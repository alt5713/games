--!strict
-- 진화: 같은 종류의 중복 유닛(미장착, 미진화)을 소모하고 보석을 내 진화형으로 바꾼다. 조건 수치는 예시 데이터.

local Inventory = require(script.Parent.Inventory)
local UnitDefs = require(script.Parent.Parent.Units.UnitDefs)

local Evolution = {}

Evolution.requirements = {
	common = { dupes = 2, gems = 100 },
	rare = { dupes = 2, gems = 250 },
	epic = { dupes = 3, gems = 600 },
	legendary = { dupes = 3, gems = 1500 },
} :: { [string]: { dupes: number, gems: number } }

function Evolution.requirementFor(defId: string): { dupes: number, gems: number }?
	local def = UnitDefs.byId[defId]
	return def and Evolution.requirements[def.rarity]
end

function Evolution.canEvolve(data: any, uid: any): (boolean, string?)
	if type(uid) ~= "string" then
		return false, "bad_unit"
	end
	local unit = data.units[uid]
	if not unit then
		return false, "bad_unit"
	end
	if unit.evolved then
		return false, "already_evolved"
	end
	local req = Evolution.requirementFor(unit.defId)
	if not req then
		return false, "bad_unit"
	end
	if #Inventory.duplicates(data, uid) < req.dupes then
		return false, "need_dupes"
	end
	if data.gems < req.gems then
		return false, "not_enough"
	end
	return true, nil
end

function Evolution.evolve(data: any, uid: any): (boolean, string?)
	local ok, reason = Evolution.canEvolve(data, uid)
	if not ok then
		return false, reason
	end
	local unit = data.units[uid]
	local req = Evolution.requirements[UnitDefs.byId[unit.defId].rarity]
	local dupes = Inventory.duplicates(data, uid)
	for i = 1, req.dupes do
		Inventory.removeUnit(data, dupes[i])
	end
	data.gems -= req.gems
	unit.evolved = true
	return true, nil
end

return Evolution
