--!strict
--[[
	잡몹 3종(오리지널 디자인, 수치는 예시 데이터). 쓰러지면 피 대신 불씨 조각으로 흩어진다.
	  허수아비 병사 : 느린 옆베기. 쳐내기 연습용(노랑)
	  녹슨 창병     : 긴 찌르기. 정면에 서 있으면 맞고, 옆으로 비키면 빗나간다(노랑)
	  불씨 나방     : 날아다니다 급강하. 막을 수는 있지만 쳐낼 수는 없다(노랑)
]]

local BossDefs = require(script.Parent.BossDefs)

export type Attack = {
	key: string,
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
	attack: Attack,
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
		embers = 35,
		attack = {
			key = "straw_swing",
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
		embers = 55,
		attack = {
			key = "pike_thrust",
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
		embers = 30,
		attack = {
			key = "moth_dive",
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
}

local byKey: { [string]: MobDef } = {}
for _, def in list do
	byKey[def.key] = def
end

return table.freeze({
	list = list,
	byKey = byKey,
})
