--!strict
--[[
	드로퍼 → 컨베이어 → 수집기 경제 모델.

	- 드로퍼는 interval 초마다 value 짜리 티켓 1장을 떨어뜨린다.
	- 소유한 컨베이어·업그레이드의 multiplier 는 모두 곱해져 티켓 가치에 적용된다.
	- external 은 리버스·게임 패스·프리미엄·합동 공연 등 바깥 배수의 곱이다.

	step() 은 이산(틱) 시뮬레이션으로 실제 떨어진 티켓 수를 돌려주고,
	perSecond() 는 같은 모델의 연속 근사(UI 표시·오프라인 보상용)다.
]]

local Buildings = require(script.Parent.Parent.Config.Buildings)
local Economy = require(script.Parent.Parent.Config.Economy)

local Income = {}

-- 수집기에 쌓일 수 있는 최대 시간(초). 자동 수집 패스가 없으면 이만큼만 쌓인다.
Income.COLLECTOR_CAP_SECONDS = Economy.COLLECTOR.capSeconds
Income.MIN_COLLECTOR_CAP = Economy.COLLECTOR.minCap

function Income.lineMultiplier(owned: { [string]: boolean }): number
	local multiplier = 1
	for id in owned do
		local building = Buildings.get(id)
		if building and (building.kind == "conveyor" or building.kind == "upgrade") then
			multiplier *= building.multiplier or 1
		end
	end
	return multiplier
end

function Income.basePerSecond(owned: { [string]: boolean }): number
	local total = 0
	for id in owned do
		local building = Buildings.get(id)
		if building and building.kind == "dropper" then
			total += (building.value or 0) / (building.interval or 1)
		end
	end
	return total
end

function Income.perSecond(owned: { [string]: boolean }, external: number?): number
	return Income.basePerSecond(owned) * Income.lineMultiplier(owned) * (external or 1)
end

export type StepResult = {
	earned: number,
	drops: { [string]: number },
}

--[[
	dt 초 동안 시뮬레이션한다. timers 는 드로퍼별 누적 시간이며 제자리에서 갱신된다.
]]
function Income.step(
	owned: { [string]: boolean },
	timers: { [string]: number },
	dt: number,
	external: number?
): StepResult
	assert(dt >= 0, "dt must be non-negative")
	local lineMult = Income.lineMultiplier(owned) * (external or 1)
	local earned = 0
	local drops = {}
	for id in owned do
		local building = Buildings.get(id)
		if building and building.kind == "dropper" then
			local interval = building.interval or 1
			local acc = (timers[id] or 0) + dt
			local count = acc // interval
			timers[id] = acc - count * interval
			if count > 0 then
				drops[id] = count
				earned += count * (building.value or 0) * lineMult
			end
		end
	end
	return { earned = earned, drops = drops }
end

function Income.collectorCap(perSecond: number): number
	return math.max(Income.MIN_COLLECTOR_CAP, perSecond * Income.COLLECTOR_CAP_SECONDS)
end

-- 수집기에 금액을 더하고 상한을 적용한다. 반환: 새 pending, 넘쳐서 버려진 양
function Income.addToCollector(pending: number, amount: number, cap: number): (number, number)
	local total = pending + amount
	if total > cap then
		return math.max(pending, cap), total - math.max(pending, cap)
	end
	return total, 0
end

return Income
