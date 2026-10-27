--!strict
--[[
	클라이언트로 보내는 상태 요약(StateSync). 서버만 만든다.
	전투 수치(체력·기력)는 속성(LC_*)으로 따로 실시간 동기화하고, 여기에는 진행·꾸미기·상점 정보만 담는다.
]]

local Account = require(script.Parent.Account)
local Cosmetics = require(script.Parent.Config.Cosmetics)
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
			color = item.color,
			source = item.source,
			owned = Cosmetics.owns(profile.cosmetics.owned, ctx.passes, item.category, item.key),
			equipped = (profile.cosmetics :: any)[item.category] == item.key,
		})
	end
	local shop = {}
	for _, pass in Monetization.passes do
		table.insert(shop, {
			key = pass.key,
			kind = "pass",
			name = pass.name,
			desc = pass.desc,
			price = pass.examplePriceRobux,
			owned = ctx.passes[pass.key] == true,
			ready = pass.id > 0,
		})
	end
	for _, product in Monetization.products do
		table.insert(shop, {
			key = product.key,
			kind = "product",
			name = product.name,
			desc = product.desc,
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
		priceNote = Monetization.PRICE_NOTE,
	}
end

return Snapshot
