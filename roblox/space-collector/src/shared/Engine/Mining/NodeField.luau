--!strict
--[[
	[C 확장 구현] 한 채굴 장소(소행성대·행성 궤도)의 노드 자리들과 리스폰.

	장소마다 slotCount 개의 자리가 있고, 빈 자리는 respawnAt 이 지나면 가중치(희귀도)로 고른
	노드가 새로 생긴다. 새로 생길 때마다 key 가 바뀌어(세대 번호) 예전 노드를 노린 요청이 새 노드에
	잘못 적용되지 않는다. 난수는 주입(roll)해서 서버는 Random, 테스트는 고정 시드를 쓴다.
]]

export type Weight = { nodeId: string, weight: number }

export type Slot = {
	index: number,
	key: string,
	nodeId: string?,
	respawnAt: number,
	generation: number,
}

export type Field = {
	siteId: string,
	slots: { Slot },
	weights: { Weight },
}

local NodeField = {}

function NodeField.new(siteId: string, slotCount: number, weights: { Weight }): Field
	local slots = {}
	for index = 1, slotCount do
		slots[index] = { index = index, key = "", nodeId = nil, respawnAt = 0, generation = 0 }
	end
	return { siteId = siteId, slots = slots, weights = weights }
end

-- 가중치로 노드 하나 고르기. roll 은 [0, 1)
function NodeField.pick(weights: { Weight }, roll: () -> number): string?
	local total = 0
	for _, entry in weights do
		total += math.max(0, entry.weight)
	end
	if total <= 0 then
		return nil
	end
	local r = roll() * total
	for _, entry in weights do
		r -= math.max(0, entry.weight)
		if r < 0 then
			return entry.nodeId
		end
	end
	return weights[#weights].nodeId
end

-- 빈 자리 중 때가 된 곳을 채운다. 반환: 새로 생긴 자리 목록
function NodeField.fill(field: Field, now: number, roll: () -> number, weights: { Weight }?): { Slot }
	local spawned = {}
	for _, slot in field.slots do
		if slot.nodeId == nil and slot.respawnAt <= now then
			local nodeId = NodeField.pick(weights or field.weights, roll)
			if nodeId then
				slot.generation += 1
				slot.nodeId = nodeId
				slot.key = ("%s:%d:%d"):format(field.siteId, slot.index, slot.generation)
				table.insert(spawned, slot)
			end
		end
	end
	return spawned
end

function NodeField.get(field: Field, key: string): Slot?
	for _, slot in field.slots do
		if slot.nodeId ~= nil and slot.key == key then
			return slot
		end
	end
	return nil
end

-- 노드를 깨서 비운다. 반환: 깨진 노드 id(없거나 이미 깨졌으면 nil)
function NodeField.breakSlot(field: Field, key: string, now: number, respawnSeconds: number): string?
	local slot = NodeField.get(field, key)
	if slot == nil then
		return nil
	end
	local nodeId = slot.nodeId
	slot.nodeId = nil
	slot.respawnAt = now + math.max(0, respawnSeconds)
	return nodeId
end

function NodeField.aliveCount(field: Field): number
	local n = 0
	for _, slot in field.slots do
		if slot.nodeId ~= nil then
			n += 1
		end
	end
	return n
end

return NodeField
