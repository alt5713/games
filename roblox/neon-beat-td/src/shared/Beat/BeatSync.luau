--!strict
-- 클라이언트 비트 위치 추정기 (순수 로직, 테스트 대상).
-- 서버 스냅샷: (서버 박 위치, 서버 전송 시각, 배속, 진행 여부). 클라이언트는 같은 시계(GetServerTimeNow)로
-- 전송 지연을 보정한 목표 위치를 구하고, 로컬 위치를 부드럽게 수렴시킨다.
--  - 작은 오차: 초당 CORRECTION_RATE 비율로 보정 (화면 펄스가 튀지 않게)
--  - 큰 오차(SNAP_BEATS 이상): 즉시 맞춤
--  - 박 번호는 뒤로 가지 않는다(같은 박 펄스 중복 방지)

local BeatClock = require(script.Parent.BeatClock)

local BeatSync = {}
BeatSync.__index = BeatSync

BeatSync.CORRECTION_RATE = 6
BeatSync.SNAP_BEATS = 0.5

type Fields = {
	bpm: number,
	position: number, -- 로컬 추정 박 위치
	target: number, -- 마지막 스냅샷 기준 목표 위치 (시간에 따라 전진)
	speed: number,
	running: boolean,
	synced: boolean,
	lastBeat: number,
}

export type BeatSync = typeof(setmetatable({} :: Fields, BeatSync))

function BeatSync.new(bpm: number): BeatSync
	local fields: Fields = {
		bpm = bpm,
		position = 0,
		target = 0,
		speed = 1,
		running = false,
		synced = false,
		lastBeat = -1,
	}
	return setmetatable(fields, BeatSync)
end

function BeatSync.beatsPerSecond(self: BeatSync): number
	return self.bpm / 60 * self.speed
end

-- 스냅샷 수신. steps: 서버 박 스텝 수, sentAt/now: 서버 시계 기준(GetServerTimeNow) 초
function BeatSync.onSnapshot(
	self: BeatSync,
	steps: number,
	sentAt: number,
	now: number,
	speed: number,
	running: boolean
)
	self.speed = speed
	self.running = running
	local transit = math.clamp(now - sentAt, 0, 1)
	local serverPos = BeatClock.beatPosition(steps, self.bpm)
	self.target = serverPos + (if running then transit * self:beatsPerSecond() else 0)
	if not self.synced or math.abs(self.target - self.position) >= BeatSync.SNAP_BEATS then
		self.position = self.target -- 큰 오차는 즉시 맞춤 (박 이벤트 중복은 lastBeat 로 막는다)
		self.synced = true
	end
end

-- 매 프레임. 반환: 현재 박 위치, 이번 프레임에 새 박이 시작됐으면 그 박 번호
function BeatSync.update(self: BeatSync, dt: number): (number, number?)
	if self.running then
		local adv = dt * self:beatsPerSecond()
		self.target += adv
		self.position += adv
		local err = self.target - self.position
		self.position += err * math.min(1, dt * BeatSync.CORRECTION_RATE)
	end
	local beat = math.floor(self.position)
	if beat > self.lastBeat then
		self.lastBeat = beat
		return self.position, beat
	end
	return self.position, nil
end

-- 탭 입력 시 노릴 박 (가장 가까운 정수 박)
function BeatSync.nearestBeat(self: BeatSync): number
	return math.floor(self.position + 0.5)
end

function BeatSync.error(self: BeatSync): number
	return self.target - self.position
end

return BeatSync
