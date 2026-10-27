--!strict
--[[
	AnalyticsService 래퍼(주입식, 헤드리스 테스트). 모든 호출을 pcall 로 감싸 지표 기록이 게임을 멈추지 않게 한다.
	  - onboarding : LogOnboardingFunnelStepEvent(player, step, stepName)   한 번만 지나는 첫 세션 퍼널
	  - funnel     : LogFunnelStepEvent(player, funnelName, sessionId, step, stepName)   되풀이 퍼널(오늘의 퍼즐)
	  - custom     : LogCustomEvent(player, eventName, value, customFields)  세션 길이·10분 도달 등
	  - progression: LogProgressionStart/Complete/FailEvent(player, pathName, level, levelName)  레벨 진행
	커스텀 필드 값은 짧은 문자열만 넣는다(개인 정보 없음).
	backend 가 없거나 함수가 없으면 아무것도 하지 않는다(Studio·구버전 대비).
]]

export type Backend = { [string]: any }

export type Analytics = {
	backend: Backend?,
	log: (string) -> (),
	sent: number,
	failed: number,
	lastError: string?,
}

local Analytics = {}

function Analytics.new(backend: Backend?, log: ((string) -> ())?): Analytics
	return { backend = backend, log = log or function() end, sent = 0, failed = 0, lastError = nil }
end

local function call(self: Analytics, method: string, ...: any): boolean
	local backend = self.backend
	if backend == nil then
		return false
	end
	local fn = backend[method]
	if type(fn) ~= "function" then
		return false
	end
	local ok, err = pcall(fn, backend, ...)
	if ok then
		self.sent += 1
		return true
	end
	self.failed += 1
	self.lastError = tostring(err)
	self.log(("%s failed: %s"):format(method, tostring(err)))
	return false
end

function Analytics.onboarding(self: Analytics, player: any, step: number, name: string): boolean
	return call(self, "LogOnboardingFunnelStepEvent", player, step, name)
end

function Analytics.funnel(
	self: Analytics,
	player: any,
	funnel: string,
	sessionId: string,
	step: number,
	name: string
): boolean
	return call(self, "LogFunnelStepEvent", player, funnel, sessionId, step, name)
end

function Analytics.custom(
	self: Analytics,
	player: any,
	eventName: string,
	value: number?,
	fields: { [string]: string }?
): boolean
	return call(self, "LogCustomEvent", player, eventName, value or 1, fields)
end

function Analytics.progression(
	self: Analytics,
	player: any,
	kind: "Start" | "Complete" | "Fail",
	path: string,
	level: number,
	levelName: string?
): boolean
	return call(self, "LogProgression" .. kind .. "Event", player, path, level, levelName)
end

return Analytics
