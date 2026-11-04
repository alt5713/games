--!strict
--[[
	일일 접속 보상(연속 출석). 하루(UTC) 한 번. 어제 받았으면 연속 +1, 하루 이상 빠지면 1일차부터.
	보상 표 길이를 넘으면 1일차부터 다시 돈다.
]]

export type State = { lastClaimDay: number, streak: number }

export type Reward = { credits: number, boostMinutes: number? }

local DailyReward = {}

function DailyReward.newState(): State
	return { lastClaimDay = -1, streak = 0 }
end

function DailyReward.canClaim(state: State, today: number): boolean
	return state.lastClaimDay < today
end

-- 오늘 받으면 몇 번째 날이 되는지
function DailyReward.nextStreak(state: State, today: number): number
	if state.lastClaimDay == today - 1 then
		return state.streak + 1
	elseif state.lastClaimDay == today then
		return state.streak
	end
	return 1
end

function DailyReward.rewardFor(streak: number, table_: { Reward }): Reward
	local index = ((math.max(1, streak) - 1) % #table_) + 1
	return table_[index]
end

-- 반환: 보상(받을 수 없으면 nil), 새 연속 일수
function DailyReward.claim(state: State, today: number, table_: { Reward }): (Reward?, number)
	if not DailyReward.canClaim(state, today) then
		return nil, state.streak
	end
	local streak = DailyReward.nextStreak(state, today)
	state.streak = streak
	state.lastClaimDay = today
	return DailyReward.rewardFor(streak, table_), streak
end

return DailyReward
