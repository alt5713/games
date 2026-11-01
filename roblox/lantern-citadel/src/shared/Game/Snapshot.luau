--!strict
--[[
	클라이언트로 보내는 상태 요약(StateSync). 서버만 만든다.
	전투 수치(체력·기력)는 속성(LC_*)으로 따로 실시간 동기화하고, 여기에는 진행·꾸미기·상점 정보만 담는다.
]]

local Account = require(script.Parent.Account)
local Cosmetics = require(script.Parent.Config.Cosmetics)
local DailyQuests = require(script.Parent.DailyQuests)
local EmberWish = require(script.Parent.EmberWish)
local Duel = require(script.Parent.Duel)
local Retention = require(script.Parent.Retention)
local Embers = require(script.Parent.Embers)
local Lantern = require(script.Parent.Lantern)
local Monetization = require(script.Parent.Config.Monetization)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local TimeAttack = require(script.Parent.TimeAttack)
local Tuning = require(script.Parent.Config.Tuning)

export type Context = {
	passes: { [string]: boolean },
	party: { { userId: number, name: string, host: boolean } },
	inFight: boolean,
	now: number, -- os.time
	playSeconds: number?, -- 이번 접속까지 더한 누적 플레이 시간
	welcome: { [string]: any }?, -- (품질 Phase 5) 복귀 안내 창: { daysAway, gift } — 이번 접속에 한 번
}

local Snapshot = {}

function Snapshot.build(profile: ProfileTemplate.Profile, ctx: Context): { [string]: any }
	local slot = Account.activeSlot(profile)
	local shadow = slot.shadow
	local cosmetics = {}
	for _, item in Cosmetics.list do
		table.insert(cosmetics, {
			category = item.category,
			key = item.key,
			name = item.name,
			nameKey = ("cos.%s.%s"):format(item.category, item.key),
			color = item.color,
			source = item.source,
			owned = Cosmetics.owns(profile.cosmetics.owned, ctx.passes, item.category, item.key),
			equipped = (profile.cosmetics :: any)[item.category] == item.key,
		})
	end
	local shop = {}
	for _, pass in Monetization.passes do
		if not Monetization.isEnabled(pass) then
			continue -- 꺼 둔 상품은 상점에 안 보인다(품질 Phase 6)
		end
		table.insert(shop, {
			key = pass.key,
			kind = "pass",
			category = pass.kind,
			priceStatus = pass.priceStatus,
			name = pass.name,
			desc = pass.desc,
			nameKey = ("shop.%s.name"):format(pass.key),
			descKey = ("shop.%s.desc"):format(pass.key),
			price = pass.examplePriceRobux,
			owned = ctx.passes[pass.key] == true,
			ready = pass.id > 0,
		})
	end
	for _, product in Monetization.products do
		if not Monetization.isEnabled(product) then
			continue
		end
		table.insert(shop, {
			key = product.key,
			kind = "product",
			category = "cosmetic",
			priceStatus = product.priceStatus,
			name = product.name,
			desc = product.desc,
			nameKey = ("shop.%s.name"):format(product.key),
			descKey = "shop.product.desc",
			price = product.examplePriceRobux,
			owned = Account.ownsProductItem(profile, product.key),
			ready = product.id > 0,
		})
	end
	local slots = {}
	for i = 1, Monetization.EXTRA_SLOTS do
		local s = profile.slots[i]
		table.insert(slots, {
			index = i,
			exists = s ~= nil,
			level = if s then s.level else 0,
			bossCleared = if s then s.bossCleared else false,
			locked = i > Account.maxSlots(ctx.passes),
		})
	end
	local day = TimeAttack.dayIndex(ctx.now)
	local canEnable, pvpReason = Duel.canEnable(ctx.playSeconds or profile.playSeconds, slot.bossCleared)
	local questsReady, questsOpen = DailyQuests.summary(profile.quests)
	local dailyRewards = {}
	for i, reward in Retention.DAILY_TABLE do
		table.insert(dailyRewards, { index = i, embers = reward.embers, cosmetic = reward.cosmetic })
	end
	local lit = {}
	for id in slot.litLanterns do
		table.insert(lit, id)
	end
	table.sort(lit)
	return {
		slot = profile.activeSlot,
		level = slot.level,
		maxLevel = Tuning.MAX_LEVEL,
		levelCost = if slot.level < Tuning.MAX_LEVEL then Lantern.levelCost(slot.level) else 0,
		embers = slot.embers,
		banked = slot.banked,
		total = Embers.total(slot),
		shadow = if shadow then { amount = shadow.amount, x = shadow.x, y = shadow.y, z = shadow.z } else nil,
		bossCleared = slot.bossCleared,
		bossKills = slot.bossKills,
		deaths = slot.deaths,
		cosmetics = cosmetics,
		shop = shop,
		slots = slots,
		party = ctx.party,
		inFight = ctx.inFight,
		records = {
			best = profile.records.bestTenths / 10,
			today = if profile.records.dailyDay == day then profile.records.dailyBestTenths / 10 else 0,
		},
		modifier = TimeAttack.modifierFor(day).key,
		lastLantern = slot.lastLantern,
		tutorial = Retention.tutorialView(profile.tutorial),
		goal = if profile.tutorial.done then Retention.nextGoal(slot) else nil,
		daily = {
			stamps = profile.daily.stamps,
			nextSlot = Retention.dailySlot(profile.daily),
			claimedToday = not Retention.canClaimDaily(profile.daily, day),
			total = #Retention.DAILY_TABLE,
		},
		friendBonus = profile.friendBonus,
		-- 품질 Phase 5: 일일 보상 패널(도장 7칸 + 퀘스트 3개), 복귀 안내, 늘 보이는 다음 목표
		dailyRewards = dailyRewards,
		quests = if profile.tutorial.done then DailyQuests.view(profile.quests) else {},
		questsReady = if profile.tutorial.done then questsReady else 0,
		nextUp = if profile.tutorial.done then Retention.nextUp(slot, questsReady, questsOpen) else nil,
		welcome = ctx.welcome,
		litLanterns = lit,
		pvp = {
			enabled = profile.pvp.enabled,
			canEnable = canEnable,
			reason = pvpReason,
			wins = profile.pvp.wins,
			losses = profile.pvp.losses,
		},
		priceNote = Monetization.PRICE_NOTE,
		-- 품질 Phase 6: Premium 회원 외형이 열렸는지, 불씨 소원(꺼져 있으면 화면에 안 보임)
		premium = ctx.passes.premium == true,
		wish = {
			enabled = Monetization.EMBER_WISH.enabled,
			cost = Monetization.EMBER_WISH.cost,
			left = #EmberWish.remaining(profile.cosmetics.owned),
			odds = EmberWish.odds(profile.cosmetics.owned),
		},
	}
end

return Snapshot
