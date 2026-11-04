--!strict
--[[
	공연 이벤트 계산식 (수치는 예시 데이터).

	  보상 = (초당 팬 × BASE_SECONDS + BASE_FLAT) × (1 + POWER_BONUS × 라인업 파워) × 무대 배수 × 외부 보너스
	  무대 배수 = 1 + STAGE_STEP × (단계 - 1)
	  - 라인업: 보유 연습생 최대 LINEUP_MAX 명(중복 불가)
	  - 쿨다운: COOLDOWN 초
	외부 보너스는 합동 공연 등(Phase 7)이다.
]]

local Catalog = require(script.Parent.Parent.Trainees.Catalog)
local Economy = require(script.Parent.Parent.Config.Economy)

local Show = {}

Show.LINEUP_MAX = Economy.SHOW.lineupMax
Show.COOLDOWN = Economy.SHOW.cooldown
Show.BASE_SECONDS = Economy.SHOW.baseSeconds
Show.BASE_FLAT = Economy.SHOW.baseFlat
Show.POWER_BONUS = Economy.SHOW.powerBonus

-- 라인업 검증: 배열, 문자열 id, 중복 없음, 보유한 연습생, 최대 인원
function Show.validateLineup(trainees: { [string]: any }, ids: any): (boolean, { string }?)
	if type(ids) ~= "table" then
		return false, nil
	end
	local count = 0
	for _ in ids do
		count += 1
	end
	if count > Show.LINEUP_MAX or count ~= #ids then
		return false, nil
	end
	local seen = {}
	local clean = {}
	for _, id in ipairs(ids) do
		if type(id) ~= "string" or seen[id] or trainees[id] == nil or Catalog.get(id) == nil then
			return false, nil
		end
		seen[id] = true
		table.insert(clean, id)
	end
	return true, clean
end

function Show.lineupPower(
	trainees: { [string]: { level: number, copies: number } },
	lineup: { string }
): number
	local power = 0
	for _, id in lineup do
		local entry = trainees[id]
		if entry then
			power += Catalog.power(id, entry.level)
		end
	end
	return power
end

function Show.cooldownRemaining(lastShowAt: number, now: number): number
	return math.max(0, Show.COOLDOWN - (now - lastShowAt))
end

-- 무대 단계 배수: 1단계 ×1 → 5단계 ×2 (Phase 3: 단계 그대로 곱하면 후반 공연 수입이 생산의 2.5배가 됨)
Show.STAGE_STEP = Economy.SHOW.stageStep
function Show.stageFactor(stageTier: number): number
	return 1 + Show.STAGE_STEP * (math.max(1, stageTier) - 1)
end

function Show.reward(perSecond: number, power: number, stageTier: number, bonus: number?): number
	local base = perSecond * Show.BASE_SECONDS + Show.BASE_FLAT
	return math.floor(base * (1 + Show.POWER_BONUS * power) * Show.stageFactor(stageTier) * (bonus or 1))
end

-- 반환: 가능 여부, 실패 사유 키
function Show.canPerform(profile: { lineup: { string }, lastShowAt: number }, now: number): (boolean, string?)
	if #profile.lineup == 0 then
		return false, "err.no_lineup"
	end
	if Show.cooldownRemaining(profile.lastShowAt, now) > 0 then
		return false, "err.cooldown"
	end
	return true, nil
end

return Show
