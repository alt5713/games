--!strict
--[[
	보스 "태엽 파수꾼"(오리지널 디자인) 데이터. 수치는 모두 예시 데이터.

	오래된 성채 시계탑을 지키던 태엽 인형. 몸통 뒤 큰 태엽과 진자 팔, 머리의 등불 눈이 특징.
	2페이즈 "끝까지 감긴 태엽": 체력이 절반 아래로 떨어지면 태엽을 스스로 끝까지 감아 빨라지고 새 공격을 쓴다.

	텔레그래프 색 규칙(아이도 읽을 수 있게 두 가지만):
	  yellow = 막기·쳐내기 가능 / red = 굴러서 피해야 함(막기 불가)

	hits[i].at      : active 시작 기준 판정 순간
	hits[i].shape   : Combat/Geometry 도형. origin = 보스 위치("self") 또는 텔레그래프 때 고정한 대상 위치("marks")
	windup          : 텔레그래프(예고) 시간 = 회피 준비 시간
	recover         : 공격 뒤 빈틈(반격 창)
	trackUntil      : windup 중 이 비율까지만 대상을 따라 돈다(그 뒤로는 방향 고정 → 옆으로 피하면 빗나감)
]]

local Geometry = require(script.Parent.Parent.Combat.Geometry)

export type Hit = {
	at: number,
	shape: Geometry.Shape,
	origin: "self" | "marks",
	damage: number,
	poise: number,
	parryable: boolean,
	guardable: boolean,
	yawOffset: number?, -- 라디안, 판정 방향 보정(역방향 휘두르기 등)
}

export type Pattern = {
	key: string,
	phases: { number },
	minRange: number,
	maxRange: number,
	weight: number,
	cooldown: number,
	windup: number,
	active: number,
	recover: number,
	trackUntil: number,
	color: "yellow" | "red",
	dashSpeed: number?, -- active 동안 고정 방향으로 미끄러지는 속도
	chaseSpeed: number?, -- active 동안 대상을 따라가는 속도
	hits: { Hit },
}

local sweepArc: Geometry.Shape = { kind = "arc", range = 13, arc = 200 }

local patterns: { Pattern } = {
	{
		key = "pendulum_sweep",
		phases = { 1, 2 },
		minRange = 0,
		maxRange = 12,
		weight = 3,
		cooldown = 2.5,
		windup = 0.85,
		active = 0.3,
		recover = 0.8,
		trackUntil = 0.7,
		color = "yellow",
		hits = {
			{
				at = 0.05,
				shape = sweepArc,
				origin = "self",
				damage = 28,
				poise = 22,
				parryable = true,
				guardable = true,
			},
		},
	},
	{
		key = "gear_slam",
		phases = { 1, 2 },
		minRange = 0,
		maxRange = 14,
		weight = 2,
		cooldown = 5,
		windup = 1.15,
		active = 0.25,
		recover = 1.5,
		trackUntil = 0.7,
		color = "red",
		hits = {
			{
				at = 0.05,
				shape = { kind = "line", length = 16, width = 6 },
				origin = "self",
				damage = 46,
				poise = 40,
				parryable = false,
				guardable = false,
			},
		},
	},
	{
		key = "spring_charge",
		phases = { 1, 2 },
		minRange = 12,
		maxRange = 60,
		weight = 3,
		cooldown = 4,
		windup = 1.0,
		active = 0.7,
		recover = 1.1,
		trackUntil = 0.85,
		color = "yellow",
		dashSpeed = 46,
		hits = {
			{
				at = 0.1,
				shape = { kind = "circle", radius = 5.5 },
				origin = "self",
				damage = 32,
				poise = 30,
				parryable = false,
				guardable = true,
			},
			{
				at = 0.4,
				shape = { kind = "circle", radius = 5.5 },
				origin = "self",
				damage = 32,
				poise = 30,
				parryable = false,
				guardable = true,
			},
		},
	},
	{
		key = "chime_wave",
		phases = { 1, 2 },
		minRange = 0,
		maxRange = 20,
		weight = 2,
		cooldown = 7,
		windup = 1.1,
		active = 0.7,
		recover = 1.0,
		trackUntil = 0,
		color = "red",
		hits = {
			{
				at = 0,
				shape = { kind = "circle", radius = 8 },
				origin = "self",
				damage = 24,
				poise = 24,
				parryable = false,
				guardable = false,
			},
			{
				at = 0.4,
				shape = { kind = "ring", inner = 8, radius = 17 },
				origin = "self",
				damage = 24,
				poise = 24,
				parryable = false,
				guardable = false,
			},
		},
	},
	{
		key = "needle_jabs",
		phases = { 1, 2 },
		minRange = 0,
		maxRange = 11,
		weight = 3,
		cooldown = 3,
		windup = 0.7,
		active = 1.0,
		recover = 0.9,
		trackUntil = 0.8,
		color = "yellow",
		hits = {
			{
				at = 0,
				shape = { kind = "line", length = 12, width = 4 },
				origin = "self",
				damage = 13,
				poise = 20,
				parryable = true,
				guardable = true,
			},
			{
				at = 0.35,
				shape = { kind = "line", length = 12, width = 4 },
				origin = "self",
				damage = 13,
				poise = 20,
				parryable = true,
				guardable = true,
			},
			{
				at = 0.7,
				shape = { kind = "line", length = 12, width = 4 },
				origin = "self",
				damage = 16,
				poise = 24,
				parryable = true,
				guardable = true,
			},
		},
	},
	-- ── 2페이즈 전용 ──
	{
		key = "falling_cogs",
		phases = { 2 },
		minRange = 0,
		maxRange = 80,
		weight = 3,
		cooldown = 7,
		windup = 1.3,
		active = 0.2,
		recover = 0.9,
		trackUntil = 0,
		color = "red",
		hits = {
			{
				at = 0,
				shape = { kind = "circle", radius = 6 },
				origin = "marks",
				damage = 30,
				poise = 30,
				parryable = false,
				guardable = false,
			},
		},
	},
	{
		key = "overwound_spin",
		phases = { 2 },
		minRange = 0,
		maxRange = 16,
		weight = 2,
		cooldown = 8,
		windup = 0.9,
		active = 1.6,
		recover = 1.4,
		trackUntil = 1,
		color = "yellow",
		chaseSpeed = 9,
		hits = {
			{
				at = 0.1,
				shape = { kind = "circle", radius = 9 },
				origin = "self",
				damage = 12,
				poise = 14,
				parryable = false,
				guardable = true,
			},
			{
				at = 0.6,
				shape = { kind = "circle", radius = 9 },
				origin = "self",
				damage = 12,
				poise = 14,
				parryable = false,
				guardable = true,
			},
			{
				at = 1.1,
				shape = { kind = "circle", radius = 9 },
				origin = "self",
				damage = 18,
				poise = 26,
				parryable = false,
				guardable = true,
			},
		},
	},
	{
		key = "double_sweep",
		phases = { 2 },
		minRange = 0,
		maxRange = 12,
		weight = 3,
		cooldown = 4,
		windup = 0.75,
		active = 0.75,
		recover = 0.9,
		trackUntil = 0.7,
		color = "yellow",
		hits = {
			{
				at = 0.05,
				shape = sweepArc,
				origin = "self",
				damage = 24,
				poise = 22,
				parryable = true,
				guardable = true,
			},
			{
				at = 0.6,
				shape = sweepArc,
				origin = "self",
				damage = 26,
				poise = 22,
				parryable = true,
				guardable = true,
				yawOffset = math.rad(10),
			},
		},
	},
}

local byKey: { [string]: Pattern } = {}
for _, pattern in patterns do
	byKey[pattern.key] = pattern
end

-- 2페이즈 전환 마지막에 터지는 밀어내기 파동(텔레그래프 = 전환 연출 전체). 막을 수 있다.
local transitionPulse: Hit = {
	at = 0,
	shape = { kind = "circle", radius = 14 },
	origin = "self",
	damage = 10,
	poise = 30,
	parryable = false,
	guardable = true,
}

return table.freeze({
	KEY = "clockwork_warden",
	MAX_HP = 1200,
	MAX_POISE = 90,
	POISE_REGEN_DELAY = 4,
	MOVE_SPEED = { 10, 13 },
	TURN_SPEED = { math.rad(200), math.rad(260) }, -- 초당 회전
	PREFERRED_RANGE = 8,
	BODY_RADIUS = 3.5,
	PHASE2_AT = 0.5, -- 체력 비율
	TRANSITION_TIME = 3.6,
	INTRO_TIME = 2.4,
	STAGGER_TIME = 2.6, -- 강인도 붕괴
	PARRIED_TIME = 1.8, -- 쳐내기 당함
	IDLE_GAP = { 0.55, 0.3 }, -- 공격 사이 숨 고르기
	PHASE2_WINDUP_SCALE = 0.85,
	PHASE2_RECOVER_SCALE = 0.85,
	-- 폴리싱 Phase 3: 2페이즈·일일 변형을 다 곱해도 예고는 이보다 짧아지지 않는다(아이 반응 시간 + 구르기 준비).
	MIN_WINDUP = 0.6,
	-- 판정 이 시간 전에 "지금!" 신호(imminent)를 한 번 더 보낸다(바닥 표시가 번쩍 + 화면 글자).
	IMMINENT_CUE = 0.3,
	ARENA_RADIUS = 34,
	patterns = patterns,
	byKey = byKey,
	transitionPulse = transitionPulse,
})
