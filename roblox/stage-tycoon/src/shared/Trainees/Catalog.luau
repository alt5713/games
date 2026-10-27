--!strict
--[[
	오리지널 연습생 NPC 카탈로그. 모든 이름은 일반 명사에서 만든 창작 캐릭터이며
	실존 인물·그룹과 관계없다. 외형은 서버가 도형으로 만든다(색 = color).
]]

export type Rarity = "common" | "rare" | "epic" | "legendary"

export type Trainee = {
	id: string,
	rarity: Rarity,
	nameKey: string,
	role: "vocal" | "dance" | "rap" | "visual",
	color: { number },
}

local Catalog = {}

Catalog.RARITIES = { "common", "rare", "epic", "legendary" } :: { Rarity }

Catalog.RARITY_POWER = {
	common = 1,
	rare = 3,
	epic = 8,
	legendary = 20,
} :: { [Rarity]: number }

Catalog.RARITY_COLOR = {
	common = { 200, 200, 210 },
	rare = { 90, 170, 255 },
	epic = { 190, 110, 255 },
	legendary = { 255, 200, 60 },
} :: { [Rarity]: { number } }

-- 중복 획득 시 레벨 업에 필요한 누적 사본 수: level → 필요 copies
Catalog.MAX_LEVEL = 5
Catalog.COPIES_FOR_LEVEL = { [1] = 1, [2] = 2, [3] = 3, [4] = 5 }

-- stylua: ignore
local list: { Trainee } = {
	{ id = "t_dotori", rarity = "common", nameKey = "t.dotori", role = "vocal", color = { 170, 120, 80 } },
	{ id = "t_mallang", rarity = "common", nameKey = "t.mallang", role = "dance", color = { 255, 190, 200 } },
	{ id = "t_bori", rarity = "common", nameKey = "t.bori", role = "rap", color = { 220, 200, 130 } },
	{ id = "t_kongi", rarity = "common", nameKey = "t.kongi", role = "visual", color = { 150, 200, 120 } },
	{ id = "t_saebyeok", rarity = "rare", nameKey = "t.saebyeok", role = "vocal", color = { 120, 140, 230 } },
	{ id = "t_parangsae", rarity = "rare", nameKey = "t.parangsae", role = "dance", color = { 80, 170, 255 } },
	{ id = "t_haessal", rarity = "rare", nameKey = "t.haessal", role = "visual", color = { 255, 220, 120 } },
	{ id = "t_byeolttong", rarity = "epic", nameKey = "t.byeolttong", role = "rap", color = { 200, 120, 255 } },
	{ id = "t_noeul", rarity = "epic", nameKey = "t.noeul", role = "vocal", color = { 255, 140, 110 } },
	{ id = "t_aurora", rarity = "legendary", nameKey = "t.aurora", role = "dance", color = { 120, 255, 210 } },
	{ id = "t_hyeseong", rarity = "legendary", nameKey = "t.hyeseong", role = "visual", color = { 255, 240, 170 } },
}

local byId: { [string]: Trainee } = {}
local byRarity: { [Rarity]: { Trainee } } = { common = {}, rare = {}, epic = {}, legendary = {} }
for _, trainee in list do
	assert(byId[trainee.id] == nil, "duplicate trainee " .. trainee.id)
	byId[trainee.id] = trainee
	table.insert(byRarity[trainee.rarity], trainee)
end

Catalog.list = list
Catalog.byId = byId
Catalog.byRarity = byRarity

function Catalog.get(id: string): Trainee?
	return byId[id]
end

function Catalog.power(id: string, level: number): number
	local trainee = byId[id]
	if trainee == nil then
		return 0
	end
	return Catalog.RARITY_POWER[trainee.rarity] * (1 + 0.5 * (math.clamp(level, 1, Catalog.MAX_LEVEL) - 1))
end

--[[
	획득을 프로필의 trainees 맵에 반영한다.
	반환: "new" | "copy" | "levelup", 현재 레벨
]]
function Catalog.add(trainees: { [string]: { level: number, copies: number } }, id: string): (string, number)
	assert(byId[id], "unknown trainee " .. id)
	local entry = trainees[id]
	if entry == nil then
		trainees[id] = { level = 1, copies = 0 }
		return "new", 1
	end
	if entry.level >= Catalog.MAX_LEVEL then
		return "copy", entry.level
	end
	entry.copies += 1
	local need = Catalog.COPIES_FOR_LEVEL[entry.level]
	if need and entry.copies >= need then
		entry.copies -= need
		entry.level += 1
		return "levelup", entry.level
	end
	return "copy", entry.level
end

return table.freeze(Catalog)
