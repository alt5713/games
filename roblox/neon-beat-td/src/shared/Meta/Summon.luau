--!strict
-- 비트 유닛 소환 (확률형). 확률은 UI 에 그대로 공개하며 서버에서만 판정한다.
-- 천장(pity): PITY 회 안에 전설 등급이 반드시 나온다 (마지막 회차에서 확정).
-- 확률·가격(보석)은 예시 데이터이며, 바꾸면 UI 확률표도 자동으로 따라간다.

local Inventory = require(script.Parent.Inventory)
local UnitDefs = require(script.Parent.Parent.Units.UnitDefs)

local Summon = {}

export type Banner = {
	id: string,
	costOne: number, -- 보석
	costTen: number,
	pity: number,
	rates: { { rarity: string, weight: number } }, -- 합계 1
}

Summon.RARITY_ORDER = { "common", "rare", "epic", "legendary" }

Summon.banners = {
	standard = {
		id = "standard",
		costOne = 50,
		costTen = 450,
		pity = 60,
		rates = {
			{ rarity = "common", weight = 0.62 },
			{ rarity = "rare", weight = 0.28 },
			{ rarity = "epic", weight = 0.09 },
			{ rarity = "legendary", weight = 0.01 },
		},
	},
} :: { [string]: Banner }

function Summon.pool(rarity: string): { string }
	local out = {}
	for _, def in UnitDefs.list do
		if def.rarity == rarity then
			table.insert(out, def.id)
		end
	end
	return out
end

type RngLike = { next: (any) -> number }

-- 1회 판정 → (defId, rarity, 새 천장 카운트)
function Summon.roll(rng: RngLike, banner: Banner, pityCount: number): (string, string, number)
	local count = pityCount + 1
	local rarity: string
	if count >= banner.pity then
		rarity = "legendary"
	else
		local r = rng:next()
		local acc = 0
		rarity = banner.rates[#banner.rates].rarity
		for _, entry in banner.rates do
			acc += entry.weight
			if r < acc then
				rarity = entry.rarity
				break
			end
		end
	end
	local pool = Summon.pool(rarity)
	local defId = pool[math.floor(rng:next() * #pool) + 1]
	if rarity == "legendary" then
		count = 0
	end
	return defId, rarity, count
end

-- 소환 실행: 소환권 우선 사용 후 보석 차감. 반환: (ok, results | reason)
function Summon.perform(data: any, rng: RngLike, bannerId: any, count: any, now: number?): (boolean, any)
	local banner = Summon.banners[bannerId]
	if not banner then
		return false, "bad_banner"
	end
	if count ~= 1 and count ~= 10 then
		return false, "bad_count"
	end
	if Inventory.count(data) + count > Inventory.MAX_UNITS then
		return false, "inventory_full"
	end
	local ticketsUsed = math.min(data.summonTickets, count)
	local paid = count - ticketsUsed
	local gemCost = if paid == 10 then banner.costTen else paid * banner.costOne
	if data.gems < gemCost then
		return false, "not_enough"
	end
	data.summonTickets -= ticketsUsed
	data.gems -= gemCost
	local results = {}
	for _ = 1, count do
		local defId, rarity, pity = Summon.roll(rng, banner, data.pity)
		data.pity = pity
		local uid = Inventory.addUnit(data, defId, now)
		table.insert(results, { uid = uid, defId = defId, rarity = rarity })
	end
	return true, results
end

-- 공개용 확률표: 등급별 확률과 유닛별 확률 (퍼센트, 합계 100)
function Summon.ratesTable(
	bannerId: string
): { { rarity: string, percent: number, units: { { defId: string, percent: number } } } }?
	local banner = Summon.banners[bannerId]
	if not banner then
		return nil
	end
	local out = {}
	for _, entry in banner.rates do
		local pool = Summon.pool(entry.rarity)
		local units = {}
		for _, defId in pool do
			table.insert(units, { defId = defId, percent = entry.weight * 100 / #pool })
		end
		table.insert(out, { rarity = entry.rarity, percent = entry.weight * 100, units = units })
	end
	return out
end

return Summon
