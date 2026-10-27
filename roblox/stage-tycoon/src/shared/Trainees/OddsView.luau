--!strict
--[[
	확률 공개 UI 의 뷰 모델. 등급별 합계와 연습생별 확률을 표시용 문자열로 만든다.
	상점(행운 뽑기)과 연습생 창(팬 뽑기) 모두 이 결과를 그대로 그린다.
]]

local Catalog = require(script.Parent.Catalog)
local Gacha = require(script.Parent.Gacha)
local Strings = require(script.Parent.Parent.Locale.Strings)

local OddsView = {}

export type Row = { label: string, rarity: string, percent: string, isHeader: boolean }

function OddsView.rows(poolName: string, language: string?): { Row }
	local rows: { Row } = {}
	local pool = Gacha.POOLS[poolName]
	local odds = Gacha.oddsTable(poolName)
	for _, rarity in Catalog.RARITIES do
		local chance = pool[rarity] or 0
		if chance > 0 then
			table.insert(rows, {
				label = Strings.get("r." .. rarity, language),
				rarity = rarity,
				percent = Gacha.percent(chance),
				isHeader = true,
			})
			for _, row in odds do
				if row.rarity == rarity then
					table.insert(rows, {
						label = Strings.get(Catalog.byId[row.id].nameKey, language),
						rarity = rarity,
						percent = Gacha.percent(row.probability),
						isHeader = false,
					})
				end
			end
		end
	end
	return rows
end

return OddsView
