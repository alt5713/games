--!strict
-- 서버 통합 테스트 하네스: Main.server 를 모킹된 서비스 위에서 그대로 부팅한다.
-- - RemoteEvent/RemoteFunction 은 가짜(클라이언트 → 서버 호출을 흉내, 서버 → 클라이언트 전송을 기록)
-- - task.spawn/wait/delay 는 가상 시계로 제어 (harness:advance(초))
-- - 나머지 Instance(Part, Model …)는 @lune/roblox 의 실제 구현을 쓴다.

local roblox = require("@lune/roblox")

local Loader = require("./Loader")
local Signal = require("../mocks/Signal")
local PlayersMock = require("../mocks/Players")
local DataStoreMock = require("../mocks/DataStoreService")
local MarketplaceMock = require("../mocks/MarketplaceService")

local ServerHarness = {}
ServerHarness.__index = ServerHarness

export type Options = {
	placeId: number?,
	dataStoreService: any?,
	marketplace: any?,
	jobId: string?,
	now: number?,
	analytics: any?,
}

-- 가상 시계 기반 task 라이브러리
local function makeScheduler(h: any)
	local sched = {}
	local queue: { { at: number, thread: thread?, fn: ((...any) -> ())?, args: { any } } } = {}
	h._queue = queue

	local function run(fn: (...any) -> (), ...: any)
		local co = coroutine.create(fn)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			table.insert(h.errors, tostring(err) .. "\n" .. debug.traceback(co))
		end
		return co
	end

	function sched.spawn(fnOrThread: any, ...: any)
		if type(fnOrThread) == "thread" then
			local ok, err = coroutine.resume(fnOrThread, ...)
			if not ok then
				table.insert(h.errors, tostring(err))
			end
			return fnOrThread
		end
		return run(fnOrThread, ...)
	end
	sched.defer = sched.spawn
	function sched.delay(t: number?, fn: (...any) -> (), ...: any)
		table.insert(queue, { at = h.time + (t or 0), fn = fn, args = { ... } })
		return nil
	end
	function sched.wait(t: number?): number
		local co = coroutine.running()
		table.insert(queue, { at = h.time + (t or 0), thread = co, args = {} })
		coroutine.yield()
		return t or 0
	end
	function sched.cancel(_thread: any) end
	return sched
end

-- 가짜 원격 이벤트/함수
local function makeInstanceShim(h: any)
	local shim = {}
	function shim.new(className: string, parent: any?): any
		local fake: any = nil
		if className == "RemoteEvent" then
			fake = { ClassName = className, Name = className, OnServerEvent = Signal.new() }
			function fake.FireClient(self, player: any, ...: any)
				h:_record(player, self.Name, { ... })
			end
			function fake.FireAllClients(self, ...: any)
				for _, p in h.players:GetPlayers() do
					h:_record(p, self.Name, { ... })
				end
			end
		elseif className == "RemoteFunction" then
			fake = { ClassName = className, Name = className, OnServerInvoke = nil }
		elseif className == "ProximityPrompt" then
			fake = { ClassName = className, Name = className, Triggered = Signal.new() }
		elseif className == "Folder" and string.find(debug.info(2, "s"), "RemoteService", 1, true) then
			fake = { ClassName = className, Name = className }
		end
		if fake then
			table.insert(h.fakes, fake)
			if parent then
				fake.Parent = parent
			end
			return fake
		end
		local inst = roblox.Instance.new(className)
		if parent then
			inst.Parent = parent
		end
		return inst
	end
	return setmetatable(shim, { __index = roblox.Instance })
end

-- 결정적 Random (Roblox Random 대용)
local function makeRandom()
	return {
		new = function(seed: number?)
			local state = (seed or 12345) % 2147483647
			local r = {}
			function r.NextNumber(_self, min: number?, max: number?): number
				state = (state * 48271) % 2147483647
				local x = state / 2147483647
				if min and max then
					return min + (max - min) * x
				end
				return x
			end
			function r.NextInteger(self, min: number, max: number): number
				return min + math.floor(r.NextNumber(self) * (max - min + 1))
			end
			return r
		end,
	}
end

function ServerHarness.new(opts: Options?)
	local o = opts or {}
	local h = setmetatable({}, ServerHarness) :: any
	h.time = 0
	h.wallClock = o.now or 1_760_000_000
	h.errors = {} :: { string }
	h.fakes = {} :: { any }
	h.sent = {} :: { [any]: { { name: string, args: { any } } } }
	h.players = PlayersMock.new()
	h.heartbeat = Signal.new()
	h.dataStores = o.dataStoreService or DataStoreMock.new()
	h.marketplace = o.marketplace or MarketplaceMock.new()
	h.workspace = roblox.Instance.new("Model")
	h.closeCallbacks = {}
	local sched = makeScheduler(h)
	h.task = sched

	local fakeOs = setmetatable({
		time = function(t: any?)
			if t ~= nil then
				return os.time(t)
			end
			return math.floor(h.wallClock + h.time)
		end,
		clock = function()
			return h.time
		end,
	}, { __index = os })

	local services: { [string]: any } = {
		Players = h.players,
		DataStoreService = h.dataStores,
		MarketplaceService = h.marketplace,
		RunService = {
			Heartbeat = h.heartbeat,
			IsStudio = function()
				return false
			end,
			IsServer = function()
				return true
			end,
		},
		Workspace = h.workspace,
		Lighting = roblox.Instance.new("Lighting"),
		AnalyticsService = o.analytics or {
			events = {},
			LogOnboardingStepEvent = function(self, player, step, name)
				table.insert(
					self.events,
					{ kind = "onboarding", userId = player.UserId, step = step, name = name }
				)
			end,
			LogFunnelStepEvent = function(self, player, funnel, sessionId, step, name)
				table.insert(self.events, {
					kind = "funnel",
					userId = player.UserId,
					funnel = funnel,
					step = step,
					name = name,
					session = sessionId,
				})
			end,
			LogCustomEvent = function(self, player, name, value)
				table.insert(
					self.events,
					{ kind = "custom", userId = player.UserId, name = name, value = value }
				)
			end,
		},
		SocialService = {
			PromptGameInvite = function() end,
			CanSendGameInviteAsync = function()
				return true
			end,
		},
	}
	h.analytics = services.AnalyticsService
	h.ctx = Loader.new({
		services = services,
		placeId = o.placeId or 0,
		jobId = o.jobId or "server-1",
		globals = {
			task = sched,
			Instance = makeInstanceShim(h),
			Random = makeRandom(),
			os = fakeOs,
			warn = function(...)
				h.warnings = h.warnings or {}
				table.insert(h.warnings, table.concat({ ... } :: any, " "))
			end,
		},
	})
	h.ctx.game.BindToClose = function(_, fn)
		table.insert(h.closeCallbacks, fn)
	end
	return h
end

function ServerHarness:boot()
	self.task.spawn(function()
		self.ctx:server("Main")
	end)
	self:assertNoErrors()
	return self
end

function ServerHarness:_record(player: any, name: string, args: { any })
	local list = self.sent[player]
	if not list then
		list = {}
		self.sent[player] = list
	end
	table.insert(list, { name = name, args = args })
end

function ServerHarness:_remote(name: string): any
	for _, f in self.fakes do
		if f.Name == name and (f.ClassName == "RemoteEvent" or f.ClassName == "RemoteFunction") then
			return f
		end
	end
	error("no remote " .. name)
end

-- 플레이어 접속 (프로필 로드까지 진행)
function ServerHarness:join(userId: number, props: { [string]: any }?): any
	local p = PlayersMock.newPlayer(userId, props)
	p.Parent = self.players
	p.Character = nil
	p.CharacterAdded = Signal.new()
	p.LocaleId = (props and props.LocaleId) or "ko-kr"
	p.joinData = (props and props.joinData) or {}
	function p.GetJoinData(selfP)
		return selfP.joinData
	end
	function p.GetNetworkPing(selfP)
		return selfP.ping or 0.05
	end
	self.task.spawn(function()
		self.players:add(p)
	end)
	self:assertNoErrors()
	return p
end

function ServerHarness:leave(player: any)
	self.task.spawn(function()
		self.players:remove(player)
		player.Parent = nil
	end)
	self:assertNoErrors()
end

-- 클라이언트 → 서버 RemoteEvent
function ServerHarness:fire(player: any, name: string, ...: any)
	local args = table.pack(...)
	local remote = self:_remote(name)
	self.task.spawn(function()
		remote.OnServerEvent:Fire(player, table.unpack(args, 1, args.n))
	end)
	self:assertNoErrors()
end

-- 클라이언트 → 서버 RemoteFunction
function ServerHarness:invoke(player: any, name: string, ...: any): any
	local remote = self:_remote(name)
	assert(remote.OnServerInvoke, "no handler for " .. name)
	return remote.OnServerInvoke(player, ...)
end

-- 가상 시간 진행: Heartbeat(1/30초) + 예약된 task 실행
function ServerHarness:advance(seconds: number, frame: number?)
	local dt = frame or 1 / 30
	local target = self.time + seconds
	while self.time < target - 1e-9 do
		local step = math.min(dt, target - self.time)
		self.time += step
		self.heartbeat:Fire(step)
		self:_runDue()
	end
	self:assertNoErrors()
end

function ServerHarness:_runDue()
	local guard = 0
	while true do
		guard += 1
		assert(guard < 10000, "scheduler runaway")
		local idx = nil
		for i, item in self._queue do
			if item.at <= self.time + 1e-9 and (idx == nil or item.at < self._queue[idx].at) then
				idx = i
			end
		end
		if not idx then
			return
		end
		local item = table.remove(self._queue, idx)
		if item.thread then
			local ok, err = coroutine.resume(item.thread)
			if not ok then
				table.insert(self.errors, tostring(err) .. "\n" .. debug.traceback(item.thread))
			end
		elseif item.fn then
			self.task.spawn(item.fn, table.unpack(item.args))
		end
	end
end

-- 플레이어에게 보낸 메시지 목록 (name 필터)
function ServerHarness:messages(player: any, name: string): { { any } }
	local out = {}
	for _, m in self.sent[player] or {} do
		if m.name == name then
			table.insert(out, m.args)
		end
	end
	return out
end

function ServerHarness:lastMessage(player: any, name: string): { any }?
	local list = self:messages(player, name)
	return list[#list]
end

function ServerHarness:matchEvents(player: any, eventType: string): { any }
	local out = {}
	for _, args in self:messages(player, "MatchEvent") do
		if type(args[1]) == "table" and args[1].type == eventType then
			table.insert(out, args[1])
		end
	end
	return out
end

function ServerHarness:service(name: string): any
	return self.ctx:server("Services/" .. name)
end

function ServerHarness:shared(rel: string): any
	return self.ctx:shared(rel)
end

function ServerHarness:shutdown()
	for _, fn in self.closeCallbacks do
		self.task.spawn(fn)
	end
	self:advance(1)
end

function ServerHarness:assertNoErrors()
	if #self.errors > 0 then
		local msg = table.concat(self.errors, "\n---\n")
		table.clear(self.errors)
		error("server error: " .. msg, 2)
	end
end

return ServerHarness
