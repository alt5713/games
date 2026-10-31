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

export type View = { active: boolean, index: number, total: number, textKey: string?, id: string? }

-- 클라이언트 표시용
function Tutorial.view(state: State): View
	local step = Tutorial.current(state)
	return {
		active = step ~= nil,
		index = state.step + 1,
		total = #Tutorial.STEPS,
		textKey = step and step.textKey,
		id = step and step.id,
	}
end

--[[
	화살표·하이라이트 안내 (품질 Phase 3, 아이 대상 첫 3분). 배너의 긴 문장 대신 "어디를 누를지"를 가리킨다.
	target
	  pad             : 내 플롯의 첫 번째 건설 패드 (월드 화살표 + 하이라이트)
	  collector       : 수집기 패드 (월드) — 자동 수집이면 HUD 수집 막대
	  trainees_button : 하단 '연습생' 버튼 (화면 화살표)
	  show_button     : 하단 '공연' 버튼 (화면 화살표)
	튜토리얼이 끝난 뒤에도 접속 후 POST_HINT_SECONDS 동안은 다음 건설 패드를 가리킨다(살 수 있을 때만).
]]
export type Hint = { target: string, textKey: string }
export type HintContext = { hasTrainee: boolean, canAffordNext: boolean, sessionSeconds: number }

Tutorial.POST_HINT_SECONDS = 180

function Tutorial.hint(view: View?, context: HintContext): Hint?
	if view and view.active then
		if view.id == "build" then
			return { target = "pad", textKey = "tut.hint.build" }
		elseif view.id == "collect" then
			return { target = "collector", textKey = "tut.hint.collect" }
		elseif view.id == "show" then
			if context.hasTrainee then
				return { target = "show_button", textKey = "tut.hint.perform" }
			end
			return { target = "trainees_button", textKey = "tut.hint.draw" }
		end
		return nil
	end
	if context.sessionSeconds < Tutorial.POST_HINT_SECONDS and context.canAffordNext then
		return { target = "pad", textKey = "tut.hint.next" }
	end
	return nil
end

return Tutorial
