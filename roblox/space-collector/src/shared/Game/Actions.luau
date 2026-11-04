--!strict
--[[
	별가루 청소단 게임 규칙 — 프로필을 바꾸는 모든 동작이 여기 모여 있다(순수 함수).
	서버 서비스는 월드 판정(거리·물체)만 하고 결과를 이 모듈에 넘긴다.
	그래서 경제·업그레이드·보상 규칙 전체를 Lune 헤드리스 테스트로 검증할 수 있다.

	ctx.now 는 서버 os.time(). 클라이언트가 보낸 값은 여기 오기 전에 검증된 것만 들어온다.
]]

local Engine = script.Parent.Parent.Engine
local Benefits = require(Engine.Monetization.Benefits)
local Boosts = require(Engine.Monetization.Boosts)
local Cargo = require(Engine.Cargo.Cargo)
local DailyQuests = require(Engine.Rewards.DailyQuests)
local DailyReward = require(Engine.Rewards.DailyReward)
local Day = require(Engine.Util.Day)
local Discovery = require(Engine.Collect.Discovery)
local Hash = require(Engine.Util.Hash)
local Playtime = require(Engine.Rewards.Playtime)
local PriceModel = require(Engine.Economy.PriceModel)
local Seller = require(Engine.Economy.Seller)
local ShipStats = require(Engine.Ships.ShipStats)
local Shipyard = require(Engine.Ships.Shipyard)
local StepFlow = require(Engine.Tutorial.StepFlow)
local Types = require(Engine.Types)
local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
local Wallet = require(Engine.Economy.Wallet)
local ZoneRules = require(Engine.Zones.ZoneRules)

local Config = script.Parent.Config
local Daily = require(Config.Daily)
local Items = require(Config.Items)
local Monetization = require(Config.Monetization)
local Progression = require(Config.Progression)
local Ships = require(Config.Ships)
local Tutorial = require(Config.Tutorial)
local Upgrades = require(Config.Upgrades)
local Zones = require(Config.Zones)

local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

type Profile = ProfileTemplate.Profile

export type Context = {
	now: number,
	passes: { [string]: boolean },
	friendInServer: boolean?,
	atSellPad: string?, -- 판매 가능 거리 안에 있는 정거장 패드의 구역 id
	premium: boolean?, -- Roblox Premium 회원(외형·편의만, 능력치 없음)
}

export type CollectResult = {
	newDiscovery: boolean,
	discoveryBonus: number,
	tankFull: boolean,
	questsFinished: { number },
	tutorialAdvanced: boolean,
}

local Actions = {}

Actions.DISCOVERY_BONUS_MULTIPLIER = Progression.DISCOVERY_BONUS_MULTIPLIER -- 처음 발견하면 기본가 × 5 보너스

local fixedPrices = PriceModel.fixed(Items.byId)

local function smallestWeight(): number
	local smallest = math.huge
	for _, def in Items.list do
		smallest = math.min(smallest, def.weight)
	end
	return smallest
end
local SMALLEST_WEIGHT = smallestWeight()

-- 튜토리얼 이벤트(서버 발생)
local function tutorialEvent(profile: Profile, event: string, amount: number?): boolean
	return StepFlow.record(profile.tutorial, Tutorial.steps, event, amount, false)
end

---------------------------------------------------------------- 능력치

function Actions.ship(profile: Profile): Types.ShipDef
	return Ships.byId[profile.ships.equipped] or Ships.byId[Ships.STARTER]
end

function Actions.activeBoosts(profile: Profile, now: number): { [string]: boolean }
	local active = {}
	for kind in profile.boosts do
		if Boosts.isActive(profile.boosts, kind, now) then
			active[kind] = true
		end
	end
	return active
end

function Actions.modifiers(profile: Profile, ctx: Context): Types.Modifiers
	return Benefits.compute(
		ctx.passes,
		Monetization.passEffects,
		Actions.activeBoosts(profile, ctx.now),
		Monetization.boostEffects
	)
end

function Actions.stats(profile: Profile, ctx: Context): Types.ShipStats
	return ShipStats.compute(
		Actions.ship(profile),
		profile.upgrades,
		Upgrades.byId,
		Actions.modifiers(profile, ctx)
	)
end

function Actions.freeCapacity(profile: Profile, ctx: Context): number
	return math.max(0, Actions.stats(profile, ctx).capacity - profile.cargo.used)
end

function Actions.featuredZone(day: number): string
	local rng = Hash.rng(day * 104729 + Hash.string("featured"))
	return Zones.list[Hash.int(rng, #Zones.list)].id
end

function Actions.sellMultiplier(ctx: Context, marketZone: string): number
	local multiplier = 1
	if Actions.featuredZone(Day.index(ctx.now)) == marketZone then
		multiplier *= Daily.FEATURED_ZONE_BONUS
	end
	if ctx.friendInServer then
		multiplier *= Daily.FRIEND_BONUS
	end
	local zone = Zones.byId[marketZone]
	if zone then
		multiplier *= zone.valueMultiplier
	end
	return multiplier
end

---------------------------------------------------------------- 일일 갱신

function Actions.refreshDaily(profile: Profile, ctx: Context)
	local today = Day.index(ctx.now)
	DailyQuests.refresh(profile.quests, today, Daily.questPool, Daily.QUESTS_PER_DAY, "stardust")
end

local function recordQuest(
	profile: Profile,
	ctx: Context,
	kind: DailyQuests.QuestKind,
	amount: number,
	itemId: string?
): { number }
	Actions.refreshDaily(profile, ctx)
	return DailyQuests.record(profile.quests, Daily.questById, kind, amount, itemId)
end

---------------------------------------------------------------- 수집

--[[
	서버가 흡입 완료로 판정한 물체 1개를 싣는다. 반환 nil = 실을 수 없음(용량·알 수 없는 아이템).
]]
function Actions.collect(profile: Profile, itemId: string, ctx: Context): CollectResult?
	local def = Items.byId[itemId]
	if def == nil then
		return nil
	end
	local stats = Actions.stats(profile, ctx)
	if def.tier > stats.power then
		return nil
	end
	if not Cargo.add(profile.cargo, def, stats.capacity) then
		return nil
	end
	profile.stats.collected += 1

	local result: CollectResult = {
		newDiscovery = false,
		discoveryBonus = 0,
		tankFull = false,
		questsFinished = {},
		tutorialAdvanced = false,
	}
	if Discovery.record(profile.discovery, itemId) then
		result.newDiscovery = true
		result.discoveryBonus = Wallet.earn(profile, def.value * Actions.DISCOVERY_BONUS_MULTIPLIER)
	end

	for _, index in recordQuest(profile, ctx, "collect", 1) do
		table.insert(result.questsFinished, index)
	end
	for _, index in recordQuest(profile, ctx, "collectItem", 1, itemId) do
		table.insert(result.questsFinished, index)
	end

	result.tutorialAdvanced = tutorialEvent(profile, "collect")
	if def.tier >= 2 then
		result.tutorialAdvanced = tutorialEvent(profile, "collect_tier2") or result.tutorialAdvanced
	end
	if Cargo.isFull(profile.cargo, stats.capacity, SMALLEST_WEIGHT) then
		result.tankFull = true
		result.tutorialAdvanced = tutorialEvent(profile, "tank_full") or result.tutorialAdvanced
	end
	return result
end

-- 흡입은 했지만 탱크가 가득 차서 실패한 경우(튜토리얼 "탱크 가득" 단계용)
function Actions.notifyTankFull(profile: Profile): boolean
	return tutorialEvent(profile, "tank_full")
end

---------------------------------------------------------------- 판매

export type SellReason = "ok" | "empty" | "not_at_pad"

--[[
	화물 전부 판매. auto=true 는 자동 판매 패스(어디서든, 탱크가 찼을 때)로만 허용한다.
	반환: 사유, 판매 결과
]]
function Actions.sell(profile: Profile, ctx: Context, auto: boolean?): (SellReason, Seller.SaleResult?)
	local marketZone: string
	if auto then
		if not Actions.modifiers(profile, ctx).autoSell then
			return "not_at_pad", nil
		end
		marketZone = profile.zones.current
	else
		if ctx.atSellPad == nil then
			return "not_at_pad", nil
		end
		marketZone = ctx.atSellPad :: string
	end
	if next(profile.cargo.items) == nil then
		return "empty", nil
	end
	local sale = Seller.sellAll(profile, fixedPrices, {
		marketId = marketZone,
		multiplier = Actions.sellMultiplier(ctx, marketZone),
	})
	profile.stats.sold += sale.itemCount
	profile.stats.sales += 1
	recordQuest(profile, ctx, "sell", 1)
	recordQuest(profile, ctx, "earn", sale.earned)
	tutorialEvent(profile, "sell")
	return "ok", sale
end

function Actions.quote(profile: Profile, ctx: Context, marketZone: string): number
	return Seller.quote(profile.cargo, fixedPrices, {
		marketId = marketZone,
		multiplier = Actions.sellMultiplier(ctx, marketZone),
	})
end

---------------------------------------------------------------- 업그레이드·배·구역

function Actions.isUpgradeFree(profile: Profile, axisId: string): boolean
	local step = StepFlow.current(profile.tutorial, Tutorial.steps)
	return step ~= nil and step.id == Tutorial.FREE_UPGRADE_STEP and axisId == "power"
end

function Actions.buyUpgrade(profile: Profile, axisId: string): (UpgradeTree.Reason, number, number)
	local axis = Upgrades.byId[axisId]
	local reason: UpgradeTree.Reason, cost, level =
		UpgradeTree.buy(profile, axis, Actions.ship(profile), Actions.isUpgradeFree(profile, axisId))
	if reason == "ok" then
		tutorialEvent(profile, "upgrade_" .. axisId)
	end
	return reason :: UpgradeTree.Reason, cost, level
end

function Actions.buyShip(profile: Profile, shipId: string): Shipyard.Reason
	return Shipyard.buy(profile, Ships.byId[shipId])
end

function Actions.equipShip(profile: Profile, shipId: string): Shipyard.Reason
	return Shipyard.equip(profile, Ships.byId[shipId])
end

function Actions.unlockZone(profile: Profile, zoneId: string): ZoneRules.Reason
	return ZoneRules.unlock(profile, Zones.byId[zoneId], Shipyard.bestTier(profile, Ships.byId))
end

function Actions.travel(profile: Profile, zoneId: string, ctx: Context): ZoneRules.Reason
	local reason: ZoneRules.Reason = ZoneRules.travel(profile, Zones.byId[zoneId])
	if reason == "ok" then
		recordQuest(profile, ctx, "travel", 1)
	end
	return reason :: ZoneRules.Reason
end

---------------------------------------------------------------- 보상

-- 반환: 받은 보상(nil = 오늘 이미 받음), 연속 일수
function Actions.claimDaily(profile: Profile, ctx: Context): (DailyReward.Reward?, number)
	local reward, streak = DailyReward.claim(profile.daily, Day.index(ctx.now), Daily.loginRewards)
	if reward then
		Wallet.earn(profile, reward.credits)
		if reward.boostMinutes then
			Boosts.add(profile.boosts, "suction", reward.boostMinutes * 60, ctx.now)
		end
	end
	return reward, streak
end

function Actions.claimQuest(profile: Profile, index: number, ctx: Context): number?
	Actions.refreshDaily(profile, ctx)
	local reward = DailyQuests.claim(profile.quests, Daily.questById, index)
	if reward then
		Wallet.earn(profile, reward)
	end
	return reward
end

function Actions.tickPlaytime(profile: Profile, ctx: Context, dt: number)
	Playtime.tick(profile.playtime, Day.index(ctx.now), dt)
end

function Actions.claimPlaytime(profile: Profile, ctx: Context): number?
	if not Playtime.claim(profile.playtime, Day.index(ctx.now), Daily.PLAYTIME_GOAL_SECONDS) then
		return nil
	end
	return Wallet.earn(profile, Daily.PLAYTIME_REWARD)
end

---------------------------------------------------------------- 보스 이벤트

function Actions.recordBossHit(profile: Profile, amount: number, ctx: Context)
	local whole = math.floor(amount)
	if whole <= 0 then
		return
	end
	profile.stats.bossHits += whole
	recordQuest(profile, ctx, "bossHit", whole)
end

function Actions.grantBossReward(profile: Profile, credits: number, defeated: boolean): number
	if defeated then
		profile.stats.bossesCleared += 1
	end
	return Wallet.earn(profile, math.floor(credits))
end

---------------------------------------------------------------- 튜토리얼(클라이언트 확인 버튼)

Actions.CLIENT_TUTORIAL_EVENTS = table.freeze({ launch = true, open_starmap = true })

function Actions.tutorialClientEvent(profile: Profile, event: string): boolean
	if not Actions.CLIENT_TUTORIAL_EVENTS[event] then
		return false
	end
	return StepFlow.record(profile.tutorial, Tutorial.steps, event, 1, true)
end

function Actions.skipTutorial(profile: Profile)
	StepFlow.skip(profile.tutorial)
end

---------------------------------------------------------------- 꾸미기·결제

-- 이 꼬리 빛을 쓸 수 있는지: 기본 / 플레이로 연 것 / VIP 패스 전용 / Premium 회원 전용
function Actions.canUseTrail(profile: Profile, trailId: string, ctx: Context): boolean
	if Monetization.trails[trailId] == nil then
		return false
	end
	if table.find(Monetization.PREMIUM_TRAILS, trailId) then
		return Monetization.premium.ENABLED and ctx.premium == true
	end
	if trailId == "default" or profile.cosmetics.unlocked[trailId] == true then
		return true
	end
	return table.find(Monetization.VIP_TRAILS, trailId) ~= nil and Actions.modifiers(profile, ctx).vip
end

function Actions.setTrail(profile: Profile, trailId: string, ctx: Context): boolean
	if not Actions.canUseTrail(profile, trailId, ctx) then
		return false
	end
	profile.cosmetics.trail = trailId
	return true
end

---------------------------------------------------------------- 첫 세션 리텐션(튜토리얼 묶음 보상·초대·세션)

export type StageGrant = { stage: number, credits: number, trail: string? }

--[[
	다 마친 튜토리얼 묶음의 보상을 아직 안 받았으면 준다(한 번만, 건너뛴 묶음은 없음).
	서비스가 진행이 바뀔 때마다 부른다. 반환: 이번에 준 보상 목록
]]
function Actions.claimStageRewards(profile: Profile): { StageGrant }
	local granted: { StageGrant } = {}
	for _, stage in StepFlow.completedStages(profile.tutorial, Tutorial.steps) do
		local key = "s" .. stage
		local reward = Tutorial.stageRewards[stage]
		if reward and not profile.onboarding.stagesRewarded[key] then
			profile.onboarding.stagesRewarded[key] = true
			local credits = Wallet.earn(profile, reward.credits)
			if reward.trail then
				profile.cosmetics.unlocked[reward.trail] = true
			end
			table.insert(granted, { stage = stage, credits = credits, trail = reward.trail })
		end
	end
	return granted
end

--[[
	친구 초대(ReferredByPlayerId)로 함께 들어왔을 때: "친구" 꼬리 빛을 연다. 꾸미기만 주고 크레딧은 없다.
	같은 상대에게서는 한 번만 센다. 반환: 꼬리 빛을 이번에 처음 열었는지
]]
Actions.INVITE_TRAIL = "friend"

function Actions.recordInvite(profile: Profile, otherUserId: number): boolean
	if type(otherUserId) ~= "number" or otherUserId <= 0 or otherUserId % 1 ~= 0 then
		return false
	end
	local key = tostring(otherUserId)
	if not profile.invites.rewardedFrom[key] then
		profile.invites.rewardedFrom[key] = true
		profile.invites.count += 1
	end
	if profile.cosmetics.unlocked[Actions.INVITE_TRAIL] then
		return false
	end
	profile.cosmetics.unlocked[Actions.INVITE_TRAIL] = true
	return true
end

-- 접속 시작 기록. 반환: 이번이 첫 세션(신규 유저)인지, 오늘이 새로 노는 날인지
function Actions.beginSession(profile: Profile, now: number): (boolean, boolean)
	local sessions = profile.sessions
	sessions.previousAt = sessions.lastAt -- 복귀 안내 창: 이번 접속 바로 전 접속 시각
	sessions.count += 1
	if sessions.firstAt == 0 then
		sessions.firstAt = now
	end
	sessions.lastAt = now
	local today = Day.index(now)
	local newDay = sessions.lastDay ~= today
	if newDay then
		sessions.lastDay = today
		sessions.daysPlayed += 1
	end
	return sessions.count == 1, newDay
end

function Actions.endSession(profile: Profile, seconds: number)
	local whole = math.max(0, math.floor(seconds))
	profile.sessions.totalSeconds += whole
	profile.sessions.longestSeconds = math.max(profile.sessions.longestSeconds, whole)
end

---------------------------------------------------------------- 청소 배지(작은 목표, Config/Progression.MILESTONES)

-- 배지 종류별 지금 진행 값(이미 있는 기록에서 계산)
function Actions.milestoneProgress(profile: Profile, kind: string): number
	if kind == "collect" then
		return profile.stats.collected
	elseif kind == "sales" then
		return profile.stats.sales
	elseif kind == "earn" then
		return profile.totalEarned
	elseif kind == "discover" then
		local count = 0
		for _ in profile.discovery do
			count += 1
		end
		return count
	elseif kind == "upgrades" then
		local total = 0
		for _, level in profile.upgrades do
			total += level
		end
		return total
	end
	return 0
end

export type MilestoneGrant = { id: string, kind: string, target: number, credits: number }

--[[
	달성했지만 아직 안 받은 배지를 모두 준다(각각 한 번만). 서버가 진행이 바뀔 때마다 부른다(Progress.after).
	배지 보상은 판매처럼 "번 돈"으로 센다(누적 획득·순위표에 들어감) — 플레이로 번 것이므로.
	한 번에 너무 많이 몰리지 않게 종류마다 가장 낮은 것 하나씩만 준다(다음 호출에서 이어서).
]]
function Actions.claimMilestones(profile: Profile): { MilestoneGrant }
	local granted: { MilestoneGrant } = {}
	local seenKind: { [string]: boolean } = {}
	for _, m in Progression.MILESTONES do
		if not profile.milestones.done[m.id] and not seenKind[m.kind] then
			if Actions.milestoneProgress(profile, m.kind) >= m.target then
				seenKind[m.kind] = true
				profile.milestones.done[m.id] = true
				local credits = if m.reward > 0 then Wallet.earn(profile, m.reward) else 0
				table.insert(
					granted,
					{ id = m.id, kind = m.kind :: string, target = m.target, credits = credits }
				)
			end
		end
	end
	return granted
end

-- 종류마다 다음 배지(아직 못 받은 것 중 가장 낮은 목표). 화면 "다음 목표"에 쓴다
function Actions.nextMilestones(profile: Profile): {
	{
		id: string,
		kind: string,
		target: number,
		progress: number,
		reward: number,
	}
}
	local result = {}
	local seenKind: { [string]: boolean } = {}
	for _, m in Progression.MILESTONES do
		if not profile.milestones.done[m.id] and not seenKind[m.kind] then
			seenKind[m.kind] = true
			table.insert(result, {
				id = m.id,
				kind = m.kind :: string,
				target = m.target,
				progress = Actions.milestoneProgress(profile, m.kind),
				reward = m.reward,
			})
		end
	end
	return result
end

---------------------------------------------------------------- 편의 패스·Premium 편의(Quality Phase 6)

function Actions.hasPass(ctx: Context, key: string): boolean
	return ctx.passes[key] == true
end

export type AutoClaim = { quests: { { index: number, credits: number } }, playtime: number? }

--[[
	편의 패스(comfort): 다 채운 오늘의 의뢰·10분 비행 상자를 저절로 받는다.
	받는 양은 손으로 받을 때(claimQuest·claimPlaytime)와 똑같다 → 돈이 더 생기지 않는다(Shop.spec).
	패스가 없으면 아무것도 하지 않는다. 반환: 이번에 받은 것(없으면 nil)
]]
function Actions.autoClaim(profile: Profile, ctx: Context): AutoClaim?
	local effect = Monetization.extraPassEffects.comfort
	if not (effect and effect.autoClaim and Actions.hasPass(ctx, "comfort")) then
		return nil
	end
	local result: AutoClaim = { quests = {}, playtime = nil }
	for index = 1, #profile.quests.ids do
		local credits = Actions.claimQuest(profile, index, ctx)
		if credits then
			table.insert(result.quests, { index = index, credits = credits })
		end
	end
	result.playtime = Actions.claimPlaytime(profile, ctx)
	if #result.quests == 0 and result.playtime == nil then
		return nil
	end
	return result
end

-- Premium 편의: 접속하면 오늘 출석 보상을 저절로 받는다(양은 같음). 반환: 받은 보상(없으면 nil), 연속 일수
function Actions.premiumAutoDaily(profile: Profile, ctx: Context): (DailyReward.Reward?, number)
	if not (Monetization.premium.ENABLED and Monetization.premium.AUTO_CLAIM_DAILY and ctx.premium) then
		return nil, profile.daily.streak
	end
	return Actions.claimDaily(profile, ctx)
end

-- 언어 설정 저장("auto" = 기기 로캘). 반환: 바뀌었는지
Actions.LANGUAGE_CHOICES = table.freeze({ auto = "", ko = "ko", en = "en" })

function Actions.setLanguage(profile: Profile, choice: string): boolean
	local value = Actions.LANGUAGE_CHOICES[choice]
	if value == nil or profile.settings.language == value then
		return false
	end
	profile.settings.language = value
	return true
end

-- 개발자 상품 지급(ReceiptProcessor 의 핸들러가 프로필 사본에 대해 부른다)
function Actions.grantProduct(profile: Profile, productKey: string, now: number): boolean
	local product = Monetization.productByKey[productKey]
	if product == nil then
		return false
	end
	if product.credits then
		Wallet.grant(profile, product.credits)
	end
	if product.boostKind and product.boostSeconds then
		Boosts.add(profile.boosts, product.boostKind, product.boostSeconds, now)
	end
	return true
end

return Actions
