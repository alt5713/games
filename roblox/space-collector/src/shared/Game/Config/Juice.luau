--!strict
--[[
	손맛(연출) 파라미터 — 화면 펀치·숫자 팝업·파티클·사운드를 한곳에 모은다(예시 데이터).
	클라이언트 Effects 는 이 표만 읽고, 판정은 Game/Ui/Feedback·ButtonState(순수 모듈, Feel.spec)가 한다.

	사운드 원칙
	  - Config/Audio.sounds 에 StarRoad 가 올린 rbxassetid 가 있으면 그것을 쓴다(출시용).
	  - 비어 있으면 Roblox 클라이언트에 기본으로 들어 있는 소리(rbxasset://sounds/...)를 쓴다.
	    외부 음원·다른 게임의 효과음은 쓰지 않는다.
	  - "코드 합성": 같은 기본 소리를 피치(PlaybackSpeed)만 바꿔 여러 번 울려 화음·아르페지오를 만든다.
	    notes = 피치 배율 목록, gap = 음 사이 초.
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
	punch: string?, -- 펀치할 HUD 요소("credits" | "tank" | "suck" | "objective")
	flash: { number }?, -- 화면 색 번쩍임
	shake: number?, -- 카메라 흔들림 세기(스터드, 0 = 없음)
}

local BUILTIN = "rbxasset://sounds/"

local sounds: { [string]: SoundSpec } = {
	pop = {
		id = BUILTIN .. "electronicpingshort.wav",
		volume = 0.25,
		notes = { 1.5 },
		gap = 0,
		jitter = 0.12,
	},
	discovery = {
		id = BUILTIN .. "electronicpingshort.wav",
		volume = 0.45,
		notes = { 1.0, 1.26, 1.5, 2.0 },
		gap = 0.07,
		jitter = 0,
	},
	sell = {
		id = BUILTIN .. "electronicpingshort.wav",
		volume = 0.45,
		notes = { 1.0, 1.5 },
		gap = 0.08,
		jitter = 0,
	},
	upgrade = {
		id = BUILTIN .. "electronicpingshort.wav",
		volume = 0.5,
		notes = { 1.0, 1.26, 1.5 },
		gap = 0.06,
		jitter = 0,
	},
	daily = {
		id = BUILTIN .. "electronicpingshort.wav",
		volume = 0.5,
		notes = { 1.5, 1.26, 1.5, 2.0 },
		gap = 0.09,
		jitter = 0,
	},
	tank_full = { id = BUILTIN .. "snap.wav", volume = 0.5, notes = { 0.8 }, gap = 0, jitter = 0 },
	warp = { id = BUILTIN .. "swoosh.wav", volume = 0.6, notes = { 0.8 }, gap = 0, jitter = 0 },
	launch = { id = BUILTIN .. "swoosh.wav", volume = 0.6, notes = { 1.2 }, gap = 0, jitter = 0 },
	boss_appear = {
		id = BUILTIN .. "swoosh.wav",
		volume = 0.7,
		notes = { 0.55, 0.6 },
		gap = 0.25,
		jitter = 0,
	},
	boss_hit = { id = BUILTIN .. "hit.wav", volume = 0.2, notes = { 1.4 }, gap = 0, jitter = 0.15 },
	boss_break = {
		id = BUILTIN .. "hit.wav",
		volume = 0.7,
		notes = { 0.7, 1.0, 1.4 },
		gap = 0.08,
		jitter = 0,
	},
	click = { id = BUILTIN .. "clickfast.wav", volume = 0.35, notes = { 1.1 }, gap = 0, jitter = 0.05 },
	deny = { id = BUILTIN .. "clickfast.wav", volume = 0.35, notes = { 0.6, 0.55 }, gap = 0.08, jitter = 0 },
}

local events: { [string]: EventSpec } = {
	pop = { sound = "pop", particles = 10, color = { 255, 240, 160 }, punch = "tank" },
	discovery = {
		sound = "discovery",
		particles = 36,
		color = { 140, 255, 220 },
		punch = "credits",
		flash = { 170, 255, 230 },
	},
	sell = { sound = "sell", particles = 30, color = { 255, 220, 90 }, punch = "credits" },
	upgrade = { sound = "upgrade", particles = 30, color = { 140, 200, 255 }, punch = "credits" },
	daily = { sound = "daily", particles = 30, color = { 255, 210, 120 }, punch = "credits" },
	tank_full = { sound = "tank_full", particles = 0, color = { 240, 110, 110 }, punch = "tank" },
	warp = { sound = "warp", particles = 30, color = { 200, 160, 255 }, flash = { 200, 170, 255 } },
	launch = { sound = "launch", particles = 20, color = { 255, 210, 90 }, punch = "suck" },
	boss_appear = { sound = "boss_appear", particles = 0, color = { 220, 140, 255 }, shake = 0.6 },
	boss_hit = { sound = "boss_hit", particles = 4, color = { 220, 140, 255 } },
	boss_break = {
		sound = "boss_break",
		particles = 80,
		color = { 220, 140, 255 },
		flash = { 230, 190, 255 },
		shake = 1.2,
		punch = "credits",
	},
	click = { sound = "click", particles = 0, color = { 255, 255, 255 } },
	deny = { sound = "deny", particles = 0, color = { 240, 110, 110 } },
}

return table.freeze({
	sounds = table.freeze(sounds),
	events = table.freeze(events),
	-- 펀치(살짝 커졌다 돌아오기): 최대 배율, 길이(초)
	PUNCH_SCALE = 1.14,
	PUNCH_SECONDS = 0.22,
	-- 숫자 팝업: 떠오르는 높이(화면 비율 / 월드 스터드), 보이는 시간, 동시에 보이는 최대 개수
	POPUP_RISE = 0.06,
	POPUP_WORLD_RISE = 5,
	POPUP_SECONDS = 0.9,
	POPUP_MAX = 6,
	-- 작은 팝업(흡입 +2)은 너무 많이 뜨지 않게 묶는다(초)
	POPUP_MERGE_SECONDS = 0.35,
	-- 파티클 풀 크기(이펙트마다 Part 를 새로 만들지 않고 돌려 쓴다)
	PARTICLE_POOL = 6,
	-- 버튼을 누른 뒤 같은 버튼을 다시 누를 수 있을 때까지(초). 서버 레이트 리밋보다 짧고 연타 표시용
	BUTTON_COOLDOWN = 0.45,
	-- 화면 번쩍임 세기·길이
	FLASH_BRIGHTNESS = 0.3,
	FLASH_SECONDS = 0.6,
	SHAKE_SECONDS = 0.35,
	-- 소리 전체 크기(0~1). 출시 전 설정 창에서 조절할 수 있게 한곳에 둔다
	MASTER_VOLUME = 0.8,
})
