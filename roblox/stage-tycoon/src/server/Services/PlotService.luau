--!strict
--[[
	플롯(공터) 생성·배정 서비스. 플롯은 코드로 만든 도형(프로시저럴)이며,
	배정은 서버만 결정한다. 클라이언트는 Attribute("OwnerUserId")로 결과만 본다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PlotAllocator = require(ReplicatedStorage.Shared.Plot.PlotAllocator)
local PlotLayout = require(ReplicatedStorage.Shared.Plot.PlotLayout)

local PlotService = {}

local allocator = PlotAllocator.new(PlotLayout.SLOT_COUNT)
local plotFolder: Folder
local plotModels: { [number]: Model } = {}
local claimedListeners: { (Player, Model) -> () } = {}
local releasedListeners: { (Player, Model) -> () } = {}

local function buildPlot(slot: number): Model
	local model = Instance.new("Model")
	model.Name = ("Plot_%d"):format(slot)

	local base = Instance.new("Part")
	base.Name = "Base"
	base.Anchored = true
	base.Size = Vector3.new(PlotLayout.PLOT_SIZE, 1, PlotLayout.PLOT_SIZE)
	base.Position = PlotLayout.slotPosition(slot)
	base.Material = Enum.Material.SmoothPlastic
	base.Color = Color3.fromRGB(96, 150, 110)
	base.TopSurface = Enum.SurfaceType.Smooth
	base.Parent = model

	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Name = "Spawn"
	spawnPad.Anchored = true
	spawnPad.Neutral = true
	spawnPad.Enabled = false
	spawnPad.Size = Vector3.new(6, 1, 6)
	spawnPad.Position = base.Position + Vector3.new(0, 1, PlotLayout.PLOT_SIZE / 2 - 6)
	spawnPad.Color = Color3.fromRGB(255, 200, 80)
	spawnPad.Parent = model

	local sign = Instance.new("BillboardGui")
	sign.Name = "OwnerSign"
	sign.Size = UDim2.fromOffset(200, 50)
	sign.StudsOffset = Vector3.new(0, 6, 0)
	sign.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.Parent = sign
	sign.Parent = spawnPad

	local buildings = Instance.new("Folder")
	buildings.Name = "Buildings"
	buildings.Parent = model

	model.PrimaryPart = base
	model:SetAttribute("Slot", slot)
	model:SetAttribute("OwnerUserId", 0)
	model.Parent = plotFolder
	return model
end

local function buildGround()
	local rows = math.ceil(PlotLayout.SLOT_COUNT / PlotLayout.COLUMNS)
	local step = PlotLayout.PLOT_SIZE + PlotLayout.GAP
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.Size = Vector3.new(PlotLayout.COLUMNS * step + 80, 1, rows * step + 80)
	ground.Position = Vector3.new(0, -0.6, (rows - 1) * step / 2)
	ground.Material = Enum.Material.SmoothPlastic
	ground.TopSurface = Enum.SurfaceType.Smooth
	ground.Color = Color3.fromRGB(90, 85, 110)
	ground.Parent = Workspace

	-- 플롯 배정 전·실패 시를 위한 로비 스폰 (리더보드 앞 통로)
	local lobby = Instance.new("SpawnLocation")
	lobby.Name = "LobbySpawn"
	lobby.Anchored = true
	lobby.Neutral = true
	lobby.Size = Vector3.new(8, 1, 8)
	lobby.Position = PlotLayout.boardPosition() * Vector3.new(1, 0, 1) + Vector3.new(0, 0.5, 6)
	lobby.Color = Color3.fromRGB(255, 120, 190)
	lobby.Parent = Workspace
end

function PlotService.init()
	buildGround()
	plotFolder = Instance.new("Folder")
	plotFolder.Name = "Plots"
	plotFolder.Parent = Workspace
	for slot = 1, PlotLayout.SLOT_COUNT do
		plotModels[slot] = buildPlot(slot)
	end
end

-- 모든 플롯 모델 (장식용, 슬롯 순서)
function PlotService.plots(): { Model }
	local list = {}
	for slot = 1, PlotLayout.SLOT_COUNT do
		table.insert(list, plotModels[slot])
	end
	return list
end

function PlotService.getPlot(player: Player): Model?
	local slot = PlotAllocator.slotOf(allocator, player.UserId)
	return if slot then plotModels[slot] else nil
end

-- 등록 시점에 이미 배정된 플롯에도 한 번 호출한다(서비스 시작 순서와 무관하게 동작).
function PlotService.onPlotClaimed(callback: (Player, Model) -> ())
	table.insert(claimedListeners, callback)
	for userId, slot in allocator.byUser do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			task.spawn(callback, player, plotModels[slot])
		end
	end
end

function PlotService.onPlotReleased(callback: (Player, Model) -> ())
	table.insert(releasedListeners, callback)
end

-- 캐릭터가 완전히 생성된 뒤(HumanoidRootPart 존재) 자기 플롯 스폰 패드 위로 옮긴다.
-- 리스폰·재접속 모두 이 경로를 탄다. 이미 패드 근처면 옮기지 않는다(불필요한 순간이동 방지).
local function teleportToPlot(player: Player, plot: Model)
	local character = player.Character
	local spawnPad = plot:FindFirstChild("Spawn") :: BasePart?
	if character == nil or spawnPad == nil then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 5)
	if root == nil or player.Character ~= character or plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	local target = spawnPad.CFrame + Vector3.new(0, 4, 0)
	if ((root :: BasePart).Position - target.Position).Magnitude > 8 then
		character:PivotTo(target)
	end
end

local function onPlayerAdded(player: Player)
	local slot = PlotAllocator.claim(allocator, player.UserId)
	if slot == nil then
		-- 서버 정원(Players.MaxPlayers)과 SLOT_COUNT 를 맞추므로 정상적으로는 발생하지 않는다.
		player:Kick("빈 무대가 없어요. 다른 서버로 다시 들어와 주세요.")
		return
	end
	local plot = plotModels[slot]
	plot:SetAttribute("OwnerUserId", player.UserId)
	local spawnPad = plot:FindFirstChild("Spawn")
	local sign = spawnPad and spawnPad:FindFirstChild("OwnerSign")
	if sign then
		(sign :: any).Label.Text = player.DisplayName
	end
	player:SetAttribute("PlotSlot", slot)

	-- 리스폰은 Roblox 기본 경로(RespawnLocation)로 자기 플롯에서 하고, 순간이동은 보정용으로 한 번 더 한다.
	if spawnPad and spawnPad:IsA("SpawnLocation") then
		player.RespawnLocation = spawnPad
	end
	player.CharacterAdded:Connect(function()
		task.defer(teleportToPlot, player, plot)
	end)
	if player.Character then
		task.spawn(teleportToPlot, player, plot)
	end
	for _, callback in claimedListeners do
		task.spawn(callback, player, plot)
	end
end

local function onPlayerRemoving(player: Player)
	local slot = PlotAllocator.release(allocator, player.UserId)
	if slot == nil then
		return
	end
	local plot = plotModels[slot]
	for _, callback in releasedListeners do
		callback(player, plot)
	end
	plot:SetAttribute("OwnerUserId", 0)
	-- 이전 주인의 버튼·수집기·라인업(주인 확인 클로저 포함)을 모두 지워 다음 주인이 새로 받게 한다.
	for _, child in plot:GetChildren() do
		if child.Name == "Buildings" then
			child:ClearAllChildren()
		elseif child.Name ~= "Base" and child.Name ~= "Spawn" and child.Name ~= "Decor" then
			child:Destroy()
		end
	end
	local spawnPad = plot:FindFirstChild("Spawn")
	local sign = spawnPad and spawnPad:FindFirstChild("OwnerSign")
	if sign then
		(sign :: any).Label.Text = ""
	end
end

function PlotService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return PlotService
