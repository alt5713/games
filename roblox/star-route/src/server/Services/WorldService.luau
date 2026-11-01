--!strict
--[[
	자리표시 우주 생성. Studio 에서 따로 맵을 만들지 않아도 rojo build 결과만으로 플레이할 수 있게
	성계 3개(정거장 갑판·정박 고리·워프 게이트 장식), 채굴 장소 8곳(행성 구·소행성 띠 장식),
	순위 보드를 코드로 만든다. 아트 교체 시 workspace.World 아래를 직접 꾸민 모델로 바꾸고
	이름(Deck, Dock, Gate)과 속성(StationId, SiteId)만 유지하면 된다.
	모양은 매끈한 구·원기둥·정육면체·쐐기만, 재질은 Neon·SmoothPlastic 만 쓴다(돌기 있는 블록 모양 금지).
	Quality Phase 9: 정거장 둘레 불빛·안테나·태양판·안내등, 노랑 성계 안전 구역 부표, 행성 띠·위성, 성운은
	Game/WorldLayout(순수, World.spec)이 배치를 계산하고 여기서 그대로 만든다.
	비행은 성계마다 정해진 높이의 수평면(planeY)에서만 한다(모바일 멀미·조작 부담 줄이기).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Game = ReplicatedStorage.Shared.Game
local Sites = require(Game.Config.Sites)
local Stations = require(Game.Config.Stations)
local Strings = require(Game.Locale.Strings)
local Systems = require(Game.Config.Systems)
local Tuning = require(Game.Config.Tuning)
local WorldLayout = require(Game.WorldLayout)

local WorldService = {}

WorldService.DECK_RADIUS = 28
WorldService.DOCK_SPOT = Vector3.new(0, 0, 40) -- 정거장 중심 기준 배 정박 위치(수평)
WorldService.GATE_OFFSET = Vector3.new(0, 22, -80)

local worldFolder: Folder
local nodeFolders: { [string]: Folder } = {}
local fragmentFolders: { [string]: Folder } = {}
local origins: { [string]: Vector3 } = {}
local board: BasePart? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function vec(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

local function label(parent: Instance, text: string, offset: Vector3, size: UDim2?, color: Color3?)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = size or UDim2.fromOffset(240, 60)
	gui.StudsOffsetWorldSpace = offset
	gui.AlwaysOnTop = false
	gui.MaxDistance = 900
	local text_ = Instance.new("TextLabel")
	text_.Size = UDim2.fromScale(1, 1)
	text_.BackgroundTransparency = 1
	text_.Text = text
	text_.TextScaled = true
	text_.Font = Enum.Font.FredokaOne
	text_.TextColor3 = color or Color3.new(1, 1, 1)
	text_.TextStrokeTransparency = 0.3
	text_.Parent = gui
	gui.Parent = parent
end

-- 점 여러 개로 그린 고리(정박 범위·소행성 띠 장식)
local function ring(
	parent: Instance,
	name: string,
	center: Vector3,
	radius: number,
	count: number,
	props: { [string]: any }
)
	local model = Instance.new("Model")
	model.Name = name
	for i = 1, count do
		local angle = (i / count) * math.pi * 2
		local dot = part(props)
		dot.Name = "Dot"
		dot.Position = center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		dot.Parent = model
	end
	model.Parent = parent
	return model
end

local function buildStation(systemId: string, folder: Folder)
	local info = Systems.info[systemId]
	local station = Stations.byId[info.station]
	local origin = origins[systemId]
	local model = Instance.new("Model")
	model.Name = "Station"
	model:SetAttribute("StationId", station.id)

	-- 갑판(캐릭터가 서는 곳)
	local deck = part({
		Name = "Deck",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, WorldService.DECK_RADIUS * 2, WorldService.DECK_RADIUS * 2),
		CFrame = CFrame.new(origin - Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(70, 80, 120),
		CanCollide = true,
		CanQuery = true,
	})
	deck.Parent = model
	-- 등대 탑(정거장의 상징: "빛이 닿는 곳은 안전")
	local tower = part({
		Name = "Tower",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(26, 6, 6),
		CFrame = CFrame.new(origin + Vector3.new(0, 13, -14)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(230, 230, 245),
		CanCollide = true,
	})
	tower.Parent = model
	local lamp = part({
		Name = "Lamp",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(7, 7, 7),
		Position = origin + Vector3.new(0, 28, -14),
		Color = rgb(info.starColor),
		Material = Enum.Material.Neon,
	})
	local light = Instance.new("PointLight")
	light.Range = 60
	light.Brightness = 2
	light.Color = lamp.Color
	light.Parent = lamp
	lamp.Parent = model
	label(
		lamp,
		Strings.bilingual(station.nameKey)
			.. "\n"
			.. Strings.bilingual("ui.market")
			.. " · "
			.. Strings.bilingual("ui.contracts"),
		Vector3.new(0, 8, 0),
		UDim2.fromOffset(280, 70)
	)

	-- 정박 범위 표시 고리(이 안에서 거래·계약·급유)
	ring(model, "Dock", origin + Vector3.new(0, Tuning.PLANE_HEIGHT - 2, 0), Tuning.DOCK_RANGE, 28, {
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.6, 1.6, 1.6),
		Color = Color3.fromRGB(255, 220, 110),
		Material = Enum.Material.Neon,
	})
	-- 정박 자리 표시
	local spot = part({
		Name = "DockSpot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 14, 14),
		CFrame = CFrame.new(origin + WorldService.DOCK_SPOT + Vector3.new(0, Tuning.PLANE_HEIGHT - 4, 0))
			* CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 220, 110),
		Material = Enum.Material.Neon,
		Transparency = 0.5,
	})
	spot.Parent = model

	-- 워프 게이트 장식(세운 고리). 가까이 가면 클라이언트가 성계 지도를 연다.
	local gateCenter = origin + WorldService.GATE_OFFSET
	local gate = Instance.new("Model")
	gate.Name = "Gate"
	for i = 1, 18 do
		local angle = (i / 18) * math.pi * 2
		local seg = part({
			Name = "Ring",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(3, 3, 3),
			Position = gateCenter + Vector3.new(math.cos(angle) * 12, math.sin(angle) * 12, 0),
			Color = Color3.fromRGB(190, 150, 255),
			Material = Enum.Material.Neon,
		})
		seg.Parent = gate
	end
	local core = part({
		Name = "Core",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 20, 20),
		CFrame = CFrame.new(gateCenter) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(150, 110, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.6,
	})
	core.Parent = gate
	gate.PrimaryPart = core
	label(core, Strings.bilingual("ui.starmap"), Vector3.new(0, 15, 0), UDim2.fromOffset(160, 40))
	gate.Parent = model

	model.PrimaryPart = deck
	model.Parent = folder
end

local function buildSite(siteId: string, folder: Folder)
	local site = Sites.byId[siteId]
	local origin = origins[site.system]
	local center = origin + vec(site.offset) + Vector3.new(0, Tuning.PLANE_HEIGHT, 0)
	local model = Instance.new("Model")
	model.Name = siteId
	model:SetAttribute("SiteId", siteId)

	local marker = part({
		Name = "Marker",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2, 2, 2),
		Position = center + Vector3.new(0, 30, 0),
		Transparency = 1,
	})
	marker.Parent = model
	label(
		marker,
		Strings.bilingual(site.nameKey),
		Vector3.zero,
		UDim2.fromOffset(220, 50),
		Color3.fromRGB(200, 230, 255)
	)

	if site.kind == "planet" then
		local radius = 60
		local planet = part({
			Name = "Planet",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(radius * 2, radius * 2, radius * 2),
			Position = center - Vector3.new(0, radius + 40, 0),
			Color = rgb(site.planetColor or { 150, 150, 160 }),
		})
		planet.Parent = model
	end
	-- 소행성 띠·얼음 고리의 작은 바위 장식은 WorldLayout 이 성계 장식과 함께 만든다
	model.PrimaryPart = marker
	model.Parent = folder

	local nodes = Instance.new("Folder")
	nodes.Name = siteId
	nodes.Parent = workspace:FindFirstChild("Nodes")
	nodeFolders[siteId] = nodes
end

local function buildSystem(systemId: string)
	local info = Systems.info[systemId]
	origins[systemId] = vec(info.origin)
	local folder = Instance.new("Folder")
	folder.Name = systemId
	folder:SetAttribute("Safety", info.safety)
	folder.Parent = worldFolder

	buildStation(systemId, folder)
	for _, siteId in info.sites do
		buildSite(siteId, folder)
	end
	-- 장식(WorldLayout): 원시 도형 + Neon/SmoothPlastic 만
	local decor = Instance.new("Model")
	decor.Name = "Decor"
	for _, spec in WorldLayout.forSystem(systemId) do
		local p = part({
			Name = spec.name,
			Shape = (Enum.PartType :: any)[spec.shape],
			Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3]),
			CFrame = CFrame.new(
				origins[systemId] + Vector3.new(spec.offset[1], spec.offset[2], spec.offset[3])
			) * CFrame.Angles(
				math.rad(spec.rotation[1]),
				math.rad(spec.rotation[2]),
				math.rad(spec.rotation[3])
			),
			Color = rgb(spec.color),
			Material = (Enum.Material :: any)[spec.material],
			Transparency = spec.transparency,
			CastShadow = false,
		})
		if spec.light then
			local glow = Instance.new("PointLight")
			glow.Range = spec.light
			glow.Brightness = 1.5
			glow.Color = p.Color
			glow.Parent = p
		end
		p.Parent = decor
	end
	decor.Parent = folder
	-- 멀리 보이는 성계의 별(배경)
	local star = part({
		Name = "Star",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(160, 160, 160),
		Position = origins[systemId] + Vector3.new(-900, 260, -1100),
		Color = rgb(info.starColor),
		Material = Enum.Material.Neon,
	})
	star.Parent = folder

	local fragments = Instance.new("Folder")
	fragments.Name = systemId
	fragments.Parent = workspace:FindFirstChild("Fragments")
	fragmentFolders[systemId] = fragments
end

local function buildBoard()
	local origin = origins[Systems.START]
	local boardPart = part({
		Name = "LeaderboardBoard",
		Size = Vector3.new(26, 18, 1),
		CFrame = CFrame.new(origin + Vector3.new(-22, 10, 0)) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(30, 30, 60),
		CanCollide = true,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(600, 420)
	gui.Parent = boardPart
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Text = Strings.bilingual("ui.leaderboard")
	text.Parent = gui
	boardPart.Parent = worldFolder
	board = boardPart
end

function WorldService.init()
	for _, name in { "World", "Nodes", "Fragments", "Ships", "Pirates" } do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = workspace
		if name == "World" then
			worldFolder = folder
		end
	end
	for _, zone in Systems.list do
		buildSystem(zone.id)
	end
	buildBoard()

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Duration = 0
	spawn.Position = origins[Systems.START] + Vector3.new(0, 0.5, 10)
	spawn.Parent = worldFolder

	-- 우주: 밤하늘 + 밝은 주변광(아이들이 어둡지 않게)
	Lighting.ClockTime = 0
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(130, 130, 165)
	Lighting.OutdoorAmbient = Color3.fromRGB(140, 140, 185)
	if Lighting:FindFirstChildOfClass("Sky") == nil then
		local sky = Instance.new("Sky")
		sky.StarCount = 5000
		sky.Parent = Lighting
	end
	-- Neon 장식이 은은하게 빛나게(약하게: 아이 눈부심·모바일 비용 고려)
	if Lighting:FindFirstChildOfClass("BloomEffect") == nil then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.4
		bloom.Size = 18
		bloom.Threshold = 1.4
		bloom.Parent = Lighting
	end
end

function WorldService.origin(systemId: string): Vector3
	return origins[systemId] or origins[Systems.START]
end

function WorldService.planeY(systemId: string): number
	return WorldService.origin(systemId).Y + Tuning.PLANE_HEIGHT
end

function WorldService.sitePosition(siteId: string): Vector3
	local site = Sites.byId[siteId]
	return WorldService.origin(site.system) + vec(site.offset) + Vector3.new(0, Tuning.PLANE_HEIGHT, 0)
end

-- 정박 자리(배 소환·귀환 위치)
function WorldService.spawnCFrame(systemId: string): CFrame
	local pos = WorldService.origin(systemId)
		+ WorldService.DOCK_SPOT
		+ Vector3.new(0, Tuning.PLANE_HEIGHT, 0)
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
end

-- 캐릭터가 서는 갑판 위
function WorldService.deckCFrame(systemId: string): CFrame
	return CFrame.new(WorldService.origin(systemId) + Vector3.new(0, 4, 12))
end

-- 위치가 속한 성계
function WorldService.systemAt(position: Vector3): string?
	for systemId, origin in origins do
		local flat = Vector3.new(position.X - origin.X, 0, position.Z - origin.Z)
		if flat.Magnitude <= Tuning.SYSTEM_RADIUS and math.abs(position.Y - origin.Y) < 200 then
			return systemId
		end
	end
	return nil
end

-- 정박 판정(정거장 반경 안)
function WorldService.dockedAt(position: Vector3): string?
	for systemId, origin in origins do
		local flat = Vector3.new(position.X - origin.X, 0, position.Z - origin.Z)
		if flat.Magnitude <= Tuning.DOCK_RANGE and math.abs(position.Y - origin.Y) < 40 then
			return Systems.info[systemId].station
		end
	end
	return nil
end

-- 장소 안 무작위 노드 위치(비행면 근처 ± 4)
function WorldService.randomSitePoint(siteId: string, rng: Random): Vector3
	local site = Sites.byId[siteId]
	local center = WorldService.sitePosition(siteId)
	local angle = rng:NextNumber(0, math.pi * 2)
	local dist = math.sqrt(rng:NextNumber(0.05, 1)) * site.radius
	return center + Vector3.new(math.cos(angle) * dist, rng:NextNumber(-4, 4), math.sin(angle) * dist)
end

function WorldService.nodesFolder(siteId: string): Folder
	return nodeFolders[siteId]
end

function WorldService.fragmentsFolder(systemId: string): Folder
	return fragmentFolders[systemId]
end

function WorldService.board(): BasePart?
	return board
end

return WorldService
