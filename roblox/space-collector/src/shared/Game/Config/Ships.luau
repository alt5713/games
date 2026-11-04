--!strict
--[[
	우주선 5종 (가격·능력치는 예시 데이터). 이름은 동물에서 따온 자체 명칭.
	트리: 참새호 → 토끼호 → 곰돌이호(서리 행성 필요) → 고래호(노을 행성 필요) → 혜성호.
	upgradeCap: 이 배에서 효과가 나는 업그레이드 최대 레벨(큰 배일수록 높음).
	가격·업그레이드 상한은 Config/Progression 에 있다. 토끼호 900: 보통 아이가 10분 비행 상자를 받은 직후 살 수 있게 맞춘 값(시뮬레이션, README 밸런스 절).
]]

local Types = require(script.Parent.Parent.Parent.Engine.Types)
local Progression = require(script.Parent.Progression)

local list: { Types.ShipDef } = {
	{
		id = "sparrow",
		nameKey = "ship.sparrow",
		tier = 1,
		price = Progression.SHIP_PRICE.sparrow,
		speed = 40,
		baseRadius = 10,
		baseCapacity = 20,
		basePower = 1.8,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.sparrow,
		requires = {},
		color = { 255, 200, 80 },
		size = 6,
	},
	{
		id = "bunny",
		nameKey = "ship.bunny",
		tier = 2,
		price = Progression.SHIP_PRICE.bunny,
		speed = 48,
		baseRadius = 13,
		baseCapacity = 40,
		basePower = 3,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.bunny,
		requires = { "sparrow" },
		color = { 255, 170, 200 },
		size = 7,
	},
	{
		id = "bear",
		nameKey = "ship.bear",
		tier = 3,
		price = Progression.SHIP_PRICE.bear,
		speed = 54,
		baseRadius = 16,
		baseCapacity = 80,
		basePower = 4,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.bear,
		requires = { "bunny" },
		requiresZone = "frost",
		color = { 170, 120, 80 },
		size = 8,
	},
	{
		id = "whale",
		nameKey = "ship.whale",
		tier = 4,
		price = Progression.SHIP_PRICE.whale,
		speed = 58,
		baseRadius = 20,
		baseCapacity = 150,
		basePower = 5,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.whale,
		requires = { "bear" },
		requiresZone = "ember",
		color = { 90, 140, 230 },
		size = 10,
	},
	{
		id = "comet",
		nameKey = "ship.comet",
		tier = 5,
		price = Progression.SHIP_PRICE.comet,
		speed = 66,
		baseRadius = 24,
		baseCapacity = 260,
		basePower = 6,
		upgradeCap = Progression.SHIP_UPGRADE_CAP.comet,
		requires = { "whale" },
		requiresZone = "ember",
		color = { 240, 240, 255 },
		size = 11,
	},
}

local byId: { [string]: Types.ShipDef } = {}
for _, def in list do
	assert(byId[def.id] == nil, "duplicate ship " .. def.id)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	STARTER = "sparrow",
})
