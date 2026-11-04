--!strict
--[[
	진행 곡선 한곳 모음(예시 데이터) — 비용·수입·난이도.
	Upgrades·Ships·Systems·Tutorial·Daily·Nodes·Raid·Actions 가 숫자를 여기서 읽는다. 값을 바꾸면
	  1) Curves.spec(곡선 모양) 2) Balance.spec(시뮬레이션 목표) 가 바로 알려 주고
	  3) `lune run scripts/simulate.luau 25 30` 로 docs/balance.md 표를 다시 뽑는다.

	목표(TARGETS): 첫 30분 동안(혼자·패스 없음, 보통 = 조종 효율 70%, 느림 = 45%)
	  - "할 일 공백"(살 것·받을 것·새 발견·배지·새 성계 같은 할 일이 하나도 없는 시간)이 90초를 넘지 않는다
	  - 다음 구매까지 가장 긴 기다림이 보통 5분·느림 6분 30초(중앙값)를 넘지 않는다
	  - 기다리는 시간이 그때까지 겪은 가장 긴 기다림(90초 미만은 90초로)보다 3배 넘게 갑자기 길어지지 않는다(벽 없음)
	  - 보통 아이는 20분 안에 노을 성계에 도착한다(README 결정 9번 "30분 안 노을 성계"보다 여유 있게)
	  - 항해 배지 크레딧은 수입의 15% 이하
]]

local Progression = {}

---------------------------------------------------------------- 비용(지출)

-- 업그레이드: 비용 = base × growth^레벨(반올림, 엔진 UpgradeTree.cost). 효과 = perLevel × 레벨
Progression.UPGRADE_MAX_LEVEL = 25
Progression.UPGRADE_BASE = table.freeze({ power = 70, capacity = 55, radius = 40 })
Progression.UPGRADE_GROWTH = table.freeze({ power = 1.33, capacity = 1.3, radius = 1.27 })
Progression.UPGRADE_PER_LEVEL = table.freeze({ power = 0.2, capacity = 6, radius = 1.5 })

-- 우주선 가격(배 트리 순서)과 배마다 업그레이드 상한(큰 배일수록 높음)
Progression.SHIP_PRICE =
	table.freeze({ sparrow = 0, mole = 1100, turtle = 1500, swallow = 3000, whale = 45000 })
Progression.SHIP_UPGRADE_CAP = table.freeze({ sparrow = 7, mole = 10, turtle = 10, swallow = 15, whale = 20 })

-- 성계 항로 가격과 필요한 배 등급
Progression.ZONE_UNLOCK = table.freeze({ anchor = 0, sunset = 1800, abyss = 20000 })
Progression.ZONE_TIER = table.freeze({ anchor = 1, sunset = 2, abyss = 3 })

-- 큰 목표 순서: HUD "다음 목표"(Game/NextGoal)와 밸런스 시뮬레이터가 같은 순서를 쓴다.
-- 큰 목표 값의 SAVE_FROM 넘게 모였으면 업그레이드보다 큰 목표를 권한다(거의 다 모았으면 참기)
export type GoalStep = { kind: "ship" | "zone", id: string }
local goalOrder: { GoalStep } = {
	{ kind = "ship", id = "mole" },
	{ kind = "zone", id = "sunset" },
	{ kind = "ship", id = "swallow" },
	{ kind = "zone", id = "abyss" },
	{ kind = "ship", id = "turtle" }, -- 고래호의 앞 배
	{ kind = "ship", id = "whale" },
}
Progression.GOAL_ORDER = table.freeze(goalOrder)
Progression.SAVE_FROM = 0.6

---------------------------------------------------------------- 수입

Progression.DISCOVERY_BONUS_MULTIPLIER = 5 -- 새 광석을 처음 캐면 기본가 × 5
Progression.TUTORIAL_STAGE_REWARDS = table.freeze({ 50, 100, 150 })
Progression.PLAYTIME_REWARD = 600 -- 오늘의 비행 10분 상자
Progression.PLAYTIME_GOAL_SECONDS = 10 * 60
Progression.LOGIN_REWARDS = table.freeze({ 150, 250, 350, 450, 600, 800, 1500 })
Progression.FRIEND_BONUS = 1.1

---------------------------------------------------------------- 난이도

-- 바위 단단함(필요한 레이저 힘): 희귀할수록 단단 → 더 좋은 배·업그레이드가 필요
Progression.NODE_HARDNESS = table.freeze({ common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 })
-- 해적 드론(노랑 성계 PvE): 체력·보상
Progression.RAID_HP_PER_PIRATE = 60
Progression.RAID_HP_PER_PLAYER = 30
Progression.RAID_POOL = 1800
Progression.RAID_PARTICIPATION = 150

---------------------------------------------------------------- 항해 배지(작은 목표)

--[[
	"할 일" 공백을 메우는 작은 목표. 진행은 이미 있는 기록(깬 바위·실은 광석·판 광석·누적 획득·발견 종류·
	업그레이드 수·계약·워프)으로 저절로 차고, 달성하면 바로 작은 크레딧 + 알림(받기 버튼 없이, 공유 Progress.after).
	보상은 그 시점 수입의 몇 %만이라 배 트리·업그레이드 상한 순서를 건너뛰지 못한다.
	badgeOnlyUntil: 첫 배(참새호) 단계에서는 배지·알림만 → 두더지호까지의 경제(밸런스 15분 목표)를 그대로 둔다.
]]
export type MilestoneKind =
	"mine"
	| "collect"
	| "sell"
	| "earn"
	| "discover"
	| "upgrades"
	| "contracts"
	| "warps"
export type Milestone = { id: string, kind: MilestoneKind, target: number, reward: number } -- reward 0 = 배지만

export type Track = {
	kind: MilestoneKind,
	first: number,
	ratio: number, -- 다음 목표 = 앞 목표 × ratio (1 이면 하나씩)
	count: number,
	base: number,
	growth: number,
	maxStep: number?, -- 목표 사이 간격 상한(뒤쪽에서도 너무 멀어지지 않게)
	maxReward: number?,
	badgeOnlyUntil: number?,
}

local TRACKS: { Track } = {
	{
		kind = "mine",
		first = 10,
		ratio = 1.8,
		count = 60,
		base = 6,
		growth = 1.06,
		maxStep = 12,
		maxReward = 25,
		badgeOnlyUntil = 100,
	},
	{
		kind = "collect",
		first = 30,
		ratio = 1.8,
		count = 60,
		base = 6,
		growth = 1.06,
		maxStep = 400,
		maxReward = 25,
		badgeOnlyUntil = 300,
	},
	{
		kind = "sell",
		first = 40,
		ratio = 1.8,
		count = 40,
		base = 8,
		growth = 1.08,
		maxStep = 500,
		maxReward = 30,
		badgeOnlyUntil = 300,
	},
	{
		kind = "earn",
		first = 300,
		ratio = 1.6,
		count = 30,
		base = 20,
		growth = 1.12,
		maxReward = 150,
		badgeOnlyUntil = 2500,
	},
	{
		kind = "discover",
		first = 2,
		ratio = 1,
		count = 7,
		base = 30,
		growth = 1.25,
		maxReward = 100,
		badgeOnlyUntil = 3,
	},
	{
		kind = "upgrades",
		first = 5,
		ratio = 1.5,
		count = 25,
		base = 15,
		growth = 1.1,
		maxReward = 60,
		badgeOnlyUntil = 21,
	},
	{
		kind = "contracts",
		first = 1,
		ratio = 1,
		count = 20,
		base = 30,
		growth = 1.12,
		maxReward = 150,
		badgeOnlyUntil = 1,
	},
	{ kind = "warps", first = 1, ratio = 1, count = 20, base = 40, growth = 1.1, maxReward = 150 },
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
Progression.nice = nice

local milestones: { Milestone } = {}
for _, track in TRACKS do
	local last = 0
	for k = 0, track.count - 1 do
		local target = if track.ratio == 1 then track.first + k else nice(track.first * track.ratio ^ k)
		if track.maxStep and last > 0 and target - last > track.maxStep then
			target = last + track.maxStep
		end
		if target > last then
			last = target
			-- 20 이상은 5 단위로, 그보다 작으면 정수로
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
Progression.MILESTONE_KINDS =
	table.freeze({ "mine", "collect", "sell", "earn", "discover", "upgrades", "contracts", "warps" })

local milestoneById: { [string]: Milestone } = {}
for _, m in milestones do
	milestoneById[m.id] = table.freeze(m)
end
Progression.milestoneById = table.freeze(milestoneById)

---------------------------------------------------------------- 목표(시뮬레이션·테스트)

Progression.TARGETS = table.freeze({
	SESSION_MINUTES = 30, -- 검사 범위: 첫 30분
	MAX_IDLE_GAP = 90, -- 할 일 공백 상한(초, 보통·느림 모든 시드)
	MAX_PURCHASE_WAIT = 300, -- 다음 구매까지 가장 긴 기다림(초, 보통 아이 중앙값 5분)
	MAX_PURCHASE_WAIT_SLOW = 390, -- 느린 아이(조종 효율 45%) 중앙값 6분 30초
	MAX_WAIT_JUMP = 3, -- 기다림이 그때까지 가장 긴 기다림보다 이 배수 넘게 길어지면 "벽"(중앙값)
	MAX_WAIT_JUMP_ANY = 3.5, -- 어느 시드도 이 배수를 넘지 않는다
	WAIT_JUMP_FLOOR = 90, -- 이보다 짧은 기다림은 "기다림 없음"으로 본다(할 일 공백 기준과 같게)
	SUNSET_BY = 20 * 60, -- 보통 아이가 노을 성계에 도착하는 시각(중앙값) 상한
	BADGE_INCOME_SHARE = 0.15, -- 배지 크레딧은 30분 수입의 15% 이하(배지는 "해냈다" 느낌이 목적)
})

-- 업그레이드 비용(엔진 UpgradeTree.cost 와 같은 식)
function Progression.upgradeCost(axisId: string, level: number): number
	local base = (Progression.UPGRADE_BASE :: any)[axisId]
	local growth = (Progression.UPGRADE_GROWTH :: any)[axisId]
	assert(base and growth, "unknown axis " .. tostring(axisId))
	return math.floor(base * growth ^ level + 0.5)
end

return table.freeze(Progression)
