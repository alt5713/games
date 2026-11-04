--!strict
--[[
	AnalyticsService 래퍼 (주입식 — 테스트에서 목으로 검증).
	  - 온보딩 퍼널: 신규 유저만, 단계마다 한 번, 순서대로 (LogOnboardingFunnelStepEvent)
	  - 커스텀 이벤트: 세션 시작·길이·마일스톤, 출석, 튜토리얼 완료, 초대 입장 (LogCustomEvent)
	  - 서버 전체 분당 예산을 넘기면 버린다(Roblox 분석 이벤트 한도 보호). 모든 호출은 pcall.
	개인 정보(이름·채팅 등)는 보내지 않는다. 플레이어 객체와 숫자·짧은 라벨만 쓴다.
]]

export type ServiceLike = {
	LogOnboardingFunnelStepEvent: (self: any, player: any, step: number, stepName: string?) -> (),
	LogCustomEvent: (self: any, player: any, eventName: string, value: number?, customFields: any?) -> (),
}

export type Options = {
	service: ServiceLike?,
	now: () -> number,
	budgetPerMinute: number?,
	fieldKeys: { string }?,
	log: ((string) -> ())?,
}

export type Analytics = {
	service: ServiceLike?,
	now: () -> number,
	budgetPerMinute: number,
	fieldKeys: { string },
	log: (string) -> (),
	windowStart: number,
	used: number,
	onboarding: { [any]: number }, -- player → 마지막으로 기록한 단계
	dropped: number,
}

local Analytics = {}

-- 온보딩 퍼널 단계 (튜토리얼 3단계 앞에 입장을 둔다)
Analytics.ONBOARDING = table.freeze({ "Joined", "FirstBuild", "FirstCollect", "FirstShow" })

-- 커스텀 이벤트 이름
Analytics.Events = table.freeze({
	SessionStart = "SessionStart",
	SessionLength = "SessionLength",
	SessionMilestone = "SessionMilestone",
	DailyClaim = "DailyClaim",
	TutorialComplete = "TutorialComplete",
	InviteJoin = "InviteJoin",
})

function Analytics.new(options: Options): Analytics
	return {
		service = options.service,
		now = options.now,
		budgetPerMinute = options.budgetPerMinute or 100,
		fieldKeys = options.fieldKeys or { "CustomField01", "CustomField02", "CustomField03" },
		log = options.log or function() end,
		windowStart = options.now(),
		used = 0,
		onboarding = {},
		dropped = 0,
	}
end

local function spend(self: Analytics): boolean
	local now = self.now()
	if now - self.windowStart >= 60 then
		self.windowStart = now
		self.used = 0
	end
	if self.used >= self.budgetPerMinute then
		self.dropped += 1
		return false
	end
	self.used += 1
	return true
end

local function call(self: Analytics, method: string, ...: any): boolean
	local service = self.service
	if service == nil or not spend(self) then
		return false
	end
	local ok, err = pcall((service :: any)[method], service, ...)
	if not ok then
		self.log(("%s failed: %s"):format(method, tostring(err)))
	end
	return ok
end

--[[
	온보딩 단계 기록. 신규 유저에게만 호출한다. 이미 기록한 단계 이하이거나 건너뛴 단계면 무시한다.
	반환: 기록했는지
]]
function Analytics.onboardingStep(self: Analytics, player: any, step: number): boolean
	local last = self.onboarding[player] or 0
	if step ~= last + 1 or Analytics.ONBOARDING[step] == nil then
		return false
	end
	self.onboarding[player] = step
	return call(self, "LogOnboardingFunnelStepEvent", player, step, Analytics.ONBOARDING[step])
end

-- 라벨 최대 3개를 CustomField01~03 에 넣는다.
function Analytics.custom(
	self: Analytics,
	player: any,
	eventName: string,
	value: number?,
	labels: { string }?
): boolean
	local fields = nil
	if labels and #labels > 0 then
		fields = {}
		for index, label in labels do
			local key = self.fieldKeys[index]
			if key then
				fields[key] = string.sub(label, 1, 32)
			end
		end
	end
	return call(self, "LogCustomEvent", player, eventName, value or 1, fields)
end

function Analytics.forget(self: Analytics, player: any)
	self.onboarding[player] = nil
end

return Analytics
