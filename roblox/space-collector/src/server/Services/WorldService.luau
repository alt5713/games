--!strict
--[[
	자리표시 월드 생성. Studio 에서 따로 맵을 만들지 않아도 rojo build 결과만으로 플레이할 수 있게
	행성 3개(지면·장식·경계 표시), 정거장 패드(판매소), 워프 게이트, 순위 보드를 코드로 만든다.
	아트 교체 시 workspace.World 아래를 직접 꾸민 모델로 바꾸고 이름(Pad, Gate)만 유지하면 된다.
	모양은 매끈한 구·원기둥·정육면체만 쓴다(돌기 있는 블록 모양 금지).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Game = ReplicatedStorage.Shared.Game
local Strings = require(Game.Locale.Strings)
local Tuning = require(Game.Config.Tuning)
local Zones = require(Game.Config.Zones)

local WorldService = {}

WorldService.PAD_RADIUS = 15
WorldService.GATE_OFFSET = Vector3.new(0, 10, 45)

local worldFolder: Folder
local itemFolders: { [string]: Folder } = {}
local origins: { [string]: Vector3 } = {}
local board: BasePart? = nil

local MATERIALS: { [string]: Enum.Material } = {
	meadow = Enum.Material.Grass,
	frost = Enum.Material.Glacier,
	ember = Enum.Material.Basalt,
}

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

local function label(parent: Instance, text: string, offset: Vector3, size: UDim2?)
	local gui = Instance.new("BillboardGui")
	gui.Size = size or UDim2.fromOffset(220, 60)
	gui.StudsOffsetWorldSpace = offset
	gui.AlwaysOnTop = false
	gui.MaxDistance = 400
	local text_ = Instance.new("TextLabel")
	text_.Size = UDim2.fromScale(1, 1)
	text_.BackgroundTransparency = 1
	text_.Text = text
	text_.TextScaled = true
	text_.Font = Enum.Font.FredokaOne
	text_.TextColor3 = Color3.new(1, 1, 1)
	text_.TextStrokeTransparency = 0.3
	text_.Parent = gui
	gui.Parent = parent
end

local function buildZone(zoneId: string)
	local zone = Zones.byId[zoneId]
	local visual = Zones.visuals[zoneId]
	local origin = Vector3.new(visual.origin[1], visual.origin[2], visual.origin[3])
	origins[zoneId] = origin

	local folder = Instance.new("Folder")
	folder.Name = zoneId
	folder.Parent = worldFolder

	-- 지면(납작한 원기둥)
	local ground = part({
		Name = "Ground",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(6, visual.radius * 2, visual.radius * 2),
		CFrame = CFrame.new(origin - Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = rgb(visual.groundColor),
		Material = MATERIALS[zoneId] or Enum.Material.SmoothPlastic,
	})
	ground.Parent = folder

	-- 장식 언덕(반쯤 묻힌 구)
	local rng = Random.new(zone.order * 1009)
	for _ = 1, 26 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(60, visual.radius - 20)
		local size = rng:NextNumber(10, 28)
		local hill = part({
			Name = "Hill",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size, size, size),
			Position = origin + Vector3.new(math.cos(angle) * dist, -size * 0.3, math.sin(angle) * dist),
			Color = rgb(visual.groundColor):Lerp(Color3.new(0, 0, 0), 0.15),
			Material = MATERIALS[zoneId] or Enum.Material.SmoothPlastic,
			CanCollide = false,
		})
		hill.Parent = folder
	end

	-- 경계 표시등
	for i = 1, 32 do
		local angle = (i / 32) * math.pi * 2
		local post = part({
			Name = "EdgeLight",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(3, 3, 3),
			Position = origin
				+ Vector3.new(math.cos(angle) * visual.radius, 2, math.sin(angle) * visual.radius),
			Color = rgb(visual.skyTint),
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		post.Parent = folder
	end

	-- 정거장 패드 + 판매소 표지
	local pad = part({
		Name = "Pad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, WorldService.PAD_RADIUS * 2, WorldService.PAD_RADIUS * 2),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 220, 110),
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	pad:SetAttribute("ZoneId", zoneId)
	pad.Parent = folder
	local beacon = part({
		Name = "SellBeacon",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(30, 2, 2),
		CFrame = CFrame.new(origin + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 240, 170),
		Material = Enum.Material.Neon,
		Transparency = 0.4,
		CanCollide = false,
	})
	beacon.Parent = folder
	label(
		beacon,
		Strings.bilingual(zone.nameKey) .. "\n" .. Strings.bilingual("ui.sell"),
		Vector3.new(0, 20, 0)
	)

	-- 워프 게이트(세운 고리). 클라이언트가 가까이 오면 성계 지도를 연다.
	local gateCenter = origin + WorldService.GATE_OFFSET
	local gate = Instance.new("Model")
	gate.Name = "Gate"
	for i = 1, 16 do
		local angle = (i / 16) * math.pi * 2
		local seg = part({
			Name = "Ring",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2.5, 2.5, 2.5),
			Position = gateCenter + Vector3.new(math.cos(angle) * 9, math.sin(angle) * 9, 0),
			Color = Color3.fromRGB(190, 150, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		seg.Parent = gate
	end
	local core = part({
		Name = "Core",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 14, 14),
		CFrame = CFrame.new(gateCenter) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(150, 110, 255),
		Material = Enum.Material.ForceField,
		CanCollide = false,
		Transparency = 0.2,
	})
	core.Parent = gate
	gate.PrimaryPart = core
	gate:SetAttribute("ZoneId", zoneId)
	gate.Parent = folder
	label(core, Strings.bilingual("ui.starmap"), Vector3.new(0, 12, 0), UDim2.fromOffset(220, 40))

	local items = Instance.new("Folder")
	items.Name = zoneId
	items.Parent = workspace:FindFirstChild("Collectibles")
	itemFolders[zoneId] = items
end

local function buildBoard()
	local origin = origins[Zones.START]
	local boardPart = part({
		Name = "LeaderboardBoard",
		Size = Vector3.new(24, 16, 1),
		CFrame = CFrame.new(origin + Vector3.new(-40, 10, 0)) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(30, 30, 60),
	})
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(600, 400)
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
	worldFolder = Instance.new("Folder")
	worldFolder.Name = "World"
	worldFolder.Parent = workspace
	local collectibles = Instance.new("Folder")
	collectibles.Name = "Collectibles"
	collectibles.Parent = workspace
	local ships = Instance.new("Folder")
	ships.Name = "Ships"
	ships.Parent = workspace

	for _, zone in Zones.list do
		buildZone(zone.id)
	end
	buildBoard()

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Transparency = 1
	spawn.CanCollide = true
	spawn.Duration = 0
	spawn.Position = origins[Zones.START] + Vector3.new(0, 1, -40)
	spawn.Parent = worldFolder

	-- 우주 느낌: 밤하늘 + 밝은 주변광(아이들이 어둡지 않게)
	Lighting.ClockTime = 0
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(140, 140, 170)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 190)
	if Lighting:FindFirstChildOfClass("Sky") == nil then
		local sky = Instance.new("Sky")
		sky.StarCount = 5000
		sky.Parent = Lighting
	end
end

function WorldService.origin(zoneId: string): Vector3
	return origins[zoneId] or origins[Zones.START]
end

function WorldService.radius(zoneId: string): number
	local visual = Zones.visuals[zoneId]
	return if visual then visual.radius else 200
end

function WorldService.spawnCFrame(zoneId: string): CFrame
	local origin = WorldService.origin(zoneId)
	local pos = origin + Vector3.new(0, Tuning.HOVER_HEIGHT, -22)
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
end

-- 위치가 속한 행성(지면 반지름 + 여유 안)
function WorldService.zoneAt(position: Vector3): string?
	for zoneId, origin in origins do
		local flat = Vector3.new(position.X - origin.X, 0, position.Z - origin.Z)
		if flat.Magnitude <= WorldService.radius(zoneId) + Tuning.MAX_FLIGHT_RADIUS_PADDING then
			return zoneId
		end
	end
	return nil
end

-- 판매 가능 거리 안의 패드
function WorldService.padZoneNear(position: Vector3): string?
	for zoneId, origin in origins do
		local flat = Vector3.new(position.X - origin.X, 0, position.Z - origin.Z)
		if flat.Magnitude <= Tuning.SELL_RANGE and math.abs(position.Y - origin.Y) < 40 then
			return zoneId
		end
	end
	return nil
end

-- 패드에서 떨어진 지면 위 무작위 지점
function WorldService.randomGroundPoint(zoneId: string, rng: Random): Vector3
	local origin = WorldService.origin(zoneId)
	local radius = WorldService.radius(zoneId)
	local angle = rng:NextNumber(0, math.pi * 2)
	local dist = math.sqrt(rng:NextNumber(0, 1)) * (radius - 50) + 40
	return origin + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
end

function WorldService.itemsFolder(zoneId: string): Folder
	return itemFolders[zoneId]
end

function WorldService.board(): BasePart?
	return board
end

return WorldService
