--!strict
--[[
	진행 곡선 한곳 모음(예시 데이터) — 비용·수입·난이도.
	Upgrades·Ships·Zones·Tutorial·Daily·Boss·Actions 가 숫자를 여기서 읽는다. 값을 바꾸면
	  1) Progression.spec(곡선 모양) 2) Balance.spec(시뮬레이션 목표) 가 바로 알려 주고
	  3) `lune run scripts/simulate.luau 25 30` 로 docs/balance.md 표를 다시 뽑는다.

	목표(TARGETS): 첫 30분 동안
	  - "할 일 공백"(살 것·받을 것·새 발견·배지 같은 할 일이 하나도 없는 시간)이 90초를 넘지 않는다
	  - 다음 구매까지 기다리는 시간이 보통 4분 30초·느림 5분 30초를 넘지 않는다(급격한 난이도 벽 없음)
	  - 기다리는 시간이 그때까지 겪은 가장 긴 기다림(90초 미만은 90초로)보다 3배 넘게 갑자기 길어지지 않는다
]]

local Progression = {}

---------------------------------------------------------------- 비용(지출)

-- 업그레이드: 비용 = base × growth^레벨(반올림). 효과 = perLevel × 레벨
Progression.UPGRADE_GROWTH = 1.45
Progression.UPGRADE_MAX_LEVEL = 25
Progression.UPGRADE_BASE = table.freeze({ radius = 50, capacity = 60, power = 80 })
Progression.UPGRADE_PER_LEVEL = table.freeze({ radius = 1, capacity = 6, power = 0.2 })

-- 우주선 가격(배 트리 순서). 토끼호 900 = 보통 아이가 10분 비행 상자 직후 살 수 있는 값
Progression.SHIP_PRICE =
	table.freeze({ sparrow = 0, bunny = 900, bear = 4000, whale = 40000, comet = 150000 })
-- 배마다 업그레이드 상한(큰 배일수록 높음)
Progression.SHIP_UPGRADE_CAP = table.freeze({ sparrow = 5, bunny = 10, bear = 15, whale = 20, comet = 25 })

-- 행성 항로 가격
Progression.ZONE_UNLOCK = table.freeze({ meadow = 0, frost = 2500, ember = 20000 })

---------------------------------------------------------------- 수입

Progression.DISCOVERY_BONUS_MULTIPLIER = 5 -- 처음 발견하면 기본가 × 5
Progression.TUTORIAL_STAGE_REWARDS = table.freeze({ 20, 40, 60 })
Progression.PLAYTIME_REWARD = 500 -- 오늘의 비행 10분 상자
Progression.FEATURED_ZONE_BONUS = 1.25
Progression.FRIEND_BONUS = 1.1

---------------------------------------------------------------- 난이도(거대 잔해)

Progression.BOSS_BASE_HP = 300
Progression.BOSS_HP_PER_PLAYER = 150
Progression.BOSS_REWARD_POOL = 1500
Progression.BOSS_PARTICIPATION_REWARD = 100

---------------------------------------------------------------- 청소 배지(작은 목표)

--[[
	"할 일" 공백을 메우는 작은 목표. 진행은 이미 있는 기록(수집 수·판매 횟수·누적 획득·발견 종류·업그레이드 수)으로
	저절로 차고, 달성하면 바로 작은 크레딧 + 알림(받기 버튼 없이). 보상은 그 시점 수입의 몇 %만이라
	배 트리·업그레이드 상한 순서를 건너뛰지 못한다.
	kind: collect(빨아들인 개수) | sales(판매 횟수) | earn(누적 획득) | discover(발견 종류) | upgrades(업그레이드 단계 합)
]]
export type MilestoneKind = "collect" | "sales" | "earn" | "discover" | "upgrades"
export type Milestone = { id: string, kind: MilestoneKind, target: number, reward: number } -- reward 0 = 배지만

-- 목표 = first × ratio^k 를 앞 두 자리로 다듬은 값(예: 30, 37, 45, 55 …). 보상 = base × growth^k(5 단위)
export type Track = {
	kind: MilestoneKind,
	first: number,
	ratio: number,
	count: number,
	base: number,
	growth: number,
	maxStep: number?, -- 목표 사이 간격 상한(뒤쪽에서도 너무 멀어지지 않게, 한 번 비우러 가는 동안 하나쯤)
	maxReward: number?,
	badgeOnlyUntil: number?, -- 이 목표 이하는 크레딧 없이 배지·알림만(첫 배 단계의 경제를 그대로 두려고)
}

-- badgeOnlyUntil: 참새호 단계(첫 10분)까지는 배지·알림만 → 토끼호까지의 경제(밸런스 15분 목표)를 그대로 둔다
local TRACKS: { Track } = {
	{
		kind = "collect",
		first = 25,
		ratio = 1.3,
		count = 80,
		base = 4,
		growth = 1.04,
		maxStep = 40,
		maxReward = 25,
		badgeOnlyUntil = 450,
	},
	{
		kind = "sales",
		first = 2,
		ratio = 1.2,
		count = 30,
		base = 5,
		growth = 1.12,
		maxStep = 3,
		maxReward = 40,
		badgeOnlyUntil = 12,
	},
	{ kind = "earn", first = 300, ratio = 1.2, count = 30, base = 10, growth = 1.15, badgeOnlyUntil = 3500 },
	{
		kind = "discover",
		first = 3,
		ratio = 1,
		count = 11,
		base = 20,
		growth = 1.2,
		maxReward = 60,
		badgeOnlyUntil = 5,
	},
	{
		kind = "upgrades",
		first = 3,
		ratio = 1,
		count = 20,
		base = 10,
		growth = 1.1,
		maxReward = 60,
		badgeOnlyUntil = 15,
	},
}
Progression.MILESTONE_TRACKS = table.freeze(TRACKS)

-- 앞 두 자리만 남긴다(아이가 읽기 쉬운 숫자). 10 미만은 그대로
local function nice(value: number): number
	if value < 10 then
		return math.floor(value + 0.5)
	end
	local digits = math.floor(math.log10(value)) - 1
	local unit = 10 ^ digits
	return math.floor(value / unit + 0.5) * unit
end

local milestones: { Milestone } = {}
for _, track in TRACKS do
	local last = 0
	for k = 0, track.count - 1 do
		-- ratio 1 = 1, 2, 3 … 처럼 하나씩(발견 종류·업그레이드 수는 작은 수라 매번 배지)
		local target = if track.ratio == 1 then track.first + k else nice(track.first * track.ratio ^ k)
		if track.maxStep and last > 0 and target - last > track.maxStep then
			target = last + track.maxStep
		end
		if target > last then
			last = target
			-- 20 이상은 5 단위로, 그보다 작으면 정수로(초반 배지는 아주 작게: 경제보다 "해냈다" 느낌이 목적)
			local raw = track.base * track.growth ^ k
			local reward = if raw >= 20
				then math.floor(raw / 5 + 0.5) * 5
				else math.max(1, math.floor(raw + 0.5))
			if track.maxReward then
				reward = math.min(reward, track.maxReward)
			end
			if track.badgeOnlyUntil and target <= track.badgeOnlyUntil then
				reward = 0
			end
			table.insert(milestones, {
				id = ("%s_%d"):format(track.kind, target),
				kind = track.kind,
				target = target,
				reward = reward,
			})
		end
	end
end
Progression.MILESTONES = table.freeze(milestones)
Progression.MILESTONE_KINDS = table.freeze({ "collect", "sales", "earn", "discover", "upgrades" })

local milestoneById: { [string]: Milestone } = {}
for _, m in milestones do
	milestoneById[m.id] = table.freeze(m)
end
Progression.milestoneById = table.freeze(milestoneById)

---------------------------------------------------------------- 목표(시뮬레이션·테스트)

Progression.TARGETS = table.freeze({
	SESSION_MINUTES = 30, -- 검사 범위: 첫 30분
	MAX_IDLE_GAP = 90, -- 할 일 공백 상한(초, 보통·느림 모두)
	MAX_PURCHASE_WAIT = 270, -- 다음 구매까지 상한(초, 보통 아이 4분 30초)
	MAX_PURCHASE_WAIT_SLOW = 330, -- 느린 아이(조종 효율 45%)는 5분 30초
	MAX_WAIT_JUMP = 3, -- 기다림이 그때까지 가장 긴 기다림보다 이 배수 넘게 길어지면 "벽"
	WAIT_JUMP_FLOOR = 90, -- 이보다 짧은 기다림은 "기다림 없음"으로 본다(할 일 공백 기준과 같게)
})

Progression.nice = nice

-- 업그레이드 비용(UpgradeTree.cost 와 같은 식)
function Progression.upgradeCost(axisId: string, level: number): number
	local base = (Progression.UPGRADE_BASE :: any)[axisId]
	assert(base, "unknown axis " .. tostring(axisId))
	return math.floor(base * Progression.UPGRADE_GROWTH ^ level + 0.5)
end

return table.freeze(Progression)
