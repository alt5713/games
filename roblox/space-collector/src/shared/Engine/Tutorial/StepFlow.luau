--!strict
--[[
	튜토리얼 단계 진행기. 각 단계는 "어떤 이벤트를 몇 번" 하면 끝난다.
	서버가 게임 이벤트(collect, sell, upgrade, ...)를 넣으면 현재 단계만 진행된다.
	클라이언트가 보낼 수 있는 이벤트는 clientEvents 에 있는 것(예: 버튼 확인)뿐이다.
]]

export type StepDef = {
	id: string,
	event: string,
	count: number,
	textKey: string,
	clientEvent: boolean?, -- 클라이언트 요청으로 진행 가능한 단계인지
}

export type State = { step: number, progress: number, done: boolean }

local StepFlow = {}

function StepFlow.newState(): State
	return { step = 1, progress = 0, done = false }
end

function StepFlow.current(state: State, steps: { StepDef }): StepDef?
	if state.done then
		return nil
	end
	return steps[state.step]
end

-- 반환: 단계를 넘겼는지
function StepFlow.record(
	state: State,
	steps: { StepDef },
	event: string,
	amount: number?,
	fromClient: boolean?
): boolean
	local step = StepFlow.current(state, steps)
	if step == nil or step.event ~= event then
		return false
	end
	if fromClient and not step.clientEvent then
		return false
	end
	state.progress += math.max(1, amount or 1)
	if state.progress < step.count then
		return false
	end
	state.step += 1
	state.progress = 0
	if state.step > #steps then
		state.done = true
	end
	return true
end

function StepFlow.skip(state: State)
	state.done = true
end

return StepFlow
