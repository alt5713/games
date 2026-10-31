--!strict
-- 클라이언트 스모크 하네스: Main.client 를 가짜 Instance(FakeInstance) 위에서 실제로 실행한다.
-- 서버 → 클라이언트 이벤트를 흘려 넣고, 버튼을 눌러 보고, 클라이언트가 보낸 원격 호출을 기록한다.
-- 렌더링·물리는 없다. 목적: 엔진에서만 돌던 UI 코드의 nil 인덱스·타입 오류를 테스트 단계에서 잡기.

local roblox = require("@lune/roblox")

local Loader = require("./Loader")
local FakeInstance = require("../mocks/FakeInstance")
local Signal = require("../mocks/Signal")

local ClientHarness = {}
ClientHarness.__index = ClientHarness

export type Options = { touch: boolean?, viewport: Vector2?, profile: any?, userId: number? }

function ClientHarness.new(opts: Options?)
	local o = opts or {}
	local h = setmetatable({}, ClientHarness) :: any
	h.errors = {} :: { string }
	h.sent = {} :: { { name: string, args: { any } } }
	h.queue = {} :: { { at: number, fn: any, args: { any } } }
	h.time = 0
	h.renderStepped = Signal.new()
	h.heartbeat = Signal.new()
	h.inputBegan = Signal.new()
	h.invokeResults = {} :: { [string]: any }

	-- task (가상 시계)
	local sched = {}
	function sched.spawn(fn: any, ...: any)
		local co = if type(fn) == "thread" then fn else coroutine.create(fn)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			table.insert(h.errors, tostring(err) .. "\n" .. debug.traceback(co))
		end
		return co
	end
	sched.defer = sched.spawn
	function sched.delay(t: number?, fn: any, ...: any)
		table.insert(h.queue, { at = h.time + (t or 0), fn = fn, args = { ... } })
	end
	function sched.wait(t: number?)
		local co = coroutine.running()
		table.insert(h.queue, { at = h.time + (t or 0), fn = co, args = {} })
		coroutine.yield()
		return t or 0
	end
	h.task = sched

	-- 원격 폴더 (서버가 만든 것을 흉내)
	local Remotes = Loader.new():shared("Net/Remotes")
	local folder = FakeInstance.new("Folder")
	folder.Name = Remotes.FOLDER
	h.remotes = {}
	for _, name in Remotes.Events do
		local ev: any = FakeInstance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
		ev.FireServer = function(_, ...)
			table.insert(h.sent, { name = name, args = { ... } })
		end
		h.remotes[name] = ev
	end
	for _, name in Remotes.Functions do
		local fn: any = FakeInstance.new("RemoteFunction")
		fn.Name = name
		fn.Parent = folder
		fn.InvokeServer = function(_, ...)
			local r = h.invokeResults[name]
			if type(r) == "function" then
				return r(...)
			end
			return r
		end
		h.remotes[name] = fn
	end

	-- LocalPlayer
	local player = FakeInstance.new("Player")
	player.Name = "Tester"
	player.UserId = o.userId or 77
	player.DisplayName = "Tester"
	local playerGui = FakeInstance.new("PlayerGui")
	playerGui.Name = "PlayerGui"
	playerGui.Parent = player
	h.player = player
	h.playerGui = playerGui

	-- workspace + 카메라
	local ws: any = FakeInstance.new("Workspace")
	ws.Name = "Workspace"
	local camera: any = FakeInstance.new("Camera")
	camera.ViewportSize = o.viewport or roblox.Vector2.new(1280, 720)
	camera.ScreenPointToRay = function(_, x, y)
		return { Origin = roblox.Vector3.new(x, 100, y), Direction = roblox.Vector3.new(0, -200, 0) }
	end
	camera.ViewportPointToRay = camera.ScreenPointToRay
	ws.CurrentCamera = camera
	ws.Raycast = function()
		-- 테스트가 h.rayHit(Vector3) 를 정하면 바닥에 맞은 것으로 본다
		return if h.rayHit then { Position = h.rayHit, Instance = ws } else nil
	end
	ws.BulkMoveTo = function() end
	ws.GetServerTimeNow = function()
		return h.time
	end
	h.workspace = ws
	h.camera = camera

	local touch = o.touch == true
	local services: { [string]: any } = {
		Players = { LocalPlayer = player, PlayerAdded = Signal.new(), PlayerRemoving = Signal.new() },
		UserInputService = {
			TouchEnabled = touch,
			MouseEnabled = not touch,
			KeyboardEnabled = not touch,
			GamepadEnabled = false,
			InputBegan = h.inputBegan,
			InputEnded = Signal.new(),
			InputChanged = Signal.new(),
			TouchTap = Signal.new(),
			GetMouseLocation = function()
				return roblox.Vector2.new(640, 360)
			end,
			IsKeyDown = function()
				return false
			end,
		},
		RunService = {
			RenderStepped = h.renderStepped,
			Heartbeat = h.heartbeat,
			IsClient = function()
				return true
			end,
			IsStudio = function()
				return false
			end,
		},
		ContextActionService = {
			bound = {},
			BindAction = function(self, name, fn)
				self.bound[name] = fn
			end,
			UnbindAction = function() end,
		},
		SocialService = {
			invites = 0,
			CanSendGameInviteAsync = function()
				return true
			end,
			PromptGameInvite = function(self)
				self.invites += 1
			end,
		},
		SoundService = FakeInstance.new("SoundService"),
		TweenService = {
			Create = function()
				return { Play = function() end, Cancel = function() end, Completed = Signal.new() }
			end,
		},
		Workspace = ws,
	}
	h.services = services

	-- Lune 의 EnumItem 은 접근할 때마다 새 userdata 라 == 비교가 실패할 수 있다 → 같은 객체를 돌려주는 캐시
	local enumCache: { [string]: any } = {}
	h.Enum = setmetatable({}, {
		__index = function(_, enumName: string)
			local cached = enumCache[enumName]
			if cached then
				return cached
			end
			local items: { [string]: any } = {}
			local realEnum = (roblox.Enum :: any)[enumName]
			cached = setmetatable({}, {
				__index = function(_, itemName: string)
					local item = items[itemName]
					if item == nil then
						item = realEnum[itemName]
						items[itemName] = item
					end
					return item
				end,
			})
			enumCache[enumName] = cached
			return cached
		end,
	})

	local instanceShim = setmetatable({
		new = function(className: string, parent: any?)
			return FakeInstance.new(className, parent)
		end,
	}, { __index = roblox.Instance })

	h.ctx = Loader.new({
		services = services,
		globals = {
			task = sched,
			Instance = instanceShim,
			typeof = FakeInstance.typeof,
			Enum = h.Enum,
			ColorSequence = roblox.ColorSequence,
			NumberSequence = roblox.NumberSequence,
			RaycastParams = {
				new = function()
					return {}
				end,
			},
			TweenInfo = {
				new = function(...)
					return { ... }
				end,
			},
			warn = function(...)
				table.insert(h.errors, "warn: " .. table.concat({ ... } :: any, " "))
			end,
		},
		extraChildren = { ReplicatedStorage = { [Remotes.FOLDER] = folder } },
	})
	return h
end

function ClientHarness:boot(profile: any)
	self.invokeResults.GetProfile = profile
	self.task.spawn(function()
		self.ctx:client("Main")
	end)
	self:assertNoErrors()
	return self
end

function ClientHarness:serverFire(name: string, ...: any)
	local args = table.pack(...)
	self.task.spawn(function()
		self.remotes[name].OnClientEvent:Fire(table.unpack(args, 1, args.n))
	end)
	self:assertNoErrors()
end

function ClientHarness:advance(seconds: number)
	local target = self.time + seconds
	while self.time < target - 1e-9 do
		local dt = math.min(1 / 60, target - self.time)
		self.time += dt
		self.task.spawn(function()
			self.renderStepped:Fire(dt)
			self.heartbeat:Fire(dt)
		end)
		local i = 1
		while i <= #self.queue do
			local item = self.queue[i]
			if item.at <= self.time + 1e-9 then
				table.remove(self.queue, i)
				self.task.spawn(item.fn, table.unpack(item.args))
			else
				i += 1
			end
		end
	end
	self:assertNoErrors()
end

-- PlayerGui 아래 이름으로 찾기 (첫 번째)
function ClientHarness:find(name: string): any
	for _, d in self.playerGui:GetDescendants() do
		if d.Name == name then
			return d
		end
	end
	return nil
end

function ClientHarness:findButtonByText(fragment: string): any
	for _, d in self.playerGui:GetDescendants() do
		if d.ClassName == "TextButton" and string.find(d.Text, fragment, 1, true) then
			return d
		end
	end
	return nil
end

function ClientHarness:findButtonExact(text: string): any
	for _, d in self.playerGui:GetDescendants() do
		if d.ClassName == "TextButton" and d.Text == text then
			return d
		end
	end
	return nil
end

function ClientHarness:click(button: any)
	assert(button, "button not found")
	self.task.spawn(function()
		button.Activated:Fire()
	end)
	self:assertNoErrors()
end

function ClientHarness:sentNames(): { string }
	local out = {}
	for _, s in self.sent do
		table.insert(out, s.name)
	end
	return out
end

function ClientHarness:assertNoErrors()
	if #self.errors > 0 then
		local msg = table.concat(self.errors, "\n---\n")
		table.clear(self.errors)
		error("client error: " .. msg, 2)
	end
end

return ClientHarness
