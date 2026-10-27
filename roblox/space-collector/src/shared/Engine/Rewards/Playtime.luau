--!strict
--[[
	오늘의 비행 시간 목표. 하루에 goalSeconds(예: 10분) 이상 플레이하면 보상 상자 1회.
	Creator Rewards 일일 참여 조건(그날 10분 이상)과 같은 길이로 맞춰 재방문 루프를 만든다.
	시간은 서버 틱으로만 쌓는다.
]]

export type State = { day: number, seconds: number, claimed: boolean }

local Playtime = {}

function Playtime.newState(): State
	return { day = -1, seconds = 0, claimed = false }
end

function Playtime.tick(state: State, today: number, dt: number)
	if state.day ~= today then
		state.day = today
		state.seconds = 0
		state.claimed = false
	end
	state.seconds += math.clamp(dt, 0, 60)
end

function Playtime.canClaim(state: State, today: number, goalSeconds: number): boolean
	return state.day == today and not state.claimed and state.seconds >= goalSeconds
end

function Playtime.claim(state: State, today: number, goalSeconds: number): boolean
	if not Playtime.canClaim(state, today, goalSeconds) then
		return false
	end
	state.claimed = true
	return true
end

return Playtime
