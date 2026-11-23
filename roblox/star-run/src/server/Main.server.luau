--[[
	별길 달리기 서버: 맵(구워 둔 맵이 없을 때만 만들기), 조명, 움직이는 장애물(Mechanics), 체크포인트,
	떨어지면/용암에 닿으면 페이드 후 되돌리기, 기록(타이머), 저장(SaveStore), 플레이어끼리 안 부딪히기, 광장 귀환.

	플레이어 속성(클라이언트 HUD 가 읽음)
	  CheckpointIndex : 지금 다시 시작할 체크포인트(앞으로만 늘어남, 광장 귀환·다시 하기에서만 0 으로)
	  BestCheckpoint  : 가장 멀리 간 체크포인트(절대 줄지 않음, 저장됨)
	  RespawnCount    : 떨어져서 되돌아간 횟수(이번 접속)
	  RunStart·RunEnd·RunValid·ZoneStart·ZoneValid·RunFalls·Zone1~3Time : 이번 달리기 기록
	  BestTime·BestZone1~3·Clears·SoundOn : 저장되는 최고 기록·설정
	  LastTime·LastFalls·LastValid·LastNewBest·ResultSeq : 완주 결과 화면
]]

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local WorldBuilder = require(Shared:WaitForChild("WorldBuilder"))
local Body = require(Shared:WaitForChild("Body"))
local Records = require(Shared:WaitForChild("Records"))
local Mechanics = require(script.Parent:WaitForChild("Mechanics"))
local SaveStore = require(script.Parent:WaitForChild("SaveStore"))

local PLAYER_GROUP = "StarRunPlayers"
local FADE_SECONDS = 0.3 -- 화면이 어두워지는 시간(클라이언트와 같음)
local TOTAL = Course.STAGE_COUNT

-- 서버 ↔ 클라이언트 신호
local remotes = ReplicatedStorage:FindFirstChild("StarRunRemotes") or Instance.new("Folder")
remotes.Name = "StarRunRemotes"
local function remote(name: string): RemoteEvent
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r :: RemoteEvent
end
local fadeRemote = remote("Fade") -- 서버→클라: ("out", 이유) 어둡게, ("in") 밝게
local restartRemote = remote("Restart") -- 클라→서버: 결과 화면 "다시 하기"
local settingsRemote = remote("Settings") -- 클라→서버: ("soundOn", true|false)
remotes.Parent = ReplicatedStorage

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

--[[
	달리기 기록(타이머). 플레이어 속성으로 내보낸다(클라이언트 HUD 가 읽음).
	  RunStart(서버 시각, 0 = 아직 안 달림), RunEnd(완주 시각, 0 = 달리는 중), RunValid(처음부터 달림),
	  ZoneStart, ZoneValid, RunFalls, Zone1Time~Zone3Time(이번 기록), BestTime, BestZone1~3,
	  LastTime·LastFalls·LastValid·LastNewBest·ResultSeq(완주 결과 화면용)
]]
local runs: { [Player]: any } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function publishRun(player: Player)
	local run = runs[player]
	player:SetAttribute("RunStart", if run then run.start else 0)
	player:SetAttribute("RunEnd", if run and run.finished then run.start + run.total else 0)
	player:SetAttribute("RunValid", run ~= nil and run.valid)
	player:SetAttribute("ZoneStart", if run then run.zoneStart else 0)
	player:SetAttribute("ZoneValid", run ~= nil and run.zoneValid)
	player:SetAttribute("RunFalls", if run then run.falls else 0)
	for z = 1, Records.ZONES do
		player:SetAttribute("Zone" .. z .. "Time", if run and run.zoneTimes[z] then run.zoneTimes[z] else 0)
	end
end

local function startRun(player: Player, fromIndex: number)
	runs[player] = Records.newRun(now(), fromIndex)
	publishRun(player)
end

local function clearRun(player: Player)
	runs[player] = nil
	publishRun(player)
end

-- 저장할 것이 바뀌었음(자동 저장이 챙긴다)
local dirty: { [Player]: boolean } = {}
local function onRecord(player: Player)
	dirty[player] = true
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

	local run = runs[player]
	if run == nil then
		return
	end
	local event = Records.reach(run, index, now())
	if event.zoneDone then
		local key = "BestZone" .. event.zoneDone
		if Records.better(event.zoneTime, player:GetAttribute(key)) then
			player:SetAttribute(key, event.zoneTime)
		end
	end
	if event.finished then
		local newBest = run.valid and Records.better(event.total, player:GetAttribute("BestTime"))
		if newBest then
			player:SetAttribute("BestTime", event.total)
		end
		player:SetAttribute("Clears", (player:GetAttribute("Clears") or 0) + 1)
		player:SetAttribute("LastTime", event.total)
		player:SetAttribute("LastFalls", run.falls)
		player:SetAttribute("LastValid", run.valid)
		player:SetAttribute("LastNewBest", newBest)
		player:SetAttribute("ResultSeq", (player:GetAttribute("ResultSeq") or 0) + 1)
	end
	publishRun(player)
	onRecord(player)
end

-- 체크포인트 윗면 위, 다음 길 쪽을 바라보는 자리
local function standCFrame(index: number, character: Model): CFrame?
	local info = data.checkpoints[index] or data.checkpoints[0]
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid == nil or root == nil then
		return nil
	end
	local rootHeight = Body.fromHumanoid(humanoid, root)
	local topY = info.top + (if index == 0 then 0.4 else 0)
	local pos = Vector3.new(info.x, topY + rootHeight + 0.4, info.z)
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

-- 되돌리기: 0.3초 어둡게 → 체크포인트로 옮김 → 밝게. 떨어짐·용암 모두 같은 흐름.
local respawnBusy: { [Player]: boolean } = {}
local function respawn(player: Player, reason: string?)
	local character = player.Character
	if character == nil or respawnBusy[player] then
		return
	end
	respawnBusy[player] = true
	fadeRemote:FireClient(player, "out", reason or "fall")
	task.wait(FADE_SECONDS)
	if player.Parent ~= nil and player.Character == character then
		placeAtCheckpoint(player, character)
		player:SetAttribute("RespawnCount", (player:GetAttribute("RespawnCount") or 0) + 1)
		local run = runs[player]
		if run and not run.finished then
			run.falls += 1
			player:SetAttribute("RunFalls", run.falls)
		end
	end
	fadeRemote:FireClient(player, "in")
	task.wait(FADE_SECONDS)
	respawnBusy[player] = nil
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
local function returnToPlaza(player: Player, force: boolean?)
	if returnBusy[player] or (currentIndex(player) < TOTAL and not force) then
		return
	end
	returnBusy[player] = true
	player:SetAttribute("CheckpointIndex", 0) -- 다시 도전용. BestCheckpoint·최고 기록은 그대로.
	clearRun(player) -- 광장을 나서면 타이머가 다시 시작
	local character = player.Character
	if character then
		placeAtCheckpoint(player, character)
	end
	task.delay(2, function()
		returnBusy[player] = nil
	end)
end

-- 결과 화면 "다시 하기"(완주한 뒤에만, 중간에 눌러도 진행이 사라지지 않게)·소리 설정
local function hookRemotes()
	restartRemote.OnServerEvent:Connect(function(player)
		local run = runs[player]
		if currentIndex(player) >= TOTAL or (run and run.finished) then
			returnToPlaza(player, true)
		end
	end)
	settingsRemote.OnServerEvent:Connect(function(player, key, value)
		if key == "soundOn" and type(value) == "boolean" then
			player:SetAttribute("SoundOn", value)
		end
	end)
end

local function buildReturnPad(): BasePart
	return world:WaitForChild("ReturnPad") :: BasePart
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

-- ===== 저장(DataStore) =====
local AUTOSAVE_SECONDS = 60
local store = nil
local loaded: { [Player]: { ok: boolean } } = {}

local function snapshot(player: Player)
	local zoneBest = {}
	for z = 1, Records.ZONES do
		zoneBest[z] = player:GetAttribute("BestZone" .. z) or 0
	end
	local index = currentIndex(player)
	return {
		checkpoint = if index >= TOTAL then 0 else index, -- 다 깼으면 다음에는 광장에서
		best = player:GetAttribute("BestCheckpoint") or 0,
		bestTime = player:GetAttribute("BestTime") or 0,
		zoneBest = zoneBest,
		soundOn = player:GetAttribute("SoundOn") ~= false,
		clears = player:GetAttribute("Clears") or 0,
	}
end

local function savePlayer(player: Player)
	local state = loaded[player]
	if store == nil or state == nil then
		return -- 아직 불러오는 중이면 저장하지 않는다(빈 값으로 덮지 않게)
	end
	dirty[player] = nil
	store:save(player.UserId, snapshot(player), not state.ok)
end

local function loadPlayer(player: Player)
	if store == nil then
		loaded[player] = { ok = false }
		return
	end
	local saved, ok = store:load(player.UserId)
	if player.Parent == nil then
		return
	end
	loaded[player] = { ok = ok }
	-- 불러오는 동안 이미 더 간 것은 지키고, 저장된 것을 더한다
	local index = currentIndex(player)
	if index == 0 and saved.checkpoint > 0 and runs[player] == nil then
		player:SetAttribute("CheckpointIndex", saved.checkpoint)
		local character = player.Character
		if character and character:IsDescendantOf(workspace) then
			placeAtCheckpoint(player, character)
		end
	end
	local best = math.max(saved.best, player:GetAttribute("BestCheckpoint") or 0)
	player:SetAttribute("BestCheckpoint", best)
	local stats = player:FindFirstChild("leaderstats")
	local stage = stats and stats:FindFirstChild("스테이지") :: IntValue?
	if stage then
		stage.Value = math.max(stage.Value, best)
	end
	if Records.better(saved.bestTime, player:GetAttribute("BestTime")) then
		player:SetAttribute("BestTime", saved.bestTime)
	end
	for z = 1, Records.ZONES do
		if Records.better(saved.zoneBest[z], player:GetAttribute("BestZone" .. z)) then
			player:SetAttribute("BestZone" .. z, saved.zoneBest[z])
		end
	end
	player:SetAttribute("SoundOn", saved.soundOn)
	player:SetAttribute("Clears", math.max(saved.clears, player:GetAttribute("Clears") or 0))
end

local function startSaving()
	local ok, service = pcall(function()
		return game:GetService("DataStoreService")
	end)
	store = SaveStore.new({
		service = if ok then service else nil,
		wait = task.wait,
		log = warn,
	})
	-- 일정 간격 자동 저장(바뀐 사람만)
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for _, player in Players:GetPlayers() do
				if dirty[player] then
					task.spawn(savePlayer, player)
				end
			end
		end
	end)
	-- 서버가 닫힐 때: 모두 저장(최대 20초 기다림)
	game:BindToClose(function()
		local pending = 0
		for _, player in Players:GetPlayers() do
			pending += 1
			task.spawn(function()
				savePlayer(player)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < 20 do
			task.wait(0.2)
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
		player:SetAttribute("BestTime", 0)
		player:SetAttribute("SoundOn", true)
		player:SetAttribute("ResultSeq", 0)
		for z = 1, Records.ZONES do
			player:SetAttribute("BestZone" .. z, 0)
		end
		publishRun(player)
	end
	player.RespawnLocation = checkpointParts[0] :: SpawnLocation
	task.spawn(loadPlayer, player)
	player:GetAttributeChangedSignal("CheckpointIndex"):Connect(function()
		dirty[player] = true
	end)
	player:GetAttributeChangedSignal("SoundOn"):Connect(function()
		dirty[player] = true
	end)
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

-- 체크포인트마다 떨어짐 기준 높이(구역 안에서 뒤로 걷기는 허용)
local floors = {}
for index = 0, TOTAL do
	floors[index] = Course.fallFloor(data, index)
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
				if runs[player] == nil then
					local plaza = data.checkpoints[0]
					local index = currentIndex(player)
					local outside = math.abs(pos.X - plaza.x) > plaza.len / 2 or math.abs(pos.Z - plaza.z) > plaza.wid / 2
					if index > 0 or outside then
						startRun(player, index) -- 광장을 나서는 순간(이어 하기면 바로) 타이머 시작
					end
				end
				if currentIndex(player) >= TOTAL and onReturnPad(pos) then
					returnToPlaza(player)
				end
				local feetY = pos.Y - Body.fromHumanoid(humanoid, root)
				local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
				if Course.shouldRespawn(floors[currentIndex(player)], feetY, grounded) then
					task.spawn(respawn, player, "fall")
				end
			end
		end
	end
end

local function startMechanics()
	Mechanics.start(data, byId, function(player)
		task.spawn(respawn, player, "lava")
	end)
end

-- 시작
builder.applyLighting(game:GetService("Lighting"), 1)
setupCollisionGroup()
pcall(function()
	(Players :: any).RespawnTime = 1
end)
startSaving()
hookCheckpoints()
hookRemotes()
hookReturnPad(buildReturnPad())
startMechanics()

Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(player)
	savePlayer(player) -- 나갈 때 저장(실패해도 넘어감)
	loaded[player] = nil
	dirty[player] = nil
	returnBusy[player] = nil
	respawnBusy[player] = nil
	runs[player] = nil
end)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
task.spawn(watchPlayers)
