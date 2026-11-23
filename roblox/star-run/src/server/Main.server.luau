--[[
	별길 달리기 서버: 맵(없으면 만들기), 조명, 움직이는 장애물, 체크포인트 저장, 떨어지면/용암에 닿으면 되돌리기,
	플레이어끼리 안 부딪히기, 클리어 후 광장 귀환.

	플레이어 속성(클라이언트 HUD 가 읽음)
	  CheckpointIndex : 지금 다시 시작할 체크포인트(앞으로만 늘어남, 광장 귀환에서만 0 으로)
	  BestCheckpoint  : 가장 멀리 간 체크포인트(절대 줄지 않음)
	  RespawnCount    : 떨어져서 되돌아간 횟수
]]

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local WorldBuilder = require(Shared:WaitForChild("WorldBuilder"))
local Mechanics = require(script.Parent:WaitForChild("Mechanics"))

local PLAYER_GROUP = "StarRunPlayers"
local FALL_BELOW = 15
local LANDED_BELOW = 4
local TOTAL = Course.STAGE_COUNT

local data = Course.build()
local builder = WorldBuilder.new()

-- 맵: 구워 둔 맵(rbxl 안)이 지금 코스와 같으면 그대로 쓰고, 없거나 다르면 새로 만든다.
local world = workspace:FindFirstChild(WorldBuilder.WORLD_NAME)
local byId
if world and world:GetAttribute("Fingerprint") == Course.fingerprint(data) then
	byId = WorldBuilder.index(world)
else
	world, byId = builder.build(workspace, data)
end
local checkpointFolder = world:WaitForChild("Checkpoints")
local checkpointParts: { [number]: BasePart } = {}
for _, part in checkpointFolder:GetChildren() do
	local index = part:GetAttribute("Index")
	if typeof(index) == "number" then
		checkpointParts[index] = part
	end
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

local function currentIndex(player: Player): number
	local index = player:GetAttribute("CheckpointIndex")
	return if typeof(index) == "number" then index else 0
end

local function reachCheckpoint(player: Player, index: number)
	if index <= currentIndex(player) then
		return
	end
	player:SetAttribute("CheckpointIndex", index)
	local best = player:GetAttribute("BestCheckpoint")
	if typeof(best) ~= "number" or index > best then
		player:SetAttribute("BestCheckpoint", index)
	end
	local stats = player:FindFirstChild("leaderstats")
	local stage = stats and stats:FindFirstChild("스테이지") :: IntValue?
	if stage and index > stage.Value then
		stage.Value = index
	end
end

-- 체크포인트 윗면 위, 다음 길 쪽을 바라보는 자리
local function standCFrame(index: number, character: Model): CFrame?
	local info = data.checkpoints[index] or data.checkpoints[0]
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid == nil or root == nil then
		return nil
	end
	local rootHeight = if humanoid.RigType == Enum.HumanoidRigType.R15
		then humanoid.HipHeight + root.Size.Y / 2
		else 3
	local topY = info.top + (if index == 0 then 0.4 else 0)
	local pos = Vector3.new(info.x, topY + math.max(rootHeight, 2) + 0.4, info.z)
	local nextStage = data.stages[math.min(index + 1, TOTAL)]
	local heading = nextStage.heading
	return CFrame.lookAt(pos, pos + Vector3.new(math.cos(heading), 0, math.sin(heading)))
end

local function placeAtCheckpoint(player: Player, character: Model)
	local cf = standCFrame(currentIndex(player), character)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if cf == nil or root == nil then
		return
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(cf)
end

local function respawn(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	placeAtCheckpoint(player, character)
	player:SetAttribute("RespawnCount", (player:GetAttribute("RespawnCount") or 0) + 1)
end

local function hookCheckpoints()
	for index, part in checkpointParts do
		if index > 0 then
			part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				if player then
					reachCheckpoint(player, index)
				end
			end)
		end
	end
end

local returnBusy: { [Player]: boolean } = {}
local function returnToPlaza(player: Player)
	if returnBusy[player] or currentIndex(player) < TOTAL then
		return
	end
	returnBusy[player] = true
	player:SetAttribute("CheckpointIndex", 0)
	local character = player.Character
	if character then
		placeAtCheckpoint(player, character)
	end
	task.delay(2, function()
		returnBusy[player] = nil
	end)
end

-- 도착 지점 → 광장 귀환 발판(밟아도 높이 변화 없음)
local function buildReturnPad(): BasePart
	local finish = data.checkpoints[TOTAL]
	local heading = data.stages[TOTAL].heading
	local pad = world:FindFirstChild("ReturnPad") :: BasePart?
	if pad == nil then
		local p = Instance.new("Part")
		p.Name = "ReturnPad"
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(0.3, 5, 5)
		p.CFrame = CFrame.new(finish.x + math.cos(heading) * 5, finish.top + 0.15, finish.z + math.sin(heading) * 5)
			* CFrame.Angles(0, 0, math.rad(90))
		p.Anchored = true
		p.Color = Color3.fromRGB(120, 200, 255)
		p.Material = Enum.Material.Neon
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		builder.billboard(p, "광장으로 돌아가기 ▼", 3.5, 220, 40, { 190, 230, 255 })
		p.Parent = world
		pad = p
	end
	return pad :: BasePart
end

local returnPadPart: BasePart? = nil
local function hookReturnPad(pad: BasePart)
	returnPadPart = pad
	pad.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if player then
			returnToPlaza(player)
		end
	end)
end

local function onReturnPad(pos: Vector3): boolean
	local pad = returnPadPart
	if pad == nil then
		return false
	end
	local flat = Vector3.new(pos.X - pad.Position.X, 0, pos.Z - pad.Position.Z)
	return flat.Magnitude <= 2.6 and pos.Y >= pad.Position.Y and pos.Y <= pad.Position.Y + 6
end

local function setupCollisionGroup()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
	end)
	PhysicsService:CollisionGroupSetCollidable(PLAYER_GROUP, PLAYER_GROUP, false)
end

local function onCharacter(player: Player, character: Model)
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
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if root == nil or humanoid == nil then
			return
		end
		while character.Parent ~= nil and not character:IsDescendantOf(workspace) do
			character.AncestryChanged:Wait()
		end
		if player.Character ~= character then
			return
		end
		task.wait()
		if player.Character == character and character:IsDescendantOf(workspace) then
			placeAtCheckpoint(player, character)
		end
	end)
end

local function onPlayer(player: Player)
	if player:FindFirstChild("leaderstats") == nil then
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local stage = Instance.new("IntValue")
		stage.Name = "스테이지"
		stage.Value = 0
		stage.Parent = stats
		stats.Parent = player
	end
	if player:GetAttribute("CheckpointIndex") == nil then
		player:SetAttribute("CheckpointIndex", 0)
		player:SetAttribute("BestCheckpoint", 0)
		player:SetAttribute("RespawnCount", 0)
	end
	player.RespawnLocation = checkpointParts[0] :: SpawnLocation
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

local function insideCheckpoint(info, pos: Vector3): boolean
	local dx, dz = pos.X - info.x, pos.Z - info.z
	return math.sqrt(dx * dx + dz * dz) <= info.len / 2 + 0.5 and pos.Y >= info.top and pos.Y <= info.top + 7
end

local function watchPlayers()
	while true do
		task.wait(0.2)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if character and root and humanoid and humanoid.Health > 0 and character:IsDescendantOf(workspace) then
				local pos = root.Position
				for index = currentIndex(player) + 1, TOTAL do
					if insideCheckpoint(data.checkpoints[index], pos) then
						reachCheckpoint(player, index)
						break
					end
				end
				if currentIndex(player) >= TOTAL and onReturnPad(pos) then
					returnToPlaza(player)
				end
				local base = data.checkpoints[currentIndex(player)] or data.checkpoints[0]
				local feetY = pos.Y - 3
				local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
				if pos.Y < base.top - FALL_BELOW or (grounded and feetY < base.top - LANDED_BELOW) then
					respawn(player)
				end
			end
		end
	end
end

local function startMechanics()
	Mechanics.start(data, byId, respawn)
end

-- 시작
builder.applyLighting(game:GetService("Lighting"), 1)
setupCollisionGroup()
pcall(function()
	(Players :: any).RespawnTime = 1
end)
hookCheckpoints()
hookReturnPad(buildReturnPad())
startMechanics()

Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(player)
	returnBusy[player] = nil
end)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
task.spawn(watchPlayers)
