--!strict
--[[
	클라이언트에 보내는 상태 요약. 클라이언트는 이것만 보고 HUD·메뉴를 그린다(계산은 서버).
	가격·버튼 가능 여부까지 서버가 계산해서 보내므로 클라이언트에 규칙이 중복되지 않는다.
]]

local Engine = script.Parent.Parent.Engine
local Boosts = require(Engine.Monetization.Boosts)
local DailyReward = require(Engine.Rewards.DailyReward)
local Day = require(Engine.Util.Day)
local Discovery = require(Engine.Collect.Discovery)
local Playtime = require(Engine.Rewards.Playtime)
local Shipyard = require(Engine.Ships.Shipyard)
local StepFlow = require(Engine.Tutorial.StepFlow)
local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
local ZoneRules = require(Engine.Zones.ZoneRules)

local Config = script.Parent.Config
local Daily = require(Config.Daily)
local Items = require(Config.Items)
local Monetization = require(Config.Monetization)
local Ships = require(Config.Ships)
local Tutorial = require(Config.Tutorial)
local Upgrades = require(Config.Upgrades)
local Zones = require(Config.Zones)

local Actions = require(script.Parent.Actions)
local NextGoal = require(script.Parent.NextGoal)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local Retention = require(script.Parent.Retention)

local Snapshot = {}

function Snapshot.build(profile: ProfileTemplate.Profile, ctx: Actions.Context): { [string]: any }
	local now = ctx.now
	local today = Day.index(now)
	Actions.refreshDaily(profile, ctx)
	local ship = Actions.ship(profile)
	local stats = Actions.stats(profile, ctx)
	local mods = Actions.modifiers(profile, ctx)
	local bestTier = Shipyard.bestTier(profile, Ships.byId)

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
			status = Shipyard.check(profile, def),
		})
	end

	local zones = {}
	for _, def in Zones.list do
		table.insert(zones, {
			id = def.id,
			unlocked = profile.zones.unlocked[def.id] == true,
			current = profile.zones.current == def.id,
			cost = def.unlockCost,
			requiresShipTier = def.requiresShipTier,
			status = ZoneRules.checkUnlock(profile, def, bestTier),
		})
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

	local found, total = Discovery.progress(profile.discovery, Items.byId)
	local step = StepFlow.current(profile.tutorial, Tutorial.steps)
	local stageInfo = StepFlow.stageInfo(profile.tutorial, Tutorial.steps)
	local trails = {}
	for trailId: string in Monetization.trails :: any do
		trails[trailId] = Actions.canUseTrail(profile, trailId, ctx)
	end
	local passes = {}
	for _, pass in Monetization.allPasses do
		passes[pass.key] = ctx.passes[pass.key] == true
	end

	return {
		credits = profile.credits,
		totalEarned = profile.totalEarned,
		cargo = {
			used = profile.cargo.used,
			capacity = stats.capacity,
			items = table.clone(profile.cargo.items),
		},
		sellQuote = Actions.quote(profile, ctx, ctx.atSellPad or profile.zones.current),
		atSellPad = ctx.atSellPad,
		stats = stats,
		ship = ship.id,
		ships = ships,
		upgrades = upgrades,
		zones = zones,
		zone = profile.zones.current,
		featuredZone = Actions.featuredZone(today),
		discovery = table.clone(profile.discovery),
		discoveryFound = found,
		discoveryTotal = total,
		daily = {
			canClaim = DailyReward.canClaim(profile.daily, today),
			nextStreak = DailyReward.nextStreak(profile.daily, today),
			reward = DailyReward.rewardFor(DailyReward.nextStreak(profile.daily, today), Daily.loginRewards),
			secondsUntilReset = Day.secondsUntilNext(now),
			-- 오늘 받았으면 내일 받을 보상(받기 전에는 nil)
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
		},
		boostSeconds = Boosts.remaining(profile.boosts, "suction", now),
		passes = passes,
		vip = mods.vip,
		autoSell = mods.autoSell,
		trail = profile.cosmetics.trail,
		trails = trails, -- 꼬리 빛 id → 지금 쓸 수 있는지
		newPlayer = profile.sessions.count <= 1,
		friendBonus = ctx.friendInServer == true,
		-- Quality Phase 5: 다음 목표(항상 보임), HUD 오늘 패널, 복귀 안내 창, 저장된 언어
		nextGoal = NextGoal.compute(profile, now),
		dailyPanel = Retention.dailyPanel(profile, now),
		welcome = Retention.welcome(profile, now),
		language = profile.settings.language,
		premium = ctx.premium == true, -- Quality Phase 6: Premium 전용 외형 표시
	}
end

return Snapshot
