--!strict
--[[
	우주선 5종 (가격·능력치는 예시 데이터). 이름은 동물에서 따온 자체 명칭.
	  참새호(균형, 시작) → 두더지호(채굴형) / 거북호(화물형) → 제비호(고속형, 노을 성계 필요)
	  → 고래호(대형 화물형, 거북호·심연 성계 필요)
	엔진 필드: speed(비행 속도), baseRadius(조각 수거 범위), baseCapacity(화물칸), basePower(채굴 레이저 힘),
	upgradeCap(이 배에서 효과가 나는 업그레이드 최대 단계).
	C 필드: fuelCapacity(연료 탱크), warpEfficiency(워프 연료 효율), warpSpeed(워프 충전 속도).
	배는 로벅스로 팔지 않는다. 크레딧으로만 산다. 가격·업그레이드 상한은 Config/Progression 에서 읽는다.
]]

local GameTypes = require(script.Parent.Parent.GameTypes)
local Progression = require(script.Parent.Progression)

type ShipDef = GameTypes.ShipDef

local list: { ShipDef } = {
	{
		id = "sparrow",
		nameKey = "ship.sparrow",
		role = "balanced",
		tier = 1,
		price = Progression.SHIP_PRICE.sparrow,
		speed = 42,
		baseRadius = 14,
		baseCapacity = 24,
		basePower = 1.6,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.sparrow,
		requires = {},
		fuelCapacity = 90,
		warpEfficiency = 1,
		warpSpeed = 1,
		color = { 255, 200, 80 },
		size = 6,
	},
	{
		id = "mole",
		nameKey = "ship.mole",
		role = "mining",
		tier = 2,
		price = Progression.SHIP_PRICE.mole,
		speed = 40,
		baseRadius = 16,
		baseCapacity = 36,
		basePower = 2.6,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.mole,
		requires = { "sparrow" },
		fuelCapacity = 100,
		warpEfficiency = 1,
		warpSpeed = 1,
		color = { 150, 110, 80 },
		size = 7,
	},
	{
		id = "turtle",
		nameKey = "ship.turtle",
		role = "cargo",
		tier = 2,
		price = Progression.SHIP_PRICE.turtle,
		speed = 34,
		baseRadius = 18,
		baseCapacity = 80,
		basePower = 1.8,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.turtle,
		requires = { "sparrow" },
		fuelCapacity = 140,
		warpEfficiency = 1.1,
		warpSpeed = 0.9,
		color = { 110, 180, 120 },
		size = 9,
	},
	{
		id = "swallow",
		nameKey = "ship.swallow",
		role = "fast",
		tier = 3,
		price = Progression.SHIP_PRICE.swallow,
		speed = 64,
		baseRadius = 16,
		baseCapacity = 50,
		basePower = 2.4,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.swallow,
		requires = { "sparrow" },
		requiresZone = "sunset",
		fuelCapacity = 120,
		warpEfficiency = 1.6,
		warpSpeed = 1.8,
		color = { 70, 90, 170 },
		size = 7,
	},
	{
		id = "whale",
		nameKey = "ship.whale",
		role = "cargo",
		tier = 4,
		price = Progression.SHIP_PRICE.whale,
		speed = 46,
		baseRadius = 22,
		baseCapacity = 160,
		basePower = 3.2,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.whale,
		requires = { "turtle" },
		requiresZone = "abyss",
		fuelCapacity = 220,
		warpEfficiency = 1.2,
		warpSpeed = 1.1,
		color = { 90, 140, 230 },
		size = 11,
	},
}

local byId: { [string]: ShipDef } = {}
for _, def in list do
	assert(byId[def.id] == nil, "duplicate ship " .. def.id)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	STARTER = "sparrow",
})
