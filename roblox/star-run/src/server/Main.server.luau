--[[
	별길 달리기 서버: 1구역(별밭) 맵 생성, 조명, 체크포인트 저장, 떨어지면 마지막 체크포인트로 되돌리기,
	플레이어끼리 안 부딪히기, 클리어 후 광장 귀환.
	저장(DataStore)은 아직 없다. 서버에 들어와 있는 동안만 기억한다.

	플레이어 속성(클라이언트 HUD 가 읽음)
	  CheckpointIndex : 지금 다시 시작할 체크포인트(앞으로만 늘어남, 광장 귀환 발판에서만 0 으로)
	  BestCheckpoint  : 이번 접속에서 가장 멀리 간 체크포인트(절대 줄지 않음)
	  RespawnCount    : 떨어져서 되돌아간 횟수(늘어날 때마다 HUD 가 짧게 알림)
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StageData = require(Shared:WaitForChild("StageData"))
local Decor = require(Shared:WaitForChild("Decor"))

local PLAYER_GROUP = "StarRunPlayers"
local FALL_BELOW = 15 -- 공중에서 체크포인트 윗면보다 이만큼 아래로 떨어지면 되돌림
local LANDED_BELOW = 4 -- 체크포인트보다 이만큼 낮은 곳(아래층 발판·광장)에 서 있으면 되돌림
local TOTAL = StageData.STAGE_COUNT

local data = StageData.build()
local decor = Decor.build(data)

local function rgb(c): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local world = workspace:FindFirstChild("StarRunWorld") or Instance.new("Folder")
world.Name = "StarRunWorld"
world:ClearAllChildren()
world.Parent = workspace

local checkpointFolder = workspace:FindFirstChild("Checkpoints") or Instance.new("Folder")
checkpointFolder.Name = "Checkpoints"
checkpointFolder:ClearAllChildren()
checkpointFolder.Parent = workspace

local decorFolder = Instance.new("Folder")
decorFolder.Name = "Decor"
decorFolder.Parent = world

local function styled(p: BasePart, color: Color3, material: Enum.Material?)
	p.Anchored = true
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
end

local function ghost(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
end

local function billboard(adornee: Instance, text: string, height: number, width: number, textHeight: number, color: Color3?)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width, textHeight)
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 220
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.1
	label.TextStrokeColor3 = Color3.fromRGB(60, 50, 110)
	label.Parent = gui
	gui.Parent = adornee
	return gui
end

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, sub: string?, color: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 250
	local main = Instance.new("TextLabel")
	main.BackgroundTransparency = 1
	main.Size = if sub then UDim2.fromScale(1, 0.62) else UDim2.fromScale(1, 1)
	main.Text = text
	main.TextScaled = true
	main.Font = Enum.Font.GothamBlack
	main.TextColor3 = color or Color3.fromRGB(255, 236, 150)
	main.TextStrokeTransparency = 0.3
	main.TextStrokeColor3 = Color3.fromRGB(40, 30, 80)
	main.Parent = gui
	if sub then
		local s = Instance.new("TextLabel")
		s.BackgroundTransparency = 1
		s.Position = UDim2.fromScale(0.05, 0.64)
		s.Size = UDim2.fromScale(0.9, 0.3)
		s.Text = sub
		s.TextScaled = true
		s.Font = Enum.Font.GothamBold
		s.TextColor3 = Color3.new(1, 1, 1)
		s.Parent = gui
	end
	gui.Parent = part
	return gui
end

local function sparkle(parent: BasePart, rate: number, color: Color3)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Sparkle"
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(1.2, 2.2)
	emitter.Speed = NumberRange.new(1, 2.5)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(color)
	emitter.Parent = parent
	return emitter
end

-- 조명: 해 질 녘 별밭(보랏빛 노을 + 은은한 빛 번짐)
local function ensure(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = Lighting
	return created
end

local function setupLighting()
	Lighting.ClockTime = 17.7
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(96, 86, 140)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 138, 190)
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.ExposureCompensation = 0.15
	Lighting.GlobalShadows = true

	local atmosphere = ensure("Atmosphere", "StarRunAtmosphere") :: Atmosphere
	atmosphere.Density = 0.24
	atmosphere.Offset = 0.15
	atmosphere.Haze = 1.1
	atmosphere.Glare = 0.35
	atmosphere.Color = Color3.fromRGB(255, 206, 226)
	atmosphere.Decay = Color3.fromRGB(122, 108, 196)

	local sky = ensure("Sky", "StarRunSky") :: Sky
	sky.StarCount = 3000
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 14
	sky.MoonAngularSize = 9

	local bloom = ensure("BloomEffect", "StarRunBloom") :: BloomEffect
	bloom.Intensity = 0.5
	bloom.Size = 22
	bloom.Threshold = 1.4

	local grade = ensure("ColorCorrectionEffect", "StarRunColor") :: ColorCorrectionEffect
	grade.Brightness = 0.02
	grade.Contrast = 0.08
	grade.Saturation = 0.12
	grade.TintColor = Color3.fromRGB(255, 246, 252)
end

-- 발판·체크포인트(밟는 것). 모두 Anchored, 두께 1(광장 2).
local checkpointParts: { [number]: BasePart } = {}

local function buildPlatform(info, order: number)
	local thickness = StageData.THICKNESS
	local topColor = rgb(Decor.topColor(info, order))
	if info.kind == "plaza" then
		local plaza = Instance.new("Part")
		plaza.Name = "Plaza"
		plaza.Size = Vector3.new(info.size, thickness * 2, info.size)
		plaza.Position = Vector3.new(info.x, info.y - thickness, info.z)
		styled(plaza, topColor)
		plaza.Parent = world

		-- 스폰: 동쪽(코스 방향)을 바라보게 돌려 둔다. 윗면이 0.4 높아 걸어서 그대로 넘어간다.
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "CP_0"
		spawn.Size = Vector3.new(12, 0.4, 12)
		spawn.CFrame = CFrame.lookAt(Vector3.new(info.x, info.y + 0.2, info.z), Vector3.new(info.x + 1, info.y + 0.2, info.z))
		spawn.Neutral = true
		spawn.Duration = 0
		styled(spawn, rgb(Decor.SPAWN_COLOR))
		spawn:SetAttribute("Index", 0)
		for _, child in spawn:GetChildren() do
			if child:IsA("Decal") then
				child:Destroy()
			end
		end
		surfaceText(spawn, Enum.NormalId.Top, "★", nil, Color3.fromRGB(255, 170, 60))
		spawn.Parent = checkpointFolder
		checkpointParts[0] = spawn
		return
	end

	if info.kind == "checkpoint" then
		-- 체크포인트는 일반 파트(SpawnLocation 이 여러 개면 처음 들어올 때 아무 곳에서나 태어날 수 있음).
		local cp = Instance.new("Part")
		cp.Name = "CP_" .. info.index
		cp.Size = Vector3.new(info.size, thickness, info.size)
		cp.Position = Vector3.new(info.x, info.y - thickness / 2, info.z)
		styled(cp, topColor)
		cp:SetAttribute("Index", info.index)
		cp.Parent = checkpointFolder
		checkpointParts[info.index] = cp
		local isFinish = info.index == TOTAL
		surfaceText(
			cp,
			Enum.NormalId.Top,
			if isFinish then "★ 도착! ★" else string.format("★ %d", info.index),
			nil,
			Color3.fromRGB(255, 252, 235)
		)
		sparkle(cp, if isFinish then 14 else 4, Color3.fromRGB(255, 236, 150))
		if isFinish then
			billboard(cp, "★ 별밭 정상 ★", 7, 320, 64, Color3.fromRGB(255, 232, 120))
		end
		return
	end

	local step = Instance.new("Part")
	step.Name = string.format("Step_%d_%d", info.stage, order)
	step.Size = Vector3.new(info.size, thickness, info.size)
	step.Position = Vector3.new(info.x, info.y - thickness / 2, info.z)
	styled(step, topColor)
	step.Parent = world
end

local MATERIALS = {
	SmoothPlastic = Enum.Material.SmoothPlastic,
	Neon = Enum.Material.Neon,
}

local function buildDecor()
	for _, d in decor.parts do
		local part = Instance.new("Part")
		part.Name = d.name
		if d.shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		end
		part.Size = Vector3.new(d.sx, d.sy, d.sz)
		part.Position = Vector3.new(d.cx, d.cy, d.cz)
		styled(part, rgb(d.color), MATERIALS[d.material])
		ghost(part)
		part.Transparency = d.transparency or 0
		if d.surfaceText then
			surfaceText(part, Enum.NormalId[d.surfaceFace or "Front"], d.surfaceText, d.surfaceSub)
			if d.surfaceFace == nil then
				surfaceText(part, Enum.NormalId.Back, d.surfaceText, d.surfaceSub)
			end
		end
		if d.billboard then
			billboard(part, d.billboard, 2.6, 90, 44, Color3.fromRGB(255, 236, 140))
		end
		part.Parent = decorFolder
	end
end

-- 정상 → 광장 귀환 발판(체크포인트 10 위, 도착 문 쪽). 밟아도 높이 변화 없음(충돌 끔).
local function buildReturnPad()
	local finish = checkpointParts[TOTAL]
	local fx, fz = Decor.heading(TOTAL)
	local pad = Instance.new("Part")
	pad.Name = "ReturnPad"
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.3, 5, 5)
	local top = finish.Position.Y + StageData.THICKNESS / 2
	pad.CFrame = CFrame.new(finish.Position.X + fx * 4, top + 0.15, finish.Position.Z + fz * 4)
		* CFrame.Angles(0, 0, math.rad(90))
	styled(pad, Color3.fromRGB(120, 200, 255), Enum.Material.Neon)
	pad.CanCollide = false
	pad.CanQuery = false
	pad.CastShadow = false
	pad.Parent = world
	billboard(pad, "광장으로 돌아가기 ▼", 3.5, 220, 40, Color3.fromRGB(190, 230, 255))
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

local function currentIndex(player: Player): number
	local index = player:GetAttribute("CheckpointIndex")
	return if typeof(index) == "number" then index else 0
end

-- 앞으로만 저장한다(뒤 체크포인트를 다시 밟아도 줄지 않음).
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
	local topY = info.y + (if index == 0 then 0.4 else 0) -- 광장 스폰 패드 두께
	local pos = Vector3.new(info.x, topY + math.max(rootHeight, 2) + 0.4, info.z)
	local fx, fz
	if index >= TOTAL then
		fx, fz = Decor.heading(TOTAL)
	else
		fx, fz = Decor.heading(index + 1)
	end
	return CFrame.lookAt(pos, pos + Vector3.new(fx, 0, fz))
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
	player:SetAttribute("CheckpointIndex", 0) -- 다시 도전용. BestCheckpoint·리더보드는 그대로.
	local character = player.Character
	if character then
		placeAtCheckpoint(player, character)
	end
	task.delay(2, function()
		returnBusy[player] = nil
	end)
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

-- 플레이어끼리 부딪히지 않게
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
	-- 캐릭터가 workspace 에 들어오고 몸이 준비된 뒤 마지막 체크포인트 위에 세운다.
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
		task.wait() -- 기본 스폰 위치 계산이 끝난 다음 프레임에 옮긴다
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

-- 0.2초마다: (1) 떨어졌으면 마지막 체크포인트로 되돌림 (2) Touched 를 놓쳐도 체크포인트 위에 있으면 저장
local function insideCheckpoint(info, pos: Vector3): boolean
	local half = info.size / 2 + 0.5
	return math.abs(pos.X - info.x) <= half
		and math.abs(pos.Z - info.z) <= half
		and pos.Y >= info.y
		and pos.Y <= info.y + 7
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
				local index = currentIndex(player)
				local base = data.checkpoints[index] or data.checkpoints[0]
				local feetY = pos.Y - 3
				local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
				if pos.Y < base.y - FALL_BELOW or (grounded and feetY < base.y - LANDED_BELOW) then
					placeAtCheckpoint(player, character)
					player:SetAttribute("RespawnCount", (player:GetAttribute("RespawnCount") or 0) + 1)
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
buildDecor()
hookCheckpoints()
hookReturnPad(buildReturnPad())

Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(player)
	returnBusy[player] = nil
end)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
task.spawn(watchPlayers)
