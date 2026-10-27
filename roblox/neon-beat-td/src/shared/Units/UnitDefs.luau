--!strict
-- 비트 유닛 정의 (모두 오리지널). 수치는 예시 데이터이며 밸런스 조정 대상.
-- 레벨 1 = 배치 시 스탯, 업그레이드마다 레벨 +1 (최대 MAX_LEVEL).

export type Rarity = "common" | "rare" | "epic" | "legendary"

export type LevelStats = {
	cost: number, -- 이 레벨에 도달하기 위한 비용 (레벨1 = 배치 비용)
	damage: number,
	range: number,
	cooldown: number,
	splash: number, -- 0 = 단일 대상
	slow: number, -- 0 = 없음, 0.6 = 속도 60%로
	slowDuration: number,
	income: number, -- 웨이브 클리어마다 볼트 (농장형)
}

export type UnitDef = {
	id: string,
	index: number,
	name: { ko: string, en: string },
	evoName: { ko: string, en: string },
	rarity: Rarity,
	color: Color3,
	radius: number, -- 배치 점유 반경
	placementLimit: number, -- 플레이어당 동시 배치 수
	defaultTargeting: string,
	levels: { LevelStats },
}

local MAX_LEVEL = 5
local EVOLVED_DAMAGE = 1.5
local EVOLVED_RANGE = 1.1

type Base = {
	cost: number,
	damage: number,
	range: number,
	cooldown: number,
	splash: number?,
	slow: number?,
	slowDuration: number?,
	income: number?,
}

-- 레벨별 스탯을 기본값에서 일관된 규칙으로 생성
local function buildLevels(base: Base): { LevelStats }
	local levels = {}
	for lvl = 1, MAX_LEVEL do
		local k = lvl - 1
		levels[lvl] = {
			cost = if lvl == 1 then base.cost else math.floor(base.cost * (0.55 + 0.3 * k) / 5 + 0.5) * 5,
			damage = base.damage * (1.35 ^ k),
			range = base.range + math.min(k * 1.5, 5),
			cooldown = base.cooldown * (0.93 ^ k),
			splash = if base.splash then base.splash + k * 0.5 else 0,
			slow = if base.slow then math.max(0.3, base.slow - k * 0.05) else 0,
			slowDuration = base.slowDuration or 0,
			income = if base.income then math.floor(base.income * (1 + 0.5 * k)) else 0,
		}
	end
	return levels
end

local list: { UnitDef } = {
	{
		id = "kick_drummer",
		index = 1,
		name = { ko = "킥 드러머", en = "Kick Drummer" },
		evoName = { ko = "썬더 킥", en = "Thunder Kick" },
		rarity = "common",
		color = Color3.fromRGB(80, 160, 255),
		radius = 1.5,
		placementLimit = 8,
		defaultTargeting = "first",
		levels = buildLevels({ cost = 200, damage = 8, range = 14, cooldown = 0.8 }),
	},
	{
		id = "hihat_sprite",
		index = 2,
		name = { ko = "하이햇 스프라이트", en = "Hi-Hat Sprite" },
		evoName = { ko = "크래시 스프라이트", en = "Crash Sprite" },
		rarity = "common",
		color = Color3.fromRGB(255, 230, 90),
		radius = 1.2,
		placementLimit = 8,
		defaultTargeting = "first",
		levels = buildLevels({ cost = 250, damage = 3, range = 12, cooldown = 0.25 }),
	},
	{
		id = "synth_caster",
		index = 3,
		name = { ko = "신스 캐스터", en = "Synth Caster" },
		evoName = { ko = "아르페지오 위저드", en = "Arpeggio Wizard" },
		rarity = "rare",
		color = Color3.fromRGB(190, 110, 255),
		radius = 1.5,
		placementLimit = 6,
		defaultTargeting = "first",
		levels = buildLevels({ cost = 450, damage = 10, range = 16, cooldown = 1.4, splash = 5 }),
	},
	{
		id = "bass_golem",
		index = 4,
		name = { ko = "베이스 골렘", en = "Bass Golem" },
		evoName = { ko = "서브우퍼 타이탄", en = "Subwoofer Titan" },
		rarity = "rare",
		color = Color3.fromRGB(60, 220, 140),
		radius = 2,
		placementLimit = 4,
		defaultTargeting = "first",
		levels = buildLevels({
			cost = 400,
			damage = 4,
			range = 11,
			cooldown = 1.0,
			splash = 4,
			slow = 0.6,
			slowDuration = 1.5,
		}),
	},
	{
		id = "echo_sniper",
		index = 5,
		name = { ko = "에코 스나이퍼", en = "Echo Sniper" },
		evoName = { ko = "리버브 헌터", en = "Reverb Hunter" },
		rarity = "epic",
		color = Color3.fromRGB(255, 120, 90),
		radius = 1.5,
		placementLimit = 4,
		defaultTargeting = "strongest",
		levels = buildLevels({ cost = 800, damage = 60, range = 40, cooldown = 2.5 }),
	},
	{
		id = "chorus_angel",
		index = 6,
		name = { ko = "코러스 엔젤", en = "Chorus Angel" },
		evoName = { ko = "하모니 세라프", en = "Harmony Seraph" },
		rarity = "epic",
		color = Color3.fromRGB(255, 200, 240),
		radius = 1.5,
		placementLimit = 3,
		defaultTargeting = "first",
		levels = buildLevels({ cost = 600, damage = 0, range = 0, cooldown = 1, income = 60 }),
	},
	{
		id = "prism_diva",
		index = 7,
		name = { ko = "프리즘 디바", en = "Prism Diva" },
		evoName = { ko = "오로라 디바", en = "Aurora Diva" },
		rarity = "legendary",
		color = Color3.fromRGB(120, 255, 255),
		radius = 2,
		placementLimit = 2,
		defaultTargeting = "strongest",
		levels = buildLevels({ cost = 1500, damage = 30, range = 20, cooldown = 1.2, splash = 7 }),
	},
}

local UnitDefs = {
	MAX_LEVEL = MAX_LEVEL,
	EVOLVED_DAMAGE = EVOLVED_DAMAGE,
	EVOLVED_RANGE = EVOLVED_RANGE,
	list = list,
	byId = {} :: { [string]: UnitDef },
	byIndex = {} :: { [number]: UnitDef },
}
for _, def in list do
	UnitDefs.byId[def.id] = def
	UnitDefs.byIndex[def.index] = def
end

-- 레벨·진화 반영 스탯
function UnitDefs.stats(def: UnitDef, level: number, evolved: boolean?): LevelStats
	local s = def.levels[math.clamp(level, 1, MAX_LEVEL)]
	if not evolved then
		return s
	end
	local e = table.clone(s)
	e.damage *= EVOLVED_DAMAGE
	e.range *= EVOLVED_RANGE
	e.income = math.floor(e.income * EVOLVED_DAMAGE)
	return e
end

-- 레벨 1..level 까지 쓴 총 비용
function UnitDefs.totalSpent(def: UnitDef, level: number): number
	local total = 0
	for lvl = 1, math.clamp(level, 1, MAX_LEVEL) do
		total += def.levels[lvl].cost
	end
	return total
end

UnitDefs.SELL_RATIO = 0.7

function UnitDefs.sellValue(def: UnitDef, level: number): number
	return math.floor(UnitDefs.totalSpent(def, level) * UnitDefs.SELL_RATIO)
end

return UnitDefs
