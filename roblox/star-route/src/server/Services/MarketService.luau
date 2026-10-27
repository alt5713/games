--!strict
--[[
	서버 시세(엔진 DynamicMarket). 서버 한 대에 하나이며 메모리에만 있다(서버마다 시세가 따로 움직임).
	  - MARKET_TICK 마다 tick → 많이 판 품목이 시간이 지나며 기본 시세로 돌아온다.
	  - 오늘의 수요(Actions.dailyDemand): 날짜가 바뀌면 그 정거장·광석에 +40% 이벤트를 하루 끝까지 건다.
	  - 해적 습격 결과: 이기면 그 성계 정거장 전체 +15%(10분), 지면 -10%(5분).
	시세 계산은 모두 엔진·Actions(테스트됨)에 있고 여기서는 시계와 이벤트만 돌린다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Engine = ReplicatedStorage.Shared.Engine
local Day = require(Engine.Util.Day)
local DynamicMarket = require(Engine.Economy.DynamicMarket)
local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Market = require(Game.Config.Market)
local Raid = require(Game.Config.Raid)
local Tuning = require(Game.Config.Tuning)

local MarketService = {}

local market: DynamicMarket.Market = Market.new()
local demandDay = -1

local function applyDailyDemand()
	local now = os.time()
	local today = Day.index(now)
	if today == demandDay then
		return
	end
	demandDay = today
	local stationId, itemId = Actions.dailyDemand(today)
	DynamicMarket.setEvent(
		market,
		stationId,
		itemId,
		Market.DAILY_DEMAND_MULTIPLIER,
		Day.secondsUntilNext(now),
		"daily_demand"
	)
end

function MarketService.market(): DynamicMarket.Market
	return market
end

function MarketService.applyRaidOutcome(stationId: string, won: boolean)
	if won then
		DynamicMarket.setEvent(
			market,
			stationId,
			DynamicMarket.ALL,
			Raid.WIN_MARKET_MULTIPLIER,
			Raid.WIN_MARKET_SECONDS,
			"raid_won"
		)
	else
		DynamicMarket.setEvent(
			market,
			stationId,
			DynamicMarket.ALL,
			Raid.LOSE_MARKET_MULTIPLIER,
			Raid.LOSE_MARKET_SECONDS,
			"raid_lost"
		)
	end
end

function MarketService.start()
	applyDailyDemand()
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Tuning.MARKET_TICK)
			local now = os.clock()
			market:tick(now - last)
			last = now
			applyDailyDemand()
		end
	end)
end

return MarketService
