--!strict
--[[
	AnalyticsService 기록 래퍼. Roblox API 는 주입한다(테스트는 가짜 서비스, Studio 에 없으면 아무것도 안 함).
	  - 모든 호출을 pcall 로 감싸 분석 오류가 게임을 멈추지 않게 한다.
	  - 플레이어마다 1분에 perMinute 건까지만 보낸다(Roblox 기록 한도·스팸 방지). 넘치면 버리고 센다.
	  - 사용자 지정 필드는 최대 3개(CustomField01~03). 값은 문자열로 바꿔 보낸다.
	개인정보: 이름·채팅 같은 개인 정보는 보내지 않는다(UserId 는 Roblox 가 플레이어 인자로 처리).
]]

export type ServiceLike = {
	LogOnboardingFunnelStepEvent: ((
		self: any,
		player: any,
		step: number,
		stepName: string?,
		fields: any?
	) -> ())?,
	LogFunnelStepEvent: ((
		self: any,
		player: any,
		funnelName: string,
		funnelSessionId: string?,
		step: number,
		stepName: string?,
		fields: any?
	) -> ())?,
	LogCustomEvent: ((self: any, player: any, eventName: string, value: number?, fields: any?) -> ())?,
	LogEconomyEvent: ((
		self: any,
		player: any,
		flowType: any,
		currencyType: string,
		amount: number,
		endingBalance: number,
		transactionType: string,
		itemSku: string?,
		fields: any?
	) -> ())?,
}

export type Options = {
	service: ServiceLike?,
	now: () -> number,
	perMinute: number?,
	-- 사용자 지정 필드 키 이름(Roblox: Enum.AnalyticsCustomFieldKeys.CustomField01.Name …)
	fieldKeys: { string }?,
	-- 경제 흐름 값(Roblox: Enum.AnalyticsEconomyFlowType.Source / Sink)
	flowSource: any?,
	flowSink: any?,
	log: ((string) -> ())?,
}

export type Logger = {
	service: ServiceLike?,
	now: () -> number,
	perMinute: number,
	fieldKeys: { string },
	flowSource: any,
	flowSink: any,
	log: (string) -> (),
	windows: { [any]: { start: number, count: number } },
	dropped: number,
	sent: number,
}

local MetricsLogger = {}

function MetricsLogger.new(options: Options): Logger
	return {
		service = options.service,
		now = options.now,
		perMinute = options.perMinute or 60,
		fieldKeys = options.fieldKeys or { "CustomField01", "CustomField02", "CustomField03" },
		flowSource = options.flowSource or "Source",
		flowSink = options.flowSink or "Sink",
		log = options.log or function() end,
		windows = {},
		dropped = 0,
		sent = 0,
	}
end

local function allow(self: Logger, player: any): boolean
	local key = if type(player) == "table" or type(player) == "userdata" then player else tostring(player)
	local now = self.now()
	local window = self.windows[key]
	if window == nil or now - window.start >= 60 then
		window = { start = now, count = 0 }
		self.windows[key] = window
	end
	if window.count >= self.perMinute then
		self.dropped += 1
		return false
	end
	window.count += 1
	return true
end

-- { "a", 3 } → { CustomField01 = "a", CustomField02 = "3" }
function MetricsLogger.fields(self: Logger, values: { any }?): { [string]: string }?
	if values == nil or #values == 0 then
		return nil
	end
	local result = {}
	for index = 1, math.min(#values, #self.fieldKeys) do
		result[self.fieldKeys[index]] = tostring(values[index])
	end
	return result
end

local function call(self: Logger, player: any, method: string, ...: any): boolean
	local service = self.service
	if service == nil then
		return false
	end
	-- Roblox 인스턴스는 없는 멤버를 읽기만 해도 오류를 낸다(옛 서버 버전 등) → pcall 로 찾는다
	local found, fn = pcall(function()
		return (service :: any)[method]
	end)
	if not found or type(fn) ~= "function" then
		return false
	end
	if not allow(self, player) then
		return false
	end
	local ok, err = pcall(fn, service, ...)
	if not ok then
		self.log(("%s failed: %s"):format(method, tostring(err)))
		return false
	end
	self.sent += 1
	return true
end

function MetricsLogger.onboarding(self: Logger, player: any, step: number, stepName: string): boolean
	return call(self, player, "LogOnboardingFunnelStepEvent", player, step, stepName)
end

function MetricsLogger.funnel(
	self: Logger,
	player: any,
	funnelName: string,
	sessionId: string?,
	step: number,
	stepName: string
): boolean
	return call(self, player, "LogFunnelStepEvent", player, funnelName, sessionId, step, stepName)
end

function MetricsLogger.custom(
	self: Logger,
	player: any,
	eventName: string,
	value: number?,
	fields: { any }?
): boolean
	return call(
		self,
		player,
		"LogCustomEvent",
		player,
		eventName,
		value or 1,
		MetricsLogger.fields(self, fields)
	)
end

--[[
	경제 기록. amount 는 양수로 넣고 source=true(번 돈) / false(쓴 돈)로 흐름을 고른다.
	transactionType 예: "Gameplay", "Onboarding", "TimedReward", "Shop", "IAP"
]]
function MetricsLogger.economy(
	self: Logger,
	player: any,
	source: boolean,
	currency: string,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string?
): boolean
	if amount <= 0 or amount ~= amount then
		return false
	end
	return call(
		self,
		player,
		"LogEconomyEvent",
		player,
		if source then self.flowSource else self.flowSink,
		currency,
		math.floor(amount),
		math.floor(endingBalance),
		transactionType,
		itemSku
	)
end

function MetricsLogger.forget(self: Logger, player: any)
	self.windows[player] = nil
end

return MetricsLogger
