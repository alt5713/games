--!strict
--[[
	세션 락 DataStore 래퍼 (ProfileStore 와 같은 원리를 최소 구현).

	레코드 형태: { data = <프로필>, meta = { lock = { jobId, sessionId, time }?, createdAt, updatedAt, saveCount } }
	락의 주인은 sessionId(로드마다 새로 발급)로 판단한다. 같은 서버에 빠르게 재접속해도
	이전 세션의 해제 저장이 끝나기 전에는 새 세션이 락을 잡지 않는다.

	- load: UpdateAsync 로 락을 잡는다. 다른 서버가 lockTimeout 안에 잡고 있으면 재시도하고,
	        그보다 오래된 락(서버 크래시)은 가져온다.
	- save: 락이 여전히 우리 것일 때만 기록한다. 아니면 세션을 lost 로 표시하고 기록하지 않는다.
	- release=true 로 저장하면 락을 푼다(플레이어 퇴장·서버 종료).
	- forceLoadAfter(선택): 그 횟수만큼 기다려도 락이 안 풀리면(이전 서버의 해제 저장이 실패·지연)
	        락을 넘겨받는다. 이전 서버는 다음 저장에서 lost 를 보고 더 쓰지 않는다(덮어쓰기 없음).
	- 저장할 데이터는 UpdateAsync 의 변환 함수가 실제로 실행되는 순간에 복사한다.
	        저장 요청이 겹쳐 순서가 바뀌어도 오래된 사본이 새 데이터를 덮어쓰지 않는다.
	- budget(선택): 남은 DataStore 요청 예산을 돌려주는 함수. 0 이면 잠깐 기다렸다가 보낸다.
	- jitter(선택, 별가루 청소단 Quality Phase 7): 0~1 난수 함수. 재시도 대기에 retryDelay × 난수를 더해
	        서버 종료·장애 뒤 여러 서버가 같은 순간에 몰려 재시도하지 않게 한다. 없으면 예전과 똑같다.

	Roblox API 는 생성자에 주입하므로 tests/mocks 로 헤드리스 테스트한다.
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
	forceLoadAfter: number?,
	budget: (() -> number)?,
	budgetWaits: number?,
	jitter: (() -> number)?,
}

export type Session = {
	key: string,
	sessionId: string,
	data: any,
	active: boolean,
	lost: boolean,
	loadedAt: number,
	tookOverLock: boolean?, -- 오래 안 풀린 락을 넘겨받아 로드했는지(로그·분석용)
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
	forceLoadAfter: number?,
	budget: (() -> number)?,
	budgetWaits: number,
	jitter: (() -> number)?,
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
		releaseAttempts = options.releaseAttempts or options.saveAttempts or 3,
		forceLoadAfter = options.forceLoadAfter,
		budget = options.budget,
		budgetWaits = options.budgetWaits or 5,
		jitter = options.jitter,
	}
end

-- 재시도 대기 + 선택 지터(0 ~ retryDelay 초)
local function backoff(self: SessionStore, base: number)
	local extra = 0
	local jitter = self.jitter
	if jitter then
		local ok, value = pcall(jitter)
		if ok and type(value) == "number" and value == value then
			extra = math.clamp(value, 0, 1) * self.retryDelay
		end
	end
	self.wait(base + extra)
end

-- 요청 예산이 바닥났으면 조금씩 기다린다(최대 budgetWaits 초). 그래도 없으면 그냥 보낸다(Roblox 가 대기열에 넣음).
local function awaitBudget(self: SessionStore)
	local budget = self.budget
	if budget == nil then
		return
	end
	for _ = 1, self.budgetWaits do
		local ok, left = pcall(budget)
		if not ok or type(left) ~= "number" or left >= 1 then
			return
		end
		self.wait(1)
	end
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
	local tookOver = false
	for attempt = 1, self.loadAttempts do
		local outcome = "error"
		local now = self.now()
		local force = self.forceLoadAfter ~= nil and attempt > (self.forceLoadAfter :: number)
		awaitBudget(self)
		local ok, result = pcall(function()
			return self.store:UpdateAsync(key, function(record)
				record = record or { data = nil, meta = { createdAt = now, saveCount = 0 } }
				record.meta = record.meta or { createdAt = now, saveCount = 0 }
				local lock = record.meta.lock
				tookOver = false
				if lock and lock.sessionId ~= sessionId and now - (lock.time or 0) < self.lockTimeout then
					if not force then
						outcome = "locked"
						return nil
					end
					tookOver = true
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
			return {
				key = key,
				sessionId = sessionId,
				data = data,
				active = true,
				lost = false,
				loadedAt = now,
				tookOverLock = tookOver,
			},
				nil
		end

		lastReason = if outcome == "locked" then "locked" else "error"
		if attempt < self.loadAttempts then
			backoff(self, self.retryDelay * attempt)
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
	for attempt = 1, attempts do
		local stillOurs = false
		awaitBudget(self)
		local ok = pcall(function()
			self.store:UpdateAsync(session.key, function(record)
				local lock = record and record.meta and record.meta.lock
				if lock == nil or lock.sessionId ~= session.sessionId then
					stillOurs = false
					return nil
				end
				stillOurs = true
				-- 지금 이 순간의 데이터를 복사한다(먼저 보낸 저장이 늦게 실행돼도 최신 상태를 쓴다)
				local now = self.now()
				record.data = deepCopy(session.data)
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
				return false
			end
			if release then
				session.active = false
			end
			return true
		end
		if attempt < attempts then
			backoff(self, attempt)
		end
	end
	return false
end

return SessionStore
