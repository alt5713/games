--!strict
--[[
	화물칸. 아이템 id 별 개수와 차지량(used)을 들고 있다.
	용량(capacity)은 배·업그레이드·패스로 계산된 값을 매번 넘겨받는다(저장하지 않음).
	화물은 프로필에 저장되므로 나갔다 와도 사라지지 않는다(아동 대상: 손실 없음).
]]

local Types = require(script.Parent.Parent.Types)

type Cargo = Types.Cargo
type ItemDef = Types.ItemDef

local Cargo = {}

function Cargo.new(): Cargo
	return { items = {}, used = 0 }
end

function Cargo.canFit(cargo: Cargo, weight: number, capacity: number): boolean
	return weight > 0 and cargo.used + weight <= capacity
end

function Cargo.isFull(cargo: Cargo, capacity: number, smallestWeight: number?): boolean
	return cargo.used + (smallestWeight or 1) > capacity
end

function Cargo.add(cargo: Cargo, item: ItemDef, capacity: number, count: number?): boolean
	local n = count or 1
	if n < 1 or n % 1 ~= 0 then
		return false
	end
	local weight = item.weight * n
	if not Cargo.canFit(cargo, weight, capacity) then
		return false
	end
	cargo.items[item.id] = (cargo.items[item.id] or 0) + n
	cargo.used += weight
	return true
end

-- 지정한 아이템을 최대 count 개 내린다. 반환: 실제로 내린 개수(C 확장: 품목별 판매·계약 화물)
function Cargo.remove(cargo: Cargo, item: ItemDef, count: number): number
	local have = cargo.items[item.id] or 0
	local n = math.min(have, math.floor(math.max(0, count)))
	if n <= 0 then
		return 0
	end
	local left = have - n
	if left > 0 then
		cargo.items[item.id] = left
	else
		cargo.items[item.id] = nil
	end
	cargo.used = math.max(0, cargo.used - item.weight * n)
	return n
end

function Cargo.count(cargo: Cargo, itemId: string): number
	return cargo.items[itemId] or 0
end

-- 화물을 비우고 비우기 전 내용을 돌려준다.
function Cargo.clear(cargo: Cargo): { [string]: number }
	local items = cargo.items
	cargo.items = {}
	cargo.used = 0
	return items
end

-- 카탈로그에 없는 아이템을 버리고 used 를 다시 계산한다(로드 시 무결성 보정).
function Cargo.normalize(cargo: Cargo, catalog: { [string]: ItemDef })
	local used = 0
	for itemId, count in cargo.items do
		local def = catalog[itemId]
		if def == nil or type(count) ~= "number" or count <= 0 or count % 1 ~= 0 then
			cargo.items[itemId] = nil
		else
			used += def.weight * count
		end
	end
	cargo.used = used
end

function Cargo.fillRatio(cargo: Cargo, capacity: number): number
	if capacity <= 0 then
		return 1
	end
	return math.clamp(cargo.used / capacity, 0, 1)
end

return Cargo
