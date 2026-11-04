--!strict
--[[
	클라이언트에 보내는 상태 요약. 클라이언트는 이것만 보고 HUD·메뉴를 그린다(계산은 서버).
	가격·버튼 가능 여부·워프 비용까지 서버가 계산해서 보내므로 클라이언트에 규칙이 중복되지 않는다.
	시세: 정박 중이면 그 정거장 실시간 시세. 정보 부스트가 켜져 있으면 모든 정거장 실시간 시세·추세.
	없으면 "마지막으로 본 시세"(lastPrices)만 보여 준다.
]]

local Engine = script.Parent.Parent.Engine
local Boosts = require(Engine.Monetization.Boosts)
local ContractBook = require(Engine.Contracts.ContractBook)
local DailyReward = require(Engine.Rewards.DailyReward)
local Day = require(Engine.Util.Day)
local Discovery = require(Engine.Collect.Discovery)
local DynamicMarket = require(Engine.Economy.DynamicMarket)
local Playtime = require(Engine.Rewards.Playtime)
local Shipyard = require(Engine.Ships.Shipyard)
local StepFlow = require(Engine.Tutorial.StepFlow)
local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
local ZoneRules = require(Engine.Zones.ZoneRules)

local Config = script.Parent.Config
local Contracts = require(Config.Contracts)
local Daily = require(Config.Daily)
local Items = require(Config.Items)
local Monetization = require(Config.Monetization)
local Nodes = require(Config.Nodes)
local Ships = require(Config.Ships)
local Stations = require(Config.Stations)
local Systems = require(Config.Systems)
local Tutorial = require(Config.Tutorial)
local Upgrades = require(Config.Upgrades)

local Actions = require(script.Parent.Actions)
local NextGoal = require(script.Parent.NextGoal)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local Retention = require(script.Parent.Retention)

local Snapshot = {}

local function stationPrices(market: DynamicMarket.Market, stationId: string): { [string]: any }
	local rows = {}
	for _, def in Items.list do
		if def.kind ~= "contract" and DynamicMarket.canTrade(market, stationId, def.id) then
			rows[def.id] = {
				sell = DynamicMarket.sellPrice(market, stationId, def.id),
				buy = DynamicMarket.buyPrice(market, stationId, def.id),
				trend = DynamicMarket.trend(market, stationId, def.id),
			}
		end
	end
	return rows
end

function Snapshot.build(profile: ProfileTemplate.Profile, ctx: Actions.Context): { [string]: any }
	local now = ctx.now
	local today = Day.index(now)
	Actions.refreshDaily(profile, ctx)
	local ship = Actions.ship(profile)
	local stats = Actions.stats(profile, ctx)
	local mods = Actions.modifiers(profile, ctx)
	local bestTier = Shipyard.bestTier(profile, Ships.byId :: any)
	local intel = Actions.intelActive(profile, now)
	local market = ctx.market

	local upgrades = {}
	for _, axis in Upgrades.list do
		local free = Actions.isUpgradeFree(profile, axis.id)
		local reason, cost = UpgradeTree.check(profile, axis, ship, free)
		table.insert(upgrades, {
			id = axis.id,
			level = profile.upgrades[axis.id] or 0,
			cap = math.min(axis.maxLevel, ship.upgradeCap),
			cost = cost,
			free = free,
			status = reason,
		})
	end

	local ships = {}
	for _, def in Ships.list do
		table.insert(ships, {
			id = def.id,
			owned = profile.ships.owned[def.id] == true,
			equipped = profile.ships.equipped == def.id,
			price = def.price,
			status = Shipyard.check(profile, def :: any),
		})
	end

	local systems = {}
	for _, def in Systems.list do
		local jumps, fuel, seconds = Actions.warpCost(profile, def.id)
		table.insert(systems, {
			id = def.id,
			safety = Systems.info[def.id].safety,
			unlocked = profile.zones.unlocked[def.id] == true,
			current = profile.zones.current == def.id,
			cost = def.unlockCost,
			requiresShipTier = def.requiresShipTier,
			status = ZoneRules.checkUnlock(profile, def, bestTier),
			jumps = jumps,
			fuel = fuel,
			seconds = seconds,
		})
	end

	-- 시세
	local prices: { [string]: any } = {}
	local live: { [string]: boolean } = {}
	for _, station in Stations.list do
		if market and (intel or ctx.dockedAt == station.id) then
			prices[station.id] = stationPrices(market, station.id)
			live[station.id] = true
		elseif profile.lastPrices[station.id] then
			local rows = {}
			for itemId, price in profile.lastPrices[station.id] do
				rows[itemId] = { sell = price, buy = 0, trend = 0 }
			end
			prices[station.id] = rows
		end
	end

	-- 계약: 지금 정거장 게시판 + 진행 중
	local board = {}
	local active = {}
	for _, def in Contracts.list do
		local isActive = profile.contracts.active[def.id] ~= nil
		local onBoard = ctx.dockedAt ~= nil and ContractBook.boardStation(def) == ctx.dockedAt
		local entry = {
			id = def.id,
			kind = def.kind,
			itemId = def.itemId,
			amount = def.amount,
			from = def.from,
			to = def.to,
			reward = def.reward,
			bonusWithin = def.bonusWithin,
			have = profile.cargo.items[def.itemId] or 0,
		}
		if isActive then
			entry.status = ContractBook.checkDeliver(profile.contracts, def, ctx.dockedAt, entry.have)
			entry.acceptedAt = profile.contracts.active[def.id].acceptedAt
			table.insert(active, entry)
		elseif onBoard then
			entry.status = Actions.contractStatus(profile, def.id, ctx)
			entry.cooldown = ContractBook.cooldownLeft(profile.contracts, def, now)
			if entry.status ~= "locked" then
				table.insert(board, entry)
			end
		end
	end

	local quests = {}
	for index, questId in profile.quests.ids do
		local def = Daily.questById[questId]
		if def then
			table.insert(quests, {
				index = index,
				id = questId,
				kind = def.kind,
				itemId = def.itemId,
				target = def.target,
				progress = profile.quests.progress[index] or 0,
				reward = def.reward,
				claimed = profile.quests.claimed[index] == true,
			})
		end
	end

	-- 레이저 초록 칸(노드별, 지금 배 기준) — 클라이언트 압력 게이지 표시용
	local laser = {}
	for _, node in Nodes.list do
		local lo, hi, canBreak = Actions.laserWindow(profile, node.id, ctx)
		laser[node.id] = { lo = lo, hi = hi, ok = canBreak, hardness = node.hardness }
	end

	local ores = {}
	for _, def in Items.ores do
		ores[def.id] = profile.discovery[def.id] or 0
	end
	local found, total = Discovery.progress(ores, ores)
	local step = StepFlow.current(profile.tutorial, Tutorial.steps)
	local passes = {}
	for _, pass in Monetization.allPasses do
		passes[pass.key] = ctx.passes[pass.key] == true
	end
	local demandStation, demandItem = Actions.dailyDemand(today)
	local cargoItems = table.clone(profile.cargo.items)

	local stageInfo = StepFlow.stageInfo(profile.tutorial, Tutorial.steps)
	local trails = {}
	for trailId: string in Monetization.trails :: any do
		trails[trailId] = Actions.canUseTrail(profile, trailId, ctx)
	end

	return {
		credits = profile.credits,
		tradeVolume = profile.stats.tradeVolume,
		fuel = profile.fuel,
		fuelCapacity = Actions.fuelCapacity(profile),
		jumpFuel = Actions.jumpFuel(profile, 1),
		cargo = { used = profile.cargo.used, capacity = stats.capacity, items = cargoItems },
		stats = stats,
		ship = ship.id,
		ships = ships,
		upgrades = upgrades,
		systems = systems,
		zone = profile.zones.current,
		safety = Systems.info[profile.zones.current].safety,
		dockedAt = ctx.dockedAt,
		station = Systems.info[profile.zones.current].station,
		prices = prices,
		livePrices = live,
		lastPricesAt = table.clone(profile.lastPricesAt),
		intelSeconds = Boosts.remaining(profile.boosts, "intel", now),
		contracts = { board = board, active = active, max = Contracts.MAX_ACTIVE },
		laser = laser,
		laserRate = Actions.BREAKER.chargeRate,
		laserOverheat = Actions.BREAKER.overheatAt,
		featuredSite = Actions.featuredSite(today),
		demand = { station = demandStation, itemId = demandItem },
		discovery = ores,
		discoveryFound = found,
		discoveryTotal = total,
		daily = {
			canClaim = DailyReward.canClaim(profile.daily, today),
			nextStreak = DailyReward.nextStreak(profile.daily, today),
			reward = DailyReward.rewardFor(DailyReward.nextStreak(profile.daily, today), Daily.loginRewards),
			secondsUntilReset = Day.secondsUntilNext(now),
			-- 오늘 받았으면 내일 받을 보상(재방문 예고). 받기 전에는 nil
			tomorrow = if DailyReward.canClaim(profile.daily, today)
				then nil
				else DailyReward.rewardFor(
					DailyReward.nextStreak(profile.daily, today + 1),
					Daily.loginRewards
				),
		},
		quests = quests,
		playtime = {
			seconds = if profile.playtime.day == today then math.floor(profile.playtime.seconds) else 0,
			goal = Daily.PLAYTIME_GOAL_SECONDS,
			reward = Daily.PLAYTIME_REWARD,
			claimed = profile.playtime.day == today and profile.playtime.claimed,
			canClaim = Playtime.canClaim(profile.playtime, today, Daily.PLAYTIME_GOAL_SECONDS),
		},
		tutorial = {
			done = profile.tutorial.done,
			stepId = if step then step.id else nil,
			textKey = if step then step.textKey else nil,
			progress = profile.tutorial.progress,
			count = if step then step.count else 0,
			index = profile.tutorial.step,
			total = #Tutorial.steps,
			stage = stageInfo.stage,
			stages = stageInfo.stages,
			stepInStage = stageInfo.stepInStage,
			stepsInStage = stageInfo.stepsInStage,
			stageNameKey = Tutorial.stageNameKeys[stageInfo.stage],
			stageReward = Tutorial.stageRewards[stageInfo.stage],
		},
		passes = passes,
		autoRoute = Actions.hasAutoRoute(ctx),
		vip = mods.vip,
		trail = profile.cosmetics.trail,
		trails = trails, -- 꼬리 빛 id → 지금 쓸 수 있는지
		invites = profile.invites.count,
		newPlayer = profile.sessions.count <= 1,
		raidProtection = if profile.tutorial.done then math.ceil(profile.raid.protectionLeft) else -1,
		friendBonus = ctx.friendInServer == true,
		-- Quality Phase 5: 다음 목표(항상 보임)·HUD 오늘 패널·복귀 안내·저장한 언어
		nextGoal = NextGoal.compute(profile, now),
		dailyPanel = Retention.dailyPanel(profile, now),
		welcome = Retention.welcome(profile, now),
		language = profile.settings.language,
		-- Quality Phase 6: Premium 회원 여부(외형·편의 혜택 표시), 편의 패스 자동 받기
		premium = ctx.premium == true,
		autoClaim = Actions.hasAutoClaim(ctx),
	}
end

return Snapshot
