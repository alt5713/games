--[[
	기록 계산(순수 계산): 시간 글자, 달리기 상태(시작·구역 기록·완주), 최고 기록 비교, 저장 데이터 정리.
	서버가 상태를 바꾸고 플레이어 속성으로 내보내며, 클라이언트는 글자 만들기만 쓴다.
]]

local Records = {}

Records.ZONES = 3
Records.STAGES_PER_ZONE = 8
Records.TOTAL = 24
Records.SAVE_VERSION = 1

-- 83.456 → "1:23.45", 3725.2 → "1:02:05.20", 음수·nil → "--:--"
function Records.format(seconds: number?): string
	if seconds == nil or seconds ~= seconds or seconds < 0 then
		return "--:--"
	end
	local cs = math.floor(seconds * 100 + 0.5)
	local h = math.floor(cs / 360000)
	local m = math.floor(cs / 6000) % 60
	local s = math.floor(cs / 100) % 60
	local c = cs % 100
	if h > 0 then
		return string.format("%d:%02d:%02d.%02d", h, m, s, c)
	end
	return string.format("%d:%02d.%02d", m, s, c)
end

-- 새 달리기 상태. fromIndex > 0 이면 이어 하기(전체 최고 기록에는 안 들어감).
function Records.newRun(now: number, fromIndex: number)
	return {
		start = now,
		zoneStart = now,
		valid = fromIndex == 0, -- 처음부터 달린 것만 전체 기록
		zoneValid = fromIndex % Records.STAGES_PER_ZONE == 0, -- 구역 시작점에서 시작해야 구역 기록
		falls = 0,
		zoneTimes = {},
		finished = false,
	}
end

--[[
	체크포인트에 닿았을 때 상태 갱신. 반환: 이벤트 표
	  { zoneDone = 구역 번호?, zoneTime = 초?, finished = bool, total = 초? }
]]
function Records.reach(run, index: number, now: number)
	local result = { finished = false }
	if run == nil or run.finished then
		return result
	end
	if index % Records.STAGES_PER_ZONE == 0 and index > 0 then
		local zone = index // Records.STAGES_PER_ZONE
		if run.zoneValid then
			run.zoneTimes[zone] = now - run.zoneStart
			result.zoneDone = zone
			result.zoneTime = run.zoneTimes[zone]
		end
		run.zoneStart = now
		run.zoneValid = true
	end
	if index >= Records.TOTAL then
		run.finished = true
		run.total = now - run.start
		result.finished = true
		result.total = run.total
	end
	return result
end

-- 더 좋은 기록인지(0·nil 은 기록 없음)
function Records.better(new: number?, old: number?): boolean
	if new == nil or new <= 0 then
		return false
	end
	return old == nil or old <= 0 or new < old
end

-- 저장 데이터 기본값
function Records.blank()
	return {
		version = Records.SAVE_VERSION,
		checkpoint = 0, -- 다음에 이어 할 체크포인트
		best = 0, -- 가장 멀리 간 체크포인트
		bestTime = 0, -- 전체 최고 기록(초, 0 = 없음)
		zoneBest = { 0, 0, 0 },
		soundOn = true,
		clears = 0,
	}
end

local function num(v, lo: number, hi: number, default: number): number
	if type(v) ~= "number" or v ~= v then
		return default
	end
	return math.clamp(v, lo, hi)
end

-- DataStore 에서 읽은 값을 믿지 않고 정리한다(형식이 틀리거나 범위 밖이면 기본값)
function Records.sanitize(raw)
	local d = Records.blank()
	if type(raw) ~= "table" then
		return d
	end
	d.best = math.floor(num(raw.best, 0, Records.TOTAL, 0))
	d.checkpoint = math.floor(num(raw.checkpoint, 0, d.best, 0))
	d.bestTime = num(raw.bestTime, 0, 360000, 0)
	if type(raw.zoneBest) == "table" then
		for z = 1, Records.ZONES do
			d.zoneBest[z] = num(raw.zoneBest[z], 0, 360000, 0)
		end
	end
	d.soundOn = if type(raw.soundOn) == "boolean" then raw.soundOn else true
	d.clears = math.floor(num(raw.clears, 0, 1e6, 0))
	return d
end

-- 저장된 값과 지금 값을 합친다(최고 기록은 더 좋은 쪽, 진행은 더 먼 쪽)
function Records.merge(saved, current)
	local a, b = Records.sanitize(saved), Records.sanitize(current)
	local out = Records.blank()
	out.best = math.max(a.best, b.best)
	out.checkpoint = b.checkpoint
	out.bestTime = if Records.better(a.bestTime, b.bestTime) then a.bestTime else b.bestTime
	for z = 1, Records.ZONES do
		out.zoneBest[z] = if Records.better(a.zoneBest[z], b.zoneBest[z]) then a.zoneBest[z] else b.zoneBest[z]
	end
	out.soundOn = b.soundOn
	out.clears = math.max(a.clears, b.clears)
	return out
end

return Records
