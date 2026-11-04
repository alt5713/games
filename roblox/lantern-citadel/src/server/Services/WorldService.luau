--!strict
--[[
	회색 상자 성채 구간을 코드로 만든다(Layout.luau 의 숫자 그대로). Studio 에서 따로 맵을 만들 필요가 없다.
	  성문 안뜰(등불·부활 지점·순위판) → 무너진 회랑 → 종탑 계단 → 층계참 → 태엽 문 → 대기실 → 빛의 장막 → 태엽 홀
	  지름길 통로와 지름길 문(안쪽에서만 열림)
	문·장막의 열림 상태는 서버 전체 공용이다.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Build = require(script.Parent.Parent.Render.Build)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Decor = require(ReplicatedStorage.Shared.Game.Decor)
local Layout = require(ReplicatedStorage.Shared.Game.Layout)
local WorldStyle = require(ReplicatedStorage.Shared.Game.Config.WorldStyle)
local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local WorldService = {}

local STONE = Color3.fromRGB(150, 146, 160)
local STONE_DARK = Color3.fromRGB(110, 106, 124)
local FLOOR = Color3.fromRGB(176, 168, 150)
local BRASS = Color3.fromRGB(200, 160, 80)
local CALM_LIGHT = Color3.fromRGB(255, 210, 150)
local PHASE2_LIGHT = Color3.fromRGB(255, 120, 80)
local CLEARED_LIGHT = Color3.fromRGB(150, 200, 255)

local root: Folder
local folders: { [string]: Folder } = {}
local prompts: { [string]: ProximityPrompt } = {}
local arenaLights: { PointLight } = {}
local arenaLamps: { BasePart } = {}
local lanternFlames: { [string]: BasePart } = {}
local doorPart: BasePart
local shortcutPart: BasePart
local fogPart: BasePart
local rankingFrame: Frame?
local doorOpen = false
local shortcutOpen = false

WorldService.ROOT_NAME = "Citadel"

local function wall(
	name: string,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	floorY: number,
	height: number?
)
	return Build.box(
		root,
		name,
		minX,
		maxX,
		floorY,
		floorY + (height or Layout.WALL_HEIGHT),
		minZ,
		maxZ,
		STONE_DARK
	)
end

local function floor(
	name: string,
	box: { minX: number, maxX: number, minZ: number, maxZ: number },
	top: number
)
	return Build.box(
		root,
		name,
		box.minX,
		box.maxX,
		top - 2,
		top,
		box.minZ,
		box.maxZ,
		FLOOR,
		Enum.Material.SmoothPlastic
	)
end

local function buildCourtyard()
	floor("CourtyardFloor", Layout.courtyard, 0)
	local c = Layout.courtyard
	wall("CourtyardWallS", c.minX - 1, c.maxX + 1, c.minZ - 1, c.minZ, 0)
	-- 서쪽 벽: 등나무 회랑 입구를 비운다
	local p = Layout.cloisterPassage
	wall("CourtyardWallW1", c.minX - 1, c.minX, c.minZ, p.minZ, 0)
	wall("CourtyardWallW2", c.minX - 1, c.minX, p.maxZ, c.maxZ, 0)
	wall("CourtyardWallE", c.maxX, c.maxX + 1, c.minZ, c.maxZ, 0)
	-- 북쪽 벽: 회랑(-9..9)과 지름길(20..30) 입구를 비운다
	wall("CourtyardWallN1", c.minX - 1, Layout.corridor.minX, c.maxZ, c.maxZ + 1, 0)
	wall("CourtyardWallN2", Layout.corridor.maxX, Layout.shortcut.minX, c.maxZ, c.maxZ + 1, 0)
	wall("CourtyardWallN3", Layout.shortcut.maxX, c.maxX + 1, c.maxZ, c.maxZ + 1, 0)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LanternSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(Layout.respawn.x, Layout.respawn.y + 0.5, Layout.respawn.z)
	spawn.Color = Color3.fromRGB(230, 200, 140)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = root
end

-- "gate_lantern" → "GateLantern"
local function modelName(id: string): string
	return (id:gsub("^%l", string.upper):gsub("_(%l)", string.upper))
end

local function buildLantern(l: Layout.LanternSpot)
	local model = Build.model(modelName(l.id), root)
	Build.part({
		Name = "Base",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.5, 7, 7),
		CFrame = CFrame.new(l.x, l.y + 0.75, l.z) * CFrame.Angles(0, 0, math.pi / 2),
		Color = STONE,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	Build.part({
		Name = "Post",
		Size = Vector3.new(1, 7, 1),
		CFrame = CFrame.new(l.x, l.y + 5, l.z),
		Color = Color3.fromRGB(90, 70, 50),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	local cage = Build.part({
		Name = "Cage",
		Size = Vector3.new(2.6, 3, 2.6),
		CFrame = CFrame.new(l.x, l.y + 9.5, l.z),
		Color = BRASS,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.6,
		CanCollide = false,
		Parent = model,
	})
	local lanternFlame = Build.part({
		Name = "Flame",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.6, 1.6, 1.6),
		CFrame = cage.CFrame,
		Color = Color3.fromRGB(255, 170, 80),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	Build.light(lanternFlame, CALM_LIGHT, WorldStyle.LANTERN.range, WorldStyle.LANTERN.brightness)
	lanternFlames[l.id] = lanternFlame
	model.PrimaryPart = cage
	model:SetAttribute("LC_LanternId", l.id)
	local prompt = Build.prompt(cage, "prompt.rest", "object.lantern", 12)
	prompts["lantern:" .. l.id] = prompt
	if l.id == Layout.DEFAULT_LANTERN then
		prompts.lantern = prompt
	end
	Build.billboard(cage, "label.lantern", Color3.fromRGB(255, 230, 170), 3)
end

local function buildRankingBoard()
	local b = Layout.rankingBoard
	local board = Build.part({
		Name = "RankingBoard",
		Size = Vector3.new(12, 9, 0.6),
		CFrame = CFrame.new(b.x, b.y + 6, b.z) * CFrame.Angles(0, math.rad(-30), 0),
		Color = Color3.fromRGB(70, 56, 44),
		Material = Enum.Material.SmoothPlastic,
		Parent = root,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(600, 450)
	gui.Parent = board
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(40, 32, 26)
	frame.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = frame
	rankingFrame = frame
	WorldService.setRanking({})
end

-- PvP 동의 구역(결투장): 바닥 원 + 둘레 말뚝. 결투는 신청·수락한 두 사람이 이 원 안에 있을 때만 판정이 켜진다.
local function buildDuelRing()
	local ring = Layout.duelRing
	local disc = Build.part({
		Name = "DuelRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, ring.radius * 2, ring.radius * 2),
		CFrame = CFrame.new(ring.x, ring.y + 0.15, ring.z) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(120, 150, 210),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = root,
	})
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		Build.part({
			Name = "DuelPost" .. i,
			Size = Vector3.new(0.8, 3, 0.8),
			CFrame = CFrame.new(
				ring.x + math.sin(angle) * ring.radius,
				ring.y + 1.5,
				ring.z + math.cos(angle) * ring.radius
			),
			Color = Color3.fromRGB(230, 220, 190),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = root,
		})
	end
	Build.billboard(disc, "label.duel", Color3.fromRGB(200, 220, 255), 4)
end

-- 등나무 회랑(폴리싱 Phase 4): 안뜰 서쪽. 앞뜰(잡몹 2) → 정원(중간 보스 풍향계 기사). 입구에 등불.
local WISTERIA = Color3.fromRGB(170, 130, 220)
local function buildCloister()
	local p = Layout.cloisterPassage
	floor("CloisterPassageFloor", p, 0)
	wall("CloisterPassageWallS", p.minX, p.maxX, p.minZ - 1, p.minZ, 0)
	wall("CloisterPassageWallN", p.minX, p.maxX, p.maxZ, p.maxZ + 1, 0)
	local c = Layout.cloister
	floor("CloisterFloor", c, 0)
	wall("CloisterWallS", c.minX - 1, c.maxX + 1, c.minZ - 1, c.minZ, 0)
	wall("CloisterWallN", c.minX - 1, c.maxX + 1, c.maxZ, c.maxZ + 1, 0)
	wall("CloisterWallW", c.minX - 1, c.minX, c.minZ, c.maxZ, 0)
	wall("CloisterWallE1", c.maxX, c.maxX + 1, c.minZ, p.minZ, 0)
	wall("CloisterWallE2", c.maxX, c.maxX + 1, p.maxZ, c.maxZ, 0)
	-- 기둥과 등나무 꽃(둥근 보라 덩어리) — 길잡이 겸 엄폐물
	for i = 0, 5 do
		local x = c.minX + 10 + i * 8
		for _, z in { c.minZ + 4, c.maxZ - 4 } do
			Build.part({
				Name = ("CloisterPillar%d_%d"):format(i, z),
				Size = Vector3.new(2, 12, 2),
				CFrame = CFrame.new(x, 6, z),
				Color = STONE,
				Material = Enum.Material.SmoothPlastic,
				Parent = root,
			})
			Build.part({
				Name = ("Wisteria%d_%d"):format(i, z),
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(4, 3, 4),
				CFrame = CFrame.new(x, 12.5, z),
				Color = WISTERIA,
				Material = Enum.Material.Neon,
				Transparency = 0.25,
				CanCollide = false,
				Parent = root,
			})
		end
	end
	-- 정원 가운데 낮은 원형 단(중간 보스 자리)
	Build.part({
		Name = "GardenDais",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 22, 22),
		CFrame = CFrame.new(-84, 0.2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(130, 150, 120),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = root,
	})
end

local function buildCorridor()
	floor("CorridorFloor", Layout.corridor, 0)
	local c = Layout.corridor
	wall("CorridorWallW", c.minX - 1, c.minX, c.minZ, c.maxZ, 0)
	wall("CorridorWallE", c.maxX, c.maxX + 1, c.minZ, Layout.crossPassage.minZ, 0)
	-- 무너진 기둥(엄폐물 겸 길잡이)
	for i, z in { 46, 62, 78, 96 } do
		local side = if i % 2 == 0 then 1 else -1
		Build.part({
			Name = "BrokenPillar" .. i,
			Size = Vector3.new(2.4, 4 + i, 2.4),
			CFrame = CFrame.new(side * 6.5, (4 + i) / 2, z),
			Color = STONE,
			Material = Enum.Material.SmoothPlastic,
			Parent = root,
		})
	end
	-- 옆 통로와 지름길 통로
	floor("CrossFloor", Layout.crossPassage, 0)
	local x = Layout.crossPassage
	wall("CrossWallS", x.minX, x.maxX, x.minZ - 1, x.minZ, 0)
	wall("CrossWallN", Layout.stairs.maxX, Layout.shortcut.maxX + 1, x.maxZ, x.maxZ + 1, 0)
	floor("ShortcutFloor", Layout.shortcut, 0)
	local s = Layout.shortcut
	wall("ShortcutWallW", s.minX - 1, s.minX, s.minZ, x.minZ - 1, 0)
	wall("ShortcutWallE", s.maxX, s.maxX + 1, s.minZ, s.maxZ, 0)
	-- 회랑 끝 모서리(회랑 폭 18, 계단 폭 16)
	wall("CorridorEndW", c.minX - 1, Layout.stairs.minX, c.maxZ, c.maxZ + 1, 0)

	local g = Layout.shortcutGate
	shortcutPart = Build.part({
		Name = "ShortcutGate",
		Size = Vector3.new(g.width, g.height, 1),
		CFrame = CFrame.new(g.x, g.y + g.height / 2, g.z),
		Color = Color3.fromRGB(90, 80, 70),
		Material = Enum.Material.SmoothPlastic,
		Parent = root,
	})
	prompts.shortcut = Build.prompt(shortcutPart, "prompt.shortcut", "object.shortcut", 8)
end

local function buildStairs()
	local rise, run = Layout.stepSize()
	local s = Layout.stairs
	for i = 1, Layout.STAIR_STEPS do
		local z0 = s.minZ + (i - 1) * run
		Build.box(
			root,
			"Step" .. i,
			s.minX,
			s.maxX,
			-1,
			i * rise,
			z0,
			z0 + run,
			FLOOR,
			Enum.Material.SmoothPlastic
		)
	end
	local top = Layout.UPPER_Y
	wall("StairWallW", s.minX - 1, s.minX, s.minZ, s.maxZ, 0, top + Layout.WALL_HEIGHT)
	wall("StairWallE", s.maxX, s.maxX + 1, s.minZ + 1, s.maxZ, 0, top + Layout.WALL_HEIGHT)

	floor("LandingFloor", Layout.landing, top)
	Build.box(
		root,
		"LandingSupport",
		Layout.landing.minX,
		Layout.landing.maxX,
		0,
		top - 2,
		Layout.landing.minZ,
		Layout.landing.maxZ,
		STONE_DARK
	)
	local l = Layout.landing
	wall("LandingWallW", l.minX - 1, l.minX, l.minZ, l.maxZ, top)
	wall("LandingWallE", l.maxX, l.maxX + 1, l.minZ, l.maxZ, top)
	wall("LandingWallS1", l.minX - 1, s.minX - 1, l.minZ - 1, l.minZ, top)
	wall("LandingWallS2", s.maxX + 1, l.maxX + 1, l.minZ - 1, l.minZ, top)
	local d = Layout.clockDoor
	wall("LandingWallN1", l.minX - 1, d.x - d.width / 2, l.maxZ - 1, l.maxZ, top)
	wall("LandingWallN2", d.x + d.width / 2, l.maxX + 1, l.maxZ - 1, l.maxZ, top)
	Build.box(
		root,
		"DoorLintel",
		d.x - d.width / 2,
		d.x + d.width / 2,
		top + d.height,
		top + Layout.WALL_HEIGHT,
		l.maxZ - 1,
		l.maxZ,
		STONE_DARK
	)

	doorPart = Build.part({
		Name = "ClockDoor",
		Size = Vector3.new(d.width, d.height, 1),
		CFrame = CFrame.new(d.x, d.y + d.height / 2, d.z - 0.5),
		Color = BRASS,
		Material = Enum.Material.SmoothPlastic,
		Parent = root,
	})
	-- 문 가운데 큰 톱니 장식
	local gear = Build.part({
		Name = "DoorGear",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 7, 7),
		CFrame = doorPart.CFrame * CFrame.new(0, 1, -0.6) * CFrame.Angles(0, math.pi / 2, 0),
		Color = Color3.fromRGB(150, 110, 60),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = doorPart,
	})
	gear.Name = "DoorGear"
	prompts.door = Build.prompt(doorPart, "prompt.door", "object.door", 10)
end

local function buildAntechamberAndArena()
	local top = Layout.UPPER_Y
	floor("AnteFloor", Layout.antechamber, top)
	Build.box(
		root,
		"AnteSupport",
		Layout.antechamber.minX,
		Layout.antechamber.maxX,
		0,
		top - 2,
		Layout.antechamber.minZ,
		Layout.antechamber.maxZ,
		STONE_DARK
	)
	local a = Layout.antechamber
	wall("AnteWallW", a.minX - 1, a.minX, a.minZ, a.maxZ, top)
	wall("AnteWallE", a.maxX, a.maxX + 1, a.minZ, a.maxZ, top)
	local b = Layout.bridge
	wall("AnteWallN1", a.minX - 1, b.minX, a.maxZ - 1, a.maxZ, top)
	wall("AnteWallN2", b.maxX, a.maxX + 1, a.maxZ - 1, a.maxZ, top)
	floor("BridgeFloor", b, top)
	wall("BridgeWallW", b.minX - 1, b.minX, b.minZ, b.maxZ + 2, top)
	wall("BridgeWallE", b.maxX, b.maxX + 1, b.minZ, b.maxZ + 2, top)

	local f = Layout.fogGate
	fogPart = Build.part({
		Name = "FogGate",
		Size = Vector3.new(f.width, f.height, 0.6),
		CFrame = CFrame.new(f.x, f.y + f.height / 2, f.z),
		Color = Color3.fromRGB(235, 235, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		Parent = root,
	})
	prompts.fog = Build.prompt(fogPart, "prompt.fog", "object.fog", 10)

	local ar = Layout.arena
	Build.part({
		Name = "ArenaFloor",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, ar.radius * 2 + 2, ar.radius * 2 + 2),
		CFrame = CFrame.new(ar.x, top - 1, ar.z) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(150, 130, 110),
		Material = Enum.Material.SmoothPlastic,
		Parent = root,
	})
	Build.box(
		root,
		"ArenaSupport",
		ar.x - ar.radius,
		ar.x + ar.radius,
		0,
		top - 2,
		ar.z - ar.radius,
		ar.z + ar.radius,
		STONE_DARK
	)
	-- 바닥 무늬: 시계판 눈금
	for i = 0, 11 do
		local angle = i / 12 * math.pi * 2
		Build.part({
			Name = "ClockMark" .. i,
			Size = Vector3.new(1.2, 0.1, 5),
			CFrame = CFrame.new(
				ar.x + math.sin(angle) * (ar.radius - 5),
				top + 0.05,
				ar.z + math.cos(angle) * (ar.radius - 5)
			) * CFrame.Angles(0, angle, 0),
			Color = BRASS,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = root,
		})
	end
	-- 둥근 벽(입구 쪽만 비움)
	local segments = 36
	for i = 0, segments - 1 do
		local angle = (i + 0.5) / segments * math.pi * 2
		local x = ar.x + math.sin(angle) * (ar.radius + 1)
		local z = ar.z + math.cos(angle) * (ar.radius + 1)
		if not (z < ar.z and math.abs(x - ar.x) < Layout.bridge.maxX + 0.5) then
			Build.part({
				Name = "ArenaWall" .. i,
				Size = Vector3.new(7, 28, 2),
				CFrame = CFrame.new(x, top + 14, z) * CFrame.Angles(0, angle, 0),
				Color = STONE_DARK,
				Material = Enum.Material.SmoothPlastic,
				Parent = root,
			})
		end
	end
	-- 등불 기둥 6개(페이즈에 따라 색이 바뀜)
	for i = 0, 5 do
		local angle = (i + 0.5) / 6 * math.pi * 2
		local lamp = Build.part({
			Name = "ArenaLamp" .. i,
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2.4, 2.4, 2.4),
			CFrame = CFrame.new(
				ar.x + math.sin(angle) * (ar.radius - 2),
				top + 12,
				ar.z + math.cos(angle) * (ar.radius - 2)
			),
			Color = CALM_LIGHT,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = root,
		})
		table.insert(arenaLamps, lamp)
		table.insert(arenaLights, Build.light(lamp, CALM_LIGHT, 30, 1.6))
	end
	local exit = Build.part({
		Name = "ArenaExit",
		Size = Vector3.new(6, 0.4, 3),
		CFrame = CFrame.new(Layout.arenaExit.x, top + 0.2, Layout.arenaExit.z),
		Color = Color3.fromRGB(200, 220, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.5,
		CanCollide = false,
		Parent = root,
	})
	prompts.exit = Build.prompt(exit, "prompt.exit", "object.exit", 8)
end

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- 조명·안개·대기(품질 Phase 9: Shared/Game/Config/WorldStyle). 효과 인스턴스는 한 번만 만든다.
local function setLighting()
	local L = WorldStyle.LIGHTING
	Lighting.ClockTime = L.clockTime
	Lighting.Brightness = L.brightness
	Lighting.Ambient = rgb(L.ambient)
	Lighting.OutdoorAmbient = rgb(L.outdoorAmbient)
	Lighting.FogEnd = L.fogEnd
	Lighting.FogColor = rgb(L.fogColor)
	pcall(function()
		for _, name in { "LC_Atmosphere", "LC_Bloom", "LC_Color" } do
			local old = Lighting:FindFirstChild(name)
			if old then
				old:Destroy()
			end
		end
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = "LC_Atmosphere"
		atmosphere.Density = L.density
		atmosphere.Offset = L.offset
		atmosphere.Haze = L.haze
		atmosphere.Glare = L.glare
		atmosphere.Color = rgb(L.atmosphereColor)
		atmosphere.Decay = rgb(L.decay)
		atmosphere.Parent = Lighting
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "LC_Bloom"
		bloom.Intensity = L.bloomIntensity
		bloom.Size = L.bloomSize
		bloom.Threshold = L.bloomThreshold
		bloom.Parent = Lighting
		local color = Instance.new("ColorCorrectionEffect")
		color.Name = "LC_Color"
		color.Saturation = L.saturation
		color.TintColor = rgb(L.tint)
		color.Parent = Lighting
	end)
end

-- 장식(품질 Phase 9: Shared/Game/Decor). 원시 도형 + SmoothPlastic/Neon 만, 충돌·판정 없음.
local function buildDecor()
	local folder = Build.folder("Decor", root)
	for _, piece in Decor.list() do
		local isWedge = piece.kind == "wedge"
		local cf = CFrame.new(piece.x, piece.y, piece.z)
			* CFrame.Angles(0, piece.yaw or 0, 0)
			* CFrame.Angles(0, 0, piece.roll or 0)
		Build.part({
			ClassName = if isWedge then "WedgePart" else "Part",
			Name = piece.name,
			Shape = if piece.kind == "cylinder"
				then Enum.PartType.Cylinder
				elseif piece.kind == "ball" then Enum.PartType.Ball
				else nil,
			Size = Vector3.new(piece.sx, piece.sy, piece.sz),
			CFrame = cf,
			Color = rgb(WorldStyle.COLORS[piece.color]),
			Material = if piece.material == "Neon" then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = piece.material ~= "Neon",
			Parent = folder,
		})
	end
end

function WorldService.init()
	root = Build.folder(WorldService.ROOT_NAME, workspace)
	for _, name in { "Enemies", "Telegraphs", "Effects", "Boss" } do
		folders[name] = Build.folder(name, root)
	end
	setLighting()
	buildCourtyard()
	for _, spot in Layout.lanterns do
		buildLantern(spot)
	end
	buildRankingBoard()
	buildDuelRing()
	buildCloister()
	buildCorridor()
	buildStairs()
	buildDecor()
	buildAntechamberAndArena()
	Players.CharacterAutoLoads = false
end

local function slide(part: BasePart, offset: Vector3)
	part.CanCollide = false
	local ok = pcall(function()
		TweenService
			:Create(part, TweenInfo.new(1.6, Enum.EasingStyle.Quad), { CFrame = part.CFrame + offset })
			:Play()
	end)
	if not ok then
		part.CFrame += offset
	end
end

function WorldService.openDoor(): boolean
	if doorOpen then
		return false
	end
	doorOpen = true
	prompts.door.Enabled = false
	slide(doorPart, Vector3.new(0, Layout.clockDoor.height - 1, 0))
	return true
end

-- 지름길 문은 북쪽(안쪽)에서만 열린다. 반환: 열었는지, 이유
function WorldService.tryOpenShortcut(fromZ: number): (boolean, string?)
	if shortcutOpen then
		return false, "open"
	end
	if fromZ < Layout.shortcutGate.openSideMinZ then
		return false, "wrong_side"
	end
	shortcutOpen = true
	prompts.shortcut.Enabled = false
	slide(shortcutPart, Vector3.new(0, Layout.shortcutGate.height - 1, 0))
	return true, nil
end

function WorldService.isDoorOpen(): boolean
	return doorOpen
end

function WorldService.isShortcutOpen(): boolean
	return shortcutOpen
end

function WorldService.prompt(name: string): ProximityPrompt
	return prompts[name]
end

function WorldService.folder(name: string): Folder
	return folders[name]
end

function WorldService.setFogBusy(busy: boolean)
	prompts.fog.Enabled = not busy
	prompts.exit.Enabled = not busy
	fogPart.Color = if busy then Color3.fromRGB(255, 200, 150) else Color3.fromRGB(235, 235, 255)
end

function WorldService.setArenaMood(mood: string)
	local color = if mood == "phase2"
		then PHASE2_LIGHT
		elseif mood == "cleared" then CLEARED_LIGHT
		else CALM_LIGHT
	for _, light in arenaLights do
		light.Color = color
	end
	for _, lamp in arenaLamps do
		lamp.Color = color
	end
end

function WorldService.setLanternGlow(id: string, bright: boolean)
	local flame = lanternFlames[id]
	if flame then
		flame.Color = if bright then Color3.fromRGB(255, 200, 110) else Color3.fromRGB(255, 150, 70)
	end
end

function WorldService.setRanking(rows: { { rank: number, name: string, time: number } })
	local frame = rankingFrame
	if frame == nil then
		return
	end
	for _, child in frame:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	-- 글자 키·값을 속성으로 달아 두면 클라이언트 Localizer 가 자기 언어로 바꾼다(기본은 한국어)
	local function line(key: string, args: { [string]: any }?, order: number, size: number, color: Color3)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 0, size)
		label.BackgroundTransparency = 1
		label.Text = Strings.format(key, args, "ko")
		label:SetAttribute("LC_TextKey", key)
		for name, value in args or {} do
			label:SetAttribute("LC_Arg_" .. name, value)
		end
		label.TextColor3 = color
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.LayoutOrder = order
		label.Parent = frame
	end
	line("ui.rank_title", nil, 0, 52, Color3.fromRGB(255, 220, 140))
	if #rows == 0 then
		line("ui.rank_empty", nil, 1, 36, Color3.fromRGB(230, 220, 200))
	end
	for i, row in rows do
		line(
			"ui.rank_row",
			{ rank = row.rank, name = row.name, time = row.time },
			i,
			34,
			Color3.fromRGB(240, 235, 220)
		)
	end
end

function WorldService.start()
	prompts.door.Triggered:Connect(function(player: Player)
		if WorldService.openDoor() then
			NetService.notify(player, "msg.door_opened")
		end
	end)
	prompts.shortcut.Triggered:Connect(function(player: Player)
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if rootPart == nil then
			return
		end
		local ok, reason = WorldService.tryOpenShortcut(rootPart.CFrame.Position.Z)
		if ok then
			-- 기록용(누가 지름길을 열었는지). 문 상태 자체는 서버 공용
			local profile = DataService.get(player)
			if profile then
				local slot = profile.slots[profile.activeSlot]
				if slot then
					slot.shortcutOpened = true
				end
			end
			NetService.notify(player, "msg.shortcut_opened")
		elseif reason == "wrong_side" then
			NetService.notify(player, "err.shortcut_wrong_side")
		end
	end)
end

return WorldService
