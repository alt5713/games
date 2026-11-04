--!strict
--[[
	월드 생성: 공방 바닥, 시작 지점, 플레이어별 작업대(Plot), 쇼케이스 전시관 받침대.
	맵은 코드가 만들므로 Studio 에서 따로 맵을 만들 필요가 없다. 모든 블록은 매끈한 면.
	  - 작업대: 들어온 순서대로 하나씩 배정(PLOT_COUNT 개). 퍼즐·자유 모드가 같은 작업대를 쓴다.
	  - 전시관: 작업대와 같은 번호의 받침대에 그 플레이어의 전시 작품이 놓인다.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tuning = require(ReplicatedStorage.Shared.Game.Config.Tuning)
local WorldDecor = require(ReplicatedStorage.Shared.Game.WorldDecor)
local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local WorldService = {}

export type Plot = {
	index: number,
	center: Vector3,
	standCFrame: CFrame,
	pedestal: BasePart,
	sign: BillboardGui,
	prompt: ProximityPrompt,
	owner: Player?,
}

local plots: { Plot } = {}
local byPlayer: { [Player]: Plot } = {}
local world: Folder

WorldService.HALL_Z = 170
WorldService.BOARD_Y = 1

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

local function label(parent: Instance, text: string, size: UDim2, offset: Vector3): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Size = size
	gui.StudsOffset = offset
	gui.AlwaysOnTop = false
	gui.MaxDistance = 120
	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "Text"
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 0.2
	textLabel.BackgroundColor3 = Color3.fromRGB(40, 44, 80)
	textLabel.TextColor3 = Color3.new(1, 1, 1)
	textLabel.TextScaled = true
	textLabel.Font = Enum.Font.FredokaOne
	textLabel.Text = text
	textLabel.Parent = gui
	gui.Parent = parent
	return gui
end

-- 장식(Game/WorldDecor): 원시 도형·매끈한 면만. 장식은 충돌·레이캐스트·그림자를 꺼서 가볍게 한다.
local function buildDecor(parent: Instance): Folder
	local decorFolder = Instance.new("Folder")
	decorFolder.Name = "Decor"
	for _, d in WorldDecor.build() do
		local p: BasePart
		if d.shape == "Wedge" then
			p = Instance.new("WedgePart")
		else
			local block = Instance.new("Part")
			block.Shape = (Enum.PartType :: any)[d.shape]
			p = block
		end
		p.Name = d.name
		p.Anchored = true
		p.CanCollide = d.collide == true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = d.material ~= "Neon" and d.collide == true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = (Enum.Material :: any)[d.material]
		p.Color = Color3.fromRGB(d.color[1], d.color[2], d.color[3])
		p.Size = Vector3.new(d.size[1], d.size[2], d.size[3])
		p.CFrame = CFrame.new(d.pos[1], d.pos[2], d.pos[3])
			* CFrame.Angles(0, math.rad(d.yaw or 0), math.rad(d.roll or 0))
		p.Parent = decorFolder
	end
	decorFolder.Parent = parent
	return decorFolder
end

-- 밝고 부드러운 오후 조명 + 옅은 대기(멀리 있는 것은 살짝 흐리게 → 아이 눈에 편하게)
local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.2
	Lighting.OutdoorAmbient = Color3.fromRGB(160, 160, 182)
	Lighting.Ambient = Color3.fromRGB(70, 70, 90)
	Lighting.EnvironmentDiffuseScale = 0.5
	if Lighting:FindFirstChild("WorkshopAtmosphere") == nil then
		local ok = pcall(function()
			local atmosphere = Instance.new("Atmosphere")
			atmosphere.Name = "WorkshopAtmosphere"
			atmosphere.Density = 0.25
			atmosphere.Haze = 1
			atmosphere.Color = Color3.fromRGB(220, 230, 255)
			atmosphere.Parent = Lighting
		end)
		if not ok then
			warn("[WorldService] Atmosphere unavailable")
		end
	end
end

function WorldService.init()
	world = Instance.new("Folder")
	world.Name = "Workshop"

	setupLighting()

	local spacing = Tuning.PLOT_SPACING
	local width = spacing * (Tuning.PLOT_COUNT + 1)
	part({
		Name = "Floor",
		Size = Vector3.new(width, 2, 420),
		Position = Vector3.new(0, -1, 60),
		Color = Color3.fromRGB(214, 222, 200),
		Parent = world,
	})

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(16, 1, 16)
	spawn.Position = Vector3.new(0, 0.5, 90)
	spawn.Color = Color3.fromRGB(255, 214, 120)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = world
	label(spawn, Strings.GAME_TITLE, UDim2.fromOffset(320, 70), Vector3.new(0, 9, 0))

	local hall = part({
		Name = "ShowcaseHallFloor",
		Size = Vector3.new(width, 1, 70),
		Position = Vector3.new(0, 0.5, WorldService.HALL_Z),
		Color = Color3.fromRGB(240, 232, 214),
		Parent = world,
	})
	label(hall, Strings.get("ui.showcase"), UDim2.fromOffset(280, 60), Vector3.new(0, 30, -30))

	for index = 1, Tuning.PLOT_COUNT do
		local x = (index - (Tuning.PLOT_COUNT + 1) / 2) * spacing
		local center = Vector3.new(x, WorldService.BOARD_Y, 0)
		part({
			Name = "Plot" .. index,
			Size = Vector3.new(spacing - 8, 1, spacing - 8),
			Position = Vector3.new(x, 0.5, 0),
			Color = Color3.fromRGB(236, 228, 210),
			Parent = world,
		})
		local pedestal = part({
			Name = "Pedestal" .. index,
			Size = Vector3.new(30, 2, 30),
			Position = Vector3.new(x, 2, WorldService.HALL_Z),
			Color = Color3.fromRGB(200, 190, 230),
			Parent = world,
		})
		local sign = label(pedestal, "", UDim2.fromOffset(220, 60), Vector3.new(0, 4, 16))
		sign.Enabled = false
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = Strings.get("ui.like")
		prompt.ObjectText = ""
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 18
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Parent = pedestal
		local plot: Plot = {
			index = index,
			center = center,
			standCFrame = CFrame.lookAt(
				center + Vector3.new(0, 3, spacing / 2 - 8),
				center + Vector3.new(0, 3, 0)
			),
			pedestal = pedestal,
			sign = sign,
			prompt = prompt,
			owner = nil,
		}
		table.insert(plots, plot)
	end

	local decor = buildDecor(world)
	-- 아치 문 위 회사 표기(StarRoad)
	local gateTop = decor:FindFirstChild("Gate_Top")
	if gateTop then
		label(gateTop, Strings.STUDIO, UDim2.fromOffset(260, 50), Vector3.new(0, 3, 0))
	end

	world.Parent = workspace
	local boards = Instance.new("Folder")
	boards.Name = "Boards"
	boards.Parent = workspace
	local showcase = Instance.new("Folder")
	showcase.Name = "Showcase"
	showcase.Parent = workspace
end

function WorldService.plotFor(player: Player): Plot?
	local plot = byPlayer[player]
	if plot then
		return plot
	end
	for _, candidate in plots do
		if candidate.owner == nil then
			candidate.owner = player
			byPlayer[player] = candidate
			return candidate
		end
	end
	return nil
end

-- 배정만 조회(새로 배정하지 않음)
function WorldService.plotOf(player: Player): Plot?
	return byPlayer[player]
end

function WorldService.plots(): { Plot }
	return plots
end

function WorldService.boardsFolder(): Folder
	return workspace:FindFirstChild("Boards") :: Folder
end

function WorldService.showcaseFolder(): Folder
	return workspace:FindFirstChild("Showcase") :: Folder
end

function WorldService.teleport(player: Player, cframe: CFrame)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = cframe
	end
end

function WorldService.setFrozen(player: Player, frozen: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = if frozen then 0 else 16
		humanoid.JumpPower = if frozen then 0 else 50
	end
end

function WorldService.start()
	Players.PlayerAdded:Connect(function(player)
		WorldService.plotFor(player)
	end)
	for _, player in Players:GetPlayers() do
		WorldService.plotFor(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local plot = byPlayer[player]
		if plot then
			plot.owner = nil
			byPlayer[player] = nil
		end
	end)
end

return WorldService
