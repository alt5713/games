--!strict
--[[
	첫 세션 페이싱 모델(순수 함수, tests/balance.spec.luau).
	레벨 데이터(3별 기준 시간·최소 조각 수)와 난이도 점수로 "초보가 첫 15~30분에 어디서 막히나"를 추정한다.

	  초보 판 시간     = 3별 기준 시간 × NOVICE_FACTOR
	  가장 어려운 한 수 = (초보 판 시간 ÷ 최소 조각 수) × HARD_STEP_FACTOR
	  막힘 간격        = 한 수가 HINT_NUDGE 를 넘으면 → 힌트 깜빡임(NUDGE) + 힌트 따라 놓기(FOLLOW)
	                     (힌트가 남아 있을 때. 다 썼으면 그 한 수 그대로)
	                     1~GUIDED_LEVELS 번은 온보딩 화살표가 매 단계를 안내 → GUIDE_SECONDS

	클라이언트는 nudge() 로 실제 막힘 시간을 보고 힌트·건너뛰기 버튼을 깜빡인다.
]]

local Balance = require(script.Parent.Config.Balance)
local Difficulty = require(script.Parent.Parent.Levels.Difficulty)
local Levels = require(script.Parent.Parent.Levels)

local P = Balance.PACING

local Pacing = {}

function Pacing.noviceSeconds(level: Levels.Level): number
	return level.stars.time * P.NOVICE_FACTOR
end

function Pacing.hardestStep(level: Levels.Level): number
	return Pacing.noviceSeconds(level) / math.max(1, level.stars.pieces) * P.HARD_STEP_FACTOR
end

function Pacing.guided(level: Levels.Level): boolean
	return level.number <= P.GUIDED_LEVELS
end

-- 이 판에서 힌트가 필요할 것 같은가(가장 어려운 한 수가 힌트 깜빡임 시간을 넘음)
function Pacing.needsHint(level: Levels.Level): boolean
	return not Pacing.guided(level) and Pacing.hardestStep(level) > P.HINT_NUDGE_SECONDS
end

-- 진전 없는 가장 긴 시간(초) 추정
function Pacing.longestGap(level: Levels.Level, hintAvailable: boolean): number
	if Pacing.guided(level) then
		return P.GUIDE_SECONDS
	end
	local step = Pacing.hardestStep(level)
	if step <= P.HINT_NUDGE_SECONDS then
		return step
	end
	if hintAvailable then
		return P.HINT_NUDGE_SECONDS + P.HINT_FOLLOW_SECONDS
	end
	return step
end

export type Session = {
	seconds: number,
	levels: { Levels.Level },
	hintsUsed: number,
	hintBudget: number,
	longestGap: number,
	worstLevel: string?,
	maxJump: number,
	jumpLevel: string?,
}

-- 첫날 무료로 받는 힌트(결제 없음): 하루 무료 + 튜토리얼 보상. (오늘의 퍼즐 보상은 안 했다고 가정 — 보수적)
function Pacing.firstDayHintBudget(): number
	return Balance.INCOME.FREE_HINTS_PER_DAY + Balance.INCOME.TUTORIAL_HINTS
end

-- 처음부터 차례로 초보 속도로 할 때 maxSeconds 안에 끝나는 레벨들과 막힘·난이도 벽 요약
function Pacing.simulate(maxSeconds: number, hintBudget: number?): Session
	local budget = hintBudget or Pacing.firstDayHintBudget()
	local session: Session = {
		seconds = 0,
		levels = {},
		hintsUsed = 0,
		hintBudget = budget,
		longestGap = 0,
		worstLevel = nil,
		maxJump = 0,
		jumpLevel = nil,
	}
	local previousScore: number? = nil
	for _, level in Levels.list do
		local t = Pacing.noviceSeconds(level)
		if session.seconds + t > maxSeconds then
			break
		end
		session.seconds += t
		table.insert(session.levels, level)
		local hintAvailable = session.hintsUsed < budget
		local gap = Pacing.longestGap(level, hintAvailable)
		if Pacing.needsHint(level) and hintAvailable then
			session.hintsUsed += Balance.COST.HINT
		end
		if gap > session.longestGap then
			session.longestGap = gap
			session.worstLevel = level.id
		end
		local score = Difficulty.score(level, Levels.target(level))
		if previousScore and score - previousScore > session.maxJump then
			session.maxJump = score - previousScore
			session.jumpLevel = level.id
		end
		previousScore = score
	end
	return session
end

export type Nudge = "none" | "hint" | "skip"

-- 실제 플레이: 진전 없이 지난 시간(초)으로 무엇을 깜빡일지
function Pacing.nudge(idleSeconds: number, hintReady: boolean, skipReady: boolean): Nudge
	if hintReady and idleSeconds >= P.HINT_NUDGE_SECONDS then
		return "hint"
	end
	if not hintReady and skipReady and idleSeconds >= P.SKIP_NUDGE_SECONDS then
		return "skip"
	end
	return "none"
end

return table.freeze(Pacing)
