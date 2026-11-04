--!strict
--[[
	자리표시 월드 생성. Studio 에서 따로 맵을 만들지 않아도 rojo build 결과만으로 플레이할 수 있게
	행성 3개(지면·장식·경계 표시), 정거장 패드(판매소), 워프 게이트, 순위 보드를 코드로 만든다.
	아트 교체 시 workspace.World 아래를 직접 꾸민 모델로 바꾸고 이름(Pad, Gate)만 유지하면 된다.
	모양은 매끈한 구·원기둥·정육면체·쐐기만, 재질은 Neon·SmoothPlastic 만 쓴다(돌기 있는 블록 모양 금지).
	(Quality Phase 9) 장식 배치는 Game/WorldLayout(순수, World.spec)이 정하고 여기서는 원시 도형으로 만들기만 한다.
	조명: 밤하늘 + 밝은 주변광 + 은은한 Bloom/Atmosphere(아이들이 어둡지 않게).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Game = ReplicatedStorage.Shared.Game
local Strings = require(Game.Locale.Strings)
local WorldLayout = require(Game.WorldLayout)
local Tuning = require(Game.Config.Tuning)
local Zones = require(Game.Config.Zones)

local WorldService = {}

WorldService.PAD_RADIUS = 15
WorldService.GATE_OFFSET = Vector3.new(0, 10, 45)

local worldFolder: Folder
local itemFolders: { [string]: Folder } = {}
local origins: { [string]: Vector3 } = {}
local board: BasePart? = nil

-- 지면 재질: 모두 SmoothPlastic(행성 느낌은 색으로). 장식의 빛은 Neon
local MATERIALS: { [string]: Enum.Material } = {
	meadow = Enum.Material.SmoothPlastic,
	frost = Enum.Material.SmoothPlastic,
	ember = Enum.Material.SmoothPlastic,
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

-- 장식용: 부딪히지 않고, 레이·터치 판정에서 빠지고, 그림자도 안 만든다(성능)
local function deco(props: { [string]: any }, className: string?): BasePart
	local p: BasePart = if className == "WedgePart" then Instance.new("WedgePart") else Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

-- WorldLayout 의 장식 한 개 → 원시 도형
local function buildPiece(folder: Instance, origin: Vector3, piece: WorldLayout.Piece)
	local base = origin + Vector3.new(piece.x, 0, piece.z)
	local color = rgb(piece.color)
	local turn = CFrame.Angles(0, piece.rotation, 0)
	if piece.kind == "crystal" then
		-- 쐐기 두 개를 등지게 세워 뾰족한 수정 기둥
		local h = piece.size * 2
		for side = 0, 1 do
			deco({
				Name = "Crystal",
				Size = Vector3.new(piece.size * 0.6, h, piece.size * 0.5),
				CFrame = CFrame.new(base + Vector3.new(0, h / 2, 0))
					* turn
					* CFrame.Angles(0, math.pi * side, 0)
					* CFrame.new(0, 0, piece.size * 0.25),
				Color = color,
				Material = Enum.Material.Neon,
				Transparency = 0.15,
			}, "WedgePart").Parent =
				folder
		end
	elseif piece.kind == "lamp" then
		local h = 9
		deco({
			Name = "LampPost",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h, piece.size, piece.size),
			CFrame = CFrame.new(base + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(70, 74, 110),
		}).Parent =
			folder
		local head = deco({
			Name = "LampHead",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * piece.size * 2.2,
			Position = base + Vector3.new(0, h + piece.size, 0),
			Color = color,
			Material = Enum.Material.Neon,
		})
		if piece.light then
			local light = Instance.new("PointLight")
			light.Color = color
			light.Range = 18
			light.Brightness = 1.2
			light.Shadows = false
			light.Parent = head
		end
		head.Parent = folder
	elseif piece.kind == "ring" then
		-- 떠 있는 얇은 고리(원기둥 원판 가장자리만 보이게 반투명)
		deco({
			Name = "FloatRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, piece.size, piece.size),
			CFrame = CFrame.new(base + Vector3.new(0, 18 + piece.size * 0.5, 0)) * turn,
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = 0.55,
		}).Parent =
			folder
	elseif piece.kind == "rock" then
		deco({
			Name = "Rock",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(piece.size * 1.4, piece.size, piece.size * 1.2),
			CFrame = CFrame.new(base + Vector3.new(0, -piece.size * 0.25, 0)) * turn,
			Color = color,
		}).Parent =
			folder
	elseif piece.kind == "path" then
		deco({
			Name = "PathLight",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, piece.size, piece.size),
			CFrame = CFrame.new(base + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = Enum.Material.Neon,
		}).Parent =
			folder
	end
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
		Material = Enum.Material.Neon,
		CanCollide = false,
		Transparency = 0.6,
	})
	core.Parent = gate
	gate.PrimaryPart = core
	gate:SetAttribute("ZoneId", zoneId)
	gate.Parent = folder
	label(core, Strings.bilingual("ui.starmap"), Vector3.new(0, 12, 0), UDim2.fromOffset(220, 40))

	-- 장식(수정 기둥·가로등·떠 있는 고리·바위·통로 불빛)
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = folder
	for _, piece in WorldLayout.build(zoneId) do
		buildPiece(decor, origin, piece)
	end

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
	spawn.Material = Enum.Material.SmoothPlastic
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
	-- 은은한 빛 번짐(Neon 장식이 반짝이게) + 옅은 대기(멀리 있는 행성 장식이 부드럽게)
	if Lighting:FindFirstChildOfClass("BloomEffect") == nil then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.6
		bloom.Size = 24
		bloom.Threshold = 0.9
		bloom.Parent = Lighting
	end
	if Lighting:FindFirstChildOfClass("Atmosphere") == nil then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.25
		atmosphere.Color = Color3.fromRGB(150, 160, 220)
		atmosphere.Decay = Color3.fromRGB(90, 80, 140)
		atmosphere.Glare = 0
		atmosphere.Haze = 0.5
		atmosphere.Parent = Lighting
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
