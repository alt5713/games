--!strict
--[[
	첫 세션 튜토리얼 3단계 (보상은 예시 데이터).
	  1. build   : 건설 패드에서 첫 건물 짓기
	  2. collect : 수집기에서 팬 모으기
	  3. show    : 첫 연습생(무료) 뽑고 공연 열기
	현재 단계에 맞는 행동만 진행으로 인정한다(순서 고정). 진행 상태는 프로필 tutorial = { step, done } 에 저장된다.
]]

local Tutorial = {}

export type State = { step: number, done: boolean }
export type Step = { id: string, textKey: string, reward: number }

Tutorial.STEPS = table.freeze({
	{ id = "build", textKey = "tut.build", reward = 20 },
	{ id = "collect", textKey = "tut.collect", reward = 30 },
	{ id = "show", textKey = "tut.show", reward = 50 },
}) :: { Step }

-- 지금 해야 할 단계(1부터). 끝났으면 nil
function Tutorial.current(state: State): Step?
	if state.done then
		return nil
	end
	return Tutorial.STEPS[state.step + 1]
end

--[[
	행동(event)을 반영한다. 반환: 진행 여부, 보상, 끝난 단계 번호
]]
function Tutorial.advance(state: State, event: string): (boolean, number, number)
	local step = Tutorial.current(state)
	if step == nil or step.id ~= event then
		return false, 0, state.step
	end
	state.step += 1
	if state.step >= #Tutorial.STEPS then
		state.done = true
	end
	return true, step.reward, state.step
end

-- 클라이언트 표시용
function Tutorial.view(state: State): { active: boolean, index: number, total: number, textKey: string? }
	local step = Tutorial.current(state)
	return {
		active = step ~= nil,
		index = state.step + 1,
		total = #Tutorial.STEPS,
		textKey = step and step.textKey,
	}
end

return Tutorial
