--!strict
-- 인벤토리 / 로드아웃 조작. 모두 Profile.Data 를 직접 수정하며 (ok, reason) 반환.

local UnitDefs = require(script.Parent.Parent.Units.UnitDefs)

local Inventory = {}

Inventory.BASE_SLOTS = 4 -- 모든 플레이어 동일 (유료로 늘리지 않는다)
Inventory.MAX_UNITS = 300 -- 인벤토리 상한 (데이터 크기 보호)
Inventory.PRESET_COUNT = 3 -- 로드아웃 프리셋 (편의 게임 패스)

function Inventory.slotCount(): number
	return Inventory.BASE_SLOTS
end

-- 현재 로드아웃을 프리셋 index 에 저장
function Inventory.savePreset(data: any, index: any): (boolean, string?)
	if
		type(index) ~= "number"
		or index ~= math.floor(index)
		or index < 1
		or index > Inventory.PRESET_COUNT
	then
		return false, "bad_preset"
	end
	data.presets[index] = table.clone(data.loadout)
	return true, nil
end

-- 프리셋 불러오기: 지금도 가지고 있는 유닛만, 같은 종류 중복 없이, 슬롯 수 이내로
function Inventory.loadPreset(data: any, index: any): (boolean, string?)
	if
		type(index) ~= "number"
		or index ~= math.floor(index)
		or index < 1
		or index > Inventory.PRESET_COUNT
	then
		return false, "bad_preset"
	end
	local preset = data.presets[index]
	if type(preset) ~= "table" then
		return false, "empty_preset"
	end
	local loadout, seen = {}, {}
	for _, uid in preset do
		local u = data.units[uid]
		if u and not seen[u.defId] and #loadout < Inventory.slotCount() then
			seen[u.defId] = true
			table.insert(loadout, uid)
		end
	end
	if #loadout == 0 then
		return false, "empty_preset"
	end
	data.loadout = loadout
	return true, nil
end

function Inventory.count(data: any): number
	local n = 0
	for _ in data.units do
		n += 1
	end
	return n
end

function Inventory.addUnit(data: any, defId: string, now: number?): (string?, string?)
	if not UnitDefs.byId[defId] then
		return nil, "bad_unit"
	end
	if Inventory.count(data) >= Inventory.MAX_UNITS then
		return nil, "inventory_full"
	end
	local uid = "u" .. data.nextUid
	data.nextUid += 1
	data.units[uid] = { defId = defId, evolved = false, obtainedAt = now or 0 }
	return uid, nil
end

function Inventory.removeUnit(data: any, uid: string)
	data.units[uid] = nil
	local i = table.find(data.loadout, uid)
	if i then
		table.remove(data.loadout, i)
	end
end

-- 슬롯에 장착. 같은 종류 유닛은 로드아웃에 하나만.
function Inventory.equip(data: any, uid: any, slot: any, slotCount: number): (boolean, string?)
	if type(uid) ~= "string" or data.units[uid] == nil then
		return false, "bad_unit"
	end
	if type(slot) ~= "number" or slot ~= math.floor(slot) or slot < 1 or slot > slotCount then
		return false, "bad_slot"
	end
	local defId = data.units[uid].defId
	local loadout = data.loadout
	-- 기존 위치에서 제거
	local existing = table.find(loadout, uid)
	if existing then
		table.remove(loadout, existing)
	end
	for i = #loadout, 1, -1 do
		local other = data.units[loadout[i]]
		if other == nil or other.defId == defId then
			table.remove(loadout, i)
		end
	end
	local index = math.min(slot, #loadout + 1)
	table.insert(loadout, index, uid)
	while #loadout > slotCount do
		table.remove(loadout)
	end
	return true, nil
end

function Inventory.unequip(data: any, uid: any): boolean
	local i = table.find(data.loadout, uid)
	if i and #data.loadout > 1 then
		table.remove(data.loadout, i)
		return true
	end
	return false
end

-- 매치에 넘길 로드아웃 (슬롯 수 제한 적용)
function Inventory.loadoutEntries(data: any, slotCount: number): { { defId: string, evolved: boolean } }
	local out = {}
	for i, uid in data.loadout do
		if i > slotCount then
			break
		end
		local u = data.units[uid]
		if u and UnitDefs.byId[u.defId] then
			table.insert(out, { defId = u.defId, evolved = u.evolved })
		end
	end
	if #out == 0 then
		table.insert(out, { defId = "kick_drummer", evolved = false })
	end
	return out
end

-- 같은 종류(진화 안 됨, 지정 uid 제외, 미장착) 중복 유닛 uid 목록
function Inventory.duplicates(data: any, uid: string): { string }
	local target = data.units[uid]
	local out = {}
	if not target then
		return out
	end
	for otherUid, u in data.units do
		if
			otherUid ~= uid
			and u.defId == target.defId
			and not u.evolved
			and not table.find(data.loadout, otherUid)
		then
			table.insert(out, otherUid)
		end
	end
	table.sort(out)
	return out
end

return Inventory
