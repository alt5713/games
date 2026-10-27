--!strict
-- DataStore 래퍼 (ProfileStore 대신 직접 구현).
-- - 세션 락: 다른 서버가 쓰는 중인 데이터는 덮어쓰지 않는다 (로비↔매치 이동 시 이중 저장 방지)
-- - 재시도: DataStore 호출 실패 시 지수 백오프로 재시도
-- - 자동 저장 + 퇴장/종료(BindToClose) 시 저장·락 해제
-- 의존성(DataStoreService, 시계, 대기 함수)을 주입받아 Lune 에서 테스트한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Profile = require(ReplicatedStorage.Shared.Meta.Profile)

local DataService = {}
DataService.__index = DataService

DataService.STORE_NAME = "NBT_Profiles_v1"
DataService.LOCK_TIMEOUT = 30 * 60 -- 이보다 오래된 락은 끊긴 서버로 보고 가져온다
DataService.LOAD_ATTEMPTS = 5
DataService.AUTOSAVE_INTERVAL = 120

export type Options = {
	dataStoreService: any,
	jobId: string,
	now: () -> number,
	wait: ((number) -> ())?,
	retries: number?,
	storeName: string?,
}

type Record = { data: any, lock: { jobId: string, time: number }? }

function DataService.new(opts: Options)
	local self = setmetatable({}, DataService)
	self.store = opts.dataStoreService:GetDataStore(opts.storeName or DataService.STORE_NAME)
	self.jobId = opts.jobId
	self.now = opts.now
	self.wait = opts.wait or function(_s: number) end
	self.retries = opts.retries or 3
	self.profiles = {} :: { [number]: Profile.Data }
	self.dirty = {} :: { [number]: boolean }
	return self
end

local function key(userId: number): string
	return "u_" .. userId
end

-- DataStore 호출 재시도 래퍼
function DataService:_retry<T>(fn: () -> T): (boolean, T | string)
	local lastErr: any = nil
	for attempt = 1, self.retries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < self.retries then
			self.wait(2 ^ (attempt - 1))
		end
	end
	return false, tostring(lastErr)
end

-- 로드 + 세션 락 획득. 반환: (profile?, err?)
function DataService:load(userId: number): (Profile.Data?, string?)
	if self.profiles[userId] then
		return self.profiles[userId], nil
	end
	for attempt = 1, DataService.LOAD_ATTEMPTS do
		local lockedByOther = false
		local loaded: any = nil
		local ok, err = self:_retry(function()
			return self.store:UpdateAsync(key(userId), function(old: Record?)
				-- UpdateAsync 콜백은 여러 번 호출될 수 있으므로 매번 초기화
				lockedByOther = false
				loaded = nil
				local now: number = self.now()
				local record: Record = if type(old) == "table" then old else { data = nil, lock = nil }
				local lock = record.lock
				if lock and lock.jobId ~= self.jobId and now - lock.time < DataService.LOCK_TIMEOUT then
					lockedByOther = true
					return nil :: any -- 변경 취소
				end
				record.data = Profile.reconcile(record.data, now)
				record.lock = { jobId = self.jobId, time = now }
				loaded = record.data
				return record :: any
			end)
		end)
		if not ok then
			return nil, "datastore_error: " .. tostring(err)
		end
		if not lockedByOther and loaded then
			self.profiles[userId] = loaded
			return loaded, nil
		end
		if attempt < DataService.LOAD_ATTEMPTS then
			self.wait(2)
		end
	end
	return nil, "session_locked"
end

function DataService:get(userId: number): Profile.Data?
	return self.profiles[userId]
end

function DataService:markDirty(userId: number)
	self.dirty[userId] = true
end

-- 저장. release=true 면 락 해제(퇴장 시). 다른 서버가 락을 가져갔으면 덮어쓰지 않는다.
function DataService:save(userId: number, release: boolean?): (boolean, string?)
	local data = self.profiles[userId]
	if not data then
		return false, "not_loaded"
	end
	local stolen = false
	local ok, err = self:_retry(function()
		return self.store:UpdateAsync(key(userId), function(old: Record?)
			stolen = false
			local record: Record = if type(old) == "table" then old else { data = nil, lock = nil }
			if record.lock and record.lock.jobId ~= self.jobId then
				stolen = true
				return nil :: any
			end
			record.data = data
			record.lock = if release then nil else { jobId = self.jobId, time = self.now() }
			return record :: any
		end)
	end)
	if not ok then
		return false, "datastore_error: " .. tostring(err)
	end
	if stolen then
		return false, "lock_lost"
	end
	self.dirty[userId] = nil
	return true, nil
end

function DataService:release(userId: number): (boolean, string?)
	local ok, err = self:save(userId, true)
	self.profiles[userId] = nil
	self.dirty[userId] = nil
	return ok, err
end

-- 프로필 변경 헬퍼: fn 이 false 를 반환하면 변경 없음으로 본다
function DataService:update(userId: number, fn: (Profile.Data) -> boolean?): boolean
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

function DataService:autosave()
	for userId in self.profiles do
		self:save(userId, false) -- 락 갱신 겸 저장
	end
end

function DataService:releaseAll()
	local ids = {}
	for userId in self.profiles do
		table.insert(ids, userId)
	end
	for _, userId in ids do
		self:release(userId)
	end
end

return DataService
