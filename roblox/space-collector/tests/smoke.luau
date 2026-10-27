--!nonstrict
--[[
	헤드리스 스모크 테스트: 서버의 월드·우주선·수집물·거대 잔해 생성과 클라이언트 UI 조립을
	Lune 의 Roblox 인스턴스(@lune/roblox, 실제 API 덤프로 속성·열거형 이름을 검사함)로 실행한다.
	물리·네트워크·DataStore 는 없으므로 동작 검증이 아니라 "잘못된 속성/열거형/nil 접근" 검사용이다.
	사용: lune run tests/smoke.luau
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local VirtualGame = require("./lib/VirtualGame")

local real = roblox.Instance.new("DataModel")
local realWorkspace = real:GetService("Workspace")

-- Roblox Random 대체(스모크 전용)
local RandomShim = {}
RandomShim.__index = RandomShim
function RandomShim.new(_seed)
	return setmetatable({}, RandomShim)
end
function RandomShim:NextNumber(a, b)
	a, b = a or 0, b or 1
	return a + math.random() * (b - a)
end
function RandomShim:NextInteger(a, b)
	return math.random(a, b)
end

local function event()
	return {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
end

-- Lune 인스턴스에는 이벤트가 없어서 UI 가 쓰는 이벤트만 가짜로 붙인다.
for _, className in { "TextButton", "ImageButton" } do
	for _, eventName in { "Activated", "InputBegan", "InputEnded", "MouseButton1Click" } do
		roblox.implementProperty(className, eventName, function()
			return event()
		end)
	end
end

local playerGui = roblox.Instance.new("Folder")
playerGui.Name = "PlayerGui"
local localPlayer = {
	UserId = 1,
	Name = "Tester",
	DisplayName = "Tester",
	Character = nil,
	CharacterRemoving = event(),
	CharacterAdded = event(),
	CameraMinZoomDistance = 0.5,
	WaitForChild = function(_self, name)
		if name == "PlayerGui" then
			return playerGui
		end
		error("no child " .. name)
	end,
}

local stubs = {
	Players = {
		LocalPlayer = localPlayer,
		PlayerAdded = event(),
		PlayerRemoving = event(),
		GetPlayers = function()
			return {}
		end,
	},
	RunService = {
		Heartbeat = event(),
		RenderStepped = event(),
		IsStudio = function()
			return true
		end,
	},
	PhysicsService = { RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end },
	ContextActionService = { BindAction = function() end },
	UserInputService = { InputEnded = event(), InputBegan = event() },
	SocialService = {},
	MarketplaceService = {},
	DataStoreService = {},
	TweenService = {},
	SoundService = real:GetService("SoundService"),
	Debris = { AddItem = function() end },
	HttpService = {},
}

local virtualGame, virtualRequire
local gameProxy = {
	JobId = "",
	GetService = function(_self, name)
		if name == "Workspace" then
			return realWorkspace
		elseif name == "Lighting" then
			return real:GetService("Lighting")
		elseif stubs[name] then
			return stubs[name]
		end
		return virtualGame:GetService(name)
	end,
	BindToClose = function() end,
}

virtualGame, virtualRequire = VirtualGame.create(process.cwd, "default.project.json", {
	game = gameProxy,
	workspace = realWorkspace,
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	ColorSequence = roblox.ColorSequence,
	NumberSequence = roblox.NumberSequence,
	NumberRange = roblox.NumberRange,
	Enum = roblox.Enum,
	Random = RandomShim,
	task = task,
	warn = function(...)
		print("[warn]", ...)
	end,
})

-- Remotes 폴더 자리(클라이언트 Net 모듈이 기다리는 것)
VirtualGame._newNode("Remotes", "Folder", virtualGame:GetService("ReplicatedStorage"))

local checks = 0
local function check(name, fn)
	local ok, err = pcall(fn)
	checks += 1
	if not ok then
		print("SMOKE FAIL " .. name .. ": " .. tostring(err))
		process.exit(1)
	end
	print("ok  " .. name)
end

local Server = virtualGame:GetService("ServerScriptService").Server
local Shared = virtualGame:GetService("ReplicatedStorage").Shared

check("WorldService.init builds 3 planets", function()
	local WorldService = virtualRequire(Server.Services.WorldService)
	WorldService.init()
	local world = realWorkspace:FindFirstChild("World")
	assert(world, "World folder")
	for _, zoneId in { "meadow", "frost", "ember" } do
		local zone = world:FindFirstChild(zoneId)
		assert(zone and zone:FindFirstChild("Pad") and zone:FindFirstChild("Gate"), "zone parts " .. zoneId)
		assert(WorldService.itemsFolder(zoneId), "items folder " .. zoneId)
	end
end)

check("CollectService spawns every item kind", function()
	local CollectService = virtualRequire(Server.Services.CollectService)
	local Items = virtualRequire(Shared.Game.Config.Items)
	for _, def in Items.list do
		local zone = def.zones[1] or "meadow"
		local part = CollectService.spawnItem(zone, def, roblox.Vector3.new(10, 0, 10))
		assert(part:GetAttribute("ItemId") == def.id)
	end
end)

check("ShipService builds all 5 ships", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	for _, def in Ships.list do
		local record = ShipService._buildModel(localPlayer, def.id, "gold", true)
		assert(record.model:FindFirstChild("Seat"), "seat")
		assert(record.hull:FindFirstChild("Move") and record.hull:FindFirstChild("Turn"), "constraints")
		record.model.Parent = realWorkspace
	end
end)

check("BossService builds the giant debris", function()
	local BossService = virtualRequire(Server.Services.BossService)
	local model = BossService._buildModel(roblox.Vector3.new(0, 10, 0))
	assert(model:FindFirstChild("Core"))
end)

check("Client UI mounts and renders a snapshot", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Hud = virtualRequire(Client.Controllers.Hud)
	local Menus = virtualRequire(Client.Controllers.Menus)
	local Toast = virtualRequire(Client.Controllers.Toast)
	local Tutorial = virtualRequire(Client.Controllers.Tutorial)
	local Store = virtualRequire(Client.Store)
	local screen = roblox.Instance.new("ScreenGui")
	screen.Parent = playerGui
	Hud.mount(screen)
	Menus.mount(screen)
	Toast.mount(screen)
	Tutorial.mount(screen)

	local Snapshot = virtualRequire(Shared.Game.Snapshot)
	local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
	local Actions = virtualRequire(Shared.Game.Actions)
	local profile = ProfileTemplate.new()
	local ctx = { now = 1800000000, passes = { vip = true }, atSellPad = "meadow" }
	Actions.collect(profile, "stardust", ctx)
	local state = Snapshot.build(profile, ctx)
	Store.state = state
	Store.leaderboard = { { rank = 1, name = "Tester", value = 1234 } }
	Hud.render(state)
	Hud.renderBoss({ phase = "active", zoneId = "meadow", hp = 50, maxHp = 100, endsAt = os.time() + 60 })
	for _, name in { "upgrades", "shipyard", "starmap", "daily", "book", "shop" } do
		Menus.open(name)
	end
end)

print(("SMOKE OK: %d checks"):format(checks))
process.exit(0)
