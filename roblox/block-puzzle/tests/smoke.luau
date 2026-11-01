--!nonstrict
--[[
	헤드리스 스모크 테스트: 서버 월드·작업대 렌더링(모든 레벨)·쇼케이스와 클라이언트 UI 조립을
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

local function event()
	return {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
end

-- Lune 인스턴스에 없는 이벤트·메서드만 가짜로 붙인다.
for _, className in { "TextButton", "ImageButton" } do
	for _, eventName in { "Activated", "InputBegan", "InputEnded", "MouseButton1Click" } do
		roblox.implementProperty(className, eventName, function()
			return event()
		end)
	end
end
roblox.implementProperty("ProximityPrompt", "Triggered", function()
	return event()
end)
roblox.implementMethod("Instance", "WaitForChild", function(self, name)
	local child = self:FindFirstChild(name)
	if child == nil then
		error("no child " .. tostring(name) .. " in " .. self.Name)
	end
	return child
end)
local function bounds(model)
	local minV, maxV
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local p, s = d.CFrame.Position, d.Size / 2
			local lo, hi = p - s, p + s
			minV = if minV
				then roblox.Vector3.new(
					math.min(minV.X, lo.X),
					math.min(minV.Y, lo.Y),
					math.min(minV.Z, lo.Z)
				)
				else lo
			maxV = if maxV
				then roblox.Vector3.new(
					math.max(maxV.X, hi.X),
					math.max(maxV.Y, hi.Y),
					math.max(maxV.Z, hi.Z)
				)
				else hi
		end
	end
	minV = minV or roblox.Vector3.zero
	maxV = maxV or roblox.Vector3.zero
	return minV, maxV
end
roblox.implementMethod("Model", "GetBoundingBox", function(self)
	local lo, hi = bounds(self)
	return roblox.CFrame.new((lo + hi) / 2), hi - lo
end)
roblox.implementMethod("Model", "GetExtentsSize", function(self)
	local lo, hi = bounds(self)
	return hi - lo
end)
roblox.implementMethod("Model", "ScaleTo", function() end)
roblox.implementMethod("Model", "GetPivot", function(self)
	local lo, hi = bounds(self)
	return roblox.CFrame.new((lo + hi) / 2)
end)
roblox.implementMethod("Model", "PivotTo", function() end)

local playerGui = roblox.Instance.new("Folder")
playerGui.Name = "PlayerGui"
local localPlayer = {
	UserId = 1,
	Name = "Tester",
	DisplayName = "Tester",
	Character = nil,
	Parent = true,
	WaitForChild = function(_self, name)
		if name == "PlayerGui" then
			return playerGui
		end
		error("no child " .. name)
	end,
	IsFriendsWith = function()
		return false
	end,
	Kick = function() end,
}

local stubs = {
	Players = {
		LocalPlayer = localPlayer,
		PlayerAdded = event(),
		PlayerRemoving = event(),
		GetPlayers = function()
			return { localPlayer }
		end,
		GetPlayerByUserId = function(_self, id)
			return if id == 1 then localPlayer else nil
		end,
	},
	RunService = {
		Heartbeat = event(),
		RenderStepped = event(),
		IsStudio = function()
			return true
		end,
	},
	UserInputService = {
		InputEnded = event(),
		InputBegan = event(),
		InputChanged = event(),
		TouchTapInWorld = event(),
		GetMouseLocation = function()
			return roblox.Vector2.new(0, 0)
		end,
	},
	SocialService = {},
	MarketplaceService = { PromptGamePassPurchaseFinished = event() },
	DataStoreService = {},
	TweenService = {
		created = 0,
		Create = function(self, _target, _info, _goal)
			self.created += 1
			return {
				Play = function() end,
				Cancel = function() end,
				Completed = { Wait = function() end, Connect = function() end },
			}
		end,
	},
	SoundService = real:GetService("SoundService"),
	HttpService = {},
	Lighting = real:GetService("Lighting"),
}

local virtualGame, virtualRequire
local gameProxy = {
	JobId = "",
	GetService = function(_self, name)
		if name == "Workspace" then
			return realWorkspace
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
	RaycastParams = roblox.RaycastParams,
	TweenInfo = {
		new = function(...)
			return { args = table.pack(...) }
		end,
	},
	Enum = roblox.Enum,
	task = task,
	typeof = typeof,
	warn = function(...)
		print("[warn]", ...)
	end,
})

-- Remotes 폴더 자리(클라이언트 Net 모듈이 기다리는 것)
local remotesFolder = VirtualGame._newNode("Remotes", "Folder", virtualGame:GetService("ReplicatedStorage"))
local Shared = virtualGame:GetService("ReplicatedStorage").Shared
local Remotes = virtualRequire(Shared.Game.Net.Remotes)
local remoteLog = { sent = {}, connected = {} }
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
local Levels = virtualRequire(Shared.Levels)
local Board = virtualRequire(Shared.Puzzle.Board)
local Solver = virtualRequire(Shared.Puzzle.Solver)
local Visual = virtualRequire(Shared.Game.Visual)

check("WorldService builds floor, plots and showcase pedestals", function()
	local WorldService = virtualRequire(Server.Services.WorldService)
	WorldService.init()
	local world = realWorkspace:FindFirstChild("Workshop")
	assert(world and world:FindFirstChild("Spawn"), "spawn")
	assert(world:FindFirstChild("Plot1") and world:FindFirstChild("Pedestal1"), "plot")
	assert(realWorkspace:FindFirstChild("Boards"), "boards folder")
	assert(#WorldService.plots() >= 8, "plots")
	-- 월드 규칙: 모든 파트는 매끈한 면(SmoothPlastic/Neon), 위·아래 Smooth, 무늬·데칼 없음(돌기 있는 완구 블록 모양 금지)
	local decor = world:FindFirstChild("Decor")
	assert(decor and #decor:GetChildren() > 40, "decor built")
	local shapes = {}
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") then
			local material = d.Material.Name
			assert(material == "SmoothPlastic" or material == "Neon", d.Name .. " material " .. material)
			assert(d.TopSurface.Name == "Smooth" and d.BottomSurface.Name == "Smooth", d.Name .. " surfaces")
			if d:IsA("Part") then
				shapes[d.Shape.Name] = true
			elseif d:IsA("WedgePart") then
				shapes.Wedge = true
			end
		elseif d:IsA("Texture") or d:IsA("Decal") then
			error("no textures or decals on world parts: " .. d:GetFullName())
		end
	end
	assert(shapes.Ball and shapes.Cylinder and shapes.Block and shapes.Wedge, "primitive shapes used")
	assert(real:GetService("Lighting"):FindFirstChild("WorkshopAtmosphere"), "atmosphere")
end)

check("wedge cells face the silhouette direction", function()
	-- '>' 칸: 꽉 찬 면이 바닥(-Y)과 -X. 경사면 법선은 +X·+Y 쪽이어야 한다.
	local Shape = virtualRequire(Shared.Puzzle.Shape)
	local target = Shape.parse({ { ">" } })
	local cf = Visual.cellCFrame(roblox.Vector3.zero, target.cells[1])
	-- WedgePart 의 경사면 법선(로컬) = (0, 1, -1)/√2
	local normal = cf:VectorToWorldSpace(roblox.Vector3.new(0, 1, -1).Unit)
	assert(
		normal.X > 0.5 and normal.Y > 0.5 and math.abs(normal.Z) < 0.01,
		"slope normal " .. tostring(normal)
	)
end)

check("BoardRenderer draws every level and its solution", function()
	local BoardRenderer = virtualRequire(Server.Services.BoardRenderer)
	local parent = realWorkspace:FindFirstChild("Boards")
	for _, level in Levels.list do
		local board = Board.newPuzzle(Levels.target(level), level.pieces)
		local handle =
			BoardRenderer.create(localPlayer, roblox.Vector3.new(0, 1, 0), board, "campaign", "basic", parent)
		local result = Solver.solve(Levels.target(level), level.pieces, { minimize = false })
		for _, p in result.placements do
			Board.place(board, p.piece, p.rot, p.x, p.y, p.z)
		end
		BoardRenderer.update(handle, board, "glass")
		assert(#handle.model.Pieces:GetChildren() == board.placedCount, "pieces drawn " .. level.id)
		BoardRenderer.celebrate(handle)
		BoardRenderer.destroy(handle)
	end
	-- 틀린 자리 표시
	local level = Levels.list[1]
	local board = Board.newPuzzle(Levels.target(level), level.pieces)
	local handle =
		BoardRenderer.create(localPlayer, roblox.Vector3.new(0, 1, 0), board, "campaign", "basic", parent)
	Board.place(board, "bar2", 1, -2, 0, -2)
	BoardRenderer.update(handle, board, "neon")
	local pieceModel = handle.model.Pieces:GetChildren()[1]
	assert(pieceModel:FindFirstChild("Wrong"), "wrong marker")
	BoardRenderer.destroy(handle)
end)

check("every skin builds pieces", function()
	local Skins = virtualRequire(Shared.Game.Config.Skins)
	local Pieces = virtualRequire(Shared.Puzzle.Pieces)
	for _, skin in Skins.list do
		for _, def in Pieces.list do
			local model =
				Visual.buildPiece(roblox.Vector3.zero, def.key, Pieces.oriented(def.key, 1), skin.key)
			assert(#model:GetChildren() == #def.cells)
			model:Destroy()
		end
	end
end)

check("client Net sends and listens on the right remotes", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Net = virtualRequire(Client.Net)
	Net.send("Place", "cube", 1, 0, 0, 0)
	assert(#remoteLog.sent == 1 and remoteLog.sent[1].name == "Place", "FireServer called")
	assert(remoteLog.sent[1].args[1] == "cube" and remoteLog.sent[1].args.n == 5, "args passed through")
	Net.on("BoardSync", function() end)
	assert(remoteLog.connected.BoardSync, "OnClientEvent connected")
	assert(not pcall(Net.send, "NotARemote"), "unknown remote rejected")
end)

check("Client UI mounts and renders every screen", function()
	local Client = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Hud = virtualRequire(Client.Controllers.Hud)
	local Menus = virtualRequire(Client.Controllers.Menus)
	local Toast = virtualRequire(Client.Controllers.Toast)
	local Builder = virtualRequire(Client.Controllers.Builder)
	local Store = virtualRequire(Client.Store)
	local screen = roblox.Instance.new("ScreenGui")
	screen.Parent = playerGui
	Hud.mount(screen)
	Builder.mount(screen)
	Menus.mount(screen)
	Toast.mount(screen)

	local Snapshot = virtualRequire(Shared.Game.Snapshot)
	local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
	local profile = ProfileTemplate.new()
	local state = Snapshot.build(profile, { now = 1800000000, passes = { skin_pack = true } })
	Store.state = state
	Store.showcase =
		{ { userId = 2, name = "Friend", title = "멋진 집", pieces = 3, likes = 1, plot = 2 } }
	Store.leaderboard =
		{ week = 1, levelId = Levels.list[21].id, rows = { { rank = 1, name = "Tester", time = 42.5 } } }
	Hud.render(state)
	local Strings = virtualRequire(Shared.Game.Locale.Strings)
	local banner = screen:FindFirstChild("Tutorial")
	assert(banner and banner.Visible and banner.Text == Strings.get("tut.step1"), "tutorial banner step 1")
	local done = ProfileTemplate.new()
	done.tutorial = { step = 3, done = true }
	Hud.render(Snapshot.build(done, { now = 1800000000, passes = {} }))
	assert(not banner.Visible, "banner hidden after tutorial")
	Hud.render(state)

	-- 첫 3분 온보딩: 새 유저 로비 → "레벨" 버튼에 화살표·하이라이트·문장
	local Onboarding = virtualRequire(Client.Controllers.Onboarding)
	Onboarding.mount(screen)
	Onboarding.update(0)
	local bubble = screen:FindFirstChild("OnboardingBubble")
	assert(bubble and bubble.Visible and bubble.Text == Strings.get("onb.open_levels"), "onboarding bubble")
	assert(screen:FindFirstChild("OnboardingArrow").Visible, "arrow points at the levels button")
	local Targets = virtualRequire(Client.UI.Targets)
	assert(Targets.get("menu.levels"):FindFirstChild("FxPulse"), "levels button highlighted")
	-- 모바일 가독성 규칙(Game/UiRules): 높이를 계산할 수 있는 버튼은 48px 이상, 글자 최소 14px
	local UiRules = virtualRequire(Shared.Game.UiRules)
	local function pad(gui)
		local p = gui:FindFirstChildOfClass("UIPadding")
		return if p then p.PaddingTop.Offset + p.PaddingBottom.Offset else 0
	end
	local function height(gui)
		if gui == nil or not gui:IsA("GuiObject") then
			return nil
		end
		local size = gui.Size
		if size.Y.Scale == 0 then
			return size.Y.Offset
		end
		local parentHeight = height(gui.Parent)
		if parentHeight == nil then
			return nil
		end
		return (parentHeight - pad(gui.Parent)) * size.Y.Scale + size.Y.Offset
	end
	local function shown(gui, root)
		local node = gui
		while node and node ~= root do
			if node:IsA("GuiObject") and not node.Visible then
				return false
			end
			node = node.Parent
		end
		return true
	end
	local function checkUiRules(root, label)
		local checked = 0
		for _, d in root:GetDescendants() do
			if d:IsA("TextButton") and shown(d, root) then
				local grid = d.Parent and d.Parent:FindFirstChildOfClass("UIGridLayout")
				local h = if grid then grid.CellSize.Y.Offset else height(d)
				if h then
					checked += 1
					assert(h >= UiRules.MIN_TOUCH, ("%s: button %q is %dpx tall"):format(label, d.Text, h))
				end
			elseif d:IsA("UITextSizeConstraint") then
				assert(d.MinTextSize >= UiRules.MIN_TEXT, label .. ": text can shrink below the minimum")
			end
		end
		return checked
	end
	local touched = 0
	for _, name in { "levels", "rewards", "challenges", "versus", "showcase", "skins", "shop" } do
		Menus.open(name)
		touched += checkUiRules(screen, "menu " .. name)
	end
	assert(touched > 40, "ui rule check saw buttons: " .. touched)
	Menus.showInvite({ fromUserId = 2, fromName = "Friend", levelId = Levels.list[3].id })
	Menus.showWelcome({ daysAway = 9 })
	assert(screen:FindFirstChild("NextGoal").Visible, "next goal always visible")
	Menus.showResult({
		mode = "campaign",
		levelId = Levels.list[1].id,
		stars = 3,
		piecesOk = true,
		movesOk = true,
		timeOk = true,
		hintCapped = false,
		used = { pieces = 1, moves = 1, time = 3.2 },
		par = Levels.list[1].stars,
		nextLevelId = Levels.list[2].id,
	})

	-- 판 화면: 서버 렌더러가 만든 모델을 클라이언트가 찾는다
	local BoardRenderer = virtualRequire(Server.Services.BoardRenderer)
	local level = Levels.byId.t05_tiny_house
	local board = Board.newPuzzle(Levels.target(level), level.pieces)
	Board.place(board, "square4", 1, 0, 0, 0)
	BoardRenderer.create(
		localPlayer,
		roblox.Vector3.new(0, 1, 0),
		board,
		"campaign",
		"basic",
		realWorkspace.Boards
	)
	Builder.setBoard({
		mode = "campaign",
		levelId = level.id,
		origin = roblox.Vector3.new(0, 1, 0),
		bounds = board.bounds,
		inventory = board.inventory,
		unlimited = false,
		placements = { { id = 1, piece = "square4", rot = 1, x = 0, y = 0, z = 0, wrong = false } },
		moves = 1,
		elapsed = 2,
		filled = 4,
		total = 8,
		finished = false,
		locked = false,
		hintsAllowed = true,
		skipAllowed = true,
		hintsUsed = 0,
	})
	-- 손맛: 같은 판에 조각이 하나 늘면 소리·파티클·+N칸 팝업, 바닥층이 다 차면 층 완성 연출
	local Fx = virtualRequire(Client.Controllers.Fx)
	Fx.mount(screen)
	local tweensBefore = stubs.TweenService.created
	Builder.setBoard({
		mode = "campaign",
		levelId = level.id,
		origin = roblox.Vector3.new(0, 1, 0),
		bounds = board.bounds,
		inventory = board.inventory,
		unlimited = false,
		placements = {
			{ id = 1, piece = "square4", rot = 1, x = 0, y = 0, z = 0, wrong = false },
			{ id = 2, piece = "square4", rot = 1, x = 0, y = 0, z = 0, wrong = false },
		},
		moves = 2,
		elapsed = 3,
		filled = 8,
		total = 8,
		finished = true,
		locked = false,
		hintsAllowed = true,
		skipAllowed = true,
		hintsUsed = 0,
	})
	assert(stubs.TweenService.created > tweensBefore, "feedback tweens played")
	assert(screen:FindFirstChild("FxLayer") and #screen.FxLayer:GetChildren() > 0, "popup shown")
	assert(realWorkspace:FindFirstChild("FxEmitter"), "particle emitter reused part")
	assert(real:GetService("SoundService"):FindFirstChild("Fx_place"), "built-in place sound")
	Builder.showHint({ kind = "place", placement = { piece = "roof2", rot = 1, x = 0, y = 1, z = 0 } })
	Builder.showHint({ kind = "remove", removeId = 1 })

	-- 모바일 배치: 작은 휴대폰 가로 화면에서 큰 놓기 버튼·더보기 패널, PC 로 돌아가면 세로 목록
	local Layout = virtualRequire(Shared.Game.Layout)
	Builder.applyLayout(667, 375, true)
	local builderRoot = screen:FindFirstChild("Builder")
	local placeButton
	for _, child in builderRoot:GetChildren() do
		if child:IsA("TextButton") and child.Text == Strings.get("ui.place") then
			placeButton = child
		end
	end
	assert(placeButton, "place button moved onto the screen")
	assert(placeButton.Size.X.Offset >= Layout.PRIMARY_MIN, "big place button")
	assert(builderRoot:FindFirstChild("More").Visible, "more button on touch")
	assert(
		#builderRoot:FindFirstChild("MorePanel"):GetChildren() >= #Layout.MORE_KEYS,
		"more panel holds buttons"
	)
	assert(Builder.touchLayout() ~= nil)
	checkUiRules(builderRoot, "touch layout")
	Builder.applyLayout(1280, 720, false)
	assert(not builderRoot:FindFirstChild("More").Visible, "no more button on PC")
	assert(placeButton.Parent.Name == "Controls", "back to the PC list")
	Builder.setBoard(nil)

	-- 영어 화면: 같은 화면을 영어로 다시 만들어도 오류 없이 그려지고, 영어 문구가 나온다
	Strings.setLanguage("en")
	local english = roblox.Instance.new("ScreenGui")
	english.Parent = playerGui
	Hud.mount(english)
	Builder.mount(english)
	Menus.mount(english)
	Toast.mount(english)
	Hud.render(state)
	assert(
		english:FindFirstChild("Tutorial").Text == Strings.getIn("en", "tut.step1"),
		"english tutorial text"
	)
	for _, name in { "levels", "rewards", "challenges", "versus", "showcase", "skins", "shop" } do
		Menus.open(name)
	end
	Strings.setLanguage("ko")
end)

print(("SMOKE OK: %d checks"):format(checks))
process.exit(0)
