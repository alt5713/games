--!strict
--[[
	별광맥 항로 — 화물 15종 (모든 수치는 예시 데이터).
	  광석 8종(채굴, 희귀도 5단계) / 교역품 3종(정거장에서 사고팖) / 계약 화물 4종(판매 불가)
	value: 기본 시세(정거장 배율·수급·이벤트가 곱해진다). weight: 화물칸 차지량.
	tier 는 엔진 Suction(수거) 판정용이며 조각은 모두 1(누구나 수거 가능). 채굴 난도는 노드 단단함이 정한다.
	모양은 매끈한 구·정육면체·원기둥·쐐기만 쓴다(돌기 있는 블록 모양 금지).
]]

local GameTypes = require(script.Parent.Parent.GameTypes)
local Types = require(script.Parent.Parent.Parent.Engine.Types)

type ItemDef = GameTypes.ItemDef

local function ore(
	id: string,
	rarity: GameTypes.Rarity,
	zones: { string },
	weight: number,
	value: number,
	shape: Types.Shape,
	color: { number }
): ItemDef
	return {
		id = id,
		nameKey = "item." .. id,
		zones = zones,
		tier = 1,
		weight = weight,
		value = value,
		spawnWeight = 0, -- 자연 생성 없음: 노드를 깨야 나온다
		pullTime = 0.15,
		shape = shape,
		size = 1.4 + weight * 0.3,
		color = color,
		rare = rarity ~= "common" and rarity ~= "uncommon",
		rarity = rarity,
		kind = "ore",
	}
end

local function good(id: string, weight: number, value: number, color: { number }): ItemDef
	return {
		id = id,
		nameKey = "item." .. id,
		zones = {},
		tier = 1,
		weight = weight,
		value = value,
		spawnWeight = 0,
		pullTime = 0.15,
		shape = "Block",
		size = 2,
		color = color,
		rarity = "common",
		kind = "good",
	}
end

local function crate(id: string, weight: number, color: { number }): ItemDef
	return {
		id = id,
		nameKey = "item." .. id,
		zones = {},
		tier = 1,
		weight = weight,
		value = 0,
		spawnWeight = 0,
		pullTime = 0.15,
		shape = "Block",
		size = 2,
		color = color,
		rarity = "common",
		kind = "contract",
	}
end

local list: { ItemDef } = {
	-- 광석
	ore("iron_ore", "common", { "anchor", "sunset", "abyss" }, 1, 4, "Ball", { 150, 150, 160 }),
	ore("blue_crystal", "common", { "anchor", "sunset", "abyss" }, 1, 7, "Wedge", { 90, 170, 255 }),
	ore("sunset_copper", "uncommon", { "anchor", "sunset" }, 2, 16, "Ball", { 230, 130, 70 }),
	ore("frost_ice", "uncommon", { "sunset", "abyss" }, 1, 12, "Block", { 200, 240, 255 }),
	ore("star_amber", "rare", { "sunset", "abyss" }, 2, 40, "Ball", { 255, 190, 60 }),
	ore("rainbow_opal", "rare", { "anchor", "sunset", "abyss" }, 1, 55, "Wedge", { 210, 160, 255 }),
	ore("meteor_gold", "epic", { "sunset", "abyss" }, 3, 130, "Block", { 255, 215, 90 }),
	ore("void_pearl", "legendary", { "abyss" }, 2, 380, "Ball", { 120, 80, 200 }),
	-- 교역품
	good("supply_tea", 2, 30, { 170, 220, 120 }),
	good("repair_parts", 3, 55, { 160, 170, 190 }),
	good("star_cell", 2, 95, { 120, 230, 255 }),
	-- 계약 화물
	crate("crate_letter", 1, { 250, 240, 200 }),
	crate("crate_medicine", 2, { 255, 120, 130 }),
	crate("crate_seed", 2, { 120, 200, 120 }),
	crate("crate_beacon", 3, { 255, 230, 120 }),
}

local byId: { [string]: ItemDef } = {}
local ores: { ItemDef } = {}
local goods: { ItemDef } = {}
for _, def in list do
	assert(byId[def.id] == nil, "duplicate item " .. def.id)
	byId[def.id] = table.freeze(def)
	if def.kind == "ore" then
		table.insert(ores, def)
	elseif def.kind == "good" then
		table.insert(goods, def)
	end
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	ores = table.freeze(ores),
	goods = table.freeze(goods),
	RARITY_ORDER = table.freeze({ "common", "uncommon", "rare", "epic", "legendary" }),
})
