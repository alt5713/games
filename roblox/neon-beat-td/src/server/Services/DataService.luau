--!strict
-- DataStore 래퍼 (ProfileStore 대신 직접 구현).
-- - 세션 락: 로드할 때 {jobId, session} 락을 걸고, 저장은 "내 세션 락이 그대로 있을 때만" 한다.
--   락이 없어졌거나(다른 서버가 오래된 락을 인수 후 해제) 다른 세션이면 덮어쓰지 않고 lock_lost.
-- - 재시도: DataStore 호출 실패 시 지수 백오프(+지터, 상한)로 재시도. 예산 초과 시 오류 반환.
-- - 데이터 버전: Profile.migrate 로 구버전을 올린다. 이 서버보다 새 버전 데이터는 로드 거부(다운그레이드 손실 방지).
-- - 동시성: 같은 유저의 load 는 한 번만 진행(나머지는 결과를 기다림), save 는 직렬화(진행 중이면 1회로 합침).
-- - 자동 저장 + 퇴장/종료(BindToClose) 시 저장·락 해제.
-- 의존성(DataStoreService, 시계, 대기 함수)을 주입받아 Lune 에서 테스트한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Profile = require(ReplicatedStorage.Shared.Meta.Profile)

local DataService = {}
DataService.__index = DataService

DataService.STORE_NAME = "NBT_Profiles_v1"
DataService.LOCK_TIMEOUT = 30 * 60 -- 이보다 오래된 락은 끊긴 서버로 보고 가져온다
DataService.LOAD_ATTEMPTS = 5
DataService.AUTOSAVE_INTERVAL = 120
DataService.BACKOFF_BASE = 1
DataService.BACKOFF_MAX = 8

export type Options = {
	dataStoreService: any,
	jobId: string,
	now: () -> number,
	wait: ((number) -> ())?,
	retries: number?,
	storeName: string?,
	random: (() -> number)?, -- 0~1, 백오프 지터 (테스트에서 고정)
	onLockLost: ((userId: number) -> ())?,
}

type Lock = { jobId: string, session: string?, time: number }
type Record = { data: any, lock: Lock?, corrupt: { at: number, kind: string, raw: string? }? }

type SaveState = { pending: boolean, release: boolean, ok: boolean, err: string? }

type Fields = {
	store: any,
	jobId: string,
	now: () -> number,
	wait: (number) -> (),
	random: () -> number,
	retries: number,
	onLockLost: ((userId: number) -> ())?,
	profiles: { [number]: Profile.Data },
	sessions: { [number]: string },
	dirty: { [number]: boolean },
	loading: { [number]: { done: boolean, data: Profile.Data?, err: string? } },
	saving: { [number]: SaveState },
	releasing: { [number]: boolean },
	sessionCounter: number,
	stats: { retries: number, lockLost: number, saves: number, repaired: number, corrupt: number },
}

export type DataService = typeof(setmetatable({} :: Fields, DataService))

function DataService.new(opts: Options): DataService
	local fields: Fields = {
		store = opts.dataStoreService:GetDataStore(opts.storeName or DataService.STORE_NAME),
		jobId = opts.jobId,
		now = opts.now,
		wait = opts.wait or function(_s: number) end,
		random = opts.random or math.random,
		retries = opts.retries or 4,
		onLockLost = opts.onLockLost,
		profiles = {},
		sessions = {},
		dirty = {},
		loading = {},
		saving = {},
		releasing = {},
		sessionCounter = 0,
		stats = { retries = 0, lockLost = 0, saves = 0, repaired = 0, corrupt = 0 },
	}
	return setmetatable(fields, DataService)
end

local function key(userId: number): string
	return "u_" .. userId
end

-- 지수 백오프 대기 시간: base·2^(n-1) 에 ±25% 지터, 상한 BACKOFF_MAX
function DataService.backoff(self: DataService, attempt: number): number
	local base = math.min(DataService.BACKOFF_MAX, DataService.BACKOFF_BASE * 2 ^ (attempt - 1))
	return base * (0.75 + 0.5 * self.random())
end

-- DataStore 호출 재시도 래퍼
function DataService._retry<T>(self: DataService, fn: () -> T): (boolean, any)
	local lastErr: any = nil
	for attempt = 1, self.retries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < self.retries then
			self.stats.retries += 1
			self.wait(self:backoff(attempt))
		end
	end
	return false, tostring(lastErr)
end

-- 로드 + 세션 락 획득. 반환: (profile?, err?)
-- err: "datastore_error: …" | "session_locked" | "newer_version"
function DataService.load(self: DataService, userId: number): (Profile.Data?, string?)
	-- 같은 서버로 빠르게 재접속: 이전 세션의 해제 저장이 끝날 때까지 기다린 뒤 새로 로드한다
	-- (기다리지 않으면 곧 지워질 이전 프로필을 돌려받아 새 세션이 저장되지 않는다)
	while self.releasing[userId] do
		self.wait(0.1)
	end
	local existing = self.profiles[userId]
	if existing then
		return existing, nil
	end
	-- 같은 유저의 로드가 이미 진행 중이면 그 결과를 기다린다 (중복 락 획득 방지)
	local inflight = self.loading[userId]
	if inflight then
		while not inflight.done do
			self.wait(0.1)
		end
		return inflight.data, inflight.err
	end
	local entry: { done: boolean, data: Profile.Data?, err: string? } =
		{ done = false, data = nil, err = nil }
	self.loading[userId] = entry
	local data, err = self:_load(userId)
	entry.data, entry.err, entry.done = data, err, true
	self.loading[userId] = nil
	return data, err
end

function DataService._load(self: DataService, userId: number): (Profile.Data?, string?)
	self.sessionCounter += 1
	local session = self.jobId .. "#" .. self.sessionCounter
	for attempt = 1, DataService.LOAD_ATTEMPTS do
		local lockedByOther = false
		local tooNew = false
		local wasCorrupt = false
		local loaded: any = nil
		local ok, err = self:_retry(function()
			return self.store:UpdateAsync(key(userId), function(old: any): any
				-- UpdateAsync 콜백은 여러 번 호출될 수 있으므로 매번 초기화
				lockedByOther, tooNew, loaded, wasCorrupt = false, false, nil, false
				local now: number = self.now()
				local record: Record = if type(old) == "table" then old else { data = nil, lock = nil }
				-- 손상된 레코드(테이블이 아님 / data 가 테이블이 아님): 새 프로필로 시작하되 원본 일부를 남긴다
				local rawData = if type(old) == "table" then old.data else old
				if rawData ~= nil and type(rawData) ~= "table" then
					wasCorrupt = true
					record = {
						data = nil,
						lock = if type(old) == "table" then old.lock else nil,
						corrupt = {
							at = now,
							kind = type(rawData),
							raw = string.sub(tostring(rawData), 1, 500),
						},
					}
				end
				local lock = record.lock
				-- 이 서버의 이전 세션이 남긴 락(해제 저장 실패 등)은 지금 이 유저를 들고 있지 않으면 인수한다
				local ownStale = lock ~= nil and lock.jobId == self.jobId and self.sessions[userId] == nil
				if
					lock
					and lock.session ~= session
					and not ownStale
					and now - lock.time < DataService.LOCK_TIMEOUT
				then
					lockedByOther = true
					return nil -- 변경 취소
				end
				if Profile.isNewer(record.data) then
					tooNew = true
					return nil
				end
				record.data = Profile.migrate(record.data, now)
				record.lock = { jobId = self.jobId, session = session, time = now }
				loaded = record.data
				return record
			end)
		end)
		if not ok then
			return nil, "datastore_error: " .. tostring(err)
		end
		if tooNew then
			return nil, "newer_version"
		end
		if not lockedByOther and loaded then
			if wasCorrupt then
				self.stats.corrupt += 1
				warn(
					string.format(
						"[DataService] corrupt record for %d: started fresh (original kept in record.corrupt)",
						userId
					)
				)
			end
			self.profiles[userId] = loaded
			self.sessions[userId] = session
			return loaded, nil
		end
		if attempt < DataService.LOAD_ATTEMPTS then
			self.wait(self:backoff(attempt) + 1)
		end
	end
	return nil, "session_locked"
end

function DataService.get(self: DataService, userId: number): Profile.Data?
	return self.profiles[userId]
end

function DataService.markDirty(self: DataService, userId: number)
	self.dirty[userId] = true
end

-- 락을 잃었을 때: 메모리 프로필을 버리고(더 이상 저장 불가) 알린다
function DataService._lockLost(self: DataService, userId: number)
	self.stats.lockLost += 1
	self.profiles[userId] = nil
	self.sessions[userId] = nil
	self.dirty[userId] = nil
	if self.onLockLost then
		self.onLockLost(userId)
	end
end

-- 저장. release=true 면 락 해제(퇴장 시). 내 세션 락이 아니면 덮어쓰지 않는다.
-- 같은 유저의 저장이 진행 중이면 끝난 뒤 한 번 더 저장하도록 합친다(순서 보장).
function DataService.save(self: DataService, userId: number, release: boolean?): (boolean, string?)
	if not self.profiles[userId] then
		return false, "not_loaded"
	end
	local inflight = self.saving[userId]
	if inflight then
		-- 진행 중인 저장에 합친다. 결과는 합쳐진 마지막 쓰기의 실제 결과를 그대로 돌려준다
		inflight.pending = true
		inflight.release = inflight.release or release == true
		while self.saving[userId] == inflight do
			self.wait(0.1)
		end
		return inflight.ok, inflight.err
	end
	local state: SaveState = { pending = false, release = release == true, ok = false, err = nil }
	self.saving[userId] = state
	local ok, err
	repeat
		state.pending = false
		local rel = state.release
		ok, err = self:_saveOnce(userId, rel)
		if not ok then
			-- 실패해도 해제 요청이 합쳐져 있었다면 해제 쓰기를 한 번 더 시도 (락을 남기지 않도록)
			if state.release and not rel and self.sessions[userId] then
				ok, err = self:_saveOnce(userId, true)
			end
			break
		end
	until rel or not state.pending
	state.ok, state.err = ok, err
	self.saving[userId] = nil
	return ok, err
end

function DataService._saveOnce(self: DataService, userId: number, release: boolean): (boolean, string?)
	local data = self.profiles[userId]
	local session = self.sessions[userId]
	if not data or not session then
		return false, "not_loaded"
	end
	-- 저장 직전 정리: 코드 버그로 NaN·잘못된 타입이 들어가도 DataStore 에 그대로 쓰지 않는다
	local fixes = Profile.sanitize(data)
	if fixes > 0 then
		self.stats.repaired += fixes
		warn(string.format("[DataService] repaired %d field(s) before saving %d", fixes, userId))
	end
	local lost = false
	local ok, err = self:_retry(function()
		return self.store:UpdateAsync(key(userId), function(old: any): any
			lost = false
			local record: Record = if type(old) == "table" then old else { data = nil, lock = nil }
			local lock = record.lock
			if lock == nil or lock.session ~= session then
				lost = true
				return nil
			end
			record.data = data
			record.lock = if release
				then nil
				else { jobId = self.jobId, session = session, time = self.now() }
			return record
		end)
	end)
	if not ok then
		return false, "datastore_error: " .. tostring(err)
	end
	if lost then
		self:_lockLost(userId)
		return false, "lock_lost"
	end
	self.stats.saves += 1
	self.dirty[userId] = nil
	return true, nil
end

function DataService.release(self: DataService, userId: number): (boolean, string?)
	self.releasing[userId] = true
	local ok, err = self:save(userId, true)
	self.profiles[userId] = nil
	self.sessions[userId] = nil
	self.dirty[userId] = nil
	self.releasing[userId] = nil
	return ok, err
end

-- 프로필 변경 헬퍼: fn 이 false 를 반환하면 변경 없음으로 본다
function DataService.update(self: DataService, userId: number, fn: (Profile.Data) -> boolean?): boolean
	local data = self.profiles[userId]
	if not data then
		return false
	end
	local changed = fn(data)
	if changed ~= false then
		self.dirty[userId] = true
	end
	return true
end

function DataService.autosave(self: DataService)
	local ids = {}
	for userId in self.profiles do
		table.insert(ids, userId)
	end
	for _, userId in ids do
		self:save(userId, false) -- 락 갱신 겸 저장
	end
end

-- 종료 시: 모두 병렬로 저장·해제 (BindToClose 30초 제한 안에 끝나도록)
function DataService.releaseAll(self: DataService, spawn: ((() -> ()) -> ())?)
	local ids = {}
	for userId in self.profiles do
		table.insert(ids, userId)
	end
	if not spawn then
		for _, userId in ids do
			self:release(userId)
		end
		return
	end
	local remaining = #ids
	for _, userId in ids do
		spawn(function()
			self:release(userId)
			remaining -= 1
		end)
	end
	local waited = 0
	while remaining > 0 and waited < 25 do
		self.wait(0.1)
		waited += 0.1
	end
end

return DataService
