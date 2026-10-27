--!strict
--[[
	[C 확장 구현] 수요·공급 시세. Extensions/TradeMarket 의 TradeMarket 인터페이스를 구현한다.

	가격 = 기본가 × 정거장 배율 × 수급 배율 × 이벤트 배율 (정수, 최소 1)
	  - 수급 배율 = clamp(1 - 압력, minMultiplier, maxMultiplier)
	  - 팔면 압력이 +impact × 개수 만큼 쌓여 값이 내려가고(공급 많음),
	    사면 압력이 -impact × 개수 만큼 쌓여 값이 올라간다(수요 많음).
	  - 압력은 tick 마다 반감기(recoveryHalfLife)로 0 에 돌아간다 → 시간이 지나면 기본 시세로 회복.
	  - 압력 자체도 배율 범위 안으로 묶어 두어, 아무리 많이 팔아도 회복 시간이 끝없이 늘지 않는다.
	  - 사는 값 = 파는 값 × (1 + buySpread). 같은 정거장에서 사고팔면 항상 손해(무한 차익 방지).
	서버에서만 만들고 바꾼다. 상태는 서버 메모리에만 있고(서버마다 따로), 시각은 tick 으로만 흐른다.
]]

local TradeMarket = require(script.Parent.Parent.Extensions.TradeMarket)

export type ItemRule = {
	base: number, -- 기본 시세(크레딧)
	impact: number, -- 1개 거래가 만드는 압력(0.01 = 1%)
}

export type StationRule = {
	factors: { [string]: number }, -- 아이템별 정거장 배율. 없는 아이템은 거래하지 않는다
	sells: { [string]: boolean }?, -- 이 정거장이 플레이어에게 파는 품목(살 수 있는 것)
}

export type Config = {
	items: { [string]: ItemRule },
	stations: { [string]: StationRule },
	minMultiplier: number,
	maxMultiplier: number,
	recoveryHalfLife: number,
	buySpread: number,
}

export type Event = { multiplier: number, endsAt: number, reason: string }

export type Market = {
	config: Config,
	pressure: { [string]: { [string]: number } },
	events: { [string]: { [string]: Event } }, -- 정거장 → 아이템 id 또는 "*" → 이벤트
	clock: number,
	quote: (self: Market, marketId: string, itemId: string) -> number,
	recordSale: (self: Market, marketId: string, itemId: string, count: number) -> (),
	tick: (self: Market, dt: number) -> (),
}

local DynamicMarket = {}

DynamicMarket.ALL = "*"

local function pressureOf(market: Market, stationId: string, itemId: string): number
	local station = market.pressure[stationId]
	return if station then station[itemId] or 0 else 0
end

local function addPressure(market: Market, stationId: string, itemId: string, delta: number)
	local config = market.config
	local station = market.pressure[stationId]
	if station == nil then
		station = {}
		market.pressure[stationId] = station
	end
	-- 1 - p 가 [min, max] 안에 오도록 p 를 묶는다
	local lo, hi = 1 - config.maxMultiplier, 1 - config.minMultiplier
	station[itemId] = math.clamp((station[itemId] or 0) + delta, lo, hi)
end

function DynamicMarket.canTrade(market: Market, stationId: string, itemId: string): boolean
	local station = market.config.stations[stationId]
	return station ~= nil and station.factors[itemId] ~= nil and market.config.items[itemId] ~= nil
end

function DynamicMarket.canBuy(market: Market, stationId: string, itemId: string): boolean
	local station = market.config.stations[stationId]
	return DynamicMarket.canTrade(market, stationId, itemId)
		and station ~= nil
		and station.sells ~= nil
		and (station.sells :: { [string]: boolean })[itemId] == true
end

function DynamicMarket.eventMultiplier(market: Market, stationId: string, itemId: string): number
	local events = market.events[stationId]
	if events == nil then
		return 1
	end
	local multiplier = 1
	for key, event in events do
		if (key == itemId or key == DynamicMarket.ALL) and event.endsAt > market.clock then
			multiplier *= event.multiplier
		end
	end
	return multiplier
end

-- 수급 배율(이벤트 제외). 1 보다 작으면 공급 과잉(값이 내려감)
function DynamicMarket.supplyMultiplier(market: Market, stationId: string, itemId: string): number
	local config = market.config
	return math.clamp(1 - pressureOf(market, stationId, itemId), config.minMultiplier, config.maxMultiplier)
end

-- 플레이어가 팔 때 받는 1개 값. 거래하지 않는 품목은 0
function DynamicMarket.sellPrice(market: Market, stationId: string, itemId: string): number
	if not DynamicMarket.canTrade(market, stationId, itemId) then
		return 0
	end
	local rule = market.config.items[itemId]
	local factor = market.config.stations[stationId].factors[itemId]
	local price = rule.base
		* factor
		* DynamicMarket.supplyMultiplier(market, stationId, itemId)
		* DynamicMarket.eventMultiplier(market, stationId, itemId)
	return math.max(1, math.floor(price + 0.5))
end

-- 플레이어가 살 때 내는 1개 값. 팔지 않는 품목은 0
function DynamicMarket.buyPrice(market: Market, stationId: string, itemId: string): number
	if not DynamicMarket.canBuy(market, stationId, itemId) then
		return 0
	end
	local sell = DynamicMarket.sellPrice(market, stationId, itemId)
	return math.max(sell + 1, math.ceil(sell * (1 + market.config.buySpread)))
end

-- 시세 방향: -1 내려간 상태(공급 많음), 1 올라간 상태(수요 많음), 0 보통
function DynamicMarket.trend(market: Market, stationId: string, itemId: string): number
	local p = pressureOf(market, stationId, itemId)
	if p > 0.03 then
		return -1
	elseif p < -0.03 then
		return 1
	end
	return 0
end

function DynamicMarket.recordPurchase(market: Market, stationId: string, itemId: string, count: number)
	local rule = market.config.items[itemId]
	if rule == nil or count <= 0 then
		return
	end
	addPressure(market, stationId, itemId, -rule.impact * count)
end

function DynamicMarket.setEvent(
	market: Market,
	stationId: string,
	key: string,
	multiplier: number,
	duration: number,
	reason: string
)
	local events = market.events[stationId]
	if events == nil then
		events = {}
		market.events[stationId] = events
	end
	events[key] = { multiplier = multiplier, endsAt = market.clock + math.max(0, duration), reason = reason }
end

function DynamicMarket.activeEvents(market: Market, stationId: string): { [string]: Event }
	local result = {}
	local events: { [string]: Event } = market.events[stationId] or {}
	for key, event in events do
		if event.endsAt > market.clock then
			result[key] = event
		end
	end
	return result
end

function DynamicMarket.validate(config: Config): { string }
	local problems = {}
	if not (config.minMultiplier > 0 and config.minMultiplier < 1 and config.maxMultiplier > 1) then
		table.insert(problems, "multiplier range")
	end
	if config.recoveryHalfLife <= 0 then
		table.insert(problems, "recoveryHalfLife")
	end
	if config.buySpread <= 0 then
		table.insert(problems, "buySpread must be > 0 (no same-station arbitrage)")
	end
	for itemId, rule in config.items do
		if rule.base <= 0 or rule.impact < 0 then
			table.insert(problems, "item rule " .. itemId)
		end
	end
	for stationId, station in config.stations do
		for itemId, factor in station.factors do
			if config.items[itemId] == nil or factor <= 0 then
				table.insert(problems, ("station %s factor %s"):format(stationId, itemId))
			end
		end
		local sells: { [string]: boolean } = station.sells or {}
		for itemId in sells do
			if station.factors[itemId] == nil then
				table.insert(problems, ("station %s sells untraded %s"):format(stationId, itemId))
			end
		end
	end
	return problems
end

function DynamicMarket.new(config: Config): Market
	local market = {
		config = config,
		pressure = {},
		events = {},
		clock = 0,
	}
	function market.quote(self: Market, marketId: string, itemId: string): number
		return DynamicMarket.sellPrice(self, marketId, itemId)
	end
	function market.recordSale(self: Market, marketId: string, itemId: string, count: number)
		local rule = self.config.items[itemId]
		if rule == nil or count <= 0 then
			return
		end
		addPressure(self, marketId, itemId, rule.impact * count)
	end
	function market.tick(self: Market, dt: number)
		local step = math.clamp(dt, 0, 3600)
		self.clock += step
		local decay = 0.5 ^ (step / self.config.recoveryHalfLife)
		for _, station in self.pressure do
			for itemId, p in station do
				local nextP = p * decay
				if math.abs(nextP) < 1e-4 then
					station[itemId] = nil
				else
					station[itemId] = nextP
				end
			end
		end
		for _, events in self.events do
			for key, event in events do
				if event.endsAt <= self.clock then
					events[key] = nil
				end
			end
		end
	end
	local typed = market :: any
	assert(TradeMarket.conforms(typed), "DynamicMarket must implement TradeMarket")
	return typed :: Market
end

-- Seller 가 쓰는 PriceModel 로 감싼다(TradeMarket.toPriceModel 재사용)
function DynamicMarket.priceModel(market: Market)
	return TradeMarket.toPriceModel(market :: any)
end

return DynamicMarket
