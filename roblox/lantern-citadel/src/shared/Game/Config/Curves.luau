--!strict
--[[
	진행 곡선(품질 Phase 4): 비용·수입·난이도·실패 손실을 한곳에서 본다. 모든 숫자는 예시 데이터다.
	  - 비용   : 강해지기 비용 곡선(levelCost) — Lantern.levelCost 가 여기 값을 쓴다.
	  - 수입   : 구역별 잡몹 불씨 + 중간 보스·보스·튜토리얼·출석 큰 보상(아래 함수가 MobDefs·Tuning 에서 모음)
	  - 난이도 : 구역별 적 체력·한 방 피해·보스 패턴 간격(BossDefs), 등불에서 막는 곳까지 거리(Layout)
	  - 실패   : 쓰러지면 불씨를 떨어뜨림 → 되찾으러 가는 거리(가장 가까운 앞 등불부터)
	  - 응원   : "등불의 응원" — 같은 구역에서 CHEER.start 번 잠들면 다음 도전에 물약·체력이 조금 늘어남(무료, 판매 안 함)
	tests/curves.spec 이 곡선이 매끄럽고(급격한 벽 없음) 첫 30분 시뮬레이션에서 막힘이 없는지 검사한다.
]]

local Tuning = require(script.Parent.Tuning)

export type CheerTuning = {
	start: number, -- 같은 구역에서 이만큼 잠들면 응원 1단계
	maxLevel: number,
	flasksPerLevel: number,
	hpPerLevel: number, -- 최대 체력 비율(+8% → 0.08)
}

local Curves = {}

-- 강해지기 비용: 60 + 40(n-1). 다음 단계 비용이 이전보다 MAX_COST_JUMP 배 넘게 뛰지 않는다(벽 없음).
function Curves.levelCost(level: number): number
	return Tuning.LEVEL_COST_BASE + (level - 1) * Tuning.LEVEL_COST_STEP
end

-- 1 → level 까지 누적 비용
function Curves.totalCost(level: number): number
	local sum = 0
	for l = 1, level - 1 do
		sum += Curves.levelCost(l)
	end
	return sum
end

Curves.MAX_COST_JUMP = 1.7 -- 레벨 비용이 한 단계에 이 배수를 넘게 오르면 "벽"
Curves.MAX_DIFFICULTY_JUMP = 2.6 -- 다음 구역의 적 위협(체력 × 피해)이 앞 구역의 이 배수를 넘으면 "벽"
Curves.MAX_LANTERN_WALK = 260 -- 등불에서 그 구역의 마지막 적까지 걷는 거리(스터드) 상한 — 불씨 회수 거리 상한
Curves.MIN_BOSS_GAP = 1.6 -- 보스가 공격을 마치고 다음 공격 예고를 시작하기까지(빈틈 + 대기) 최소 초(2페이즈 포함)

-- 등불의 응원(Phase 4). 숫자는 예시 데이터.
Curves.CHEER = table.freeze({
	start = 3,
	maxLevel = 3,
	flasksPerLevel = 1,
	hpPerLevel = 0.08,
} :: CheerTuning)

-- 첫 30분 목표(시뮬레이션). tests/curves.spec 이 검사하고 README 밸런스 절에 적는다.
Curves.TARGETS = table.freeze({
	minutes = 30,
	maxSleepsPerZone = 5, -- 같은 구역에서 5번 넘게 잠들면 막힘
	reachFirstBoss = 1.0, -- 처음 해 보는 아이도 모두 첫 보스까지 간다
	reachFirstBossMedianSeconds = 600, -- 그리고 절반은 10분 안에
	noviceClear30 = 0.9, -- 30분 안에 처음 해 보는 아이 90% 이상 보스 처치
})

return table.freeze(Curves)
