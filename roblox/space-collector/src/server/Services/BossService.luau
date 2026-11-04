--!strict
--[[
	보스급 대형 잔해 이벤트 "떠돌이 거대 잔해".
	  - FIRST_DELAY 후, 그 뒤 INTERVAL 마다 플레이어가 있는 행성 중 하나에 나타난다.
	  - 근처(흡입 반경 × REACH_MULTIPLIER)에서 흡입 중이면 흡입 힘 × 시간만큼 깎인다(CollectService 훅).
	  - 다 깎으면 조각(giant_fragment)이 쏟아지고 기여 비율로 크레딧 보상, 실패해도 참가 보상.
	상태 계산은 Engine/Events/GroupTarget(순수 모듈, 테스트됨)이 한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local CollectService = require(script.Parent.CollectService)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)
local PlayerContext = require(script.Parent.PlayerContext)
local WorldService = require(script.Parent.WorldService)

local Engine = ReplicatedStorage.Shared.Engine
local GroupTarget = require(Engine.Events.GroupTarget)
local Types = require(Engine.Types)
local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Boss = require(Game.Config.Boss)
local Items = require(Game.Config.Items)

local BossService = {}

local state = GroupTarget.newState()
local zoneId: string? = nil
local model: Model? = nil
local core: BasePart? = nil
local rng = Random.new()
local pendingHits: { [Player]: number } = {}

local function broadcast()
	NetService.fireAll("BossState", {
		phase = state.phase,
		zoneId = zoneId,
		hp = state.hp,
		maxHp = state.maxHp,
		endsAt = state.endsAt,
		position = if core then core.Position else nil,
	})
end

local function buildModel(origin: Vector3): (Model, BasePart)
	local m = Instance.new("Model")
	m.Name = "GiantDebris"
	local center = Instance.new("Part")
	center.Name = "Core"
	center.Shape = Enum.PartType.Ball
	center.Size = Vector3.one * Boss.SIZE
	center.Color = Color3.fromRGB(Boss.COLOR[1], Boss.COLOR[2], Boss.COLOR[3])
	center.Material = Enum.Material.SmoothPlastic
	center.TopSurface = Enum.SurfaceType.Smooth
	center.BottomSurface = Enum.SurfaceType.Smooth
	center.Anchored = true
	center.CanCollide = false
	center.Position = origin
	center.Parent = m
	-- 붙어 있는 잔해 덩어리(정육면체·원기둥)
	for i = 1, 10 do
		local chunk = Instance.new("Part")
		chunk.Name = "Chunk"
		chunk.Shape = if i % 2 == 0 then Enum.PartType.Block else Enum.PartType.Cylinder
		local size = rng:NextNumber(4, 8)
		chunk.Size = Vector3.new(size, size * 0.7, size)
		chunk.Color = center.Color:Lerp(Color3.new(0.6, 0.6, 0.7), 0.4)
		chunk.Material = if i % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		chunk.TopSurface = Enum.SurfaceType.Smooth
		chunk.BottomSurface = Enum.SurfaceType.Smooth
		chunk.Anchored = true
		chunk.CanCollide = false
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.5, 1), rng:NextNumber(-1, 1)).Unit
		chunk.CFrame = CFrame.new(origin + dir * Boss.SIZE * 0.45)
			* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		chunk.Parent = m
	end
	local glow = Instance.new("PointLight")
	glow.Color = center.Color
	glow.Range = 40
	glow.Brightness = 2
	glow.Parent = center
	m.PrimaryPart = center
	return m, center
end

local function playersInZone(id: string): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		local profile = DataService.get(player)
		if profile and profile.zones.current == id then
			table.insert(list, player)
		end
	end
	return list
end

function BossService.spawn(targetZone: string?): boolean
	if state.phase == "active" then
		return false
	end
	local candidates = {}
	if targetZone then
		table.insert(candidates, targetZone)
	else
		local seen = {}
		for _, player in Players:GetPlayers() do
			local profile = DataService.get(player)
			if profile and not seen[profile.zones.current] then
				seen[profile.zones.current] = true
				table.insert(candidates, profile.zones.current)
			end
		end
	end
	if #candidates == 0 then
		return false
	end
	local chosen = candidates[rng:NextInteger(1, #candidates)]
	local spot = WorldService.randomGroundPoint(chosen, rng) + Vector3.new(0, Boss.SIZE * 0.6, 0)
	local m, c = buildModel(spot)
	m.Parent = workspace
	model, core, zoneId = m, c, chosen
	local count = #playersInZone(chosen)
	GroupTarget.start(
		state,
		Boss.BASE_HP + Boss.HP_PER_PLAYER * math.max(1, count),
		os.time(),
		Boss.DURATION_SECONDS
	)
	for _, player in Players:GetPlayers() do
		NetService.notify(player, "msg.boss_appear", { zoneId = chosen })
		NetService.effect(player, "boss_appear", spot, { zoneId = chosen })
	end
	broadcast()
	return true
end

local function finish()
	local defeated = state.phase == "defeated"
	local payouts = GroupTarget.payouts(state, Boss.REWARD_POOL, Boss.PARTICIPATION_REWARD)
	for _, payout in payouts do
		local player = Players:GetPlayerByUserId(payout.userId)
		local profile = player and DataService.get(player)
		if player and profile then
			local credits = Actions.grantBossReward(profile, payout.credits, defeated)
			NetService.notify(player, if defeated then "msg.boss_defeated" else "msg.boss_expired")
			NetService.notify(player, "msg.boss_reward", { credits = credits })
			Bus.dirty:fire(player)
		end
	end
	local at = if core then core.Position else nil
	if defeated and zoneId and at then
		for _ = 1, Boss.FRAGMENT_COUNT do
			local offset = Vector3.new(rng:NextNumber(-25, 25), 0, rng:NextNumber(-25, 25))
			local ground = WorldService.origin(zoneId :: string)
			CollectService.spawnItem(
				zoneId :: string,
				Items.byId[Items.BOSS_FRAGMENT],
				Vector3.new(at.X + offset.X, ground.Y, at.Z + offset.Z)
			)
		end
		NetService.fireAll("Effect", "boss_break", at, {})
	end
	if model then
		model:Destroy()
	end
	model, core, zoneId = nil, nil, nil
	GroupTarget.reset(state)
	table.clear(pendingHits)
	broadcast()
end

-- CollectService 가 흡입 중인 플레이어마다 부른다.
local function onSuction(player: Player, position: Vector3, stats: Types.ShipStats, dt: number)
	if state.phase ~= "active" or core == nil or zoneId == nil then
		return
	end
	local profile = DataService.get(player)
	if profile == nil or profile.zones.current ~= zoneId then
		return
	end
	local reach = stats.radius * Boss.REACH_MULTIPLIER + Boss.SIZE * 0.5
	if ((core :: BasePart).Position - position).Magnitude > reach then
		return
	end
	local amount = stats.power * Boss.DAMAGE_PER_SECOND_PER_POWER * math.clamp(dt, 0, 1)
	local dealt = GroupTarget.hit(state, player.UserId, amount, os.time())
	if dealt > 0 then
		-- 의뢰 진행은 정수 단위로 모아서 기록
		local acc = (pendingHits[player] or 0) + dealt
		local whole = math.floor(acc)
		pendingHits[player] = acc - whole
		if whole > 0 then
			Actions.recordBossHit(profile, whole, PlayerContext.build(player))
		end
	end
end

-- 헤드리스 스모크 테스트용(tests/smoke.luau)
BossService._buildModel = buildModel

function BossService.start()
	CollectService.setBossHook(onSuction)
	task.spawn(function()
		local nextSpawn = os.clock() + Boss.FIRST_DELAY_SECONDS
		local lastBroadcast = 0
		while true do
			task.wait(0.5)
			local now = os.clock()
			if state.phase == "idle" and now >= nextSpawn then
				if BossService.spawn(nil) then
					nextSpawn = now + Boss.INTERVAL_SECONDS
				else
					nextSpawn = now + 30
				end
			elseif state.phase == "active" then
				GroupTarget.update(state, os.time())
				if core then
					core.CFrame = core.CFrame * CFrame.Angles(0, 0.02, 0.01)
				end
				if now - lastBroadcast >= 0.5 then
					lastBroadcast = now
					broadcast()
				end
			end
			if state.phase == "defeated" or state.phase == "expired" then
				finish()
			end
		end
	end)
	Players.PlayerAdded:Connect(function()
		task.delay(3, broadcast)
	end)
	Players.PlayerRemoving:Connect(function(player)
		pendingHits[player] = nil
	end)
end

-- 테스트·운영용(Studio 명령줄): require(game.ServerScriptService.Server.Services.BossService).spawn("meadow")
return BossService
