--!strict
--[[
	빈 플롯(공터) 배정기. 순수 로직이라 서버·테스트 양쪽에서 쓴다.
	가장 낮은 번호의 빈 슬롯을 주고, 같은 유저가 다시 요청하면 기존 슬롯을 돌려준다.
]]

export type PlotAllocator = {
	slotCount: number,
	owners: { [number]: number },
	byUser: { [number]: number },
}

local PlotAllocator = {}

function PlotAllocator.new(slotCount: number): PlotAllocator
	assert(slotCount > 0 and slotCount % 1 == 0, "slotCount must be a positive integer")
	return {
		slotCount = slotCount,
		owners = {},
		byUser = {},
	}
end

-- 배정된 슬롯 번호를 돌려준다. 꽉 차 있으면 nil.
function PlotAllocator.claim(self: PlotAllocator, userId: number): number?
	local existing = self.byUser[userId]
	if existing ~= nil then
		return existing
	end
	for slot = 1, self.slotCount do
		if self.owners[slot] == nil then
			self.owners[slot] = userId
			self.byUser[userId] = slot
			return slot
		end
	end
	return nil
end

function PlotAllocator.release(self: PlotAllocator, userId: number): number?
	local slot = self.byUser[userId]
	if slot == nil then
		return nil
	end
	self.byUser[userId] = nil
	self.owners[slot] = nil
	return slot
end

function PlotAllocator.ownerOf(self: PlotAllocator, slot: number): number?
	return self.owners[slot]
end

function PlotAllocator.slotOf(self: PlotAllocator, userId: number): number?
	return self.byUser[userId]
end

function PlotAllocator.freeCount(self: PlotAllocator): number
	local used = 0
	for _ in self.owners do
		used += 1
	end
	return self.slotCount - used
end

return PlotAllocator
