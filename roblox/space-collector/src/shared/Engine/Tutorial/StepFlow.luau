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
	stage: number?, -- 묶음 번호(예: 3단계 튜토리얼). 없으면 1
}

export type StageInfo = {
	stage: number, -- 지금 단계 묶음(끝났으면 마지막 묶음)
	stages: number, -- 묶음 수
	stepInStage: number, -- 묶음 안에서 지금 몇 번째(1부터)
	stepsInStage: number,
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

local function stageOf(step: StepDef): number
	return step.stage or 1
end

function StepFlow.stageCount(steps: { StepDef }): number
	local count = 0
	for _, step in steps do
		count = math.max(count, stageOf(step))
	end
	return count
end

-- 화면 표시용 "2/3 단계 · 1/3" 정보
function StepFlow.stageInfo(state: State, steps: { StepDef }): StageInfo
	local stages = StepFlow.stageCount(steps)
	local index = math.clamp(state.step, 1, math.max(1, #steps))
	local current = steps[index]
	local stage = if current then stageOf(current) else stages
	local first, total = 0, 0
	for i, step in steps do
		if stageOf(step) == stage then
			total += 1
			if first == 0 then
				first = i
			end
		end
	end
	return {
		stage = stage,
		stages = stages,
		stepInStage = if state.done then total else math.max(1, index - first + 1),
		stepsInStage = total,
	}
end

-- 모든 단계를 마친 묶음 번호 목록(건너뛰기로 끝낸 것은 빼려면 state.done 대신 단계 수로 판단)
function StepFlow.completedStages(state: State, steps: { StepDef }): { number }
	local result = {}
	for stage = 1, StepFlow.stageCount(steps) do
		local last = 0
		for i, step in steps do
			if stageOf(step) == stage then
				last = i
			end
		end
		if last > 0 and state.step > last then
			table.insert(result, stage)
		end
	end
	return result
end

return StepFlow
