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

function WorldService.init()
	world = Instance.new("Folder")
	world.Name = "Workshop"

	Lighting.ClockTime = 14
	Lighting.Brightness = 2
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 170)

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
