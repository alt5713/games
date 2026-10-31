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
	-- Quality Phase 5: 복귀 안내 창·다음 목표도 그려 보도록 예시 값을 채운다
	state.welcome = {
		days = 3,
		streakKept = false,
		nextStreak = 1,
		loginCredits = 100,
		canClaim = true,
		questCount = 3,
		featuredZone = "meadow",
	}
	state.nextGoal = {
		kind = "upgrade",
		id = "radius",
		textKey = "goal.next_upgrade",
		args = { axisId = "radius", cost = 50 },
		current = 10,
		target = 50,
		ratio = 0.2,
		ready = false,
		menu = "upgrades",
	}
	Store.state = state
	Store.leaderboard = { { rank = 1, name = "Tester", value = 1234 } }
	Hud.render(state)
	Hud.renderBoss({ phase = "active", zoneId = "meadow", hp = 50, maxHp = 100, endsAt = os.time() + 60 })
	for _, name in { "upgrades", "shipyard", "starmap", "daily", "book", "shop", "welcome" } do
		Menus.open(name)
	end
end)

-- Phase 6: 모든 버튼이 가장 작은 화면 배율에서도 44pt 이상, 언어 바꾸기가 고정 글자·메뉴에 반영된다
check("touch targets are large enough and the language toggle works", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Layout = virtualRequire(Client.UI.Layout)
	local Locale = virtualRequire(Client.UI.Locale)
	local Menus = virtualRequire(Client.Controllers.Menus)
	local Store = virtualRequire(Client.Store)
	local Strings = virtualRequire(Shared.Game.Locale.Strings)
	assert(Layout.scaleFor(roblox.Vector2.new(800, 360)) == Layout.MIN_SCALE, "small phone scale")
	assert(Layout.compact(roblox.Vector2.new(800, 360)), "phone landscape must be compact")
	assert(not Layout.compact(roblox.Vector2.new(1920, 1080)), "desktop must not be compact")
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
	for _, name in { "upgrades", "shipyard", "starmap", "daily", "book", "shop" } do
		Menus.open(name)
		scan()
	end
	assert(scanned > 60, "button scan found too few buttons: " .. scanned)
	assert(#problems == 0, "too small to tap: " .. table.concat(problems, ", "))
	Strings.setLanguage("ko")
	Locale.toggle()
	assert(Strings.language() == "en", "toggle did not switch to English")
	local englishSell = false
	for _, gui in playerGui:GetDescendants() do
		if gui:IsA("TextButton") and gui.Text == "Sell" then
			englishSell = true
		end
	end
	assert(englishSell, "bound Sell button was not translated")
	Menus.open("shop")
	Menus.open("daily")
	Store.state = Store.state
	Locale.toggle()
	assert(Strings.language() == "ko", "toggle did not switch back")
end)

-- Quality Phase 3: 실제 픽셀 크기(부모 사슬의 Scale·Offset·크기 제한·여백·UIScale)로 다시 계산해
-- 대표 화면 4개 모두에서 버튼 48px 이상, 글자 최소 14px, 화면 맨 위 묶음은 Scale 위치인지 본다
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
		for _, name in { "upgrades", "shipyard", "starmap", "daily", "book", "shop", "welcome" } do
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
	assert(buttons > 200, "too few buttons scanned: " .. buttons)
	assert(#problems == 0, table.concat(problems, "\n"))
	-- 화면 맨 위 묶음(HUD·창·튜토리얼)은 Scale 위치
	local offsets = {}
	for _, screen in playerGui:GetChildren() do
		if screen:IsA("ScreenGui") then
			for _, top in screen:GetChildren() do
				if top:IsA("GuiObject") and top.Name ~= "CoachArrow" then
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

-- 회귀: "순간이동 → 가만히" 를 반복하면 의심 판정이 0 으로 돌아가 이동 검사를 피하던 약점
check("movement guard catches teleport-then-rest", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	local record = ShipService._buildModel(localPlayer, Ships.STARTER, "default", false)
	record.model.Parent = realWorkspace
	local start = virtualRequire(Server.Services.WorldService).spawnCFrame("meadow")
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

-- 회귀(Phase 2): 검사 사이에 순간이동한 위치는 판매·흡입 판정에 쓰지 않는다
check("trusted position ignores a teleport between movement checks", function()
	local ShipService = virtualRequire(Server.Services.ShipService)
	local Ships = virtualRequire(Shared.Game.Config.Ships)
	local record = ShipService._buildModel(localPlayer, Ships.STARTER, "default", false)
	record.model.Parent = realWorkspace
	local start = virtualRequire(Server.Services.WorldService).spawnCFrame("meadow")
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

-- 회귀(Phase 2): 이미 조종 중일 때 Board 를 반복해도 유예가 늘지 않는다(유예 이어 붙이기 순간이동)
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
	-- 리뷰 반영: 내렸다(묶임) 다시 타도 유예가 생기지 않는다(내리기 → 타기 반복 속도 핵)
	record.hull.Anchored = true
	assert(ShipService.board(localPlayer), "re-board after leaving the seat failed")
	assert(record.tracker.graceUntil == 0, "leaving and re-boarding must not grant grace")
	ShipService._records[localPlayer] = nil
	localPlayer.Character = nil
	record.model:Destroy()
end)

-- 회귀(Phase 2): 배가 월드에서 사라지면 대장에서 빼고 다시 만든다(예전에는 영영 배 없이 남음)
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

-- Phase 4: 분석·초대 서비스가 AnalyticsService 없이도(헤드리스) 오류 없이 돈다
check("metrics and invite services run without AnalyticsService", function()
	local MetricsService = virtualRequire(Server.Services.MetricsService)
	local InviteService = virtualRequire(Server.Services.InviteService)
	local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
	MetricsService.init()
	local profile = ProfileTemplate.new()
	MetricsService.syncOnboarding(localPlayer, profile)
	MetricsService.custom(localPlayer, "smoke", 1, { "a" })
	assert(profile.onboarding.funnel.joined == true, "onboarding funnel not recorded")
	local fake = {
		UserId = 5,
		GetJoinData = function()
			return { ReferredByPlayerId = 7 }
		end,
	}
	assert(InviteService.referrerOf(fake) == 7, "referrer not read")
	fake.GetJoinData = function()
		return { ReferredByPlayerId = 5 }
	end
	assert(InviteService.referrerOf(fake) == nil, "self-referral must be ignored")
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

-- Quality Phase 2: 손맛 연출이 모든 이벤트에서 실제 Roblox 속성 이름으로 동작하고, 풀 크기를 넘지 않는다
check("effects play every event with pooled particles and popups", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local played = 0
	roblox.implementMethod("Sound", "Play", function()
		played += 1
	end)
	roblox.implementMethod("ParticleEmitter", "Emit", function() end)
	local Effects = virtualRequire(Client.Controllers.Effects)
	local Juice = virtualRequire(Shared.Game.Config.Juice)
	local screen = roblox.Instance.new("ScreenGui")
	screen.Parent = playerGui
	Effects.mount(screen)
	local label = roblox.Instance.new("TextLabel")
	label.Parent = screen
	Effects.registerPunch("credits", label)
	for _ = 1, 3 do
		for name in Juice.events do
			Effects.play(name, roblox.Vector3.new(0, 5, 0), { itemId = "stardust" })
		end
	end
	Effects.popup({ text = "+12", color = "ACCENT", big = true }, label)
	Effects.worldPopup(roblox.Vector3.new(0, 5, 0), { text = "-3", color = "PAY", big = false })
	Effects.press(label, false)
	task.wait(0.4)
	local fx = realWorkspace:FindFirstChild("ClientFx")
	assert(fx, "ClientFx folder")
	local bursts, popups = 0, 0
	for _, child in fx:GetChildren() do
		if child.Name == "Burst" then
			bursts += 1
		elseif child.Name == "Popup" then
			popups += 1
		end
	end
	assert(bursts <= Juice.PARTICLE_POOL and bursts > 0, "particle pool size " .. bursts)
	assert(popups <= Juice.POPUP_MAX and popups > 0, "world popup pool size " .. popups)
	local punch = label:FindFirstChildOfClass("UIScale")
	assert(punch and math.abs(punch.Scale - 1) < 1e-6, "punch must settle back to 1")
	assert(played > 0, "no sound played")
end)

-- Quality Phase 9: 월드·배·거대 잔해·수집물은 원시 도형(Part·WedgePart)과 Neon·SmoothPlastic 재질만,
-- 돌기(스터드) 표면·메시·텍스처 없음
check("world, ships, boss and items use only primitive shapes with Neon / SmoothPlastic", function()
	local allowedMaterial =
		{ [roblox.Enum.Material.Neon] = true, [roblox.Enum.Material.SmoothPlastic] = true }
	local allowedClass = { Part = true, WedgePart = true, SpawnLocation = true, VehicleSeat = true }
	local problems = {}
	local parts = 0
	for _, root in { realWorkspace } do
		for _, inst in root:GetDescendants() do
			if inst:IsA("BasePart") and inst.Name ~= "Burst" and inst.Name ~= "Popup" then
				parts += 1
				if not allowedClass[inst.ClassName] then
					table.insert(problems, "class " .. inst.ClassName .. " " .. inst:GetFullName())
				end
				if not allowedMaterial[inst.Material] then
					table.insert(
						problems,
						"material " .. tostring(inst.Material) .. " " .. inst:GetFullName()
					)
				end
				if inst.ClassName ~= "SpawnLocation" then
					for _, face in { "TopSurface", "BottomSurface" } do
						if inst[face] ~= roblox.Enum.SurfaceType.Smooth then
							table.insert(problems, face .. " " .. inst:GetFullName())
						end
					end
				end
			elseif inst:IsA("Decal") or inst:IsA("Texture") or inst:IsA("SpecialMesh") then
				table.insert(problems, "asset " .. inst.ClassName .. " " .. inst:GetFullName())
			end
		end
	end
	-- 거대 잔해는 부모 없이 만들어 검사
	local BossService = virtualRequire(Server.Services.BossService)
	local boss = BossService._buildModel(roblox.Vector3.new(0, 10, 0))
	for _, inst in boss:GetDescendants() do
		if inst:IsA("BasePart") and not allowedMaterial[inst.Material] then
			table.insert(problems, "boss material " .. tostring(inst.Material))
		end
	end
	assert(parts > 200, "too few parts scanned: " .. parts)
	assert(#problems == 0, table.concat(problems, "\n"))
	-- 장식은 행성마다 만들어졌다
	for _, zoneId in { "meadow", "frost", "ember" } do
		local decor = realWorkspace.World[zoneId]:FindFirstChild("Decor")
		assert(decor and #decor:GetChildren() > 20, "decor for " .. zoneId)
	end
end)

print(("SMOKE OK: %d checks"):format(checks))
process.exit(0)
