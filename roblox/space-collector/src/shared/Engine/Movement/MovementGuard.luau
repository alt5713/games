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

return MovementGuard
