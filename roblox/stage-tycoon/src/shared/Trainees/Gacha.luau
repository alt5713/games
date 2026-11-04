--!strict
--[[
	연습생 뽑기. 확률표는 UI 에 그대로 공개된다(oddsTable). 수치는 예시 데이터.

	- standard : 팬으로 뽑기 (게임 안에서 버는 재화만 사용)
	유료(로벅스) 뽑기는 두지 않는다(Phase 5 수익화 정책). 팬은 판매하지 않으므로 간접 유료 뽑기도 없다.
	같은 등급 안에서는 모든 연습생이 같은 확률이다.
	rng 는 [0, 1) 난수를 돌려주는 함수(서버: Random.new():NextNumber)이며 테스트에서 주입한다.
]]

local Catalog = require(script.Parent.Catalog)
local Economy = require(script.Parent.Parent.Config.Economy)

local Gacha = {}

Gacha.POOLS = {
	standard = { common = 0.70, rare = 0.24, epic = 0.05, legendary = 0.01 },
} :: { [string]: { [string]: number } }

-- 팬 뽑기 가격: 현재 초당 팬 2분치, 최소 200 (예시 데이터)
Gacha.STANDARD_COST_SECONDS = Economy.GACHA.costSeconds
Gacha.STANDARD_COST_MIN = Economy.GACHA.costMin

-- ownedCount 가 0 이면(첫 연습생) 무료: 첫 공연까지 걸리는 시간을 줄인다(Phase 3 밸런스).
function Gacha.standardCost(perSecond: number, ownedCount: number?): number
	if ownedCount == 0 then
		return 0
	end
	return math.max(Gacha.STANDARD_COST_MIN, math.floor(perSecond * Gacha.STANDARD_COST_SECONDS))
end

export type OddsRow = { id: string, rarity: string, probability: number }

-- 공개용 확률표: 연습생별 확률(등급 확률 / 등급 인원), 카탈로그 순서
function Gacha.oddsTable(poolName: string): { OddsRow }
	local pool = Gacha.POOLS[poolName]
	assert(pool, "unknown pool " .. poolName)
	local rows: { OddsRow } = {}
	for _, trainee in Catalog.list do
		local rarityChance = pool[trainee.rarity] or 0
		if rarityChance > 0 then
			table.insert(rows, {
				id = trainee.id,
				rarity = trainee.rarity :: string,
				probability = rarityChance / #Catalog.byRarity[trainee.rarity],
			})
		end
	end
	return rows
end

function Gacha.roll(poolName: string, rng: () -> number): string
	local rows = Gacha.oddsTable(poolName)
	local roll = rng()
	local acc = 0
	for _, row in rows do
		acc += row.probability
		if roll < acc then
			return row.id
		end
	end
	-- 부동소수 오차 대비: 마지막 항목
	return rows[#rows].id
end

-- 화면 표시용 퍼센트 문자열 (예: "17.5%", "0.5%")
function Gacha.percent(probability: number): string
	local value = probability * 100
	local text = string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", "")
	return text .. "%"
end

return Gacha
