--!strict
--[[
	일일 출석 보상 (수치는 예시 데이터). 날짜 경계는 UTC 자정.
	연속 출석이면 streak +1, 하루라도 빠지면 1부터 다시. 7일 주기로 보상이 커진다.
	보상 = max(BASE × 일차, 초당 팬 × MINUTES_PER_DAY분 × 일차) (7일차는 ×DAY7_BONUS)
]]

local Economy = require(script.Parent.Parent.Config.Economy)

local DailyLogin = {}

DailyLogin.CYCLE = Economy.DAILY.cycle
DailyLogin.BASE = Economy.DAILY.base
DailyLogin.MINUTES_PER_DAY = Economy.DAILY.minutesPerDay
DailyLogin.DAY7_BONUS = Economy.DAILY.day7Bonus

export type DailyState = { lastClaimDay: number, streak: number }

function DailyLogin.dayIndex(unix: number): number
	return unix // 86400
end

function DailyLogin.canClaim(state: DailyState, now: number): boolean
	return DailyLogin.dayIndex(now) > state.lastClaimDay
end

-- 오늘 받으면 몇 번째 연속 출석인지 (상태는 바꾸지 않음)
function DailyLogin.nextStreak(state: DailyState, now: number): number
	local today = DailyLogin.dayIndex(now)
	if state.lastClaimDay == today then
		return state.streak
	end
	if state.lastClaimDay == today - 1 then
		return state.streak + 1
	end
	return 1
end

function DailyLogin.cycleDay(streak: number): number
	return ((math.max(streak, 1) - 1) % DailyLogin.CYCLE) + 1
end

function DailyLogin.reward(cycleDay: number, perSecond: number): number
	local amount = math.max(
		DailyLogin.BASE * cycleDay,
		math.floor(perSecond * 60 * DailyLogin.MINUTES_PER_DAY * cycleDay)
	)
	if cycleDay == DailyLogin.CYCLE then
		amount *= DailyLogin.DAY7_BONUS
	end
	return amount
end

-- 수령 처리. 반환: 성공 여부, 주기 내 일차, 보상
function DailyLogin.claim(state: DailyState, now: number, perSecond: number): (boolean, number, number)
	if not DailyLogin.canClaim(state, now) then
		return false, DailyLogin.cycleDay(state.streak), 0
	end
	local streak = DailyLogin.nextStreak(state, now)
	state.streak = streak
	state.lastClaimDay = DailyLogin.dayIndex(now)
	local day = DailyLogin.cycleDay(streak)
	return true, day, DailyLogin.reward(day, perSecond)
end

return DailyLogin
