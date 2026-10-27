--!strict
--[[
	잡몹 3종 + 중간 보스 1명(오리지널 디자인, 수치는 예시 데이터). 쓰러지면 피 대신 불씨 조각으로 흩어진다.
	  허수아비 병사 : 느린 옆베기. 쳐내기 연습용(노랑)
	  녹슨 창병     : 긴 찌르기. 정면에 서 있으면 맞고, 옆으로 비키면 빗나간다(노랑)
	  불씨 나방     : 날아다니다 급강하. 막을 수는 있지만 쳐낼 수는 없다(노랑)
	  풍향계 기사   : (폴리싱 Phase 4) 등나무 회랑의 반복 등장 중간 보스. 패턴 4개, 등불에서 쉴 때마다 다시 나타난다.
	                  첫 처치에만 보너스 불씨 + 외형 보상, 그 뒤로는 보통 보상.

	attacks: 몹이 고를 수 있는 공격들. 거리(minRange~maxRange)·쿨다운·가중치로 고른다.
	attack : attacks[1](공격이 하나뿐인 잡몹을 위한 짧은 이름)
]]

local BossDefs = require(script.Parent.BossDefs)

export type Attack = {
	key: string,
	minRange: number,
	maxRange: number,
	weight: number,
	cooldown: number,
	windup: number,
	active: number,
	recover: number,
	trackUntil: number,
	color: "yellow" | "red",
	dashSpeed: number?,
	hits: { BossDefs.Hit },
}

export type MobDef = {
	key: string,
	hp: number,
	poise: number,
	speed: number,
	aggroRange: number,
	leashRange: number,
	attackRange: number,
	keepDistance: number,
	hover: number, -- 바닥에서 띄우는 높이
	bodyRadius: number,
	staggerTime: number,
	embers: number,
	attacks: { Attack },
	attack: Attack?, -- attacks[1] 별칭(로드할 때 채움)
	miniBoss: boolean?, -- 체력 막대·예고 문구를 보여 주고 "지금!" 신호를 보냄
	firstClearEmbers: number?, -- 첫 처치 보너스(슬롯마다 한 번)
}

-- 풍향계 기사의 공격 4개(타입을 먼저 정해 두어야 서로 다른 판정 도형을 한 목록에 담을 수 있다)
local knightAttacks: { Attack } = {
	{
		key = "vane_slash",
		minRange = 0,
		maxRange = 8,
		weight = 3,
		cooldown = 1.2,
		windup = 0.8,
		active = 0.25,
		recover = 0.9,
		trackUntil = 0.7,
		color = "yellow",
		hits = {
			{
				at = 0.05,
				shape = { kind = "arc", range = 9, arc = 160 },
				origin = "self",
				damage = 26,
				poise = 22,
				parryable = true,
				guardable = true,
			},
		},
	},
	{
		key = "gust_lunge",
		minRange = 6,
		maxRange = 16,
		weight = 2,
		cooldown = 3,
		windup = 0.9,
		active = 0.5,
		recover = 1.1,
		trackUntil = 0.8,
		color = "yellow",
		dashSpeed = 26,
		hits = {
			{
				at = 0.1,
				shape = { kind = "circle", radius = 3.5 },
				origin = "self",
				damage = 28,
				poise = 26,
				parryable = false,
				guardable = true,
			},
		},
	},
	{
		key = "whirl_gust",
		minRange = 0,
		maxRange = 9,
		weight = 2,
		cooldown = 4,
		windup = 1.1,
		active = 0.6,
		recover = 1.2,
		trackUntil = 0,
		color = "red",
		hits = {
			{
				at = 0,
				shape = { kind = "circle", radius = 6.5 },
				origin = "self",
				damage = 24,
				poise = 24,
				parryable = false,
				guardable = false,
			},
			{
				at = 0.4,
				shape = { kind = "ring", inner = 6.5, radius = 11 },
				origin = "self",
				damage = 24,
				poise = 24,
				parryable = false,
				guardable = false,
			},
		},
	},
	{
		key = "feather_volley",
		minRange = 7,
		maxRange = 30,
		weight = 2,
		cooldown = 5,
		windup = 1.2,
		active = 0.2,
		recover = 0.9,
		trackUntil = 0,
		color = "red",
		hits = {
			{
				at = 0,
				shape = { kind = "circle", radius = 4 },
				origin = "marks",
				damage = 24,
				poise = 20,
				parryable = false,
				guardable = false,
			},
		},
	},
}

local list: { MobDef } = {
	{
		key = "straw_soldier",
		hp = 70,
		poise = 20,
		speed = 9,
		aggroRange = 28,
		leashRange = 42,
		attackRange = 6.5,
		keepDistance = 4,
		hover = 0,
		bodyRadius = 1.5,
		staggerTime = 1.4,
		embers = 30,
		attacks = {
			{
				key = "straw_swing",
				minRange = 0,
				maxRange = 6.5,
				weight = 1,
				cooldown = 0,
				windup = 0.8,
				active = 0.2,
				recover = 1.0,
				trackUntil = 0.6,
				color = "yellow",
				hits = {
					{
						at = 0.05,
						shape = { kind = "arc", range = 7, arc = 120 },
						origin = "self",
						damage = 14,
						poise = 20,
						parryable = true,
						guardable = true,
					},
				},
			},
		},
	},
	{
		key = "rust_pikeman",
		hp = 100,
		poise = 30,
		speed = 8,
		aggroRange = 30,
		leashRange = 44,
		attackRange = 11,
		keepDistance = 8,
		hover = 0,
		bodyRadius = 1.6,
		staggerTime = 1.6,
		embers = 45,
		attacks = {
			{
				key = "pike_thrust",
				minRange = 0,
				maxRange = 11,
				weight = 1,
				cooldown = 0,
				windup = 0.95,
				active = 0.2,
				recover = 1.1,
				trackUntil = 0.65,
				color = "yellow",
				hits = {
					{
						at = 0.05,
						shape = { kind = "line", length = 13, width = 3 },
						origin = "self",
						damage = 19,
						poise = 22,
						parryable = true,
						guardable = true,
					},
				},
			},
		},
	},
	{
		key = "ember_moth",
		hp = 40,
		poise = 14,
		speed = 13,
		aggroRange = 34,
		leashRange = 48,
		attackRange = 14,
		keepDistance = 9,
		hover = 5,
		bodyRadius = 1.4,
		staggerTime = 1.2,
		embers = 25,
		attacks = {
			{
				key = "moth_dive",
				minRange = 0,
				maxRange = 14,
				weight = 1,
				cooldown = 0,
				windup = 0.7,
				active = 0.45,
				recover = 1.2,
				trackUntil = 0.8,
				color = "yellow",
				dashSpeed = 30,
				hits = {
					{
						at = 0.15,
						shape = { kind = "circle", radius = 4 },
						origin = "self",
						damage = 11,
						poise = 20,
						parryable = false,
						guardable = true,
					},
				},
			},
		},
	},
	{
		key = "weathervane_knight",
		hp = 450,
		poise = 55,
		speed = 10,
		aggroRange = 24,
		leashRange = 40,
		attackRange = 30,
		keepDistance = 5,
		hover = 0,
		bodyRadius = 2.2,
		staggerTime = 2.0,
		embers = 60,
		firstClearEmbers = 100,
		miniBoss = true,
		attacks = knightAttacks,
	},
}

local byKey: { [string]: MobDef } = {}
for _, def in list do
	def.attack = def.attacks[1]
	byKey[def.key] = def
end

return table.freeze({
	list = list,
	byKey = byKey,
})
