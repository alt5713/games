--[[
	점프 물리(순수 계산, Roblox API 없음).
	Roblox 기본 중력 196.2, 이동 속도 18, 점프력 55 기준으로 한 번 점프에 갈 수 있는 거리·높이를 계산한다.
	코스 검사(tests/run.luau)와 패드 세기 설정이 같은 값을 쓴다.
]]

local Physics = {}

Physics.GRAVITY = 196.2
Physics.WALK_SPEED = 18
Physics.JUMP_POWER = 55
Physics.JUMP_PAD_POWER = 85 -- 점프 패드를 밟으면 위로 이 속도
Physics.SPEED_PAD_SPEED = 32 -- 속도 패드를 밟으면 잠깐 이 이동 속도
Physics.SPEED_PAD_SECONDS = 2.5
Physics.MARGIN = 1.2 -- 갈 수 있는 거리/높이가 필요한 값의 1.2배 이상(여유 20%)

-- 위로 vy 속도로 뛰었을 때 가장 높이 올라가는 높이
function Physics.maxHeight(vy: number): number
	return vy * vy / (2 * Physics.GRAVITY)
end

-- rise 만큼 높은(음수면 낮은) 곳에 내려앉을 때까지 걸리는 시간. 닿을 수 없으면 nil.
function Physics.airTime(vy: number, rise: number): number?
	local g = Physics.GRAVITY
	local d = vy * vy - 2 * g * rise
	if d < 0 then
		return nil
	end
	return (vy + math.sqrt(d)) / g
end

-- 수평 속도 v, 위 속도 vy 로 rise 높이에 내려앉을 때 갈 수 있는 수평 거리
function Physics.reach(v: number, vy: number, rise: number): number
	local t = Physics.airTime(vy, rise)
	return if t then v * t else 0
end

--[[
	점프 하나가 얼마나 빠듯한지(0 = 아주 쉬움, 1 = 딱 한계).
	간격(가장자리 사이 수평 거리)과 높이 차 중 더 빠듯한 쪽.
]]
function Physics.tightness(gap: number, rise: number, v: number?, vy: number?): number
	local speed = v or Physics.WALK_SPEED
	local up = vy or Physics.JUMP_POWER
	local reach = Physics.reach(speed, up, rise)
	if reach <= 0 then
		return math.huge
	end
	local byGap = math.max(gap, 0) / reach
	local byRise = math.max(rise, 0) / Physics.maxHeight(up)
	return math.max(byGap, byRise)
end

-- 여유 20% 이상인 빠듯함 상한
Physics.LIMIT = 1 / Physics.MARGIN

return Physics
