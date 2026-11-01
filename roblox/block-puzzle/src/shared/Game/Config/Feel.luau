--!strict
--[[
	손맛(연출) 파라미터 — 클라이언트 Fx 가 읽는다. 순수 데이터라 Lune 으로 검사한다(tests/feel.spec.luau).
	  - 사운드는 Roblox 클라이언트에 기본으로 들어 있는 소리(rbxasset://sounds/…)만 쓴다. 외부 음원·업로드 음원 없음.
	    같은 소리를 재생 속도(PlaybackSpeed)만 바꿔 여러 느낌으로 쓴다(코드 합성).
	  - 모든 수치는 예시 데이터(실기기 테스트 후 조정).
]]

export type SoundDef = { id: string, volume: number, speed: number }
export type ParticleDef = { count: number, lifetime: number, speed: number, size: number }

local Feel = {}

Feel.BUILTIN_SOUND_PREFIX = "rbxasset://sounds/"

Feel.SOUNDS = table.freeze({
	pick = table.freeze({ id = "rbxasset://sounds/clickfast.wav", volume = 0.35, speed = 1.25 }),
	rotate = table.freeze({ id = "rbxasset://sounds/swoosh.wav", volume = 0.3, speed = 1.4 }),
	place = table.freeze({ id = "rbxasset://sounds/button.wav", volume = 0.5, speed = 1.0 }),
	remove = table.freeze({ id = "rbxasset://sounds/button.wav", volume = 0.35, speed = 0.75 }),
	layer = table.freeze({ id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.45, speed = 1.0 }),
	clear = table.freeze({ id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.6, speed = 0.8 }),
	star = table.freeze({ id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.5, speed = 1.2 }),
	reward = table.freeze({ id = "rbxasset://sounds/clickfast.wav", volume = 0.5, speed = 0.9 }),
	error = table.freeze({ id = "rbxasset://sounds/button.wav", volume = 0.4, speed = 0.55 }),
	click = table.freeze({ id = "rbxasset://sounds/clickfast.wav", volume = 0.25, speed = 1.0 }),
} :: { [string]: SoundDef })

-- 별이 하나씩 켜질 때마다 소리를 조금씩 높인다(도-미-솔 느낌, 재생 속도 배수)
Feel.STAR_STEP_SPEED = 0.18
Feel.STAR_DELAY = 0.35 -- 별 사이 간격(초)

Feel.PUNCH = table.freeze({ scale = 1.15, upTime = 0.07, downTime = 0.12 })
Feel.POPUP = table.freeze({ rise = 70, time = 0.9, holdTime = 0.35, textSize = 30 })

Feel.PARTICLES = table.freeze({
	place = table.freeze({ count = 10, lifetime = 0.45, speed = 8, size = 0.5 }),
	layer = table.freeze({ count = 28, lifetime = 0.7, speed = 14, size = 0.7 }),
	clear = table.freeze({ count = 60, lifetime = 1.1, speed = 20, size = 0.9 }),
} :: { [string]: ParticleDef })

-- 버튼 쿨다운(초). 서버 레이트 리밋보다 살짝 길게 잡아 "왜 안 되지?"를 막는다(Remotes.Rules 참고).
Feel.COOLDOWN = table.freeze({ hint = 2, skip = 3, claim = 1 })

-- 정보 줄·버튼 상태를 다시 그리는 간격(초). 매 프레임 문자열을 만들지 않게.
Feel.INFO_REFRESH = 0.25

-- 별 n개를 차례로 켤 때의 { 지연, 재생 속도 } 목록
function Feel.starSequence(stars: number): { { delay: number, speed: number } }
	local out = {}
	local base = Feel.SOUNDS.star.speed
	for i = 1, math.clamp(math.floor(stars), 0, 3) do
		table.insert(
			out,
			{ delay = (i - 1) * Feel.STAR_DELAY, speed = base + (i - 1) * Feel.STAR_STEP_SPEED }
		)
	end
	return out
end

-- 채운 칸 수에 따라 숫자 팝업 문구 크기를 키운다(많이 채울수록 크게)
function Feel.popupScale(cells: number): number
	return math.clamp(1 + (cells - 1) * 0.08, 1, 1.5)
end

return table.freeze(Feel)
