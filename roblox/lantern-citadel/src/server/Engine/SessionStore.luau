--!strict
--[[
	세션 락 DataStore 래퍼 (ProfileStore 와 같은 원리를 최소 구현).

	레코드 형태: { data = <프로필>, meta = { lock = { jobId, sessionId, time }?, createdAt, updatedAt, saveCount } }
	락의 주인은 sessionId(로드마다 새로 발급)로 판단한다. 같은 서버에 빠르게 재접속해도
	이전 세션의 해제 저장이 끝나기 전에는 새 세션이 락을 잡지 않는다.

	- load: UpdateAsync 로 락을 잡는다. 다른 서버가 lockTimeout 안에 잡고 있으면 재시도하고,
	        그보다 오래된 락(서버 크래시)은 가져온다. 락 시각은 자동 저장 때마다 새로 쓰므로(하트비트)
	        lockTimeout 은 자동 저장 간격의 몇 배면 충분하다.
	        같은 서버(jobId)의 락인데 이 서버에 살아 있는 세션이 없으면(퇴장 저장이 실패해 락만 남음)
	        기다리지 않고 바로 가져온다 — 빠른 재접속이 30분 잠기는 버그 방지.
	- save: 락이 여전히 우리 것일 때만 기록한다. 아니면 세션을 lost 로 표시하고 기록하지 않는다.
	- release=true 로 저장하면 락을 푼다(플레이어 퇴장·서버 종료).

	Roblox API 는 생성자에 주입하므로 tests/mocks 로 헤드리스 테스트한다.

	품질 Phase 7 보강
	  - 재시도 간격: 지수 백오프 + 지터(backoff) — 여러 서버가 동시에 실패해도 같은 순간에 몰리지 않게, 상한 있음.
	  - 저장 직전 보정(beforeSave): 메모리의 프로필에 NaN·무한대 같은 값이 섞여도(JSON 인코딩 실패 → 저장이 영영 실패)
	    복사본을 보정해서 쓴다. 보정이 실패하면 그대로 쓴다(덮어쓰기를 포기하지는 않음).
	  - 크기 상한(measure + maxBytes): DataStore 한 값 한도(4MB)보다 크면 쓰지 않고 실패로 돌린다(이전 데이터 보존).
]]

export type DataStoreLike = {
	UpdateAsync: (self: any, key: string, transform: (any) -> any) -> any,
}

export type Options = {
	store: DataStoreLike,
	jobId: string,
	now: () -> number,
	wait: ((number) -> ())?,
	newSessionId: (() -> string)?,
	lockTimeout: number?,
	loadAttempts: number?,
	retryDelay: number?,
	saveAttempts: number?,
	releaseAttempts: number?,
	random: (() -> number)?, -- 0..1 지터용(테스트에서 고정)
	maxDelay: number?, -- 백오프 상한(초)
	beforeSave: ((any) -> any)?, -- 저장 직전 보정(복사본에)
	measure: ((any) -> number)?, -- 저장할 값의 크기(바이트). 없으면 검사 안 함
	maxBytes: number?,
}

export type Session = {
	key: string,
	sessionId: string,
	data: any,
	active: boolean,
	lost: boolean,
	loadedAt: number,
}

export type SessionStore = {
	store: DataStoreLike,
	jobId: string,
	now: () -> number,
	wait: (number) -> (),
	newSessionId: () -> string,
	lockTimeout: number,
	loadAttempts: number,
	retryDelay: number,
	saveAttempts: number,
	releaseAttempts: number,
	random: () -> number,
	maxDelay: number,
	beforeSave: ((any) -> any)?,
	measure: ((any) -> number)?,
	maxBytes: number,
	live: { [string]: string }, -- 이 서버에서 살아 있는 세션(key → sessionId)
}

local SessionStore = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

SessionStore.deepCopy = deepCopy
SessionStore.MAX_BYTES = 4000000 - 50000 -- DataStore 값 한도 4MB 에서 여유

--[[
	재시도 대기(초): base × 2^(attempt-1), 상한 cap, 그리고 ±25% 지터. r 은 0..1.
	attempt 가 커져도 cap 을 넘지 않고, 같은 attempt 라도 r 에 따라 조금씩 다르다.
]]
function SessionStore.backoff(attempt: number, base: number, cap: number, r: number): number
	local raw = base * 2 ^ math.max(0, attempt - 1)
	local capped = math.min(cap, raw)
	local jitter = 0.75 + 0.5 * math.clamp(r, 0, 1)
	return math.min(cap, capped * jitter)
end

function SessionStore.new(options: Options): SessionStore
	local counter = 0
	return {
		newSessionId = options.newSessionId or function()
			counter += 1
			return options.jobId .. "#" .. counter
		end,
		store = options.store,
		jobId = options.jobId,
		now = options.now,
		wait = options.wait or function() end,
		lockTimeout = options.lockTimeout or 30 * 60,
		loadAttempts = options.loadAttempts or 6,
		retryDelay = options.retryDelay or 3,
		saveAttempts = options.saveAttempts or 3,
		releaseAttempts = options.releaseAttempts or 5,
		random = options.random or math.random,
		maxDelay = options.maxDelay or 15,
		beforeSave = options.beforeSave,
		measure = options.measure,
		maxBytes = options.maxBytes or SessionStore.MAX_BYTES,
		live = {},
	}
end

function SessionStore.isLive(self: SessionStore, key: string): boolean
	return self.live[key] ~= nil
end

--[[
	락을 잡고 데이터를 읽는다. 새 유저면 makeDefault() 를 쓴다.
	prepare(data) 는 마이그레이션·기본값 보정 훅이다.
	반환: Session 또는 nil, 실패 사유("locked" | "error")
]]
function SessionStore.load(
	self: SessionStore,
	key: string,
	makeDefault: () -> any,
	prepare: ((any) -> any)?
): (Session?, string?)
	local lastReason = "error"
	local sessionId = self.newSessionId()
	for attempt = 1, self.loadAttempts do
		local outcome = "error"
		local now = self.now()
		local ok, result = pcall(function()
			return self.store:UpdateAsync(key, function(record)
				record = record or { data = nil, meta = { createdAt = now, saveCount = 0 } }
				record.meta = record.meta or { createdAt = now, saveCount = 0 }
				local lock = record.meta.lock
				if lock and lock.sessionId ~= sessionId and now - (lock.time or 0) < self.lockTimeout then
					local orphanHere = lock.jobId == self.jobId and self.live[key] == nil
					if not orphanHere then
						outcome = "locked"
						return nil
					end
				end
				record.meta.lock = { jobId = self.jobId, sessionId = sessionId, time = now }
				outcome = "ok"
				return record
			end)
		end)

		if ok and outcome == "ok" and type(result) == "table" then
			local data = result.data
			if data == nil then
				data = makeDefault()
			end
			if prepare then
				local prepared, preparedData = pcall(prepare, data)
				if not prepared then
					-- 보정 실패: 락을 풀어 두고 실패를 알린다(데이터는 건드리지 않음).
					pcall(function()
						self.store:UpdateAsync(key, function(record)
							local lock = record and record.meta and record.meta.lock
							if lock and lock.sessionId == sessionId then
								record.meta.lock = nil
								return record
							end
							return nil
						end)
					end)
					return nil, "error"
				end
				data = preparedData
			end
			self.live[key] = sessionId
			return {
				key = key,
				sessionId = sessionId,
				data = data,
				active = true,
				lost = false,
				loadedAt = now,
			},
				nil
		end

		lastReason = if outcome == "locked" then "locked" else "error"
		if attempt < self.loadAttempts then
			self.wait(SessionStore.backoff(attempt, self.retryDelay, self.maxDelay, self.random()))
		end
	end
	return nil, lastReason
end

--[[
	저장한다. release=true 면 락을 풀고 세션을 비활성화한다.
	반환: 성공 여부
]]
function SessionStore.save(self: SessionStore, session: Session, release: boolean?): boolean
	if not session.active then
		return false
	end
	local attempts = if release then self.releaseAttempts else self.saveAttempts
	local function forget()
		if self.live[session.key] == session.sessionId then
			self.live[session.key] = nil
		end
	end
	-- 저장할 값: 복사본을 보정하고(실패하면 그대로) 크기를 본다
	local payload = deepCopy(session.data)
	if self.beforeSave then
		local fixed, result = pcall(self.beforeSave :: any, deepCopy(session.data))
		if fixed and type(result) == "table" then
			payload = result
		end
	end
	if self.measure then
		local measured, size = pcall(self.measure :: any, payload)
		if measured and type(size) == "number" and size > self.maxBytes then
			-- 너무 크면 쓰지 않는다(이전 데이터를 지킴). 퇴장이면 세션은 닫는다.
			if release then
				session.active = false
				forget()
			end
			return false
		end
	end
	for attempt = 1, attempts do
		local now = self.now()
		local stillOurs = false
		local ok = pcall(function()
			self.store:UpdateAsync(session.key, function(record)
				local lock = record and record.meta and record.meta.lock
				if lock == nil or lock.sessionId ~= session.sessionId then
					stillOurs = false
					return nil
				end
				stillOurs = true
				record.data = payload
				record.meta.updatedAt = now
				record.meta.saveCount = (record.meta.saveCount or 0) + 1
				record.meta.lock = if release
					then nil
					else { jobId = self.jobId, sessionId = session.sessionId, time = now }
				return record
			end)
		end)
		if ok then
			if not stillOurs then
				-- 다른 서버가 락을 가져갔다. 더 이상 이 세션으로 덮어쓰지 않는다.
				session.lost = true
				session.active = false
				forget()
				return false
			end
			if release then
				session.active = false
				forget()
			end
			return true
		end
		if attempt < attempts then
			self.wait(SessionStore.backoff(attempt, 1, self.maxDelay, self.random()))
		end
	end
	if release then
		-- 퇴장 저장이 끝내 실패했다. 이 서버에서는 세션을 닫아 같은 서버 재접속이 락을 바로 가져가게 한다.
		session.active = false
		forget()
	end
	return false
end

return SessionStore
