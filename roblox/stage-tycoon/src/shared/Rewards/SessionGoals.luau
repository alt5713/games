--!strict
--[[
	세션 목표: 한 번 접속해서 머문 시간에 따라 자동 지급되는 소소한 보너스(예시 데이터).
	체류 시간·일일 참여를 늘려 Creator Rewards 지표에 도움이 되도록 설계했다. 접속할 때마다 초기화된다.
]]

local SessionGoals = {}

-- seconds: 접속 후 경과 시간, minutes: 보상 = 초당 팬 × minutes분 (최소 minimum)
-- 품질 Phase 4: 15·30·60분 보너스가 생산 5·10·20분치라 첫 리버스를 15분 지점에서 한 번에 열어 버렸다 →
-- 3·4·6분치로 줄여 "소소한 보너스"로 되돌림(첫 리버스 20~30분 목표, BalanceSim).
SessionGoals.MILESTONES = {
	{ seconds = 5 * 60, minutes = 2, minimum = 100 },
	{ seconds = 15 * 60, minutes = 3, minimum = 300 },
	{ seconds = 30 * 60, minutes = 4, minimum = 800 },
	{ seconds = 60 * 60, minutes = 6, minimum = 2000 },
}

-- 이번에 새로 달성한 목표 인덱스 목록 (claimed 는 { [index] = true } 이며 갱신된다)
function SessionGoals.due(elapsed: number, claimed: { [number]: boolean }): { number }
	local due = {}
	for index, goal in SessionGoals.MILESTONES do
		if elapsed >= goal.seconds and not claimed[index] then
			claimed[index] = true
			table.insert(due, index)
		end
	end
	return due
end

function SessionGoals.reward(index: number, perSecond: number): number
	local goal = SessionGoals.MILESTONES[index]
	if goal == nil then
		return 0
	end
	return math.max(goal.minimum, math.floor(perSecond * 60 * goal.minutes))
end

-- 다음 목표까지 남은 시간(초). 모두 달성했으면 nil
function SessionGoals.nextIn(elapsed: number): number?
	for _, goal in SessionGoals.MILESTONES do
		if elapsed < goal.seconds then
			return goal.seconds - elapsed
		end
	end
	return nil
end

export type GoalRow = { index: number, minutes: number, reward: number, done: boolean, remaining: number }

-- 퀘스트 창 표시용(품질 Phase 5): 목표별 분·보상·달성 여부·남은 초
function SessionGoals.view(elapsed: number, claimed: { [number]: boolean }, perSecond: number): { GoalRow }
	local rows: { GoalRow } = {}
	for index, goal in SessionGoals.MILESTONES do
		table.insert(rows, {
			index = index,
			minutes = goal.seconds // 60,
			reward = SessionGoals.reward(index, perSecond),
			done = claimed[index] == true or elapsed >= goal.seconds,
			remaining = math.max(0, math.ceil(goal.seconds - elapsed)),
		})
	end
	return rows
end

return SessionGoals
