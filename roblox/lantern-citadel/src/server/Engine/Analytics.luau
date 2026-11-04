--!strict
--[[
	AnalyticsService 래퍼(주입식, 헤드리스 테스트 가능).
	  - 모든 호출은 pcall: 분석 실패가 게임을 멈추지 않는다.
	  - 사람마다 1분에 maxPerMinute 번까지만 보낸다(분석 요청 한도 보호, 넘치면 조용히 버림).
	  - Studio 에서도 호출한다(Roblox 가 Studio 이벤트는 따로 걸러 냄).
	사용하는 API: LogOnboardingFunnelStepEvent, LogProgressionStartEvent/CompleteEvent/FailEvent,
	              LogEconomyEvent, LogCustomEvent
	통화 이름은 "Embers"(불씨). 실제 돈(Robux) 결제는 여기서 기록하지 않는다(Roblox 가 따로 집계).
]]

export type ServiceLike = {
	LogOnboardingFunnelStepEvent: (self: any, player: any, step: number, stepName: string?) -> (),
	LogProgressionStartEvent: (self: any, player: any, path: string, level: number, levelName: string?) -> (),
	LogProgressionCompleteEvent: (
		self: any,
		player: any,
		path: string,
		level: number,
		levelName: string?
	) -> (),
	LogProgressionFailEvent: (self: any, player: any, path: string, level: number, levelName: string?) -> (),
	LogEconomyEvent: (
		self: any,
		player: any,
		flowType: any,
		currencyType: string,
		amount: number,
		endingBalance: number,
		transactionType: string,
		itemSku: string?
	) -> (),
	LogCustomEvent: (self: any, player: any, eventName: string, value: number?) -> (),
}

export type Options = {
	service: ServiceLike,
	now: () -> number,
	maxPerMinute: number?,
	flowSource: any, -- Enum.AnalyticsEconomyFlowType.Source
	flowSink: any, -- Enum.AnalyticsEconomyFlowType.Sink
	log: ((string) -> ())?,
}

export type Analytics = {
	options: Options,
	maxPerMinute: number,
	windows: { [any]: { start: number, count: number } },
	sent: number,
	dropped: number,
}

local Analytics = {}

Analytics.CURRENCY = "Embers"

function Analytics.new(options: Options): Analytics
	return {
		options = options,
		maxPerMinute = options.maxPerMinute or 40,
		windows = {},
		sent = 0,
		dropped = 0,
	}
end

local function allow(self: Analytics, player: any): boolean
	local now = self.options.now()
	local key = player.UserId
	local window = self.windows[key]
	if window == nil or now - window.start >= 60 then
		window = { start = now, count = 0 }
		self.windows[key] = window
	end
	if window.count >= self.maxPerMinute then
		self.dropped += 1
		return false
	end
	window.count += 1
	return true
end

local function call(self: Analytics, player: any, what: string, fn: () -> ()): boolean
	if not allow(self, player) then
		return false
	end
	local ok, err = pcall(fn)
	if ok then
		self.sent += 1
	elseif self.options.log then
		self.options.log(("[Analytics] %s failed: %s"):format(what, tostring(err)))
	end
	return ok
end

function Analytics.onboarding(self: Analytics, player: any, step: number, stepName: string): boolean
	local service = self.options.service
	return call(self, player, "onboarding", function()
		service:LogOnboardingFunnelStepEvent(player, step, stepName)
	end)
end

-- status: "start" | "complete" | "fail"
function Analytics.progression(
	self: Analytics,
	player: any,
	path: string,
	status: string,
	level: number,
	levelName: string?
): boolean
	local service = self.options.service
	return call(self, player, "progression", function()
		if status == "start" then
			service:LogProgressionStartEvent(player, path, level, levelName)
		elseif status == "complete" then
			service:LogProgressionCompleteEvent(player, path, level, levelName)
		else
			service:LogProgressionFailEvent(player, path, level, levelName)
		end
	end)
end

-- flow: "source"(얻음) | "sink"(씀). transactionType 은 Enum.AnalyticsEconomyTransactionType 의 Name 문자열
function Analytics.economy(
	self: Analytics,
	player: any,
	flow: string,
	amount: number,
	balance: number,
	transactionType: string,
	sku: string?
): boolean
	if amount <= 0 then
		return false
	end
	local service = self.options.service
	local flowType = if flow == "source" then self.options.flowSource else self.options.flowSink
	return call(self, player, "economy", function()
		service:LogEconomyEvent(player, flowType, Analytics.CURRENCY, amount, balance, transactionType, sku)
	end)
end

function Analytics.custom(self: Analytics, player: any, eventName: string, value: number?): boolean
	local service = self.options.service
	return call(self, player, "custom", function()
		service:LogCustomEvent(player, eventName, value)
	end)
end

function Analytics.forget(self: Analytics, player: any)
	self.windows[player.UserId] = nil
end

return Analytics
