--!strict
-- 밸런스 수치 한곳 모음 (모두 예시 데이터). 비용·수입·난이도 곡선을 여기서만 조정한다.
-- ModeDefs / Waves / WaveSimulator / UnitDefs / EnemyDefs / MatchState / Profile / Onboarding /
-- Quests / Summon / Evolution 이 이 모듈을 읽는다. 바꾼 뒤에는 `./scripts/check.sh` (밸런스 기준 포함).
--   - tests/specs/Balance.spec.luau : 곡선 모양(단조 증가·범위) 단위 테스트
--   - tools/balance_sim.luau --check : 봇 시뮬레이션 + 첫 15~30분 "할 일 공백 ≤ 90초" · 난이도 벽 목표

local Balance = {}

Balance.EXAMPLE_DATA = true -- 모든 수치는 예시 데이터

-- 모드 ---------------------------------------------------------------------------
export type Mode = {
	id: string,
	totalWaves: number?, -- nil = 무한
	lives: number,
	startVolts: number,
	hpMult: number,
	speedMult: number,
	waveBonusMult: number,
	gemsPerWave: number,
	gemsOnWin: number,
}

Balance.MODES = {
	normal = {
		id = "normal",
		totalWaves = 20,
		lives = 100,
		startVolts = 600,
		hpMult = 1,
		speedMult = 1,
		waveBonusMult = 1,
		gemsPerWave = 2,
		gemsOnWin = 60,
	},
	hard = {
		id = "hard",
		totalWaves = 25,
		lives = 75,
		startVolts = 500,
		hpMult = 1.45,
		speedMult = 1.15,
		waveBonusMult = 1,
		gemsPerWave = 4,
		gemsOnWin = 150,
	},
	endless = {
		id = "endless",
		totalWaves = nil,
		lives = 100,
		startVolts = 600,
		hpMult = 1,
		speedMult = 1,
		waveBonusMult = 1,
		gemsPerWave = 3,
		gemsOnWin = 0,
	},
} :: { [string]: Mode }

-- 웨이브 곡선 ------------------------------------------------------------------------
Balance.WAVE = {
	FIRST_DELAY = 20, -- 초: 첫 웨이브 자동 시작 전 준비 시간 (조기 시작 가능)
	INTERMISSION = 8, -- 초: 웨이브 사이 쉬는 시간
	HP_GROWTH = 0.12, -- 웨이브마다 적 HP +12%
	CLEAR_BONUS_BASE = 100, -- 웨이브 클리어 보너스 = BASE + PER_WAVE × n (모든 플레이어)
	CLEAR_BONUS_PER_WAVE = 15,
	-- 웨이브 몬스터의 절반을 막으면(처치+골인) 클리어 보너스의 이만큼을 먼저 준다 (나머지는 클리어 때).
	-- 합계는 같고 시점만 앞당긴다 → 웨이브 중간에도 살 거리가 생겨 "할 일 공백" 이 줄어든다 (Phase 4 시뮬레이션)
	MID_BONUS_SHARE = 0.5,
	EARLY_BONUS_BASE = 20, -- 조기 시작 보너스 = BASE + PER_WAVE × (다음 웨이브 번호)
	EARLY_BONUS_PER_WAVE = 5,
	BOSS_EVERY = 10,
	ENDLESS_START_SCALING = 20, -- 무한 모드: 이 웨이브 이후 HP ×GROWTH 씩
	ENDLESS_GROWTH = 1.15,
	PARTY_HP_PER_EXTRA = 0.6, -- 협동 인원 1명 늘 때마다 적 HP +60%
	-- 잡몹 그룹: 시작 웨이브, 수 = base + perWave × (n - from), 상한, 간격 = interval - intervalPerWave × n (하한)
	GROUPS = {
		{
			enemy = "static_blob",
			from = 1,
			base = 8,
			perWave = 2,
			cap = 40,
			interval = 1.0,
			intervalPerWave = 0.03,
			minInterval = 0.35,
			delay = 0,
		},
		{
			enemy = "howl_bat",
			from = 3,
			base = 5,
			perWave = 1,
			cap = 30,
			interval = 0.8,
			intervalPerWave = 0.02,
			minInterval = 0.3,
			delay = 2,
		},
		{
			enemy = "distortion_brute",
			from = 5,
			base = 1,
			perWave = 0.5,
			cap = 15,
			interval = 1.6,
			intervalPerWave = 0,
			minInterval = 1.6,
			delay = 4,
		},
		{
			enemy = "glitch_wisp",
			from = 8,
			base = 2,
			perWave = 1,
			cap = 25,
			interval = 0.9,
			intervalPerWave = 0,
			minInterval = 0.9,
			delay = 3,
		},
	},
	BOSS = { enemy = "volume_king", perThirty = 1, interval = 4, delay = 6 },
	-- 보스 조각 볼트: 보스 HP 가 75%·50%·25% 를 지날 때마다 때린 유닛 주인에게 미리 지급 (처치 볼트에서 뺌, 합계 같음).
	-- 긴 보스전 동안에도 살 거리가 생긴다 (Phase 4 페이싱)
	BOSS_SHARDS = 3,
	BOSS_SHARD_VOLTS = 40,
}

-- 몬스터 ------------------------------------------------------------------------
export type EnemyStats = {
	hp: number,
	speed: number, -- stud/초
	reward: number, -- 처치 볼트
	lifeDamage: number,
	armor: number,
	regen: number,
}
Balance.ENEMIES = {
	static_blob = { hp = 20, speed = 6, reward = 6, lifeDamage = 1, armor = 0, regen = 0 },
	howl_bat = { hp = 12, speed = 11, reward = 5, lifeDamage = 1, armor = 0, regen = 0 },
	distortion_brute = { hp = 90, speed = 4, reward = 10, lifeDamage = 3, armor = 0.2, regen = 0 },
	glitch_wisp = { hp = 35, speed = 8, reward = 6, lifeDamage = 1, armor = 0, regen = 3 },
	volume_king = { hp = 1200, speed = 3.6, reward = 150, lifeDamage = 15, armor = 0.25, regen = 0 },
} :: { [string]: EnemyStats }

-- 유닛 ------------------------------------------------------------------------------
export type UnitBase = {
	cost: number,
	damage: number,
	range: number,
	cooldown: number,
	splash: number?,
	slow: number?,
	slowDuration: number?,
	income: number?,
	placementLimit: number,
}
Balance.UNITS = {
	kick_drummer = { cost = 200, damage = 8, range = 14, cooldown = 0.8, placementLimit = 8 },
	hihat_sprite = { cost = 250, damage = 3, range = 12, cooldown = 0.25, placementLimit = 8 },
	synth_caster = { cost = 450, damage = 10, range = 16, cooldown = 1.2, splash = 5, placementLimit = 6 },
	bass_golem = {
		cost = 400,
		damage = 7,
		range = 11,
		cooldown = 1.0,
		splash = 4,
		slow = 0.6,
		slowDuration = 1.5,
		placementLimit = 4,
	},
	echo_sniper = { cost = 800, damage = 60, range = 40, cooldown = 2.5, placementLimit = 4 },
	chorus_angel = { cost = 600, damage = 0, range = 0, cooldown = 1, income = 80, placementLimit = 3 },
	prism_diva = { cost = 1500, damage = 30, range = 20, cooldown = 1.2, splash = 7, placementLimit = 2 },
} :: { [string]: UnitBase }

-- 레벨 곡선 (레벨 k = 0..4 증가분)
Balance.LEVEL = {
	MAX = 5,
	DAMAGE_MULT = 1.35, -- 레벨당 피해 ×
	RANGE_PLUS = 1.5, -- 레벨당 사거리 +
	RANGE_PLUS_MAX = 5,
	COOLDOWN_MULT = 0.93, -- 레벨당 쿨다운 ×
	SPLASH_PLUS = 0.5,
	SLOW_MINUS = 0.05, -- 감속 강화 (속도 비율 감소)
	SLOW_FLOOR = 0.3,
	INCOME_PLUS = 0.5, -- 레벨당 수입 +50%
	-- 업그레이드 비용 = 배치 비용 × (COST_BASE + COST_PER_LEVEL × k), 5 단위 반올림
	COST_BASE = 0.45,
	COST_PER_LEVEL = 0.3,
	EVOLVED_DAMAGE = 1.5,
	EVOLVED_RANGE = 1.1,
	SELL_RATIO = 0.7, -- 판매 환급 비율 (총 투자액 기준)
}

-- 메타 경제 (보석은 무료 재화, 판매하지 않음) --------------------------------------------
Balance.ECONOMY = {
	STARTING_GEMS = 300,
	TUTORIAL_GEMS = 100,
	ENDLESS_MILESTONE_GEMS = 25, -- 무한 모드 10웨이브마다
	DAILY_REWARDS = { 20, 25, 30, 35, 40, 50, 80 }, -- 연속 출석 1~7일 (7일째 소환권 1장, 4일째 부활 토큰)
	DAILY_TICKET_DAY = 7,
	DAILY_REVIVE_DAY = 4,
	-- 일일 퀘스트 후보 { 목표, 보석 }
	QUEST_POOL = {
		kill = { { 150, 25 }, { 300, 40 } },
		waves = { { 10, 25 }, { 25, 45 } },
		place = { { 15, 20 }, { 30, 35 } },
		win = { { 1, 40 }, { 2, 60 } },
		play = { { 15, 30 }, { 30, 50 } }, -- 분
		endless = { { 15, 50 } }, -- 무한 모드 도달 웨이브
	} :: { [string]: { { number } } },
	SUMMON_ONE = 50,
	SUMMON_TEN = 450,
	SUMMON_PITY = 60,
	SUMMON_RATES = {
		{ rarity = "common", weight = 0.62 },
		{ rarity = "rare", weight = 0.28 },
		{ rarity = "epic", weight = 0.09 },
		{ rarity = "legendary", weight = 0.01 },
	},
	EVOLUTION = {
		common = { dupes = 2, gems = 100 },
		rare = { dupes = 2, gems = 250 },
		epic = { dupes = 3, gems = 600 },
		legendary = { dupes = 3, gems = 1500 },
	} :: { [string]: { dupes: number, gems: number } },
}

-- 진행 목표 (밸런스 시뮬레이션·스펙이 검사) ---------------------------------------------
Balance.PACING = {
	MAX_IDLE_SECONDS = 90, -- 첫 15~30분 동안 "할 일이 없는" 구간 최대 길이 (구매·웨이브 시작 모두 불가)
	MAX_PURCHASE_GAP = 120, -- 조기 시작을 빼고 "살 것이 없는" 구간 최대 길이
	MIN_MINUTES = 15,
	MAX_MINUTES = 30,
	MAX_WAVE_LIFE_LOSS = 0.25, -- 신규 유저(캐주얼)가 웨이브 하나에서 잃는 라이프 비율 상한 (난이도 벽)
	MAX_DIFFICULTY_JUMP = 0.35, -- 보스 외 웨이브 간 필요 DPS 증가율 상한 (기존 기준과 같음)
}

-- 계산 도우미 (곡선 계산식) -------------------------------------------------------------

function Balance.upgradeCost(baseCost: number, level: number): number
	if level <= 1 then
		return baseCost
	end
	local k = level - 1
	local L = Balance.LEVEL
	return math.floor(baseCost * (L.COST_BASE + L.COST_PER_LEVEL * k) / 5 + 0.5) * 5
end

function Balance.clearBonus(modeId: string, n: number): number
	local W = Balance.WAVE
	return math.floor((W.CLEAR_BONUS_BASE + n * W.CLEAR_BONUS_PER_WAVE) * Balance.MODES[modeId].waveBonusMult)
end

-- 웨이브 중간 보너스 (클리어 보너스의 MID_BONUS_SHARE, 내림)
function Balance.midBonus(modeId: string, n: number): number
	return math.floor(Balance.clearBonus(modeId, n) * Balance.WAVE.MID_BONUS_SHARE)
end

function Balance.earlyBonus(nextWave: number): number
	return Balance.WAVE.EARLY_BONUS_BASE + Balance.WAVE.EARLY_BONUS_PER_WAVE * nextWave
end

function Balance.groupCount(group: any, n: number): number
	return math.min(group.base + math.floor(group.perWave * (n - group.from)), group.cap)
end

function Balance.groupInterval(group: any, n: number): number
	return math.max(group.minInterval, group.interval - group.intervalPerWave * n)
end

return Balance
