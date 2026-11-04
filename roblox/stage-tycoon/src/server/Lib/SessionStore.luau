--!strict
--[[
	세션 락 DataStore 래퍼 (ProfileStore 와 같은 원리를 최소 구현).

	레코드 형태: { data = <프로필>, meta = { lock = { jobId, sessionId, time }?, createdAt, updatedAt, saveCount } }
	락의 주인은 sessionId(로드마다 새로 발급)로 판단한다. 같은 서버에 빠르게 재접속해도
	이전 세션의 해제 저장이 끝나기 전에는 새 세션이 락을 잡지 않는다.

	- load: UpdateAsync 로 락을 잡는다. 다른 서버가 lockTimeout 안에 잡고 있으면 재시도하고,
	        그보다 오래된 락(서버 크래시)은 가져온다.
	- save: 락이 여전히 우리 것일 때만 기록한다. 아니면 세션을 lost 로 표시하고 기록하지 않는다.
	        실패하면 지수 백오프(1, 2, 4초 …)로 재시도한다. 시도할 때마다 최신 데이터를 다시 복사한다.
	- release=true 로 저장하면 락을 푼다(플레이어 퇴장·서버 종료).
	- 저장 순서 보장: 저장마다 seq 를 올려 meta.lastWrite 에 남긴다. 같은 세션의 더 새 저장이 이미
	  기록돼 있으면 늦게 도착한 옛 스냅샷은 쓰지 않는다(동시 저장·재시도 경합 방지).
	- 락 하트비트: 자동 저장(60초)이 락 시각을 갱신하므로 lockTimeout(기본 10분)보다 오래된 락은
	  죽은 서버의 것으로 보고 가져온다.
	- 같은 서버 재접속: 이 서버의 이전 세션이 이미 끝났다면(해제 저장 실패 포함) 기다리지 않고
	  락을 넘겨받는다. 살아 있는 세션이 있으면 해제 저장을 기다린다.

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
	saveBackoff: number?,
}

export type Session = {
	key: string,
	sessionId: string,
	data: any,
	active: boolean,
	lost: boolean,
	loadedAt: number,
	seq: number,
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
	saveBackoff: number,
	-- 이 서버에서 살아 있는 세션: key → sessionId
	held: { [string]: string },
}

local SessionStore = {}

SessionStore.DEFAULT_LOCK_TIMEOUT = 10 * 60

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
		lockTimeout = options.lockTimeout or SessionStore.DEFAULT_LOCK_TIMEOUT,
		loadAttempts = options.loadAttempts or 6,
		retryDelay = options.retryDelay or 3,
		saveAttempts = options.saveAttempts or 4,
		saveBackoff = options.saveBackoff or 1,
		held = {},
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
				local fresh = lock ~= nil and now - (lock.time or 0) < self.lockTimeout
				-- 이 서버가 잡았던 락인데 그 세션이 이미 끝났으면(해제 실패 등) 바로 넘겨받는다.
				local orphanedHere = lock ~= nil and lock.jobId == self.jobId and self.held[key] == nil
				if fresh and lock.sessionId ~= sessionId and not orphanedHere then
					outcome = "locked"
					return nil
				end
				record.meta.lock = { jobId = self.jobId, sessionId = sessionId, time = now }
				-- 락을 잡는 순간 이 서버의 살아 있는 세션으로 표시한다(로드 중 같은 서버 재접속이 가로채지 못하게).
				self.held[key] = sessionId
				outcome = "ok"
				return record
			end)
		end)

		if not (ok and outcome == "ok") and self.held[key] == sessionId then
			self.held[key] = nil
		end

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
					if self.held[key] == sessionId then
						self.held[key] = nil
					end
					return nil, "error"
				end
				data = preparedData
			end
			self.held[key] = sessionId
			return {
				key = key,
				sessionId = sessionId,
				data = data,
				active = true,
				lost = false,
				loadedAt = now,
				seq = 0,
			},
				nil
		end

		lastReason = if outcome == "locked" then "locked" else "error"
		if attempt < self.loadAttempts then
			self.wait(self.retryDelay * attempt)
		end
	end
	return nil, lastReason
end

local function endSession(self: SessionStore, session: Session)
	session.active = false
	if self.held[session.key] == session.sessionId then
		self.held[session.key] = nil
	end
end

--[[
	저장한다. release=true 면 락을 풀고 세션을 비활성화한다.
	release 저장이 끝내 실패해도 세션은 끝난 것으로 처리한다(같은 서버 재접속이 막히지 않도록).
	반환: 성공 여부
]]
function SessionStore.save(self: SessionStore, session: Session, release: boolean?): boolean
	if not session.active then
		return false
	end
	for attempt = 1, self.saveAttempts do
		local now = self.now()
		local stillOurs = false
		local releasedByUs = false
		session.seq += 1
		local seq = session.seq
		local payload = deepCopy(session.data)
		local ok = pcall(function()
			self.store:UpdateAsync(session.key, function(record)
				local lock = record and record.meta and record.meta.lock
				if lock == nil or lock.sessionId ~= session.sessionId then
					stillOurs = false
					-- 같은 세션의 다른 저장(퇴장·종료 시 해제)이 먼저 락을 푼 경우는 상실이 아니다.
					local last = record and record.meta and record.meta.lastWrite
					releasedByUs = lock == nil and last ~= nil and last.sessionId == session.sessionId
					return nil
				end
				stillOurs = true
				local last = record.meta.lastWrite
				local newer = last ~= nil and last.sessionId == session.sessionId and (last.seq or 0) > seq
				if newer then
					-- 더 새 스냅샷이 이미 기록됨: 데이터는 두고, 해제만 반영한다.
					if not release then
						return nil
					end
					record.meta.lock = nil
					return record
				end
				record.data = payload
				record.meta.updatedAt = now
				record.meta.saveCount = (record.meta.saveCount or 0) + 1
				record.meta.lastWrite = { sessionId = session.sessionId, seq = seq }
				record.meta.lock = if release
					then nil
					else { jobId = self.jobId, sessionId = session.sessionId, time = now }
				return record
			end)
		end)
		if ok then
			if releasedByUs then
				endSession(self, session)
				return true
			end
			if not stillOurs then
				-- 다른 서버가 락을 가져갔다(또는 이미 해제됨). 더 이상 이 세션으로 덮어쓰지 않는다.
				session.lost = true
				endSession(self, session)
				return false
			end
			if release then
				endSession(self, session)
			end
			return true
		end
		if attempt < self.saveAttempts then
			self.wait(self.saveBackoff * 2 ^ (attempt - 1))
		end
	end
	if release then
		endSession(self, session)
	end
	return false
end

return SessionStore
