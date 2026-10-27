--!strict
--[[
	NPC 해적 습격 이벤트 "꼬리별 해적 드론" (PvE). 규칙은 Game/RaidRules 와 Config/Raid.
	  - FIRST_DELAY 뒤, 그다음 INTERVAL 마다 노랑 성계 중 플레이어가 가장 많은 곳에 드론이 나타난다.
	    (초록 성계는 항상 안전. 노랑 성계에 아무도 없으면 이번 차례는 건너뜀)
	  - 드론은 그 성계의 채굴 장소 하나를 맴돈다. 플레이어는 채굴 레이저를 드론에 대고 있으면
	    방해 전파를 깎는다(MiningService 레이저 → setPirateHooks.damage).
	  - 전체 체력은 엔진 GroupTarget(여럿이 함께 깎는 목표)로 관리하고 기여 비율로 보상한다.
	  - 끝나면 MarketService 에 결과를 알려 그 정거장 시세를 잠시 올리거나 내린다.
	  - 약탈: 드론 가까이 있으면 광석을 조금 "슬쩍"한다(Actions.plunderOne / RaidRules 상한).
	    신규 유저 보호·안전 구역(정거장 근처·초록 성계·워프 중)이면 가져가지 않는다. 막아 내면 모두 돌려준다.
	  - 보상: 기여가 MIN_CONTRIBUTION 이상인 사람만, 하루 REWARDS_PER_DAY 번까지(RaidRules.payouts, Actions.grantRaidReward).
	  - 판정 위치는 ShipService.trustedPosition(순간이동 위치 무시). 기여·약탈 장부는 UserId 로 기록해
	    재접속해도 보상·되찾기를 잃지 않는다.
	드론은 폭발하지 않고 멀리 도망간다(연출 수위 최소~약함).
	Studio 테스트: require(game.ServerScriptService.Server.Services.RaidService).spawnNow("sunset")
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MarketService = require(script.Parent.MarketService)
local MetricsService = require(script.Parent.MetricsService)
local MiningService = require(script.Parent.MiningService)
local NetService = require(script.Parent.NetService)
local PlayerContext = require(script.Parent.PlayerContext)
local WorldService = require(script.Parent.WorldService)

local Engine = ReplicatedStorage.Shared.Engine
local GroupTarget = require(Engine.Events.GroupTarget)
local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Raid = require(Game.Config.Raid)
local RaidRules = require(Game.RaidRules)
local ShipService = require(script.Parent.ShipService)
local Systems = require(Game.Config.Systems)
local Tuning = require(Game.Config.Tuning)

local RaidService = {}

type Pirate = { key: string, model: Model, core: BasePart, hp: number, maxHp: number, angle: number }

local state = GroupTarget.newState()
local systemId: string? = nil
local siteId: string? = nil
local pirates: { [string]: Pirate } = {}
local pendingHits: { [number]: number } = {} -- UserId → 아직 의뢰에 안 센 기여
local ledgers: { [number]: RaidRules.PlunderLedger } = {} -- UserId → 이번 습격에 빼앗긴 광석
local lastPlunder: { [number]: number } = {}
local protectedHinted: { [number]: boolean } = {}
local rng = Random.new()

local function center(): Vector3
	return if siteId then WorldService.sitePosition(siteId :: string) else Vector3.zero
end

local function broadcast()
	local list = {}
	for key, pirate in pirates do
		list[key] = { hp = pirate.hp, maxHp = pirate.maxHp }
	end
	NetService.fireAll("RaidState", {
		phase = state.phase,
		systemId = systemId,
		siteId = siteId,
		hp = state.hp,
		maxHp = state.maxHp,
		endsAt = state.endsAt,
		pirates = list,
	})
end

-- 자리표시 드론: 둥근 몸통 + 날개 두 장 + 붉은 눈빛(무기 모양 없음)
local function buildPirate(key: string, position: Vector3): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = key
	local color = Color3.fromRGB(Raid.COLOR[1], Raid.COLOR[2], Raid.COLOR[3])
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(6, 6, 6)
	core.Color = Color3.fromRGB(60, 50, 70)
	core.Material = Enum.Material.Metal
	core.Anchored = true
	core.CanCollide = false
	core.Position = position
	core.Parent = model
	for _, side in { -1, 1 } do
		local wing = Instance.new("Part")
		wing.Name = "Wing"
		wing.Shape = Enum.PartType.Wedge
		wing.Size = Vector3.new(0.6, 3, 5)
		wing.Color = color
		wing.Anchored = true
		wing.CanCollide = false
		wing.CFrame = CFrame.new(position + Vector3.new(side * 4, 0, 0))
			* CFrame.Angles(0, 0, math.rad(90 * side))
		wing.Parent = model
	end
	local eye = Instance.new("Part")
	eye.Name = "Eye"
	eye.Shape = Enum.PartType.Ball
	eye.Size = Vector3.new(2, 2, 2)
	eye.Color = color
	eye.Material = Enum.Material.Neon
	eye.Anchored = true
	eye.CanCollide = false
	eye.Position = position + Vector3.new(0, 0.5, -2.6)
	eye.Parent = model
	model.PrimaryPart = core
	model:SetAttribute("PirateKey", key)
	return model, core
end

local function moveTo(pirate: Pirate, position: Vector3)
	pirate.model:PivotTo(CFrame.lookAt(position, center()))
end

local function despawnAll(fleeing: boolean)
	for key, pirate in pirates do
		if fleeing then
			local away = pirate.core.Position + Vector3.new(0, 120, 0)
			TweenService:Create(pirate.core, TweenInfo.new(2), { Position = away }):Play()
			task.delay(2, function()
				pirate.model:Destroy()
			end)
		else
			pirate.model:Destroy()
		end
		pirates[key] = nil
	end
end

local function playersBySystem(): { [string]: number }
	local counts = {}
	for _, player in Players:GetPlayers() do
		local profile = DataService.get(player)
		if profile then
			counts[profile.zones.current] = (counts[profile.zones.current] or 0) + 1
		end
	end
	return counts
end

local function finish()
	local defeated = state.phase == "defeated"
	local now = os.time()
	for userId, amount in pendingHits do
		local player = Players:GetPlayerByUserId(userId)
		local profile = player and DataService.get(player)
		if player and profile then
			Actions.recordRaidHit(profile, amount, PlayerContext.build(player))
		end
	end
	table.clear(pendingHits)
	local paidUsers: { [number]: boolean } = {}
	for _, payout in RaidRules.payouts(state) do
		local player = Players:GetPlayerByUserId(payout.userId)
		local profile = player and DataService.get(player)
		if player and profile then
			paidUsers[payout.userId] = true
			local paid, capped = Actions.grantRaidReward(profile, payout.credits, defeated, now)
			if capped then
				NetService.notify(player, "msg.raid_reward_capped")
			else
				NetService.notify(player, "msg.raid_reward", { credits = paid })
				MetricsService.economy(player, true, paid, "Gameplay", "raid_reward")
			end
			MetricsService.custom(player, "raid_result", math.floor(payout.share * 100), {
				if defeated then "won" else "lost",
				if capped then "capped" else "paid",
			})
			Bus.dirty:fire(player)
		end
	end
	for userId in state.contributions do
		local player = Players:GetPlayerByUserId(userId)
		if player and not paidUsers[userId] then
			NetService.notify(player, "msg.raid_no_reward")
		end
	end
	-- 빼앗긴 광석: 막아 냈으면 돌려주고, 아니면 잃은 개수를 알린다(나간 사람의 장부는 저장 전에 이미 처리됨)
	for userId, ledger in ledgers do
		local player = Players:GetPlayerByUserId(userId)
		local profile = player and DataService.get(player)
		if player and profile and ledger.units > 0 then
			if defeated then
				local returned, credits = Actions.returnPlunder(profile, ledger, PlayerContext.build(player))
				if returned > 0 then
					NetService.notify(player, "msg.plunder_returned", { count = returned })
				end
				if credits > 0 then
					NetService.notify(player, "msg.plunder_returned_credits", { credits = credits })
				end
			else
				NetService.notify(player, "msg.plunder_lost", { count = ledger.units })
			end
			Bus.dirty:fire(player)
		end
	end
	table.clear(ledgers)
	table.clear(lastPlunder)
	table.clear(protectedHinted)
	local stationId = if systemId then Systems.info[systemId :: string].station else nil
	if stationId then
		MarketService.applyRaidOutcome(stationId, defeated)
	end
	for _, player in Players:GetPlayers() do
		if defeated then
			NetService.notify(player, "msg.raid_won", { stationId = stationId })
			NetService.effect(player, "raid_win", nil, {})
		else
			NetService.notify(player, "msg.raid_lost")
		end
	end
	despawnAll(true)
	GroupTarget.reset(state)
	broadcast()
	systemId, siteId = nil, nil
end

-- 정거장(성계 중심)에서 수평 거리
local function stationDistance(position: Vector3, inSystem: string): number
	local origin = WorldService.origin(inSystem)
	return Vector3.new(position.X - origin.X, 0, position.Z - origin.Z).Magnitude
end

-- 약탈 틱: 드론 가까이 있는 사람에게서 광석 1개(규칙·상한은 Actions.plunderOne / RaidRules)
local function plunderTick()
	local target = systemId
	if target == nil or state.phase ~= "active" then
		return
	end
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local profile = DataService.get(player)
		local position = ShipService.trustedPosition(player)
		local userId = player.UserId
		if
			profile
			and position
			and profile.zones.current == target
			and not ShipService.isWarping(player)
			and not RaidRules.inSafeZone(target :: string, stationDistance(position, target :: string))
			and now - (lastPlunder[userId] or 0) >= Raid.PLUNDER_TICK
		then
			local near = false
			for _, pirate in pirates do
				if (pirate.core.Position - position).Magnitude <= Raid.PLUNDER_RANGE then
					near = true
					break
				end
			end
			if near then
				lastPlunder[userId] = now
				if RaidRules.isProtected(profile) then
					if not protectedHinted[userId] then
						protectedHinted[userId] = true
						NetService.notify(
							player,
							"msg.raid_protected",
							{ minutes = math.max(1, math.ceil(profile.raid.protectionLeft / 60)) }
						)
					end
				else
					local ledger = ledgers[userId] or RaidRules.newLedger()
					ledgers[userId] = ledger
					local itemId = Actions.plunderOne(profile, ledger)
					if itemId then
						NetService.notify(player, "msg.plundered", { itemId = itemId })
						NetService.effect(player, "plundered", position, { itemId = itemId })
						Bus.dirty:fire(player)
					end
				end
			end
		end
	end
end

function RaidService.spawnNow(forceSystem: string?): boolean
	if state.phase == "active" then
		return false
	end
	local counts = playersBySystem()
	local target = forceSystem or RaidRules.pickSystem(counts)
	if target == nil or RaidRules.isSafe(target :: string) then
		return false
	end
	systemId = target
	local sites = Systems.info[target :: string].sites
	siteId = sites[rng:NextInteger(1, #sites)]
	local hpEach = RaidRules.pirateHp(counts[target :: string] or 1)
	for i = 1, Raid.PIRATES do
		local key = "pirate:" .. i
		local angle = (i / Raid.PIRATES) * math.pi * 2
		local position = center() + Vector3.new(math.cos(angle), 0, math.sin(angle)) * Raid.ORBIT_RADIUS
		local model, core = buildPirate(key, position)
		model.Parent = workspace:FindFirstChild("Pirates")
		pirates[key] = { key = key, model = model, core = core, hp = hpEach, maxHp = hpEach, angle = angle }
	end
	GroupTarget.start(state, hpEach * Raid.PIRATES, os.time(), Raid.DURATION)
	for _, player in Players:GetPlayers() do
		NetService.notify(player, "msg.raid_appear", { zoneId = target, siteId = siteId })
		NetService.effect(player, "raid_appear", nil, {})
	end
	broadcast()
	return true
end

-- MiningService 레이저 틱에서 호출. 반환: 계속 대상이 되는지
local function damage(player: Player, key: string, dt: number): boolean
	local pirate = pirates[key]
	local profile = DataService.get(player)
	if pirate == nil or profile == nil or state.phase ~= "active" or profile.zones.current ~= systemId then
		return false
	end
	-- 전투 검증: 검증된 위치에서 레이저 사거리 안이어야 한다(MiningService 도 확인하지만 한 번 더)
	local position = ShipService.trustedPosition(player)
	if position == nil or (position - pirate.core.Position).Magnitude > Tuning.LASER_RANGE + 10 then
		return true
	end
	local power = Actions.stats(profile, PlayerContext.build(player)).power
	local amount = math.min(pirate.hp, RaidRules.damage(power, dt))
	local dealt = GroupTarget.hit(state, player.UserId, amount, os.time())
	pirate.hp -= dealt
	pendingHits[player.UserId] = (pendingHits[player.UserId] or 0) + dealt
	if pirate.hp <= 0 then
		-- 이 드론은 도망간다
		local away = pirate.core.Position + Vector3.new(0, 120, 0)
		TweenService:Create(pirate.core, TweenInfo.new(1.5), { Position = away }):Play()
		local model = pirate.model
		task.delay(1.5, function()
			model:Destroy()
		end)
		pirates[key] = nil
		NetService.effect(player, "pop", pirate.core.Position, {})
		broadcast()
		return false
	end
	return true
end

function RaidService.init()
	MiningService.setPirateHooks({
		isPirate = function(key: string): boolean
			return pirates[key] ~= nil
		end,
		position = function(key: string): Vector3?
			local pirate = pirates[key]
			return if pirate then pirate.core.Position else nil
		end,
		damage = damage,
	})
end

function RaidService.start()
	task.spawn(function()
		task.wait(Raid.FIRST_DELAY)
		while true do
			RaidService.spawnNow(nil)
			task.wait(Raid.INTERVAL)
		end
	end)
	task.spawn(function()
		local lastBroadcast = 0
		while true do
			task.wait(0.1)
			if state.phase == "active" then
				-- 맴돌기
				for _, pirate in pirates do
					pirate.angle += Raid.ORBIT_SPEED * 0.1
					local bob = math.sin(os.clock() * 2 + pirate.angle) * 3
					moveTo(
						pirate,
						center()
							+ Vector3.new(math.cos(pirate.angle), 0, math.sin(pirate.angle)) * Raid.ORBIT_RADIUS
							+ Vector3.new(0, bob, 0)
					)
				end
				local ok, err = pcall(plunderTick :: any)
				if not ok then
					warn("[RaidService] plunder " .. tostring(err))
				end
				GroupTarget.update(state, os.time())
				if state.phase ~= "active" or next(pirates) == nil then
					if next(pirates) == nil and state.phase == "active" then
						state.phase = "defeated"
					end
					finish()
				elseif os.clock() - lastBroadcast > 1 then
					lastBroadcast = os.clock()
					broadcast()
				end
			end
		end
	end)
	Bus.profileLoaded:connect(function()
		if state.phase == "active" then
			task.defer(broadcast)
		end
	end)
	-- 퇴장(저장 전): 쌓인 기여는 의뢰에 바로 세고, 습격 중 빼앗긴 광석은 그대로 돌려준다
	-- (나갔다 들어오기로 손해·이득이 생기지 않게. 보상은 기여 기록(UserId)이 남아 재접속하면 받는다)
	Bus.playerLeaving:connect(function(player: Player)
		local userId = player.UserId
		local profile = DataService.get(player)
		if profile == nil then
			return
		end
		local hits = pendingHits[userId]
		if hits then
			pendingHits[userId] = nil
			Actions.recordRaidHit(profile, hits, PlayerContext.build(player))
		end
		local ledger = ledgers[userId]
		if ledger and ledger.units > 0 then
			Actions.returnPlunder(profile, ledger, PlayerContext.build(player))
		end
		ledgers[userId] = nil
	end)
end

-- 스모크 테스트용
RaidService._buildPirate = buildPirate

return RaidService
