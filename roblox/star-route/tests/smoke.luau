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

-- Sound:Play/Stop 대체(Lune 에 소리 재생 없음): 연출 코드가 오류 없이 도는지만 본다
for _, method in { "Play", "Stop" } do
	roblox.implementMethod("Sound", method, function() end)
end
roblox.implementMethod("ParticleEmitter", "Emit", function() end)

-- Model:PivotTo 대체(Lune 에 없음): 주 부품만 옮긴다(스모크 전용)
roblox.implementMethod("Model", "PivotTo", function(model, cf)
	local primary = model.PrimaryPart
	if primary then
		primary.CFrame = cf
		primary.Position = cf.Position
	end
end)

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

-- Remotes 폴더와 원격(클라이언트 Net 모듈이 기다리는 것). 보낸 것·연결한 것을 기록한다
local remotesFolder = VirtualGame._newNode("Remotes", "Folder", virtualGame:GetService("ReplicatedStorage"))
local remoteLog = { sent = {}, connected = {} }
do
	local Remotes = virtualRequire(virtualGame:GetService("ReplicatedStorage").Shared.Game.Net.Remotes)
	for _, group in { Remotes.ToServer, Remotes.ToClient } do
		for name in group do
			local node = VirtualGame._newNode(name, "RemoteEvent", remotesFolder)
			rawset(node, "FireServer", function(_self, ...)
				table.insert(remoteLog.sent, { name = name, args = table.pack(...) })
			end)
			rawset(node, "OnClientEvent", {
				Connect = function(_self, _fn)
					remoteLog.connected[name] = true
					return { Disconnect = function() end }
				end,
			})
		end
	end
end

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
	local Effects = virtualRequire(Client.Controllers.Effects)
	local Today = virtualRequire(Client.Controllers.Today)
	local Store = virtualRequire(Client.Store)
	local screen = roblox.Instance.new("ScreenGui")
	screen.Parent = playerGui
	Hud.mount(screen)
	Laser.mount(screen)
	Menus.mount(screen)
	Toast.mount(screen)
	Tutorial.mount(screen)
	Effects.mount(screen)
	Today.mount(screen)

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
	-- Quality Phase 5: 튜토리얼을 마친 복귀 유저 → 다음 목표 줄·오늘 패널·복귀 안내 창
	local veteran = ProfileTemplate.new()
	Actions.skipTutorial(veteran)
	Actions.beginSession(veteran, ctx.now - 3 * 86400)
	Actions.beginSession(veteran, ctx.now)
	ctx.dockedAt = "anchor_station"
	local vstate = Snapshot.build(veteran, ctx)
	assert(vstate.nextGoal and vstate.welcome and vstate.dailyPanel, "retention fields missing")
	Store.state = vstate
	Hud.render(vstate)
	Today.render(vstate)
	assert(screen:FindFirstChild("Welcome").Visible, "welcome window not shown")
	assert(screen:FindFirstChild("TodayPanel").Visible, "today panel not shown")
	Hud.renderRaid({ phase = "active", systemId = "sunset", hp = 50, maxHp = 100, endsAt = os.time() + 60 })
	Laser.showResult("ok", 0.7)
	Toast.show("smoke")
end)

-- 폴리싱 6단계: 모든 메뉴의 버튼이 작은 폰에서도 44pt 이상이고, 언어 버튼이 한국어 ↔ English 를 바꾼다
check("touch targets are large enough and the language toggle works", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Layout = virtualRequire(Client.UI.Layout)
	local Locale = virtualRequire(Client.UI.Locale)
	local Menus = virtualRequire(Client.Controllers.Menus)
	local Store = virtualRequire(Client.Store)
	local Strings = virtualRequire(Shared.Game.Locale.Strings)
	assert(Layout.scaleFor(roblox.Vector2.new(800, 360)) == Layout.MIN_SCALE, "small phone scale")
	Layout.update(roblox.Vector2.new(800, 360))
	local problems = {}
	local scanned = 0
	local function scan()
		for _, gui in playerGui:GetDescendants() do
			if gui:IsA("TextButton") or gui:IsA("ImageButton") then
				scanned += 1
				if not Layout.touchOk(gui.Size) then
					table.insert(problems, gui:GetFullName() .. " " .. tostring(gui.Size))
				end
			end
		end
	end
	for _, name in Menus.NAMES do
		Menus.open(name)
		scan()
	end
	assert(scanned > 80, "button scan found too few buttons: " .. scanned)
	assert(#problems == 0, "too small to tap: " .. table.concat(problems, ", "))
	Strings.setLanguage("ko")
	Locale.toggle()
	assert(Strings.language() == "en", "toggle did not switch to English")
	local englishLaser = false
	for _, gui in playerGui:GetDescendants() do
		if gui:IsA("TextButton") and gui.Text == "Laser" then
			englishLaser = true
		end
	end
	assert(englishLaser, "bound Laser button was not translated")
	for _, name in Menus.NAMES do
		Menus.open(name) -- 영어로 모든 메뉴를 다시 그려도 오류가 없다
	end
	Store.set(Store.state)
	Locale.toggle()
	assert(Strings.language() == "ko", "toggle did not switch back")
end)

-- Quality Phase 3: 화면 4종(작은 폰·폰·태블릿·PC)에서 누르는 것은 48px 이상, 글자는 14px 이상,
-- 화면 맨 위 묶음은 Scale 위치(UiRules 로 실제 픽셀 크기를 계산)
check("every button is 48px+ and text 14px+ on phone, tablet and desktop", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Layout = virtualRequire(Client.UI.Layout)
	local Menus = virtualRequire(Client.Controllers.Menus)
	local UiRules = virtualRequire(Shared.Game.Ui.UiRules)
	local function udim(u)
		return { sx = u.X.Scale, ox = u.X.Offset, sy = u.Y.Scale, oy = u.Y.Offset }
	end
	local function nodeFor(gui)
		local node = { size = udim(gui.Size) }
		for _, child in gui:GetChildren() do
			if child:IsA("UISizeConstraint") then
				node.minSize = { x = child.MinSize.X, y = child.MinSize.Y }
				node.maxSize = { x = child.MaxSize.X, y = child.MaxSize.Y }
			elseif child:IsA("UIScale") then
				node.scale = (node.scale or 1) * child.Scale
			elseif child:IsA("UIPadding") then
				node.padding = {
					x = child.PaddingLeft.Offset + child.PaddingRight.Offset,
					y = child.PaddingTop.Offset + child.PaddingBottom.Offset,
				}
			end
		end
		local parent = gui.Parent
		local grid = parent and parent:FindFirstChildOfClass("UIGridLayout")
		if grid then
			node.cell = udim(grid.CellSize)
		end
		return node
	end
	local function chainOf(gui)
		local chain = {}
		local node = gui
		while node and not node:IsA("ScreenGui") and not node:IsA("BillboardGui") do
			if node:IsA("GuiObject") then
				table.insert(chain, 1, nodeFor(node))
			end
			node = node.Parent
		end
		return chain, node
	end
	local problems = {}
	local buttons = 0
	for _, viewport in UiRules.TEST_VIEWPORTS do
		Layout.update(roblox.Vector2.new(viewport.x, viewport.y))
		task.wait() -- Layout.onChanged(메뉴 격자 전환)이 돌게
		for _, name in Menus.NAMES do
			Menus.close()
			Menus.open(name)
			for _, gui in playerGui:GetDescendants() do
				if gui:IsA("TextButton") or gui:IsA("ImageButton") then
					local chain, root = chainOf(gui)
					if root and root:IsA("ScreenGui") then
						buttons += 1
						local px = UiRules.resolve(chain, viewport)
						if not UiRules.touchOk(px) then
							table.insert(
								problems,
								("%s %s %.0fx%.0f"):format(viewport.name, gui:GetFullName(), px.x, px.y)
							)
						end
					end
				end
				if (gui:IsA("TextLabel") or gui:IsA("TextButton")) and gui.TextScaled then
					local _, root = chainOf(gui)
					if root and root:IsA("ScreenGui") then
						local constraint = gui:FindFirstChildOfClass("UITextSizeConstraint")
						local minText = if constraint then constraint.MinTextSize else nil
						if not UiRules.textOk(minText, true) then
							table.insert(problems, "text too small: " .. gui:GetFullName())
						end
					end
				end
			end
		end
	end
	Menus.close()
	assert(buttons > 300, "too few buttons scanned: " .. buttons)
	assert(#problems == 0, table.concat(problems, "\n"))
	-- 화면 맨 위 묶음(HUD·창·튜토리얼·팝업)은 Scale 위치
	local offsets = {}
	for _, screen in playerGui:GetChildren() do
		if screen:IsA("ScreenGui") then
			for _, top in screen:GetChildren() do
				if top:IsA("GuiObject") then
					local pos = top.Position
					if not UiRules.isScalePosition(pos.X.Offset, pos.Y.Offset) then
						table.insert(offsets, top:GetFullName())
					end
				end
			end
		end
	end
	assert(#offsets == 0, "offset-positioned top-level UI: " .. table.concat(offsets, ", "))
end)

-- Quality Phase 3: 튜토리얼 걸음마다 코치 화살표·말풍선이 뜨고 화면 버튼을 찾아 가리킨다
check("onboarding coach shows a short hint for every tutorial step", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Tutorial = virtualRequire(Client.Controllers.Tutorial)
	local Menus = virtualRequire(Client.Controllers.Menus)
	local Store = virtualRequire(Client.Store)
	local Snapshot = virtualRequire(Shared.Game.Snapshot)
	local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
	local Market = virtualRequire(Shared.Game.Config.Market)
	local TutorialConfig = virtualRequire(Shared.Game.Config.Tutorial)
	local Strings = virtualRequire(Shared.Game.Locale.Strings)
	Strings.setLanguage("ko")
	local profile = ProfileTemplate.new()
	local ctx = { now = 1800000000, passes = {}, dockedAt = "anchor_station", market = Market.new() }
	local coach = nil
	for _, screen in playerGui:GetChildren() do
		coach = coach or screen:FindFirstChild("CoachArrow")
	end
	assert(coach, "coach arrow not mounted")
	for index = 1, #TutorialConfig.steps do
		profile.tutorial.step = index
		local state = Snapshot.build(profile, ctx)
		Store.state = state
		if TutorialConfig.steps[index].id == "upgrade" then
			Menus.open("upgrades")
		end
		Tutorial._update()
		Menus.close()
		assert(coach.Visible, "no coach hint at step " .. TutorialConfig.steps[index].id)
		local text = coach:FindFirstChild("Bubble").Text
		assert(text ~= "" and string.sub(text, 1, 4) ~= "onb.", "missing hint text at " .. index)
	end
	profile.tutorial.done = true
	Store.state = Snapshot.build(profile, ctx)
	Tutorial._update()
end)

-- Quality Phase 8: 모든 이벤트 연출을 여러 번 틀어도 파티클·팝업 부품이 풀 크기 이상 늘지 않는다
check("effects play every event with pooled particles and popups", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Effects = virtualRequire(Client.Controllers.Effects)
	local Juice = virtualRequire(Shared.Game.Config.Juice)
	local at = roblox.Vector3.new(0, 100, 0)
	for _ = 1, 5 do
		for name in Juice.events do
			Effects.play(name, at, { itemId = "iron_ore" })
		end
		Effects.laserTick(0.5)
		Effects.popup({ text = "+10", color = "ACCENT", big = false }, nil)
	end
	local fx = realWorkspace:FindFirstChild("ClientFx")
	assert(fx, "ClientFx folder missing")
	local bursts, popups = 0, 0
	for _, child in fx:GetChildren() do
		if child.Name == "Burst" then
			bursts += 1
		elseif child.Name == "Popup" then
			popups += 1
		end
	end
	assert(bursts <= Juice.PARTICLE_POOL, "particle parts grew past the pool: " .. bursts)
	assert(popups <= Juice.POPUP_MAX, "popup parts grew past the pool: " .. popups)
end)

-- Quality Phase 9: 월드·배·바위·조각·해적 드론은 원시 도형(Part: 구·원기둥·정육면체·쐐기) + Neon/SmoothPlastic 만
check(
	"world, ships, rocks, fragments and drones use only primitive shapes with Neon / SmoothPlastic",
	function()
		local allowedMaterial = { Neon = true, SmoothPlastic = true }
		local allowedShape = { Ball = true, Cylinder = true, Block = true, Wedge = true }
		local problems = {}
		local parts = 0
		for _, inst in realWorkspace:GetDescendants() do
			if inst:IsA("BasePart") and not inst:IsA("Terrain") then
				local className = inst.ClassName
				if className == "Part" then
					parts += 1
					if not allowedMaterial[inst.Material.Name] then
						table.insert(problems, inst:GetFullName() .. " material " .. inst.Material.Name)
					end
					if not allowedShape[inst.Shape.Name] then
						table.insert(problems, inst:GetFullName() .. " shape " .. inst.Shape.Name)
					end
				elseif
					className ~= "SpawnLocation"
					and className ~= "VehicleSeat"
					and className ~= "Seat"
				then
					table.insert(problems, inst:GetFullName() .. " is a " .. className)
				end
			end
		end
		assert(parts > 300, "too few parts scanned: " .. parts)
		assert(#problems == 0, table.concat(problems, "\n"))
	end
)

-- 회귀: "순간이동 → 가만히" 를 반복하면 의심 판정이 0 으로 돌아가 이동 검사를 피하던 약점
check("movement guard catches teleport-then-rest", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	local record = ShipService._buildModel(localPlayer, Ships.STARTER, "default", false)
	record.model.Parent = realWorkspace
	local start = virtualRequire(Server.Services.WorldService).spawnCFrame("anchor")
	-- Lune 인스턴스는 CFrame 과 Position 을 따로 저장하므로 둘 다 넣는다
	local function moveHull(cf)
		record.hull.CFrame = cf
		record.hull.Position = cf.Position
	end
	moveHull(start)
	record.lastPos = start.Position
	record.lastGood = start
	local jumped = start + roblox.Vector3.new(120, 0, 0)
	moveHull(jumped)
	ShipService._checkMovement(localPlayer, record, 40) -- 1: 의심
	ShipService._checkMovement(localPlayer, record, 40) -- 2: 가만히 있어도 기준이 그대로라 다시 의심
	assert((record.hull.CFrame.Position - jumped.Position).Magnitude < 1, "not reset too early")
	ShipService._checkMovement(localPlayer, record, 40) -- 3: 되돌림
	assert((record.hull.CFrame.Position - start.Position).Magnitude < 1, "teleport was not reverted")
end)

-- 회귀(폴리싱 2단계): 검사 사이에 순간이동한 위치로는 정박·채굴·해적 판정을 하지 않는다
check("trusted position ignores a teleport between movement checks", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	local record = ShipService._buildModel(localPlayer, Ships.STARTER, "default", false)
	record.model.Parent = realWorkspace
	local start = virtualRequire(Server.Services.WorldService).spawnCFrame("anchor")
	record.hull.CFrame = start
	record.hull.Position = start.Position
	record.hull.Anchored = false
	record.lastPos = start.Position
	record.lastCheck = os.clock()
	ShipService._records[localPlayer] = record
	local near = start.Position + roblox.Vector3.new(5, 0, 0)
	record.hull.Position = near
	assert((ShipService.trustedPosition(localPlayer) - near).Magnitude < 0.01, "normal move must be trusted")
	record.hull.Position = start.Position + roblox.Vector3.new(400, 0, 0)
	local trusted = ShipService.trustedPosition(localPlayer)
	assert((trusted - start.Position).Magnitude < 0.01, "teleported position must not be trusted")
	ShipService._records[localPlayer] = nil
	record.model:Destroy()
end)

-- 회귀(폴리싱 2단계): Board 를 반복하거나 내렸다 타도 이동 검사 유예가 다시 생기지 않는다
check("re-boarding does not extend the movement grace", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	roblox.implementMethod("VehicleSeat", "Sit", function() end)
	local character = roblox.Instance.new("Model")
	local humanoid = roblox.Instance.new("Humanoid")
	humanoid.Health = 100
	humanoid.Parent = character
	localPlayer.Character = character
	local record = ShipService._buildModel(localPlayer, Ships.STARTER, "default", false)
	record.model.Parent = realWorkspace
	ShipService._records[localPlayer] = record
	record.hull.Position = record.hull.CFrame.Position
	record.hull.Anchored = true
	record.pendingGrace = true -- 서버가 막 옮긴 상태(placeAt)
	assert(ShipService.board(localPlayer), "board failed")
	assert(record.tracker.graceUntil > os.clock(), "first boarding after a server move grants grace")
	record.tracker.graceUntil = 0
	assert(ShipService.board(localPlayer), "second board failed")
	assert(record.tracker.graceUntil == 0, "re-boarding must not grant grace again")
	record.hull.Anchored = true
	assert(ShipService.board(localPlayer), "re-board after leaving the seat failed")
	assert(record.tracker.graceUntil == 0, "leaving and re-boarding must not grant grace")
	ShipService._records[localPlayer] = nil
	localPlayer.Character = nil
	record.model:Destroy()
end)

-- 회귀(폴리싱 2단계): 배가 월드에서 사라지면 대장에서 빼고 다시 만든다
check("a lost ship is dropped and respawned", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	local record = ShipService._buildModel(localPlayer, Ships.STARTER, "default", false)
	record.model.Parent = realWorkspace
	ShipService._records[localPlayer] = record
	localPlayer.Parent = realWorkspace
	assert(ShipService._ensureAlive(localPlayer, record) == false, "alive ship must be kept")
	record.model.Parent = nil
	assert(ShipService._ensureAlive(localPlayer, record) == true, "lost ship not detected")
	assert(ShipService._records[localPlayer] == nil, "lost ship record not cleared")
	localPlayer.Parent = nil
end)

-- 폴리싱 4단계: 재사용하는 분석·초대 서비스가 C 프로필로 AnalyticsService 없이도(헤드리스) 오류 없이 돈다
check("metrics, invite and progress services run on this game's profile", function()
	local MetricsService = virtualRequire(Server.Services.MetricsService)
	local InviteService = virtualRequire(Server.Services.InviteService)
	local Progress = virtualRequire(Server.Services.Progress)
	local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
	MetricsService.init()
	local profile = ProfileTemplate.new()
	MetricsService.syncOnboarding(localPlayer, profile)
	MetricsService.custom(localPlayer, "smoke", 1, { "a" })
	assert(profile.onboarding.funnel.joined == true, "onboarding funnel not recorded")
	Progress.after(localPlayer, profile)
	local fake = {
		UserId = 5,
		GetJoinData = function()
			return { ReferredByPlayerId = 7 }
		end,
	}
	assert(InviteService.referrerOf(fake) == 7, "referrer not read")
end)

-- 회귀: Net.luau 에서 assert 다음 줄이 "(" 로 시작해 호출로 이어 붙던 버그(모든 원격 전송 실패)
check("client Net sends to the server and listens to it", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Net = virtualRequire(Client.Net)
	Net.send("RequestSync")
	local last = remoteLog.sent[#remoteLog.sent]
	assert(last and last.name == "RequestSync" and last.args.n == 0, "RequestSync was not fired")
	Net.send("ClaimQuest", 2)
	last = remoteLog.sent[#remoteLog.sent]
	assert(last.name == "ClaimQuest" and last.args[1] == 2, "arguments were not passed through")
	Net.on("StateSync", function() end)
	assert(remoteLog.connected.StateSync, "StateSync listener not connected")
	assert(not pcall(Net.send, "NoSuchRemote"), "unknown remote must be rejected")
end)

print(("SMOKE OK: %d checks"):format(checks))
process.exit(0)
