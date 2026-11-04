--!strict
--[[
	교역소(정거장) 3곳 — 성계마다 하나 (예시 데이터).
	factors: 품목별 시세 배율(1 보다 크면 비싸게 사 줌). 같은 광석도 정거장마다 값이 달라
	"어디에 팔까?"가 생긴다. sells: 플레이어가 이 정거장에서 살 수 있는 교역품(산지라 싸다).
	fuelPrice: 연료 1 단위 가격(크레딧). 정거장 반경(DOCK_RANGE) 안에서만 거래·계약·급유가 된다.
]]

export type StationDef = {
	id: string,
	nameKey: string,
	system: string,
	factors: { [string]: number },
	sells: { [string]: boolean },
	fuelPrice: number,
}

local list: { StationDef } = {
	{
		id = "anchor_station",
		nameKey = "station.anchor_station",
		system = "anchor",
		fuelPrice = 1,
		sells = { supply_tea = true },
		factors = {
			iron_ore = 1.0,
			blue_crystal = 1.0,
			sunset_copper = 1.25,
			frost_ice = 1.2,
			star_amber = 1.3,
			rainbow_opal = 1.1,
			meteor_gold = 1.2,
			void_pearl = 1.15,
			supply_tea = 0.8,
			repair_parts = 1.25,
			star_cell = 1.3,
		},
	},
	{
		id = "sunset_station",
		nameKey = "station.sunset_station",
		system = "sunset",
		fuelPrice = 2,
		sells = { repair_parts = true, supply_tea = true },
		factors = {
			iron_ore = 1.15,
			blue_crystal = 1.2,
			sunset_copper = 0.9,
			frost_ice = 1.0,
			star_amber = 1.1,
			rainbow_opal = 1.2,
			meteor_gold = 1.0,
			void_pearl = 1.25,
			supply_tea = 1.15,
			repair_parts = 0.8,
			star_cell = 1.1,
		},
	},
	{
		id = "abyss_station",
		nameKey = "station.abyss_station",
		system = "abyss",
		fuelPrice = 3,
		sells = { star_cell = true },
		factors = {
			iron_ore = 1.35,
			blue_crystal = 1.3,
			sunset_copper = 1.2,
			frost_ice = 1.15,
			star_amber = 0.9,
			rainbow_opal = 1.0,
			meteor_gold = 1.1,
			void_pearl = 1.0,
			supply_tea = 1.4,
			repair_parts = 1.2,
			star_cell = 0.8,
		},
	},
}

local byId: { [string]: StationDef } = {}
local bySystem: { [string]: StationDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
	bySystem[def.system] = byId[def.id]
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	bySystem = table.freeze(bySystem),
})
