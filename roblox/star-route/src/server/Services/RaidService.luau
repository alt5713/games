--!strict
--[[
	NPC 해적 습격 이벤트 "꼬리별 해적 드론" (PvE). 규칙은 Game/RaidRules 와 Config/Raid.
	  - FIRST_DELAY 뒤, 그다음 INTERVAL 마다 노랑 성계 중 플레이어가 가장 많은 곳에 드론이 나타난다.
	    (초록 성계는 항상 안전. 노랑 성계에 아무도 없으면 이번 차례는 건너뜀)
	  - 드론은 그 성계의 채굴 장소 하나를 맴돈다. 플레이어는 채굴 레이저를 드론에 대고 있으면
	    방해 전파를 깎는다(MiningService 레이저 → setPirateHooks.damage).
	  - 전체 체력은 엔진 GroupTarget(여럿이 함께 깎는 목표)로 관리하고 기여 비율로 보상한다.
	  - 끝나면 MarketService 에 결과를 알려 그 정거장 시세를 잠시 올리거나 내린다.
	플레이어는 아무것도 잃지 않는다. 드론은 폭발하지 않고 멀리 도망간다(연출 수위 최소~약함).
	Studio 테스트: require(game.ServerScriptService.Server.Services.RaidService).spawnNow("sunset")
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MarketService = require(script.Parent.MarketService)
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
local Systems = require(Game.Config.Systems)

local RaidService = {}

type Pirate = { key: string, model: Model, core: BasePart, hp: number, maxHp: number, angle: number }

local state = GroupTarget.newState()
local systemId: string? = nil
local siteId: string? = nil
local pirates: { [string]: Pirate } = {}
local pendingHits: { [Player]: number } = {}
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
	for player, amount in pendingHits do
		local profile = DataService.get(player)
		if profile then
			Actions.recordRaidHit(profile, amount, PlayerContext.build(player))
		end
	end
	table.clear(pendingHits)
	for _, payout in GroupTarget.payouts(state, Raid.POOL, Raid.PARTICIPATION) do
		local player = Players:GetPlayerByUserId(payout.userId)
		local profile = player and DataService.get(player)
		if player and profile then
			local paid = Actions.grantRaidReward(profile, payout.credits, defeated)
			NetService.notify(player, "msg.raid_reward", { credits = paid })
			Bus.dirty:fire(player)
		end
	end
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
	local power = Actions.stats(profile, PlayerContext.build(player)).power
	local amount = math.min(pirate.hp, RaidRules.damage(power, dt))
	local dealt = GroupTarget.hit(state, player.UserId, amount, os.time())
	pirate.hp -= dealt
	pendingHits[player] = (pendingHits[player] or 0) + dealt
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
	Players.PlayerRemoving:Connect(function(player)
		pendingHits[player] = nil
	end)
end

-- 스모크 테스트용
RaidService._buildPirate = buildPirate

return RaidService
