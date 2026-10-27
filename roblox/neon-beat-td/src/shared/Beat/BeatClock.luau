--!strict
-- 서버 권위 비트 시계 (순수 로직).
-- 비트는 "매치 고정 스텝 수"로 정수 계산한다: beat = steps * bpm // (60 * STEP_RATE).
-- 실수 누적이 없어서 몇 시간을 돌려도 오차가 쌓이지 않는다(이전 문제: 클라이언트가 os.clock 으로 따로 세면 드리프트).
-- 비트 시간은 시뮬레이션 시간이다: 2배속이면 박자도 2배, 부활 대기 중에는 멈춘다.

local BeatClock = {}

BeatClock.STEP_RATE = 20 -- MatchState.STEP = 1/20 과 같아야 한다
BeatClock.DROP_EVERY = 8 -- 8박마다 "비트 드롭"
BeatClock.DROP_DAMAGE_MULT = 1.25
BeatClock.PERFECT_WINDOW = 0.07 -- 초 (판정 창, 실제 시간)
BeatClock.GOOD_WINDOW = 0.14
BeatClock.MAX_LATENCY_COMP = 0.3 -- 지연 보정 상한 (초, 단방향)
BeatClock.HYPE_MAX = 16
BeatClock.HYPE_BEATS = 8 -- 하이프 발동 시 지속 박 수
BeatClock.HYPE_DAMAGE_MULT = 1.15

-- 정수 박 번호 (0부터). steps 는 0 이상 정수
function BeatClock.beatIndex(steps: number, bpm: number): number
	return (steps * bpm) // (60 * BeatClock.STEP_RATE)
end

-- 실수 박 위치 (표시·판정용)
function BeatClock.beatPosition(steps: number, bpm: number): number
	return steps * bpm / (60 * BeatClock.STEP_RATE)
end

-- 이 스텝이 새 박의 시작인지 (이전 스텝과 박 번호가 다름)
function BeatClock.isBeatStart(steps: number, bpm: number): boolean
	return steps > 0 and BeatClock.beatIndex(steps, bpm) ~= BeatClock.beatIndex(steps - 1, bpm)
end

function BeatClock.isDrop(beat: number): boolean
	return beat > 0 and beat % BeatClock.DROP_EVERY == 0
end

export type Judgement = "perfect" | "good" | "miss"

-- 박 입력 판정 (서버). claimedBeat: 클라이언트가 노린 박 번호(정수)
-- serverPos: 서버가 입력을 받은 시점의 박 위치(실수), oneWayLatency: 추정 단방향 지연(초)
-- speed: 배속. 반환: 판정, 오차(초)
function BeatClock.judge(
	claimedBeat: number,
	serverPos: number,
	bpm: number,
	speed: number,
	oneWayLatency: number
): (Judgement, number)
	local beatSec = 60 / bpm / math.max(speed, 1) -- 실제 시간 기준 박 길이
	local latency = math.clamp(oneWayLatency, 0, BeatClock.MAX_LATENCY_COMP)
	local clientPos = serverPos - latency / beatSec -- 클라이언트가 눌렀을 때의 박 위치 추정
	local errSec = math.abs(clientPos - claimedBeat) * beatSec
	if errSec <= BeatClock.PERFECT_WINDOW then
		return "perfect", errSec
	elseif errSec <= BeatClock.GOOD_WINDOW then
		return "good", errSec
	end
	return "miss", errSec
end

return BeatClock
