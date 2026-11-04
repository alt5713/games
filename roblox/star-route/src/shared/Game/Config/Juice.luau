--!strict
--[[
	손맛(연출) 파라미터 — 화면 펀치·숫자 팝업·파티클·사운드를 한곳에 모은다(예시 데이터).
	클라이언트 Effects 는 이 표만 읽고, 판정은 Game/Ui/Feedback·ButtonState(순수 모듈, Feel.spec)가 한다.

	사운드 원칙
	  - Config/Audio.sounds 에 StarRoad 가 올린 rbxassetid 가 있으면 그것을 쓴다(출시용).
	  - 비어 있으면 Roblox 클라이언트에 기본으로 들어 있는 소리(rbxasset://sounds/...)를 쓴다.
	    외부 음원·다른 게임의 효과음은 쓰지 않는다(Feel.spec 이 경로를 검사).
	  - "코드 합성": 같은 기본 소리를 피치(PlaybackSpeed)만 바꿔 여러 번 울려 화음·아르페지오를 만든다.
	    notes = 피치 배율 목록, gap = 음 사이 초. 레이저 충전음은 압력에 따라 피치가 오른다(laserTickPitch).
]]

export type SoundSpec = {
	id: string, -- rbxasset://sounds/... (Roblox 기본 제공)
	volume: number,
	notes: { number }, -- 피치 배율(1 = 원래 높이). 여러 개면 차례로 울린다
	gap: number,
	jitter: number, -- 무작위 피치 흔들림(±)
}

export type EventSpec = {
	sound: string?, -- sounds 의 키
	particles: number, -- 파티클 개수(0 = 없음)
	color: { number },
	punch: string?, -- 펀치할 HUD 요소("credits" | "cargo" | "fuel" | "objective" | "laser")
	flash: { number }?, -- 화면 색 번쩍임
	shake: number?, -- 카메라 흔들림 세기(스터드, 0 = 없음)
}

local BUILTIN = "rbxasset://sounds/"
local PING = BUILTIN .. "electronicpingshort.wav"
local SWOOSH = BUILTIN .. "swoosh.wav"
local HIT = BUILTIN .. "hit.wav"
local SNAP = BUILTIN .. "snap.wav"
local CLICK = BUILTIN .. "clickfast.wav"

local function sound(id: string, volume: number, notes: { number }, gap: number?, jitter: number?): SoundSpec
	return { id = id, volume = volume, notes = notes, gap = gap or 0, jitter = jitter or 0 }
end

local sounds: { [string]: SoundSpec } = {
	-- 채굴
	crack = sound(HIT, 0.6, { 0.75, 1.1 }, 0.05, 0.08), -- "쩍!" 둔한 타격 + 높은 울림
	fizzle = sound(CLICK, 0.35, { 0.7, 0.6 }, 0.07), -- 너무 약함: 김빠지는 두 음
	overheat = sound(SNAP, 0.55, { 0.6, 0.5 }, 0.09), -- 과열
	laser_tick = sound(CLICK, 0.18, { 1.0 }, 0, 0.02), -- 누르는 동안 압력 따라 피치 상승
	pop = sound(PING, 0.25, { 1.5 }, 0, 0.12), -- 조각 수거
	discovery = sound(PING, 0.45, { 1.0, 1.26, 1.5, 2.0 }, 0.07),
	cargo_full = sound(SNAP, 0.5, { 0.8, 0.8 }, 0.12),
	-- 교역·성장
	sell = sound(PING, 0.45, { 1.0, 1.5 }, 0.08),
	buy = sound(PING, 0.4, { 1.26, 1.0 }, 0.08),
	upgrade = sound(PING, 0.5, { 1.0, 1.26, 1.5 }, 0.06),
	ship = sound(PING, 0.55, { 1.0, 1.26, 1.5, 2.0, 2.5 }, 0.07),
	contract = sound(PING, 0.45, { 1.12, 1.5 }, 0.09),
	reward = sound(PING, 0.5, { 1.5, 1.26, 1.5, 2.0 }, 0.09), -- 출석·의뢰·비행 상자·튜토리얼 묶음
	-- 항로·워프
	launch = sound(SWOOSH, 0.6, { 1.2 }),
	warp_charge = sound(SWOOSH, 0.45, { 0.6, 0.75, 0.9 }, 0.4),
	warp = sound(SWOOSH, 0.65, { 0.8, 1.1 }, 0.12),
	-- 해적 조우
	raid_appear = sound(SWOOSH, 0.7, { 0.55, 0.6 }, 0.25),
	raid_hit = sound(HIT, 0.2, { 1.4 }, 0, 0.15),
	plundered = sound(SNAP, 0.5, { 0.7 }),
	raid_win = sound(PING, 0.6, { 1.0, 1.26, 1.5, 2.0 }, 0.08),
	-- 버튼
	click = sound(CLICK, 0.35, { 1.1 }, 0, 0.05),
	deny = sound(CLICK, 0.35, { 0.6, 0.55 }, 0.08),
}

local events: { [string]: EventSpec } = {
	crack = { sound = "crack", particles = 50, color = { 255, 230, 150 }, shake = 0.35 },
	fizzle = { sound = "fizzle", particles = 0, color = { 190, 200, 240 } },
	overheat = { sound = "overheat", particles = 24, color = { 255, 90, 60 }, punch = "laser" },
	pop = { sound = "pop", particles = 10, color = { 255, 240, 160 }, punch = "cargo" },
	discovery = {
		sound = "discovery",
		particles = 36,
		color = { 140, 255, 220 },
		punch = "credits",
		flash = { 170, 255, 230 },
	},
	cargo_full = { sound = "cargo_full", particles = 0, color = { 240, 110, 110 }, punch = "cargo" },
	sell = { sound = "sell", particles = 30, color = { 255, 220, 90 }, punch = "credits" },
	buy = { sound = "buy", particles = 20, color = { 160, 230, 140 }, punch = "cargo" },
	upgrade = { sound = "upgrade", particles = 30, color = { 140, 200, 255 }, punch = "credits" },
	ship = { sound = "ship", particles = 60, color = { 140, 200, 255 }, flash = { 200, 230, 255 } },
	contract = { sound = "contract", particles = 24, color = { 255, 200, 120 }, punch = "objective" },
	daily = { sound = "reward", particles = 30, color = { 255, 210, 120 }, punch = "credits" },
	refuel = { sound = "buy", particles = 16, color = { 120, 230, 255 }, punch = "fuel" },
	launch = { sound = "launch", particles = 20, color = { 255, 210, 90 } },
	warp_charge = { sound = "warp_charge", particles = 0, color = { 200, 160, 255 }, punch = "fuel" },
	warp = {
		sound = "warp",
		particles = 30,
		color = { 200, 160, 255 },
		flash = { 200, 170, 255 },
		shake = 0.5,
	},
	raid_appear = {
		sound = "raid_appear",
		particles = 0,
		color = { 255, 120, 140 },
		flash = { 255, 150, 160 },
		shake = 0.6,
	},
	raid_hit = { sound = "raid_hit", particles = 4, color = { 255, 120, 140 } },
	plundered = { sound = "plundered", particles = 12, color = { 230, 70, 90 }, punch = "cargo" },
	raid_win = {
		sound = "raid_win",
		particles = 80,
		color = { 255, 120, 140 },
		flash = { 255, 200, 210 },
		shake = 1.0,
		punch = "credits",
	},
	click = { sound = "click", particles = 0, color = { 255, 255, 255 } },
	deny = { sound = "deny", particles = 0, color = { 240, 110, 110 } },
}

return table.freeze({
	sounds = table.freeze(sounds),
	events = table.freeze(events),
	-- 서버가 Effect 원격으로 보내는 이름(서비스 코드). Feel.spec 이 모두 events 에 있는지 검사한다
	SERVER_EVENTS = table.freeze({
		"crack",
		"overheat",
		"pop",
		"discovery",
		"cargo_full",
		"sell",
		"buy",
		"upgrade",
		"ship",
		"contract",
		"daily",
		"refuel",
		"warp_charge",
		"warp",
		"raid_appear",
		"raid_hit",
		"plundered",
		"raid_win",
	}),
	-- 펀치(살짝 커졌다 돌아오기): 최대 배율, 길이(초)
	PUNCH_SCALE = 1.14,
	PUNCH_SECONDS = 0.22,
	-- 숫자 팝업: 떠오르는 높이(화면 비율 / 월드 스터드), 보이는 시간, 동시에 보이는 최대 개수
	POPUP_RISE = 0.06,
	POPUP_WORLD_RISE = 5,
	POPUP_SECONDS = 0.9,
	POPUP_MAX = 6,
	-- 작은 팝업(수거 +1)은 너무 많이 뜨지 않게 묶는다(초)
	POPUP_MERGE_SECONDS = 0.35,
	-- 파티클 풀 크기(이펙트마다 Part 를 새로 만들지 않고 돌려 쓴다)
	PARTICLE_POOL = 6,
	PARTICLE_MAX = 80, -- 한 번에 뿜는 최대 개수(모바일 프레임 보호)
	-- 버튼을 누른 뒤 같은 버튼을 다시 누를 수 있을 때까지(초). 서버 레이트 리밋보다 짧고 연타 표시용
	BUTTON_COOLDOWN = 0.45,
	-- 레이저 충전음: 누르는 동안 이 간격(초)마다, 피치는 압력 0 → 1 에서 LOW → HIGH
	LASER_TICK_SECONDS = 0.18,
	LASER_TICK_LOW = 0.7,
	LASER_TICK_HIGH = 1.9,
	-- 화면 번쩍임 세기·길이
	FLASH_BRIGHTNESS = 0.3,
	FLASH_SECONDS = 0.6,
	SHAKE_SECONDS = 0.35,
	-- 소리 전체 크기(0~1). 출시 전 설정 창에서 조절할 수 있게 한곳에 둔다
	MASTER_VOLUME = 0.8,
})
