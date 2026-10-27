--!nonstrict
--[[
	헤드리스 스모크 테스트: 서버의 성계·정거장·채굴 노드·광석 조각·우주선·해적 드론 생성과
	클라이언트 UI 조립을 Lune 의 Roblox 인스턴스(@lune/roblox, 실제 API 덤프로 속성·열거형 이름을 검사)로
	실행한다. 물리·네트워크·DataStore 는 없으므로 동작 검증이 아니라 "잘못된 속성/열거형/nil 접근" 검사용이다.
	가상 DataModel 도구는 공통 엔진 폴더의 것을 재사용한다.
	사용: lune run tests/smoke.luau
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local VirtualGame = require("../../space-collector/tests/lib/VirtualGame")

local real = roblox.Instance.new("DataModel")
local realWorkspace = real:GetService("Workspace")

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

for _, className in { "TextButton", "ImageButton" } do
	for _, eventName in { "Activated", "InputBegan", "InputEnded", "MouseButton1Click" } do
		roblox.implementProperty(className, eventName, function()
			return event()
		end)
	end
end
for _, className in { "Frame", "ScrollingFrame" } do
	for _, eventName in { "InputBegan", "InputEnded" } do
		roblox.implementProperty(className, eventName, function()
			return event()
		end)
	end
	roblox.implementMethod(className, "GetPropertyChangedSignal", function()
		return event()
	end)
end

local playerGui = roblox.Instance.new("Folder")
playerGui.Name = "PlayerGui"
local localPlayer = {
	UserId = 1,
	Name = "Tester",
	DisplayName = "Tester",
	Character = nil,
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
		GetPlayerByUserId = function()
			return nil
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
	TweenService = {
		Create = function()
			return { Play = function() end }
		end,
	},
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
	TweenInfo = {
		new = function()
			return {}
		end,
	},
	Enum = roblox.Enum,
	Random = RandomShim,
	task = task,
	warn = function(...)
		print("[warn]", ...)
	end,
})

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

check("every server and client module loads", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	for _, folder in { Server.Services, Client.Controllers, Client.UI } do
		for _, module in folder:GetChildren() do
			if module.ClassName == "ModuleScript" then
				virtualRequire(module)
			end
		end
	end
	virtualRequire(Client.Net)
	virtualRequire(Client.Store)
end)

check("WorldService.init builds 3 systems, stations and 8 sites", function()
	local WorldService = virtualRequire(Server.Services.WorldService)
	local Systems = virtualRequire(Shared.Game.Config.Systems)
	WorldService.init()
	local world = realWorkspace:FindFirstChild("World")
	for _, zone in Systems.list do
		local system = world:FindFirstChild(zone.id)
		local station = system and system:FindFirstChild("Station")
		assert(
			station and station:FindFirstChild("Deck") and station:FindFirstChild("Gate"),
			"station " .. zone.id
		)
		assert(station:GetAttribute("StationId") == Systems.info[zone.id].station, "station id")
		for _, siteId in Systems.info[zone.id].sites do
			assert(system:FindFirstChild(siteId), "site " .. siteId)
			assert(WorldService.nodesFolder(siteId), "nodes folder " .. siteId)
		end
		assert(WorldService.fragmentsFolder(zone.id), "fragments folder")
		local dock = WorldService.spawnCFrame(zone.id).Position
		assert(WorldService.dockedAt(dock) == Systems.info[zone.id].station, "dock spot is inside dock range")
		assert(
			WorldService.systemAt(WorldService.sitePosition(Systems.info[zone.id].sites[1])) == zone.id,
			"site in system"
		)
	end
	assert(WorldService.board(), "leaderboard board")
end)

check("MiningService spawns every node kind and every ore fragment", function()
	local MiningService = virtualRequire(Server.Services.MiningService)
	local Nodes = virtualRequire(Shared.Game.Config.Nodes)
	local Items = virtualRequire(Shared.Game.Config.Items)
	MiningService.init()
	for index, node in Nodes.list do
		MiningService._spawnNodePart("anchor_belt", {
			index = index,
			key = "anchor_belt:" .. index .. ":1",
			nodeId = node.id,
			respawnAt = 0,
			generation = 1,
		})
	end
	assert(MiningService.nodeCount() == #Nodes.list, "node parts")
	for _, def in Items.ores do
		local part = MiningService.spawnFragment("anchor", def.id, roblox.Vector3.new(0, 110, 0), 1)
		assert(part and part:GetAttribute("ItemId") == def.id, "fragment " .. def.id)
	end
end)

check("ShipService builds all 5 ships", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	for _, def in Ships.list do
		local record = ShipService._buildModel(localPlayer, def.id, "gold", true)
		assert(record.model:FindFirstChild("Seat"), "seat")
		assert(record.hull:FindFirstChild("Move") and record.hull:FindFirstChild("Turn"), "constraints")
		assert(record.hull:FindFirstChild("Muzzle"), "laser muzzle")
		record.model.Parent = realWorkspace
	end
end)

check("RaidService builds a pirate drone", function()
	local RaidService = virtualRequire(Server.Services.RaidService)
	local model = RaidService._buildPirate("pirate:1", roblox.Vector3.new(0, 110, 0))
	assert(model:FindFirstChild("Core") and model:GetAttribute("PirateKey") == "pirate:1")
end)

check("Client UI mounts and renders every menu", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Hud = virtualRequire(Client.Controllers.Hud)
	local Laser = virtualRequire(Client.Controllers.Laser)
	local Menus = virtualRequire(Client.Controllers.Menus)
	local Toast = virtualRequire(Client.Controllers.Toast)
	local Tutorial = virtualRequire(Client.Controllers.Tutorial)
	virtualRequire(Client.Controllers.Effects)
	local Store = virtualRequire(Client.Store)
	local screen = roblox.Instance.new("ScreenGui")
	screen.Parent = playerGui
	Hud.mount(screen)
	Laser.mount(screen)
	Menus.mount(screen)
	Toast.mount(screen)
	Tutorial.mount(screen)

	local Snapshot = virtualRequire(Shared.Game.Snapshot)
	local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
	local Actions = virtualRequire(Shared.Game.Actions)
	local Market = virtualRequire(Shared.Game.Config.Market)
	local market = Market.new()
	local profile = ProfileTemplate.new()
	local ctx = {
		now = 1800000000,
		passes = { vip = true, auto_route = true },
		dockedAt = "anchor_station",
		market = market,
	}
	Actions.collect(profile, "iron_ore", ctx)
	Actions.acceptContract(profile, "c01_iron", ctx)
	Actions.grantProduct(profile, "market_intel", ctx.now)
	profile.cargo.items.crate_letter = 1
	Store.leaderboard = { { rank = 1, name = "Tester", value = 1234 } }
	for _, docked in { "anchor_station", false } do
		ctx.dockedAt = if docked then docked else nil
		local state = Snapshot.build(profile, ctx)
		Store.state = state
		Hud.render(state)
		for _, name in Menus.NAMES do
			Menus.open(name)
		end
		Menus.close()
	end
	Hud.renderRaid({ phase = "active", systemId = "sunset", hp = 50, maxHp = 100, endsAt = os.time() + 60 })
	Laser.showResult("ok", 0.7)
	Toast.show("smoke")
end)

print(("SMOKE OK: %d checks"):format(checks))
process.exit(0)
