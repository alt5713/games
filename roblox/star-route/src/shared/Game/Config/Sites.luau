--!strict
--[[
	채굴 장소 8곳(성계마다 2~3곳, 예시 데이터). 행성 궤도·소행성대·얼음 고리.
	offset: 성계 origin 기준 위치(수평면). radius: 노드가 흩어지는 반지름. slots: 동시에 떠 있는 노드 수.
	nodes: 노드 등장 가중치(희귀도). "오늘의 광맥"으로 뽑힌 장소는 희귀 노드 가중치가 FEATURED_RARE_BOOST 배.
]]

export type SiteDef = {
	id: string,
	nameKey: string,
	system: string,
	kind: "belt" | "planet" | "ring",
	offset: { number },
	radius: number,
	slots: number,
	nodes: { [string]: number },
	planetColor: { number }?,
}

local list: { SiteDef } = {
	{
		id = "anchor_belt",
		nameKey = "site.anchor_belt",
		system = "anchor",
		kind = "belt",
		offset = { 260, 0, 0 },
		radius = 90,
		slots = 12,
		nodes = { rock_iron = 50, rock_blue = 40, rock_opal = 3 },
	},
	{
		id = "anchor_moon",
		nameKey = "site.anchor_moon",
		system = "anchor",
		kind = "planet",
		offset = { -240, 0, 280 },
		radius = 90,
		slots = 10,
		nodes = { rock_blue = 50, rock_iron = 30, rock_copper = 15 },
		planetColor = { 120, 170, 120 },
	},
	{
		id = "sunset_belt",
		nameKey = "site.sunset_belt",
		system = "sunset",
		kind = "belt",
		offset = { 380, 0, -120 },
		radius = 110,
		slots = 12,
		nodes = { rock_copper = 50, rock_iron = 25, rock_amber = 10, rock_gold = 2 },
	},
	{
		id = "sunset_planet",
		nameKey = "site.sunset_planet",
		system = "sunset",
		kind = "planet",
		offset = { -300, 0, 280 },
		radius = 100,
		slots = 10,
		nodes = { rock_copper = 30, rock_blue = 30, rock_opal = 15 },
		planetColor = { 230, 120, 80 },
	},
	{
		id = "sunset_ring",
		nameKey = "site.sunset_ring",
		system = "sunset",
		kind = "ring",
		offset = { 60, 0, -420 },
		radius = 100,
		slots = 10,
		nodes = { rock_ice = 60, rock_opal = 12, rock_amber = 6 },
	},
	{
		id = "abyss_belt",
		nameKey = "site.abyss_belt",
		system = "abyss",
		kind = "belt",
		offset = { 420, 0, 100 },
		radius = 110,
		slots = 12,
		nodes = { rock_amber = 45, rock_ice = 25, rock_gold = 10 },
	},
	{
		id = "abyss_crystal",
		nameKey = "site.abyss_crystal",
		system = "abyss",
		kind = "planet",
		offset = { -350, 0, -250 },
		radius = 110,
		slots = 10,
		nodes = { rock_opal = 40, rock_blue = 30, rock_gold = 15 },
		planetColor = { 160, 130, 230 },
	},
	{
		id = "abyss_rift",
		nameKey = "site.abyss_rift",
		system = "abyss",
		kind = "ring",
		offset = { 0, 0, 450 },
		radius = 90,
		slots = 8,
		nodes = { rock_gold = 30, rock_amber = 30, rock_pearl = 6 },
	},
}

local byId: { [string]: SiteDef } = {}
for _, def in list do
	assert(byId[def.id] == nil, "duplicate site " .. def.id)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	FEATURED_RARE_BOOST = 3,
})
