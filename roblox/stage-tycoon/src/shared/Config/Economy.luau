--!strict
--[[
	경제 설정 한곳 모음 (품질 Phase 4, 모든 수치는 예시 데이터).
	예전에는 Income·Offline·Rebirth·Show·Gacha·DailyLogin 에 상수가 흩어져 있었다. 이제 각 모듈은 여기 값을
	그대로 노출만 한다(기존 필드 이름 유지 → 기존 테스트·코드 호환). 건물별 비용·생산량은 Config/Buildings.

	밸런스를 바꿀 때는 이 파일과 Config/Buildings 만 고치고 `lune run scripts/balance.luau` 로 목표를 확인한다.
]]

local Economy = {}

-- 수집기: 이만큼(초)의 생산량까지만 쌓인다(최소 MIN). Premium 은 Monetization/Config 의 배수를 곱한다.
Economy.COLLECTOR = table.freeze({ capSeconds = 15 * 60, minCap = 100 })

-- 오프라인 보상: min(비운 시간, maxSeconds) × 초당 팬 × rate. minSeconds 미만은 없음.
Economy.OFFLINE = table.freeze({ minSeconds = 60, maxSeconds = 8 * 60 * 60, rate = 0.25 })

-- 리버스: 필요 팬 = baseCost × growth^횟수, 배수 = 1 + perRebirth × 횟수
-- (품질 Phase 4 검증: 계산식은 유지하고, 첫 리버스가 20~30분에 오도록 3단계 건물 곡선을 조정했다)
Economy.REBIRTH = table.freeze({ baseCost = 1000000, growth = 5, perRebirth = 0.5, max = 100 })

-- 공연: (초당 팬 × baseSeconds + baseFlat) × (1 + powerBonus × 파워) × (1 + stageStep × (단계 − 1)) × 보너스
Economy.SHOW = table.freeze({
	lineupMax = 5,
	cooldown = 60,
	baseSeconds = 30,
	baseFlat = 20,
	powerBonus = 0.1,
	stageStep = 0.25,
})

-- 팬 뽑기 가격: max(min, 초당 팬 × costSeconds), 첫 연습생 무료
Economy.GACHA = table.freeze({ costSeconds = 120, costMin = 200 })

-- 출석: max(base × 일차, 초당 팬 × 60 × minutesPerDay × 일차), 7일차 ×day7Bonus
Economy.DAILY = table.freeze({ cycle = 7, base = 100, minutesPerDay = 2, day7Bonus = 3 })

-- 무대 단계별 건설 시간(초). Config/Buildings 의 stage buildSeconds 와 같아야 한다(Economy.spec).
Economy.STAGE_BUILD_SECONDS = table.freeze({ 0, 20, 30, 300, 600 })

-- ── 곡선 도우미 (BalanceSim·Economy.spec 공용) ─────────────────────────

-- 회수 시간(초): 비용 ÷ 늘어난 초당 팬. 늘지 않으면 nil
function Economy.payback(cost: number, perSecondDelta: number): number?
	if perSecondDelta <= 0 then
		return nil
	end
	return cost / perSecondDelta
end

-- 지금 초당 팬으로 모으는 데 걸리는 시간(초)
function Economy.saveTime(cost: number, perSecond: number): number?
	if perSecond <= 0 then
		return nil
	end
	return cost / perSecond
end

-- 첫 리버스 가능 시점에 필요한 초당 팬: 모으는 시간이 maxGap 이하가 되려면
function Economy.perSecondForRebirthWithin(maxGap: number): number
	return Economy.REBIRTH.baseCost / maxGap
end

return table.freeze(Economy)
