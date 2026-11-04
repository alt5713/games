--!strict
-- 소음 몬스터 정의 (모두 오리지널 캐릭터). 수치는 예시 데이터. speed 단위: stud/초.

local Balance = require(script.Parent.Parent.Config.Balance)

export type EnemyDef = {
	id: string,
	index: number, -- 스냅샷 직렬화용 1바이트 인덱스
	name: { ko: string, en: string },
	hp: number,
	speed: number,
	reward: number, -- 처치 시 볼트
	lifeDamage: number, -- 골인 시 라이프 감소
	armor: number, -- 받는 피해 감소 비율 (0~0.9)
	regen: number, -- 초당 체력 회복
	slowImmune: boolean,
	boss: boolean,
	color: Color3,
	size: number,
}

-- 전투 수치(hp·speed·reward·lifeDamage·armor·regen)는 Config/Balance.ENEMIES 에서 채운다
local raw: { any } = {
	{
		id = "static_blob",
		index = 1,
		name = { ko = "잡음 블롭", en = "Static Blob" },
		slowImmune = false,
		boss = false,
		color = Color3.fromRGB(170, 170, 190),
		size = 2,
	},
	{
		id = "howl_bat",
		index = 2,
		name = { ko = "하울링 박쥐", en = "Howl Bat" },
		slowImmune = false,
		boss = false,
		color = Color3.fromRGB(255, 120, 200),
		size = 1.6,
	},
	{
		id = "distortion_brute",
		index = 3,
		name = { ko = "디스토션 브루트", en = "Distortion Brute" },
		slowImmune = false,
		boss = false,
		color = Color3.fromRGB(255, 90, 60),
		size = 3,
	},
	{
		id = "glitch_wisp",
		index = 4,
		name = { ko = "글리치 위스프", en = "Glitch Wisp" },
		slowImmune = false,
		boss = false,
		color = Color3.fromRGB(90, 255, 220),
		size = 1.8,
	},
	{
		id = "volume_king",
		index = 5,
		name = { ko = "볼륨 킹", en = "Volume King" },
		slowImmune = true,
		boss = true,
		color = Color3.fromRGB(255, 220, 60),
		size = 5,
	},
}

local list: { EnemyDef } = {}
for _, e in raw do
	local b = assert(Balance.ENEMIES[e.id], "missing balance for enemy " .. e.id)
	e.hp, e.speed, e.reward = b.hp, b.speed, b.reward
	e.lifeDamage, e.armor, e.regen = b.lifeDamage, b.armor, b.regen
	table.insert(list, e :: EnemyDef)
end

local EnemyDefs = { list = list, byId = {} :: { [string]: EnemyDef }, byIndex = {} :: { [number]: EnemyDef } }
for _, def in list do
	EnemyDefs.byId[def.id] = def
	EnemyDefs.byIndex[def.index] = def
end

return EnemyDefs
