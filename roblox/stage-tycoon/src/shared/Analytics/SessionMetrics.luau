--!strict
--[[
	세션 길이·재방문 지표 (Creator Rewards 의 일일 참여·신규 유저 지표를 보기 위한 자체 집계).
	프로필 playtime = { sessions, seconds, lastSessionDay, activeDays } 와 firstJoinAt 을 갱신한다.
	날짜 경계는 출석과 같은 UTC 자정.
]]

local SessionMetrics = {}

export type Playtime = { sessions: number, seconds: number, lastSessionDay: number, activeDays: number }

export type BeginInfo = {
	isNewUser: boolean, -- 첫 접속
	isNewDay: boolean, -- 오늘 첫 세션(일일 참여)
	dayNumber: number, -- 첫 접속일을 1일로 센 오늘의 번호(D1, D2 …)
	sessionIndex: number,
}

-- 세션 1회에 더할 수 있는 최대 시간(초). 시계 오류·장시간 방치 서버 방어.
SessionMetrics.MAX_SESSION_SECONDS = 24 * 60 * 60

-- 분 단위 마일스톤(커스텀 이벤트용)
SessionMetrics.MILESTONE_MINUTES = { 5, 15, 30, 60 }

local function dayIndex(unix: number): number
	return unix // 86400
end

function SessionMetrics.begin(profile: { firstJoinAt: number, playtime: Playtime }, now: number): BeginInfo
	local isNewUser = (profile.firstJoinAt or 0) <= 0
	if isNewUser then
		profile.firstJoinAt = now
	end
	local playtime = profile.playtime
	local today = dayIndex(now)
	local isNewDay = playtime.lastSessionDay ~= today
	if isNewDay then
		playtime.activeDays += 1
		playtime.lastSessionDay = today
	end
	playtime.sessions += 1
	return {
		isNewUser = isNewUser,
		isNewDay = isNewDay,
		dayNumber = today - dayIndex(profile.firstJoinAt) + 1,
		sessionIndex = playtime.sessions,
	}
end

-- 마지막으로 반영한 시각 이후의 시간을 더한다(자동 저장마다 호출해도 중복 없음). 반환: 더한 초
function SessionMetrics.accrue(playtime: Playtime, lastAccounted: number, now: number): number
	local delta = math.clamp(now - lastAccounted, 0, SessionMetrics.MAX_SESSION_SECONDS)
	playtime.seconds += delta
	return delta
end

-- 세션 길이 구간 라벨(분석 커스텀 필드용)
function SessionMetrics.bucket(seconds: number): string
	local minutes = seconds / 60
	if minutes < 5 then
		return "0-5m"
	elseif minutes < 15 then
		return "5-15m"
	elseif minutes < 30 then
		return "15-30m"
	elseif minutes < 60 then
		return "30-60m"
	end
	return "60m+"
end

-- 새로 지난 마일스톤(분) 목록. reached 는 { [minutes] = true } 이며 갱신된다.
function SessionMetrics.milestonesDue(elapsed: number, reached: { [number]: boolean }): { number }
	local due = {}
	for _, minutes in SessionMetrics.MILESTONE_MINUTES do
		if elapsed >= minutes * 60 and not reached[minutes] then
			reached[minutes] = true
			table.insert(due, minutes)
		end
	end
	return due
end

return SessionMetrics
