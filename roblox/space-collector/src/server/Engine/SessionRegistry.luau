--!strict
--[[
	플레이어 ↔ 저장 세션 대장(DataService 의 본체). Roblox API 를 모르는 순수 모듈이라 헤드리스 테스트한다.

	  - release(owner): 퇴장·서버 종료가 겹쳐도 한 번만 실행한다. onLeaving(owner) 는 프로필을 아직 읽을 수
	    있을 때 부른다(퇴장 직전 정리: 워프 도착 처리 등). 해제 저장이 끝날 때까지 세션은 대장에 남아
	    get 으로 읽을 수 있고(다른 PlayerRemoving 처리기용) count 에 잡힌다(BindToClose 가 기다리게).
	    그동안 save·autosave·release 는 아무것도 안 한다.
	  - autosave(onLost): 활성 세션을 모두 저장하고, 다른 서버에 잠금을 빼앗긴 세션은 onLost 로 알린다.
	  - releaseAll(): 서버 종료(BindToClose)용. 모든 세션을 동시에 해제 저장한다(spawn 주입).
]]

local SessionStore = require(script.Parent.SessionStore)

export type Options = {
	store: SessionStore.SessionStore,
	onLeaving: ((owner: any) -> ())?,
	spawn: ((fn: () -> ()) -> ())?,
	log: ((string) -> ())?,
}

export type Registry = {
	store: SessionStore.SessionStore,
	sessions: { [any]: SessionStore.Session },
	releasing: { [any]: boolean },
	onLeaving: (owner: any) -> (),
	spawn: (fn: () -> ()) -> (),
	log: (string) -> (),
}

local SessionRegistry = {}

function SessionRegistry.new(options: Options): Registry
	return {
		store = options.store,
		sessions = {},
		releasing = {},
		onLeaving = options.onLeaving or function() end,
		spawn = options.spawn or function(fn)
			fn()
		end,
		log = options.log or function() end,
	}
end

function SessionRegistry.add(self: Registry, owner: any, session: SessionStore.Session)
	self.sessions[owner] = session
end

function SessionRegistry.session(self: Registry, owner: any): SessionStore.Session?
	return self.sessions[owner]
end

-- 활성 세션의 데이터. 잠금을 잃었거나 해제된 세션은 nil(더 이상 바꾸면 안 됨)
function SessionRegistry.get(self: Registry, owner: any): any
	local session = self.sessions[owner]
	if session and session.active then
		return session.data
	end
	return nil
end

function SessionRegistry.save(self: Registry, owner: any): boolean
	local session = self.sessions[owner]
	if session == nil or self.releasing[owner] then
		return false
	end
	return SessionStore.save(self.store, session, false)
end

-- 반환: 이번 호출이 실제로 해제 저장을 했고 성공했는지
function SessionRegistry.release(self: Registry, owner: any): boolean
	local session = self.sessions[owner]
	if session == nil or self.releasing[owner] then
		return false
	end
	self.releasing[owner] = true
	local ok, err = pcall(self.onLeaving :: any, owner)
	if not ok then
		self.log("onLeaving error: " .. tostring(err))
	end
	local saved = SessionStore.save(self.store, session, true)
	self.sessions[owner] = nil
	self.releasing[owner] = nil
	if not saved then
		self.log("release save failed for " .. tostring(owner))
	end
	return saved
end

function SessionRegistry.autosave(self: Registry, onLost: ((owner: any) -> ())?)
	for owner, session in self.sessions do
		if session.active and not self.releasing[owner] then
			self.spawn(function()
				SessionStore.save(self.store, session, false)
				if session.lost and onLost then
					onLost(owner)
				end
			end)
		end
	end
end

-- 반환: 해제 저장을 시작한 세션 수
function SessionRegistry.releaseAll(self: Registry, onDone: (() -> ())?): number
	local owners = {}
	for owner in self.sessions do
		if not self.releasing[owner] then
			table.insert(owners, owner)
		end
	end
	for _, owner in owners do
		self.spawn(function()
			SessionRegistry.release(self, owner)
			if onDone then
				onDone()
			end
		end)
	end
	return #owners
end

function SessionRegistry.count(self: Registry): number
	local n = 0
	for _ in self.sessions do
		n += 1
	end
	return n
end

return SessionRegistry
