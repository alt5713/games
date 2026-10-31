--!strict
--[[
	연출(손맛) 파라미터 — 클라이언트 전용 연출이 읽는 값. 게임 결과(재화·건설)에는 영향이 없다.
	숫자를 바꿔 느낌을 조정하고, 상태 판정 로직은 UI/HudModel·UI/Feedback(헤드리스 테스트)에 있다.

	사운드는 Roblox 클라이언트에 기본으로 들어 있는 rbxasset://sounds/* 파일만 쓴다(외부 음원·업로드 없음).
	같은 파일을 PlaybackSpeed 로 높낮이를 바꿔 여러 소리처럼 쓴다(코드 합성).
]]

export type Punch = { scale: number, upTime: number, downTime: number }
export type SoundSpec = { id: string, volume: number, speed: number }

local Effects = {}

-- 구매·완공 시 모델 스케일 펀치(커졌다가 원래 크기로)
Effects.PUNCH = table.freeze({
	purchase = table.freeze({ scale = 1.18, upTime = 0.08, downTime = 0.22 }),
	built = table.freeze({ scale = 1.3, upTime = 0.1, downTime = 0.35 }),
	upgrade = table.freeze({ scale = 1.22, upTime = 0.08, downTime = 0.3 }),
	button = table.freeze({ scale = 1.12, upTime = 0.06, downTime = 0.16 }),
}) :: { [string]: Punch }

-- 파티클 한 번에 뿜는 개수 (ParticleEmitter:Emit). 기본 텍스처(엔진 내장 반짝이)를 쓴다.
Effects.PARTICLES = table.freeze({
	purchase = 18,
	built = 40,
	upgrade = 28,
	collect = 14,
})
Effects.PARTICLE_LIFETIME = 0.9

-- 업그레이드 연출: 바닥에서 퍼지는 네온 고리
Effects.RING = table.freeze({ startSize = 4, endSize = 22, time = 0.6, thickness = 0.3 })

-- "+팬" 팝업 숫자
Effects.POPUP = table.freeze({
	rise = 5, -- 스터드 (월드 팝업)
	time = 1.1, -- 초
	hudRise = 36, -- px (HUD 팝업)
	-- 자동 수집 보유자는 매초 입금되므로 이 간격(초)으로 모아서 한 번에 보여 준다.
	autoIncomeEvery = 3,
})

-- 사운드 (Roblox 기본 제공 파일 + 높낮이)
Effects.SOUNDS = table.freeze({
	purchase = table.freeze({ id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.5, speed = 1.0 }),
	built = table.freeze({ id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.6, speed = 1.35 }),
	upgrade = table.freeze({ id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.55, speed = 1.6 }),
	collect = table.freeze({ id = "rbxasset://sounds/clickfast.wav", volume = 0.5, speed = 1.2 }),
	construct = table.freeze({ id = "rbxasset://sounds/swoosh.wav", volume = 0.45, speed = 1.0 }),
	denied = table.freeze({ id = "rbxasset://sounds/button.wav", volume = 0.4, speed = 0.7 }),
	rebirth = table.freeze({ id = "rbxasset://sounds/swoosh.wav", volume = 0.6, speed = 0.8 }),
}) :: { [string]: SoundSpec }

-- 한 번에 화면에 둘 수 있는 연출용 파트 상한(저사양 기기 보호). 넘으면 새 연출을 줄인다.
Effects.MAX_ACTIVE_PARTS = 120

-- 버튼·패드 상태 색 (RGB). 색만으로 전달하지 않도록 상태 글자(state.*)를 함께 쓴다.
Effects.STATE_COLORS = table.freeze({
	affordable = { 80, 210, 120 }, -- 초록: 지금 살 수 있음
	short = { 120, 116, 140 }, -- 회색: 팬 부족
	constructing = { 255, 170, 60 }, -- 주황: 다른 무대 건설 중
	cooldown = { 120, 116, 140 }, -- 회색: 쉬는 시간
	ready = { 80, 210, 120 },
	locked = { 100, 96, 120 },
	owned = { 90, 170, 255 },
}) :: { [string]: { number } }

function Effects.color(state: string): Color3
	local rgb = Effects.STATE_COLORS[state] or Effects.STATE_COLORS.locked
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- 연출 예산: 새 연출이 요청한 파트 수를 남은 예산 안으로 줄인다(0 이면 생략).
function Effects.budget(active: number, requested: number): number
	return math.clamp(Effects.MAX_ACTIVE_PARTS - active, 0, requested)
end

return table.freeze(Effects)
