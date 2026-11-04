--!strict
--[[
	이동 검증(서버). 배의 물리는 반응성을 위해 조종하는 클라이언트가 소유하지만,
	서버는 주기적으로 위치를 보고 최대 속도보다 너무 빨리 움직였는지 확인한다.
	위반이 쌓이면 마지막 정상 위치로 되돌린다(rubber band). 서버가 직접 옮긴 경우(워프)는
	grace 로 잠깐 검사를 쉰다.
]]

export type Tracker = {
	strikes: number,
	graceUntil: number,
}

export type Verdict = "ok" | "suspicious" | "reset" | "grace"

local MovementGuard = {}

MovementGuard.TOLERANCE = 1.6 -- 허용 배율(지연·물리 튐 여유)
MovementGuard.SLACK = 12 -- 고정 여유 거리
MovementGuard.STRIKES_TO_RESET = 3
-- observeStrict: 유예 중에도 이 배율을 넘는 이동(유예 악용 순간이동)은 바로 되돌린다
MovementGuard.GRACE_MULTIPLIER = 3
MovementGuard.GRACE_SLACK = 40

function MovementGuard.new(): Tracker
	return { strikes = 0, graceUntil = 0 }
end

function MovementGuard.grant(tracker: Tracker, now: number, seconds: number)
	tracker.graceUntil = math.max(tracker.graceUntil, now + seconds)
	tracker.strikes = 0
end

function MovementGuard.maxDistance(maxSpeed: number, dt: number): number
	return maxSpeed * math.max(dt, 0) * MovementGuard.TOLERANCE + MovementGuard.SLACK
end

function MovementGuard.observe(
	tracker: Tracker,
	distance: number,
	dt: number,
	maxSpeed: number,
	now: number
): Verdict
	if now < tracker.graceUntil then
		return "grace"
	end
	if distance ~= distance or distance > MovementGuard.maxDistance(maxSpeed, dt) then
		tracker.strikes += 1
		if tracker.strikes >= MovementGuard.STRIKES_TO_RESET then
			tracker.strikes = 0
			return "reset"
		end
		return "suspicious"
	end
	tracker.strikes = math.max(0, tracker.strikes - 1)
	return "ok"
end

-- 한 번의 관찰이 정상 범위인지(판매·흡입 직전 즉석 확인용, 상태를 바꾸지 않음)
function MovementGuard.isPlausible(distance: number, dt: number, maxSpeed: number): boolean
	return distance == distance and distance <= MovementGuard.maxDistance(maxSpeed, dt)
end

--[[
	observe 와 같지만 유예(grace) 중에도 상한을 둔다. 서버가 배를 옮길 때 기준 위치도 함께 옮기는
	게임(A·C 의 placeAt)은 유예 중 큰 거리가 나올 일이 없으므로, 그런 이동은 유예를 악용한 순간이동이다.
	(observe 는 기존 동작 그대로 둔다: 유예 중에는 거리를 보지 않는다)
]]
function MovementGuard.observeStrict(
	tracker: Tracker,
	distance: number,
	dt: number,
	maxSpeed: number,
	now: number
): Verdict
	if now < tracker.graceUntil then
		local cap = MovementGuard.maxDistance(maxSpeed, dt) * MovementGuard.GRACE_MULTIPLIER
			+ MovementGuard.GRACE_SLACK
		if distance ~= distance or distance > cap then
			tracker.strikes = 0
			tracker.graceUntil = 0
			return "reset"
		end
		return "grace"
	end
	return MovementGuard.observe(tracker, distance, dt, maxSpeed, now)
end

return MovementGuard
