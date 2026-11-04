--[[
	별길 달리기 서버: 1구역(별밭) 맵 생성, 체크포인트 저장, 떨어지면 다시 시작, 플레이어끼리 안 부딪히기.
	저장(DataStore)은 3단계에서 붙인다. 지금은 서버에 들어와 있는 동안만 기억한다.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StageData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StageData"))

local FALL_DEPTH = 40 -- 현재 체크포인트보다 이만큼 아래로 떨어지면 다시 시작
local PLAYER_GROUP = "StarRunPlayers"

local STEP_COLORS = { Color3.fromRGB(176, 232, 196), Color3.fromRGB(150, 214, 230) }
local CHECKPOINT_COLOR = Color3.fromRGB(255, 214, 110)
local PLAZA_COLOR = Color3.fromRGB(205, 226, 255)

local data = StageData.build()

local world = Instance.new("Folder")
world.Name = "StarRunWorld"
world.Parent = workspace

local checkpointFolder = Instance.new("Folder")
checkpointFolder.Name = "Checkpoints"
checkpointFolder.Parent = workspace

local function styled(p: BasePart, color: Color3, material: Enum.Material?)
	p.Anchored = true
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
end

local function billboard(adornee: BasePart, text: string, height: number, width: number, textHeight: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width, textHeight)
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 250
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.2
	label.TextStrokeColor3 = Color3.fromRGB(60, 50, 110)
	label.Parent = gui
	gui.Parent = adornee
	return gui
end

local function sparkle(parent: BasePart, rate: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(1, 2)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new(0.35)
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 160))
	emitter.Parent = parent
end

-- 조명: 노을빛 하늘
local function setupLighting()
	Lighting.ClockTime = 17.2
	Lighting.Brightness = 2.2
	Lighting.Ambient = Color3.fromRGB(120, 110, 150)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 140, 180)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.28
	atmosphere.Haze = 1.2
	atmosphere.Color = Color3.fromRGB(255, 214, 230)
	atmosphere.Decay = Color3.fromRGB(150, 130, 200)
	atmosphere.Parent = Lighting
end

local checkpointParts: { [number]: BasePart } = {}

local function buildPlatform(info, order: number)
	local thickness = StageData.THICKNESS
	if info.kind == "plaza" then
		local plaza = Instance.new("Part")
		plaza.Name = "Plaza"
		plaza.Size = Vector3.new(info.size, thickness * 2, info.size)
		plaza.Position = Vector3.new(info.x, info.y - thickness, info.z)
		styled(plaza, PLAZA_COLOR)
		plaza.Parent = world

		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "CP_0"
		spawn.Size = Vector3.new(12, 0.4, 12)
		spawn.Position = Vector3.new(info.x, info.y + 0.2, info.z)
		spawn.Neutral = true
		spawn.Duration = 0
		styled(spawn, Color3.fromRGB(255, 236, 170), Enum.Material.Neon)
		spawn:SetAttribute("Index", 0)
		spawn.Parent = checkpointFolder
		checkpointParts[0] = spawn

		local sign = Instance.new("Part")
		sign.Name = "TitleSign"
		sign.Size = Vector3.new(1, 1, 1)
		sign.Transparency = 1
		sign.CanCollide = false
		sign.CanQuery = false
		sign.CanTouch = false
		sign.Position = Vector3.new(info.x, info.y, info.z)
		sign.Anchored = true
		sign.Parent = world
		billboard(sign, "별길 달리기", 16, 520, 110)
		billboard(sign, "1구역 별밭 ▶ 노란 발판을 따라가요", 9, 520, 50)
		return
	end

	if info.kind == "checkpoint" then
		local cp = Instance.new("SpawnLocation")
		cp.Name = "CP_" .. info.index
		cp.Size = Vector3.new(info.size, thickness, info.size)
		cp.Position = Vector3.new(info.x, info.y - thickness / 2, info.z)
		cp.Neutral = true
		cp.Duration = 0
		styled(cp, CHECKPOINT_COLOR, Enum.Material.Neon)
		cp:SetAttribute("Index", info.index)
		cp.Parent = checkpointFolder
		checkpointParts[info.index] = cp
		local title = if info.index == StageData.STAGE_COUNT
			then "★ 별밭 클리어! ★"
			else string.format("체크포인트 %d", info.index)
		billboard(cp, title, 6, 300, 60)
		sparkle(cp, 6)
		return
	end

	local step = Instance.new("Part")
	step.Name = string.format("Step_%d_%d", info.stage, order)
	step.Size = Vector3.new(info.size, thickness, info.size)
	step.Position = Vector3.new(info.x, info.y - thickness / 2, info.z)
	styled(step, STEP_COLORS[order % 2 + 1])
	step.Parent = world
end

-- 하늘에 떠 있는 장식용 별(부딪히지 않음)
local function buildStars()
	local rng = Random.new(7)
	for _ = 1, 60 do
		local star = Instance.new("Part")
		star.Name = "Star"
		star.Shape = Enum.PartType.Ball
		local size = rng:NextNumber(0.8, 2.2)
		star.Size = Vector3.new(size, size, size)
		star.Position = Vector3.new(rng:NextNumber(-60, 170), rng:NextNumber(15, 110), rng:NextNumber(-70, 140))
		star.CanCollide = false
		star.CanQuery = false
		star.CanTouch = false
		star.CastShadow = false
		styled(star, Color3.fromRGB(255, 244, 180), Enum.Material.Neon)
		star.Parent = world
	end
end

-- 광장 → 시작 위치로 돌아가는 발판(클리어 지점에 놓는다)
local function buildReturnPad()
	local finish = checkpointParts[StageData.STAGE_COUNT]
	local pad = Instance.new("Part")
	pad.Name = "ReturnPad"
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.4, 5, 5)
	pad.CFrame = CFrame.new(finish.Position + Vector3.new(0, StageData.THICKNESS / 2 + 0.2, 0) + Vector3.new(4, 0, 4))
		* CFrame.Angles(0, 0, math.rad(90))
	pad.CanCollide = false
	styled(pad, Color3.fromRGB(140, 200, 255), Enum.Material.Neon)
	pad.Parent = world
	billboard(pad, "광장으로 돌아가기", 4, 220, 40)
	return pad
end

local function playerFromHit(hit: BasePart): (Player?, Humanoid?)
	local character = hit:FindFirstAncestorOfClass("Model")
	if character == nil then
		return nil, nil
	end
	local player = Players:GetPlayerFromCharacter(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if player == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil, nil
	end
	return player, humanoid
end

local function setCheckpoint(player: Player, index: number)
	player.RespawnLocation = checkpointParts[index] :: SpawnLocation
	player:SetAttribute("CheckpointIndex", index)
	local stats = player:FindFirstChild("leaderstats")
	local stage = stats and stats:FindFirstChild("스테이지") :: IntValue?
	if stage and index > stage.Value then
		stage.Value = index
	end
end

local function hookCheckpoints()
	for index, part in checkpointParts do
		part.Touched:Connect(function(hit)
			local player = playerFromHit(hit)
			if player and player:GetAttribute("CheckpointIndex") ~= index then
				setCheckpoint(player, index)
			end
		end)
	end
end

local function hookReturnPad(pad: BasePart)
	local busy: { [Player]: boolean } = {}
	pad.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if player == nil or busy[player] then
			return
		end
		busy[player] = true
		setCheckpoint(player, 0)
		local character = player.Character
		if character then
			character:PivotTo(CFrame.new(checkpointParts[0].Position + Vector3.new(0, 4, 0)))
		end
		task.delay(2, function()
			busy[player] = nil
		end)
	end)
end

-- 플레이어끼리 부딪히지 않게
local function setupCollisionGroup()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
	end)
	PhysicsService:CollisionGroupSetCollidable(PLAYER_GROUP, PLAYER_GROUP, false)
end

local function onCharacter(character: Model)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = PLAYER_GROUP
		end
	end
	character.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			d.CollisionGroup = PLAYER_GROUP
		end
	end)
end

local function onPlayer(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local stage = Instance.new("IntValue")
	stage.Name = "스테이지"
	stage.Value = 0
	stage.Parent = stats
	stats.Parent = player
	setCheckpoint(player, 0)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

-- 떨어졌는지 주기적으로 확인 → 마지막 체크포인트에서 다시 시작
local function fallWatcher()
	while true do
		task.wait(0.25)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 then
				local index = player:GetAttribute("CheckpointIndex") or 0
				local base = data.checkpoints[index] or data.checkpoints[0]
				if root.Position.Y < base.y - FALL_DEPTH then
					humanoid.Health = 0
				end
			end
		end
	end
end

-- 시작
setupLighting()
setupCollisionGroup()
pcall(function()
	(Players :: any).RespawnTime = 1
end)
for order, info in data.platforms do
	buildPlatform(info, order)
end
buildStars()
hookCheckpoints()
hookReturnPad(buildReturnPad())

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
task.spawn(fallWatcher)
