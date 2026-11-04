--!strict
--[[
	스태미나(기력) 게이지. 시간은 밖에서 넣는다(서버 os.clock, 테스트는 숫자).
	  - 행동은 기력이 0보다 크면 할 수 있고, 비용만큼 줄되 0 아래로는 안 내려간다(아이 친화 규칙).
	  - 마지막 소모 뒤 REGEN_DELAY 가 지나야 다시 찬다. 가드 중에는 느리게 찬다.
]]

local Tuning = require(script.Parent.Parent.Game.Config.Tuning)

export type Stamina = {
	value: number,
	max: number,
	lastSpend: number,
	updatedAt: number,
}

local Stamina = {}

function Stamina.new(max: number, now: number): Stamina
	return { value = max, max = max, lastSpend = -math.huge, updatedAt = now }
end

-- now 까지 회복을 반영한다. guarding 이면 느리게.
function Stamina.update(self: Stamina, now: number, guarding: boolean?)
	local dt = now - self.updatedAt
	self.updatedAt = now
	if dt <= 0 then
		return
	end
	local regenFrom = self.lastSpend + Tuning.STAMINA_REGEN_DELAY
	local effective = math.min(dt, now - regenFrom)
	if effective <= 0 then
		return
	end
	local rate = Tuning.STAMINA_REGEN * (if guarding then Tuning.STAMINA_GUARD_REGEN_SCALE else 1)
	self.value = math.min(self.max, self.value + effective * rate)
end

function Stamina.canSpend(self: Stamina): boolean
	return self.value > 0
end

-- 비용을 쓴다. 기력이 0 이면 실패.
function Stamina.spend(self: Stamina, cost: number, now: number): boolean
	if self.value <= 0 then
		return false
	end
	self.value = math.max(0, self.value - cost)
	self.lastSpend = now
	return true
end

-- 막기처럼 "모자라면 깨지는" 소모. 반환: 다 낼 수 있었는지
function Stamina.drain(self: Stamina, cost: number, now: number): boolean
	local enough = self.value >= cost
	self.value = math.max(0, self.value - cost)
	self.lastSpend = now
	return enough
end

function Stamina.setMax(self: Stamina, max: number)
	self.max = max
	self.value = math.min(self.value, max)
end

function Stamina.refill(self: Stamina)
	self.value = self.max
end

return Stamina
