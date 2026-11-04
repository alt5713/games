--!strict
--[[
	세션 락 DataStore 래퍼 (ProfileStore 와 같은 원리를 최소 구현).

	레코드 형태: { data = <프로필>, meta = { lock = { jobId, sessionId, time }?, createdAt, updatedAt, saveCount } }
	락의 주인은 sessionId(로드마다 새로 발급)로 판단한다. 같은 서버에 빠르게 재접속해도
	이전 세션의 해제 저장이 끝나기 전에는 새 세션이 락을 잡지 않는다.

	- load: UpdateAsync 로 락을 잡는다. 다른 서버가 lockTimeout 안에 잡고 있으면 재시도하고,
	        그보다 오래된 락(서버 크래시)은 가져온다.
	- save: 락이 여전히 우리 것일 때만 기록한다. 아니면 세션을 lost 로 표시하고 기록하지 않는다.
	- release=true 로 저장하면 락을 푼다(플레이어 퇴장·서버 종료). 해제 저장은 재시도를 2번 더 한다.
	- 재시도 간격은 지수적으로 늘린다(retryDelay × 2^(n-1), 최대 maxDelay).
	- 해제 저장이 끝내 실패해 락이 남아도, 같은 서버(jobId)에 그 세션이 더 이상 살아 있지 않으면
	  다음 로드가 바로 가져온다(퇴장 저장 실패 후 같은 서버 재접속이 lockTimeout 동안 막히지 않게).
	- 자동 저장이 락 시간을 갱신하므로(heartbeat) lockTimeout 은 자동 저장 간격의 몇 배면 충분하다.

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
	maxDelay: number?,
	-- DataStore 요청 예산(GetRequestBudgetForRequestType). 자동 저장 전에 예산이 0 이면 잠깐 기다린다.
	-- 퇴장·서버 종료 저장(release)은 기다리지 않는다(데이터를 잃지 않는 쪽이 먼저).
	budget: (() -> number)?,
	budgetWait: number?,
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
	maxDelay: number,
	budget: (() -> number)?,
	budgetWait: number,
	-- 이 서버에서 지금 살아 있는 세션(key → sessionId)
	live: { [string]: string },
}

local SessionStore = {}

local function backoff(self: SessionStore, attempt: number): number
	return math.min(self.maxDelay, self.retryDelay * 2 ^ (attempt - 1))
end

SessionStore.backoff = backoff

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
		maxDelay = options.maxDelay or 15,
		budget = options.budget,
		budgetWait = options.budgetWait or 5,
		live = {},
	}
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
				local staleHere = lock ~= nil
					and lock.jobId == self.jobId
					and self.live[key] ~= lock.sessionId
				if
					lock
					and lock.sessionId ~= sessionId
					and not staleHere
					and now - (lock.time or 0) < self.lockTimeout
				then
					outcome = "locked"
					return nil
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
			self.wait(backoff(self, attempt))
		end
	end
	return nil, lastReason
end

-- 요청 예산이 없으면 budgetWait 초까지 0.5초씩 기다린다. 반환: 기다린 뒤 예산이 있었는지
function SessionStore.waitForBudget(self: SessionStore): boolean
	local budget = self.budget
	if budget == nil then
		return true
	end
	local waited = 0
	while waited < self.budgetWait do
		local ok, left = pcall(budget)
		if not ok or type(left) ~= "number" or left > 0 then
			return true -- 예산을 못 읽으면 그냥 시도한다(재시도·백오프가 따로 있다)
		end
		self.wait(0.5)
		waited += 0.5
	end
	return false
end

--[[
	저장한다. release=true 면 락을 풀고 세션을 비활성화한다.
	반환: 성공 여부
]]
function SessionStore.save(self: SessionStore, session: Session, release: boolean?): boolean
	if not session.active then
		return false
	end
	local function forget()
		if self.live[session.key] == session.sessionId then
			self.live[session.key] = nil
		end
	end
	local attempts = if release then self.saveAttempts + 2 else self.saveAttempts
	if not release then
		SessionStore.waitForBudget(self)
	end
	for attempt = 1, attempts do
		local now = self.now()
		local stillOurs = false
		local payload = deepCopy(session.data)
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
			self.wait(backoff(self, attempt))
		end
	end
	if release then
		-- 끝내 실패: 이 서버에서는 세션을 끝낸다. 남은 락은 같은 서버 재접속이면 바로, 아니면 lockTimeout 뒤 풀린다.
		session.active = false
		forget()
	end
	return false
end

return SessionStore
