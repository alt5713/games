--!strict
--[[
	손맛(게임 필) 연출 파라미터(품질 Phase 2). 모든 숫자는 플레이 테스트 전 예시 데이터다.
	연출은 클라이언트만 쓰고 판정에는 영향이 없다(히트 판정·피해·무적은 서버).

	사운드 원칙
	  - Roblox 클라이언트에 기본으로 들어 있는 소리(rbxasset://sounds/...)만 쓴다. 외부 음원·업로드 음원 없음.
	  - 같은 소리를 높낮이(PlaybackSpeed)·음 배열(notes)로 바꿔 "코드로 합성"한다(예: 승리 = 핑 3음 아르페지오).
	  - tests/feel.spec 이 모든 id 가 rbxasset://sounds/ 로 시작하는지 검사한다.
	연령 등급 "약함(Mild)": 피·비명 소리 없음. 쓰러짐은 낮은 종소리, 적은 불씨 조각 파티클로 흩어진다.
]]

export type Sound = {
	id: string,
	volume: number,
	speed: number, -- 기본 높낮이
	jitter: number, -- 매번 ±jitter 만큼 높낮이를 흔들어 반복감을 줄인다
	notes: { number }?, -- 있으면 speed 에 곱한 음을 차례로 낸다(코드 합성 아르페지오)
	gap: number?, -- notes 사이 간격(초)
	cooldown: number?, -- 이 시간 안에 같은 소리를 다시 내지 않는다(연타·스팸 방지)
}

export type Popup = {
	color: string, -- Theme 색 이름
	scale: number, -- 글자 크기 배율(1 = 기본)
	rise: number, -- 위로 떠오르는 거리(픽셀)
	life: number, -- 보이는 시간(초)
}

export type Punch = {
	scale: number, -- UIScale 최대값(1.0 → scale → 1.0)
	time: number, -- 한 번 튀는 시간(초)
	shake: number?, -- 카메라 흔들림(스터드)
	shakeTime: number?,
}

export type ButtonStyle = {
	color: string, -- 버튼 바탕 Theme 색 이름
	stroke: string?, -- 테두리 Theme 색 이름(nil = 원래 색)
	labelKey: string?, -- 버튼 글자 대신 보일 Strings 키(nil = 원래 이름)
}

local B = "rbxasset://sounds/"

local sounds: { [string]: Sound } = {
	-- 공격·방어
	swing_light = { id = B .. "swordslash.wav", volume = 0.45, speed = 1.15, jitter = 0.08, cooldown = 0.05 },
	swing_heavy = { id = B .. "swordlunge.wav", volume = 0.6, speed = 0.85, jitter = 0.05 },
	hit_dealt = { id = B .. "snap.wav", volume = 0.5, speed = 1.0, jitter = 0.1, cooldown = 0.04 },
	hit_crit = {
		id = B .. "snap.wav",
		volume = 0.7,
		speed = 0.7,
		jitter = 0.03,
		notes = { 1, 1.5 },
		gap = 0.06,
	},
	hit_taken = { id = B .. "collide.wav", volume = 0.55, speed = 0.9, jitter = 0.08, cooldown = 0.08 },
	guard = { id = B .. "unsheath.wav", volume = 0.45, speed = 1.3, jitter = 0.06 },
	guard_break = { id = B .. "collide.wav", volume = 0.7, speed = 0.6, jitter = 0.02 },
	parry = {
		id = B .. "electronicpingshort.wav",
		volume = 0.6,
		speed = 1.4,
		jitter = 0.02,
		notes = { 1, 1.33 },
		gap = 0.05,
	},
	roll = { id = B .. "swoosh.wav", volume = 0.4, speed = 1.1, jitter = 0.1, cooldown = 0.1 },
	no_stamina = { id = B .. "button.wav", volume = 0.35, speed = 0.6, jitter = 0, cooldown = 0.4 },
	flask = { id = B .. "electronicpingshort.wav", volume = 0.35, speed = 0.8, jitter = 0.02 },
	healed = { id = B .. "electronicpingshort.wav", volume = 0.4, speed = 1.2, jitter = 0.02 },

	-- 등불·불씨
	lantern_light = {
		id = B .. "electronicpingshort.wav",
		volume = 0.55,
		speed = 0.8,
		jitter = 0,
		notes = { 1, 1.25, 1.5, 2 },
		gap = 0.09,
	},
	lantern_rest = {
		id = B .. "electronicpingshort.wav",
		volume = 0.4,
		speed = 0.7,
		jitter = 0,
		notes = { 1, 1.5 },
		gap = 0.16,
	},
	embers = { id = B .. "clickfast.wav", volume = 0.35, speed = 1.4, jitter = 0.1, cooldown = 0.08 },
	recovered = {
		id = B .. "electronicpingshort.wav",
		volume = 0.5,
		speed = 1.0,
		jitter = 0,
		notes = { 1, 1.26, 1.5 },
		gap = 0.07,
	},
	level_up = {
		id = B .. "electronicpingshort.wav",
		volume = 0.55,
		speed = 0.9,
		jitter = 0,
		notes = { 1, 1.26, 1.5, 2 },
		gap = 0.08,
	},
	asleep = { id = B .. "bass.wav", volume = 0.45, speed = 0.55, jitter = 0 },

	-- 보스·중간 보스 예고(노랑 = 막기·쳐내기, 빨강 = 구르기) — 색마다 소리가 달라 화면을 안 봐도 안다
	telegraph_yellow = { id = B .. "unsheath.wav", volume = 0.6, speed = 0.75, jitter = 0 },
	telegraph_red = {
		id = B .. "bass.wav",
		volume = 0.75,
		speed = 0.9,
		jitter = 0,
		notes = { 1, 1 },
		gap = 0.12,
	},
	imminent = { id = B .. "electronicpingshort.wav", volume = 0.7, speed = 1.6, jitter = 0 },
	boss_intro = {
		id = B .. "bass.wav",
		volume = 0.7,
		speed = 0.5,
		jitter = 0,
		notes = { 1, 0.75 },
		gap = 0.35,
	},
	phase2 = {
		id = B .. "bass.wav",
		volume = 0.8,
		speed = 0.45,
		jitter = 0,
		notes = { 1, 0.9, 0.8 },
		gap = 0.25,
	},
	stagger = { id = B .. "collide.wav", volume = 0.6, speed = 0.75, jitter = 0.03 },
	victory = {
		id = B .. "electronicpingshort.wav",
		volume = 0.7,
		speed = 0.8,
		jitter = 0,
		notes = { 1, 1.26, 1.5, 2, 2.52 },
		gap = 0.11,
	},
	enemy_burst = { id = B .. "clickfast.wav", volume = 0.45, speed = 0.9, jitter = 0.1 },

	-- 화면
	ui_click = { id = B .. "button.wav", volume = 0.3, speed = 1.0, jitter = 0.03, cooldown = 0.05 },
	ui_denied = { id = B .. "button.wav", volume = 0.35, speed = 0.55, jitter = 0, cooldown = 0.3 },
	toast = { id = B .. "clickfast.wav", volume = 0.25, speed = 1.2, jitter = 0, cooldown = 0.3 },
}

local popups: { [string]: Popup } = {
	dealt = { color = "TEXT", scale = 1.0, rise = 46, life = 0.7 },
	broke = { color = "ACCENT", scale = 1.2, rise = 52, life = 0.8 },
	crit = { color = "ACCENT", scale = 1.5, rise = 64, life = 1.0 },
	taken = { color = "HP", scale = 1.1, rise = 40, life = 0.8 },
	guard = { color = "SUB", scale = 0.95, rise = 36, life = 0.7 },
	healed = { color = "STAMINA", scale = 1.1, rise = 50, life = 0.9 },
	embers = { color = "ACCENT", scale = 1.15, rise = 60, life = 1.1 },
	status = { color = "SUB", scale = 1.0, rise = 30, life = 0.75 },
	warn = { color = "BAD", scale = 1.0, rise = 24, life = 0.8 },
	now_red = { color = "RED", scale = 1.6, rise = 10, life = 0.45 },
	now_yellow = { color = "YELLOW", scale = 1.6, rise = 10, life = 0.45 },
}

local punches: { [string]: Punch } = {
	dealt = { scale = 1.06, time = 0.08, shake = 0.08, shakeTime = 0.06 },
	crit = { scale = 1.12, time = 0.12, shake = 0.25, shakeTime = 0.14 },
	taken = { scale = 1.1, time = 0.12, shake = 0.3, shakeTime = 0.16 },
	guard = { scale = 1.04, time = 0.08, shake = 0.1, shakeTime = 0.08 },
	guardBreak = { scale = 1.12, time = 0.14, shake = 0.35, shakeTime = 0.2 },
	parry = { scale = 1.1, time = 0.1, shake = 0.12, shakeTime = 0.08 },
	no_stamina = { scale = 1.12, time = 0.14 },
	embers = { scale = 1.18, time = 0.16 },
	healed = { scale = 1.1, time = 0.14 },
	level_up = { scale = 1.25, time = 0.2 },
	phase2 = { scale = 1.0, time = 0.1, shake = 0.4, shakeTime = 1.2 },
	victory = { scale = 1.2, time = 0.24, shake = 0.15, shakeTime = 0.3 },
}

-- 파티클(불씨 조각). 인스턴스를 새로 만들지 않고 미리 만든 ParticleEmitter 에서 Emit 한다.
local particles: { [string]: number } = {
	enemy_burst = 14, -- 적이 불씨 조각으로 흩어질 때
	boss_burst = 40,
	lantern_light = 24,
	lantern_rest = 10,
	embers = 8,
	recovered = 16,
	level_up = 20,
	parry = 10,
}

-- 버튼 상태(가능/부족/없음/쿨다운/막힘) 색 이름과 글자 키. 색만으로 구분하지 않고 글자도 바꾼다(색약 배려).
local buttons: { [string]: ButtonStyle } = {
	ready = { color = "BG" },
	low = { color = "WARN", stroke = "YELLOW", labelKey = "btn.low" },
	empty = { color = "DISABLED", stroke = "BAD", labelKey = "btn.empty" },
	cooldown = { color = "DISABLED", stroke = "SUB", labelKey = "btn.cooldown" },
	blocked = { color = "DISABLED", stroke = "SUB", labelKey = "btn.blocked" },
}

return table.freeze({
	SOUND_PREFIX = B,
	sounds = table.freeze(sounds),
	popups = table.freeze(popups),
	punches = table.freeze(punches),

	-- 숫자 팝업: 한 번에 보이는 최대 개수(오래된 것부터 지움)와 겹치지 않게 쌓는 간격
	POPUP_MAX = 6,
	POPUP_STACK = 26, -- 픽셀
	POPUP_SPREAD = 60, -- 좌우로 흩는 폭(픽셀)

	-- 파티클(불씨 조각). 인스턴스를 새로 만들지 않고 미리 만든 ParticleEmitter 에서 Emit 한다.
	PARTICLES = table.freeze(particles),
	PARTICLE_MAX_PER_SECOND = 120, -- 한 클라이언트가 1초에 낼 수 있는 파티클 상한(저사양 보호)

	-- 버튼 상태(가능/부족/쿨다운) 색 이름과 글자 키. 색만으로 구분하지 않고 글자도 바꾼다(색약 배려).
	BUTTON = table.freeze(buttons),

	-- 바닥 예고 표시 깜빡임(초당 횟수)과 투명도 범위. "지금!" 이후에는 더 빨라진다.
	TELEGRAPH_PULSE_HZ = 3,
	TELEGRAPH_PULSE_HZ_IMMINENT = 8,
	TELEGRAPH_TRANSPARENCY = table.freeze({ 0, 0.55 }), -- LocalTransparencyModifier 범위

	-- 보스 2페이즈 전환: 화면 번쩍임 시간, 처치 보상: 보상 띠 시간
	PHASE_FLASH = 0.35,
	VICTORY_BANNER = 4,
})
