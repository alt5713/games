--!strict
-- 게임 손맛(연출) 파라미터 + 순수 계산. 클라이언트 Fx 컨트롤러는 여기 값만 읽는다.
-- 사운드: Roblox 엔진 기본 제공 사운드(rbxasset://sounds/…)만 쓰고, 같은 소리의 재생 속도(피치)를 바꿔
-- 음계를 "합성"한다. 외부 음원·외부 IP 없음. 사운드가 없거나 막혀도 게임은 그대로 진행된다(pcall).
-- 움직임 줄이기(reducedMotion) 설정이면 트윈·파티클을 줄이고 숫자 팝업은 제자리에 잠깐 보여 준다.

local Juice = {}

export type SoundSpec = {
	id: string, -- rbxasset:// 기본 제공 사운드
	volume: number, -- 0~1
	notes: { number }, -- 반음 단위 피치 (여러 개면 짧은 아르페지오)
	gap: number, -- 아르페지오 음 간격(초)
	minInterval: number, -- 같은 종류 소리 최소 간격(초) — 연사 유닛이 소리로 화면을 덮지 않게
}

local PING = "rbxasset://sounds/electronicpingshort.wav"
local CLICK = "rbxasset://sounds/clickfast.wav"
local BUTTON = "rbxasset://sounds/button.wav"
local SWOOSH = "rbxasset://sounds/swoosh.wav"

Juice.SOUNDS = {
	click = { id = BUTTON, volume = 0.35, notes = { 0 }, gap = 0, minInterval = 0.05 },
	place = { id = SWOOSH, volume = 0.45, notes = { -3 }, gap = 0, minInterval = 0.1 },
	fire = { id = CLICK, volume = 0.12, notes = { 8 }, gap = 0, minInterval = 0.07 },
	kill = { id = PING, volume = 0.25, notes = { 7 }, gap = 0, minInterval = 0.05 },
	collect = { id = PING, volume = 0.3, notes = { 12 }, gap = 0, minInterval = 0.12 },
	upgrade = { id = PING, volume = 0.45, notes = { 0, 4, 7 }, gap = 0.07, minInterval = 0.15 },
	reward = { id = PING, volume = 0.5, notes = { 0, 4, 7, 12 }, gap = 0.08, minInterval = 0.3 },
	deny = { id = BUTTON, volume = 0.35, notes = { -7 }, gap = 0, minInterval = 0.2 },
	wave = { id = SWOOSH, volume = 0.4, notes = { 3 }, gap = 0, minInterval = 0.5 },
} :: { [string]: SoundSpec }

-- 5음 음계(펜타토닉). 연속 처치(콤보)마다 한 칸씩 올라가 "띠링띠링" 상승감을 준다.
Juice.PENTATONIC = { 0, 2, 4, 7, 9, 12, 14, 16, 19, 21 }
Juice.COMBO_WINDOW = 0.6 -- 초: 이 안에 다음 처치가 오면 콤보 유지

-- 버튼·유닛 "펀치"(살짝 커졌다 돌아오기)
Juice.PUNCH = {
	button = { scale = 1.12, up = 0.05, down = 0.12 },
	unit = { scale = 1.3, up = 0.06, down = 0.16 },
	popup = { scale = 1.25, up = 0.06, down = 0.14 },
	deny = { scale = 0.92, up = 0.04, down = 0.1 },
}

-- 숫자 팝업 (월드 BillboardGui)
Juice.POPUP = {
	rise = 3.5, -- 스터드
	life = 0.9, -- 초
	maxActive = 24, -- 동시에 보이는 팝업 상한 (풀 크기)
	mergeWindow = 0.25, -- 초: 같은 종류·가까운 팝업은 하나로 합친다 (처치가 몰려도 인스턴스 증가 없음)
	mergeRadius = 4, -- 스터드
}

-- 파티클 (ParticleEmitter:Emit 개수). 초당 예산을 넘으면 줄인다.
Juice.PARTICLES = {
	place = 16,
	kill = 6,
	upgrade = 22,
	boss = 40,
	budgetPerSecond = 160,
}

-- 발사 섬광 (유닛 몸통이 잠깐 밝아짐)
Juice.FIRE_FLASH = { duration = 0.08, brighten = 0.45, maxPerFrame = 12 }

-- 반음 → 재생 속도 (2^(n/12))
function Juice.pitch(semitones: number): number
	return 2 ^ (semitones / 12)
end

-- 콤보 n번째(1부터) 처치 음 (반음). 음계 끝에 닿으면 그 음을 유지한다.
function Juice.comboNote(combo: number): number
	local i = math.clamp(math.floor(combo), 1, #Juice.PENTATONIC)
	return Juice.PENTATONIC[i]
end

-- 콤보 갱신: 직전 처치 시각과 지금 시각으로 다음 콤보 수
function Juice.nextCombo(combo: number, lastAt: number?, now: number): number
	if lastAt ~= nil and now - lastAt <= Juice.COMBO_WINDOW then
		return combo + 1
	end
	return 1
end

-- 소리 재생 간격 제한 (종류별). 상태 테이블을 받아 순수하게 판정·갱신한다.
function Juice.allowSound(state: { [string]: number }, kind: string, now: number): boolean
	local spec = Juice.SOUNDS[kind]
	if not spec then
		return false
	end
	local last = state[kind]
	if last ~= nil and now - last < spec.minInterval then
		return false
	end
	state[kind] = now
	return true
end

-- 파티클 개수: 움직임 줄이기면 0, 초당 예산 안에서만 (budget = { windowStart, used })
function Juice.particleCount(
	kind: string,
	reducedMotion: boolean,
	budget: { windowStart: number, used: number },
	now: number
): number
	if reducedMotion then
		return 0
	end
	local want = (Juice.PARTICLES :: any)[kind]
	if type(want) ~= "number" then
		return 0
	end
	if now - budget.windowStart >= 1 then
		budget.windowStart = now
		budget.used = 0
	end
	local left = Juice.PARTICLES.budgetPerSecond - budget.used
	local n = math.max(0, math.min(want, left))
	budget.used += n
	return n
end

-- 펀치 키프레임: { {scale, duration}, ... } — 움직임 줄이기면 빈 목록
function Juice.punchFrames(kind: string, reducedMotion: boolean): { { number } }
	local p = (Juice.PUNCH :: any)[kind]
	if reducedMotion or not p then
		return {}
	end
	return { { p.scale, p.up }, { 1, p.down } }
end

return Juice
