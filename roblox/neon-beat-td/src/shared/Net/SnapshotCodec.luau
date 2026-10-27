--!strict
-- 매치 스냅샷 직렬화 (buffer). 테이블 대비 네트워크·GC 부담을 크게 줄인다.
-- 헤더 30바이트 + 적 1체당 10바이트 → 200체 ≈ 2KB, 10Hz 기준 ≈ 20KB/s.
-- v2: 비트 동기화용 beatSteps(u32) + 서버 전송 시각(f64, GetServerTimeNow) + 하이프 게이지.
-- 플레이어별 값(볼트)은 버퍼에 넣지 않고 별도 인자로 보낸다 → 버퍼는 매치당 1회만 인코딩.

local SnapshotCodec = {}

SnapshotCodec.VERSION = 2
SnapshotCodec.HEADER = 30
SnapshotCodec.PER_ENEMY = 10

local STATUS = { "playing", "reviveWindow", "victory", "defeat" }
local SIM_STATE = { "idle", "running", "intermission", "victory", "defeat" }

local function indexOf(list: { string }, v: string): number
	return table.find(list, v) or 0
end

export type Snapshot = {
	wave: number,
	totalWaves: number?,
	lives: number,
	status: string,
	simState: string,
	timer: number,
	speed: number,
	beatSteps: number,
	serverTime: number,
	hypeMeter: number,
	hypeBeats: number,
	enemies: { { number } }, -- { id, defIndex, distance, hpFrac }
}

-- state: MatchState
-- serverTime: workspace:GetServerTimeNow() (클라이언트가 전송 지연을 보정)
function SnapshotCodec.encode(state: any, serverTime: number?): buffer
	local sim = state.sim
	local enemies = sim.enemies
	local n = math.min(#enemies, 65535)
	local b = buffer.create(SnapshotCodec.HEADER + n * SnapshotCodec.PER_ENEMY)
	buffer.writeu8(b, 0, SnapshotCodec.VERSION)
	buffer.writeu8(b, 1, indexOf(STATUS, state.status))
	buffer.writeu8(b, 2, indexOf(SIM_STATE, sim.state))
	buffer.writeu8(b, 3, state.speed)
	buffer.writeu16(b, 4, math.clamp(sim.wave, 0, 65535))
	buffer.writeu16(b, 6, math.clamp(sim.mode.totalWaves or 0, 0, 65535))
	buffer.writeu16(b, 8, math.clamp(math.ceil(sim.lives), 0, 65535))
	-- timer: 부활 대기 중이면 남은 부활 시간, 아니면 인터미션 남은 시간
	local timer = if state.status == "reviveWindow" then state.reviveTimer else sim.timer
	buffer.writef32(b, 10, math.max(timer, 0))
	buffer.writeu16(b, 14, n)
	buffer.writeu32(b, 16, math.clamp(state.beatSteps or 0, 0, 4294967295))
	buffer.writef64(b, 20, serverTime or 0)
	local hype = state.hype or { meter = 0, beatsLeft = 0 }
	buffer.writeu8(b, 28, math.clamp(hype.meter, 0, 255))
	buffer.writeu8(b, 29, math.clamp(hype.beatsLeft, 0, 255))
	local o = SnapshotCodec.HEADER
	for i = 1, n do
		local e = enemies[i]
		buffer.writeu32(b, o, e.id)
		buffer.writeu8(b, o + 4, e.def.index)
		buffer.writef32(b, o + 5, e.distance)
		buffer.writeu8(b, o + 9, math.clamp(math.ceil(e.hp / e.maxHp * 255), 0, 255))
		o += SnapshotCodec.PER_ENEMY
	end
	return b
end

-- 클라이언트 디코딩. 잘못된 버퍼면 nil.
function SnapshotCodec.decode(b: any): Snapshot?
	if typeof(b) ~= "buffer" or buffer.len(b) < SnapshotCodec.HEADER then
		return nil
	end
	if buffer.readu8(b, 0) ~= SnapshotCodec.VERSION then
		return nil
	end
	local n = buffer.readu16(b, 14)
	if buffer.len(b) < SnapshotCodec.HEADER + n * SnapshotCodec.PER_ENEMY then
		return nil
	end
	local total = buffer.readu16(b, 6)
	local enemies = table.create(n)
	local o = SnapshotCodec.HEADER
	for i = 1, n do
		enemies[i] = {
			buffer.readu32(b, o),
			buffer.readu8(b, o + 4),
			buffer.readf32(b, o + 5),
			buffer.readu8(b, o + 9) / 255,
		}
		o += SnapshotCodec.PER_ENEMY
	end
	return {
		status = STATUS[buffer.readu8(b, 1)] or "playing",
		simState = SIM_STATE[buffer.readu8(b, 2)] or "idle",
		speed = buffer.readu8(b, 3),
		wave = buffer.readu16(b, 4),
		totalWaves = if total == 0 then nil else total,
		lives = buffer.readu16(b, 8),
		timer = buffer.readf32(b, 10),
		beatSteps = buffer.readu32(b, 16),
		serverTime = buffer.readf64(b, 20),
		hypeMeter = buffer.readu8(b, 28),
		hypeBeats = buffer.readu8(b, 29),
		enemies = enemies,
	}
end

return SnapshotCodec
