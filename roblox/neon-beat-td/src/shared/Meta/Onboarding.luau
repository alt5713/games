--!strict
-- 첫 세션 튜토리얼 (3단계, 서버 권위). Creator Rewards 의 신규 유저 유입·참여 지표를 위해
-- 첫 매치에서 핵심 행동 세 가지를 순서대로 안내한다:
--   1) 유닛 배치  2) 유닛 업그레이드  3) 웨이브 3개 클리어
-- 단계는 순서대로만 진행되고, 완료 보상(보석 + 외형)은 한 번만 지급된다.

local Balance = require(script.Parent.Parent.Config.Balance)
local Cosmetics = require(script.Parent.Cosmetics)

local Onboarding = {}

Onboarding.STEPS = {
	{ id = "place", key = "tutorial.step1" },
	{ id = "upgrade", key = "tutorial.step2" },
	{ id = "waves", key = "tutorial.step3", target = 3 },
}
Onboarding.FINISH_GEMS = Balance.ECONOMY.TUTORIAL_GEMS -- 예시 데이터
Onboarding.FINISH_COSMETIC = "glow_magenta"

-- 이벤트 반영. event: "place" | "upgrade" | "waveCleared"(value = 이번 매치 누적 클리어 수)
-- 반환: 완료된 단계 번호(없으면 nil), 튜토리얼이 이번에 끝났는지
function Onboarding.advance(data: any, event: string, value: number?): (number?, boolean)
	local t = data.tutorial
	if t.done then
		return nil, false
	end
	local nextStep = t.step + 1
	local spec = Onboarding.STEPS[nextStep]
	if not spec then
		return nil, false
	end
	local ok = (spec.id == "place" and event == "place")
		or (spec.id == "upgrade" and event == "upgrade")
		or (spec.id == "waves" and event == "waveCleared" and (value or 0) >= (spec.target or 1))
	if not ok then
		return nil, false
	end
	t.step = nextStep
	if nextStep >= #Onboarding.STEPS then
		t.done = true
		data.gems += Onboarding.FINISH_GEMS
		Cosmetics.grant(data, Onboarding.FINISH_COSMETIC)
		return nextStep, true
	end
	return nextStep, false
end

-- 클라이언트 안내용 현재 단계 문자열 키 (끝났으면 nil)
function Onboarding.currentKey(data: any): string?
	local t = data.tutorial
	if t.done then
		return nil
	end
	local spec = Onboarding.STEPS[t.step + 1]
	return if spec then spec.key else nil
end

return Onboarding
