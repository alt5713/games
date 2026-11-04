--!strict
--[[
	별광맥 항로 게임 규칙 — 프로필을 바꾸는 모든 동작이 여기 모여 있다(순수 함수).
	서버 서비스는 월드 판정(거리·노드·정박 여부)과 시세 상태(ctx.market)만 넘기고 결과를 알린다.
	그래서 채굴·교역·워프·계약·보상·결제 지급 규칙 전체를 Lune 헤드리스 테스트로 검증할 수 있다.

	ctx.now 는 서버 os.time(). ctx.dockedAt 은 서버가 배 위치로 판정한 정박 정거장 id.
	클라이언트가 보낸 값은 여기 오기 전에 Net/Remotes 규칙으로 검증된 것만 들어온다.
]]

local Engine = script.Parent.Parent.Engine
local Benefits = require(Engine.Monetization.Benefits)
local Boosts = require(Engine.Monetization.Boosts)
local Cargo = require(Engine.Cargo.Cargo)
local ContractBook = require(Engine.Contracts.ContractBook)
local DailyQuests = require(Engine.Rewards.DailyQuests)
local DailyReward = require(Engine.Rewards.DailyReward)
local Day = require(Engine.Util.Day)
local Discovery = require(Engine.Collect.Discovery)
local DynamicMarket = require(Engine.Economy.DynamicMarket)
local Hash = require(Engine.Util.Hash)
local NodeField = require(Engine.Mining.NodeField)
local Playtime = require(Engine.Rewards.Playtime)
local PressureBreaker = require(Engine.Mining.PressureBreaker)
local Seller = require(Engine.Economy.Seller)
local ShipStats = require(Engine.Ships.ShipStats)
local Shipyard = require(Engine.Ships.Shipyard)
local StepFlow = require(Engine.Tutorial.StepFlow)
local Types = require(Engine.Types)
local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
local Wallet = require(Engine.Economy.Wallet)
local WarpRoute = require(Engine.Travel.WarpRoute)
local ZoneRules = require(Engine.Zones.ZoneRules)

local Config = script.Parent.Config
local Contracts = require(Config.Contracts)
local Daily = require(Config.Daily)
local Items = require(Config.Items)
local Market = require(Config.Market)
local Monetization = require(Config.Monetization)
local Nodes = require(Config.Nodes)
local Progression = require(Config.Progression)
local Ships = require(Config.Ships)
local Sites = require(Config.Sites)
local Stations = require(Config.Stations)
local Systems = require(Config.Systems)
local Tutorial = require(Config.Tutorial)
local Upgrades = require(Config.Upgrades)

local GameTypes = require(script.Parent.GameTypes)
local Milestones = require(script.Parent.Milestones)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local Raid = require(Config.Raid)
local RaidRules = require(script.Parent.RaidRules)

type Profile = ProfileTemplate.Profile

export type Context = {
	now: number,
	passes: { [string]: boolean },
	friendInServer: boolean?,
	dockedAt: string?, -- 정박한 정거장 id(서버 판정)
	market: DynamicMarket.Market?, -- 서버의 시세 상태
	premium: boolean?, -- Roblox Premium 회원(서버 판정, 외형·편의 혜택만)
}

export type CollectResult = {
	newDiscovery: boolean,
	discoveryBonus: number,
	cargoFull: boolean,
	questsFinished: { number },
}

export type SaleSummary = { count: number, earned: number, unitPrice: number }

local Actions = {}

Actions.DISCOVERY_BONUS_MULTIPLIER = Progression.DISCOVERY_BONUS_MULTIPLIER -- 새 광석 첫 수거 보너스 배수
-- 시세 확인 허용 폭: 화면에서 본 값보다 이만큼 넘게 나빠졌으면 거래하지 않고 다시 보여 준다(동시 거래 경합)
Actions.QUOTE_TOLERANCE = 0.05
Actions.BREAKER = PressureBreaker.DEFAULT

local SMALLEST_ORE_WEIGHT = (function(): number
	local smallest = math.huge
	for _, def in Items.ores do
		smallest = math.min(smallest, def.weight)
	end
	return smallest
end)()

local function tutorialEvent(profile: Profile, event: string, amount: number?): boolean
	return StepFlow.record(profile.tutorial, Tutorial.steps, event, amount, false)
end

local function tutorialStepId(profile: Profile): string?
	local step = StepFlow.current(profile.tutorial, Tutorial.steps)
	return if step then step.id else nil
end

---------------------------------------------------------------- 배·능력치

function Actions.ship(profile: Profile): GameTypes.ShipDef
	return Ships.byId[profile.ships.equipped] or Ships.byId[Ships.STARTER]
end

function Actions.modifiers(_profile: Profile, ctx: Context): Types.Modifiers
	-- 능력치 부스트 상품은 없다(정보 부스트만). 패스 중 엔진 효과는 화물칸 배율과 VIP 뿐.
	return Benefits.compute(ctx.passes, Monetization.passEffects, {}, Monetization.boostEffects)
end

function Actions.stats(profile: Profile, ctx: Context): Types.ShipStats
	return ShipStats.compute(
		Actions.ship(profile),
		profile.upgrades,
		Upgrades.byId,
		Actions.modifiers(profile, ctx)
	)
end

function Actions.fuelCapacity(profile: Profile): number
	return Actions.ship(profile).fuelCapacity
end

function Actions.freeCapacity(profile: Profile, ctx: Context): number
	return math.max(0, Actions.stats(profile, ctx).capacity - profile.cargo.used)
end

function Actions.hasAutoRoute(ctx: Context): boolean
	for passKey, owned in ctx.passes do
		local pass = Monetization.passByKey[passKey]
		if owned and pass and pass.effect.autoRoute then
			return true
		end
	end
	return false
end

function Actions.intelActive(profile: Profile, now: number): boolean
	return Boosts.isActive(profile.boosts, "intel", now)
end

function Actions.sellMultiplier(ctx: Context): number
	return if ctx.friendInServer then Daily.FRIEND_BONUS else 1
end

---------------------------------------------------------------- 매일 바뀌는 것

-- 오늘의 광맥: 희귀 노드가 많이 나오는 채굴 장소
function Actions.featuredSite(day: number): string
	local rng = Hash.rng(day * 104729 + Hash.string("featured_site"))
	return Sites.list[Hash.int(rng, #Sites.list)].id
end

-- 오늘의 수요: 한 정거장의 한 광석 시세 +40%
function Actions.dailyDemand(day: number): (string, string)
	local rng = Hash.rng(day * 7727 + Hash.string("daily_demand"))
	local station = Stations.list[Hash.int(rng, #Stations.list)].id
	local itemId = Market.DEMAND_POOL[Hash.int(rng, #Market.DEMAND_POOL)]
	return station, itemId
end

-- 장소의 노드 등장 가중치(오늘의 광맥이면 희귀 이상 ×3)
function Actions.nodeWeights(siteId: string, day: number): { NodeField.Weight }
	local site = Sites.byId[siteId]
	local weights: { NodeField.Weight } = {}
	if site == nil then
		return weights
	end
	local featured = Actions.featuredSite(day) == siteId
	local ids = {}
	for nodeId in site.nodes do
		table.insert(ids, nodeId)
	end
	table.sort(ids)
	for _, nodeId in ids do
		local node = Nodes.byId[nodeId]
		local weight = site.nodes[nodeId]
		if featured and node and node.rarity ~= "common" and node.rarity ~= "uncommon" then
			weight *= Sites.FEATURED_RARE_BOOST
		end
		table.insert(weights, { nodeId = nodeId, weight = weight })
	end
	return weights
end

function Actions.refreshDaily(profile: Profile, ctx: Context)
	DailyQuests.refresh(
		profile.quests,
		Day.index(ctx.now),
		Daily.questPool,
		Daily.QUESTS_PER_DAY,
		"starroute"
	)
end

local function recordQuest(
	profile: Profile,
	ctx: Context,
	kind: DailyQuests.QuestKind,
	amount: number,
	itemId: string?
): { number }
	Actions.refreshDaily(profile, ctx)
	return DailyQuests.record(profile.quests, Daily.questById, kind, amount, itemId)
end

---------------------------------------------------------------- 채굴

-- 튜토리얼 첫 파쇄는 초록 칸을 넓혀 준다(성공 경험 우선)
function Actions.effectiveNode(profile: Profile, node: GameTypes.NodeDef): GameTypes.NodeDef
	if tutorialStepId(profile) ~= "first_break" then
		return node
	end
	local copy = table.clone(node)
	copy.pressureWindow = {
		math.max(0.05, node.pressureWindow[1] - Tutorial.TUTORIAL_WINDOW_BONUS),
		math.min(1, node.pressureWindow[2] + 0.05),
	}
	return copy
end

-- 클라이언트 게이지 표시용: 이 배로 이 노드를 깰 때 초록 칸
function Actions.laserWindow(profile: Profile, nodeId: string, ctx: Context): (number, number, boolean)
	local node = Nodes.byId[nodeId]
	if node == nil then
		return 0, 0, false
	end
	local power = Actions.stats(profile, ctx).power
	local effective = Actions.effectiveNode(profile, node)
	local lo, hi = PressureBreaker.window(effective, power, Actions.BREAKER)
	return lo, hi, power + 1e-9 >= node.hardness
end

--[[
	압력 게이지 판정. pressure 는 서버가 누른 시간으로 계산한 값이다.
	반환: 판정, 성공 시 산출 { [itemId] = 개수 }
]]
function Actions.mine(
	profile: Profile,
	nodeId: string,
	pressure: number,
	ctx: Context,
	roll: () -> number
): (PressureBreaker.Verdict, { [string]: number })
	local node = Nodes.byId[nodeId]
	if node == nil then
		return "too_hard", {}
	end
	local power = Actions.stats(profile, ctx).power
	local effective = Actions.effectiveNode(profile, node)
	local verdict = PressureBreaker.judge(effective, pressure, power, Actions.BREAKER)
	if verdict ~= "ok" then
		return verdict :: PressureBreaker.Verdict, {}
	end
	profile.stats.mined += 1
	recordQuest(profile, ctx, "mine", 1)
	tutorialEvent(profile, "break")
	return verdict, PressureBreaker.rollYields(node, roll)
end

-- 서버가 수거(Suction) 완료로 판정한 조각 1개를 싣는다. 반환 nil = 실을 수 없음
function Actions.collect(profile: Profile, itemId: string, ctx: Context): CollectResult?
	local def = Items.byId[itemId]
	if def == nil or def.kind ~= "ore" then
		return nil
	end
	local stats = Actions.stats(profile, ctx)
	if not Cargo.add(profile.cargo, def, stats.capacity) then
		return nil
	end
	profile.stats.collected += 1
	local result: CollectResult = {
		newDiscovery = false,
		discoveryBonus = 0,
		cargoFull = false,
		questsFinished = {},
	}
	if Discovery.record(profile.discovery, itemId) then
		result.newDiscovery = true
		result.discoveryBonus = Wallet.earn(profile, def.value * Actions.DISCOVERY_BONUS_MULTIPLIER)
	end
	for _, index in recordQuest(profile, ctx, "collect", 1) do
		table.insert(result.questsFinished, index)
	end
	for _, index in recordQuest(profile, ctx, "collectItem", 1, itemId) do
		table.insert(result.questsFinished, index)
	end
	tutorialEvent(profile, "collect")
	result.cargoFull = Cargo.isFull(profile.cargo, stats.capacity, SMALLEST_ORE_WEIGHT)
	return result
end

---------------------------------------------------------------- 교역

-- 남은 교역품 원가 기록(화물이 없거나 0 이하면 지운다)
local function setCost(profile: Profile, itemId: string, left: number)
	if left > 0 and Cargo.count(profile.cargo, itemId) > 0 then
		profile.cargoCost[itemId] = left
	else
		profile.cargoCost[itemId] = nil
	end
end

-- 화물을 내리면서 교역품 원가 기록도 같은 비율로 줄인다. 반환: 내린 개수, 그만큼의 원가
local function unloadItem(profile: Profile, def: GameTypes.ItemDef, count: number): (number, number)
	local have = Cargo.count(profile.cargo, def.id)
	local removed = Cargo.remove(profile.cargo, def, count)
	if removed <= 0 then
		return 0, 0
	end
	local cost = profile.cargoCost[def.id] or 0
	local basis = if have > 0 then math.floor(cost * removed / have + 0.5) else 0
	setCost(profile, def.id, cost - basis)
	return removed, basis
end

-- 정거장 시세를 "마지막으로 본 시세"로 기록한다(정보 부스트 없이도 다른 정거장 비교용)
function Actions.recordPrices(profile: Profile, stationId: string, market: DynamicMarket.Market, now: number)
	local prices = {}
	for itemId in market.config.items do
		local price = DynamicMarket.sellPrice(market, stationId, itemId)
		if price > 0 then
			prices[itemId] = price
		end
	end
	profile.lastPrices[stationId] = prices
	profile.lastPricesAt[stationId] = now
end

--[[
	시세 확인 기준. 화면 값(quoted)뿐 아니라 서버가 이 플레이어에게 마지막으로 보여 준 값(lastPrices:
	자기 거래 직후·정박 중 동기화 때 기록)도 인정한다. 그래서 자기 자신의 연속 거래로 움직인 값은
	"price_moved" 가 되지 않고(메뉴가 다시 그려지기 전에 빠르게 연타), 다른 사람 거래로 움직인 값만 걸린다.
]]
function Actions.quoteFloor(profile: Profile, stationId: string, itemId: string, quoted: number): number
	local seen = profile.lastPrices[stationId] and profile.lastPrices[stationId][itemId]
	local reference = if seen then math.min(quoted, seen) else quoted
	return reference * (1 - Actions.QUOTE_TOLERANCE)
end

function Actions.quoteCeiling(
	profile: Profile,
	stationId: string,
	itemId: string,
	quoted: number,
	market: DynamicMarket.Market
): number
	local seen = profile.lastPrices[stationId] and profile.lastPrices[stationId][itemId]
	local reference = quoted
	if seen then
		-- lastPrices 는 파는 값이므로 사는 값으로 바꾼다(DynamicMarket.buyPrice 와 같은 식)
		local spread = market.config.buySpread
		reference = math.max(quoted, math.max(seen + 1, math.ceil(seen * (1 + spread))))
	end
	return reference * (1 + Actions.QUOTE_TOLERANCE)
end

export type TradeReason =
	"ok"
	| "not_docked"
	| "unknown_item"
	| "contract_cargo"
	| "not_traded"
	| "empty"
	| "not_sold_here"
	| "no_space"
	| "no_credits"
	| "price_moved"

--[[
	한 품목 팔기. 여러 개를 한 번에 팔아도 1개씩 판 것과 같은 값이 되도록 1개마다 시세를 움직인다
	(한꺼번에 사서 시세를 올린 뒤 그 값으로 되파는 차익 방지, 쪼개 팔기 = 몰아 팔기).
	quotedUnit(선택): 클라이언트가 화면에서 본 1개 값. 지금 값이 QUOTE_TOLERANCE 넘게 내려갔으면
	(그 사이 다른 플레이어가 같은 정거장에 많이 팔았음) 팔지 않고 "price_moved" → 새 시세를 다시 보여 준다.
]]
function Actions.sellItem(
	profile: Profile,
	ctx: Context,
	itemId: string,
	count: number,
	quotedUnit: number?
): (TradeReason, SaleSummary?)
	local stationId = ctx.dockedAt
	local market = ctx.market
	if stationId == nil or market == nil then
		return "not_docked", nil
	end
	local def = Items.byId[itemId]
	if def == nil then
		return "unknown_item", nil
	end
	if def.kind == "contract" then
		return "contract_cargo", nil
	end
	if not DynamicMarket.canTrade(market, stationId, itemId) then
		return "not_traded", nil
	end
	local have = Cargo.count(profile.cargo, itemId)
	if have <= 0 then
		return "empty", nil
	end
	local current = DynamicMarket.sellPrice(market, stationId, itemId)
	if quotedUnit and current < Actions.quoteFloor(profile, stationId, itemId, quotedUnit) then
		return "price_moved", nil
	end
	local n = math.clamp(math.floor(count), 1, have)
	local cost = profile.cargoCost[itemId] or 0
	local basis = math.floor(cost * n / have + 0.5)
	local model = DynamicMarket.priceModel(market)
	local context = { marketId = stationId, multiplier = Actions.sellMultiplier(ctx) }
	local sold, earned, firstUnit = 0, 0, 0
	for _ = 1, n do
		local sale = Seller.sellItem(profile, model, context, def, 1)
		if sale.itemCount <= 0 then
			break
		end
		if sold == 0 then
			firstUnit = sale.lines[1].unitPrice
		end
		sold += sale.itemCount
		earned += sale.earned
	end
	if sold <= 0 then
		return "not_traded", nil
	end
	if sold < n then
		basis = math.floor(cost * sold / have + 0.5)
	end
	setCost(profile, itemId, cost - basis)
	profile.stats.sold += sold
	profile.stats.tradeVolume += math.max(0, earned - basis)
	recordQuest(profile, ctx, "sell", 1)
	recordQuest(profile, ctx, "earn", earned)
	tutorialEvent(profile, "sell")
	Actions.recordPrices(profile, stationId, market, ctx.now)
	return "ok", { count = sold, earned = earned, unitPrice = firstUnit }
end

-- 광석·교역품을 모두 판다(계약 화물은 남긴다). "판매" 퀘스트·튜토리얼은 한 번으로 센다
function Actions.sellAll(profile: Profile, ctx: Context): (TradeReason, SaleSummary?)
	if ctx.dockedAt == nil or ctx.market == nil then
		return "not_docked", nil
	end
	local ids = {}
	for itemId in profile.cargo.items do
		local def = Items.byId[itemId]
		if
			def
			and def.kind ~= "contract"
			and DynamicMarket.canTrade(ctx.market :: any, ctx.dockedAt :: string, itemId)
		then
			table.insert(ids, itemId)
		end
	end
	if #ids == 0 then
		return "empty", nil
	end
	table.sort(ids)
	local total: SaleSummary = { count = 0, earned = 0, unitPrice = 0 }
	local questsBefore = table.clone(profile.quests.progress)
	for _, itemId in ids do
		local reason, sale = Actions.sellItem(profile, ctx, itemId, Cargo.count(profile.cargo, itemId))
		if reason == "ok" and sale then
			total.count += sale.count
			total.earned += sale.earned
		end
	end
	-- sellItem 이 품목마다 "판매 1번"을 셌으므로, 한 번 판 것으로 되돌린다
	for index, questId in profile.quests.ids do
		local quest = Daily.questById[questId]
		if quest and quest.kind == "sell" and not profile.quests.claimed[index] then
			profile.quests.progress[index] = math.min(quest.target, (questsBefore[index] or 0) + 1)
		end
	end
	return if total.count > 0 then "ok" else "empty", total
end

--[[
	교역품 사기. 반환: 사유, 산 개수, 쓴 크레딧.
	1개마다 시세를 올리며 산다(몰아 사기 = 쪼개 사기). 크레딧이 모자라면 살 수 있는 만큼만.
	quotedUnit(선택): 화면에서 본 1개 값. 지금 값이 QUOTE_TOLERANCE 넘게 올랐으면 사지 않는다("price_moved").
]]
function Actions.buyGood(
	profile: Profile,
	ctx: Context,
	itemId: string,
	count: number,
	quotedUnit: number?
): (TradeReason, number, number)
	local stationId = ctx.dockedAt
	local market = ctx.market
	if stationId == nil or market == nil then
		return "not_docked", 0, 0
	end
	local def = Items.byId[itemId]
	if def == nil or def.kind ~= "good" then
		return "unknown_item", 0, 0
	end
	if not DynamicMarket.canBuy(market, stationId, itemId) then
		return "not_sold_here", 0, 0
	end
	local first = DynamicMarket.buyPrice(market, stationId, itemId)
	if quotedUnit and first > Actions.quoteCeiling(profile, stationId, itemId, quotedUnit, market) then
		return "price_moved", 0, 0
	end
	local fit = math.floor(Actions.freeCapacity(profile, ctx) / def.weight)
	local want = math.max(1, math.floor(count))
	local limit = math.min(want, fit)
	if limit <= 0 then
		return "no_space", 0, 0
	end
	if first <= 0 or profile.credits < first then
		return "no_credits", 0, 0
	end
	local capacity = Actions.stats(profile, ctx).capacity
	local n, cost = 0, 0
	while n < limit do
		local unit = DynamicMarket.buyPrice(market, stationId, itemId)
		if unit <= 0 or not Wallet.spend(profile, unit) then
			break
		end
		if not Cargo.add(profile.cargo, def, capacity, 1) then
			Wallet.grant(profile, unit) -- 되돌리기(일어나지 않아야 함)
			break
		end
		DynamicMarket.recordPurchase(market, stationId, itemId, 1)
		n += 1
		cost += unit
	end
	if n <= 0 then
		return "no_credits", 0, 0
	end
	profile.cargoCost[itemId] = (profile.cargoCost[itemId] or 0) + cost
	recordQuest(profile, ctx, "trade", 1)
	Actions.recordPrices(profile, stationId, market, ctx.now)
	return "ok", n, cost
end

---------------------------------------------------------------- 연료·워프

export type FuelReason = "ok" | "rescue" | "not_docked" | "full" | "no_credits"

function Actions.jumpFuel(profile: Profile, jumps: number): number
	local ship = Actions.ship(profile)
	return WarpRoute.fuelCost(jumps, Systems.WARP, ship.warpEfficiency)
end

-- 반환: 사유, 채운 양, 쓴 크레딧
function Actions.refuel(profile: Profile, ctx: Context): (FuelReason, number, number)
	local stationId = ctx.dockedAt
	if stationId == nil then
		return "not_docked", 0, 0
	end
	local station = Stations.byId[stationId]
	local capacity = Actions.fuelCapacity(profile)
	if profile.fuel >= capacity then
		return "full", 0, 0
	end
	local units, cost = WarpRoute.refuel(profile, capacity, station.fuelPrice)
	local rescued = WarpRoute.rescueFuel(profile, Actions.jumpFuel(profile, 1), station.fuelPrice)
	if rescued > 0 then
		return "rescue", units + rescued, cost
	end
	if units <= 0 then
		return "no_credits", 0, 0
	end
	return "ok", units, cost
end

-- 반환: 점프 수, 연료, 초 (갈 수 없으면 nil)
function Actions.warpCost(profile: Profile, zoneId: string): (number?, number, number)
	local jumps = WarpRoute.jumps(Systems.links, profile.zones.current, zoneId)
	if jumps == nil then
		return nil, 0, 0
	end
	local ship = Actions.ship(profile)
	return jumps,
		WarpRoute.fuelCost(jumps, Systems.WARP, ship.warpEfficiency),
		WarpRoute.duration(jumps, Systems.WARP, ship.warpSpeed)
end

export type WarpReason = ZoneRules.Reason | WarpRoute.Reason

function Actions.beginWarp(profile: Profile, zoneId: string, now: number, state: WarpRoute.State): WarpReason
	local zoneReason = ZoneRules.checkTravel(profile, Systems.byId[zoneId])
	if zoneReason ~= "ok" then
		return zoneReason :: ZoneRules.Reason
	end
	local jumps, fuel, seconds = Actions.warpCost(profile, zoneId)
	if jumps == nil then
		return "unknown_route"
	end
	return WarpRoute.begin(state, profile, zoneId, fuel, now, seconds)
end

-- 워프 도착 처리. 반환: 도착한 성계(아직이면 nil)
function Actions.completeWarp(profile: Profile, state: WarpRoute.State, now: number, ctx: Context): string?
	local target = WarpRoute.complete(state, now)
	if target == nil then
		return nil
	end
	if ZoneRules.travel(profile, Systems.byId[target]) ~= "ok" then
		return nil
	end
	profile.stats.warps += 1
	recordQuest(profile, ctx, "travel", 1)
	return target
end

---------------------------------------------------------------- 업그레이드·배·성계

function Actions.isUpgradeFree(profile: Profile, axisId: string): boolean
	return tutorialStepId(profile) == Tutorial.FREE_UPGRADE_STEP and axisId == Tutorial.FREE_UPGRADE_AXIS
end

function Actions.buyUpgrade(profile: Profile, axisId: string): (UpgradeTree.Reason, number, number)
	local reason, cost, level = UpgradeTree.buy(
		profile,
		Upgrades.byId[axisId],
		Actions.ship(profile),
		Actions.isUpgradeFree(profile, axisId)
	)
	if reason == "ok" then
		tutorialEvent(profile, "upgrade_" .. axisId)
	end
	return reason :: UpgradeTree.Reason, cost, level
end

-- 새 배는 연료를 가득 채워서 준다
function Actions.buyShip(profile: Profile, shipId: string): Shipyard.Reason
	local reason = Shipyard.buy(profile, Ships.byId[shipId] :: any)
	if reason == "ok" then
		profile.fuel = Actions.fuelCapacity(profile)
	end
	return reason :: Shipyard.Reason
end

function Actions.equipShip(profile: Profile, shipId: string): Shipyard.Reason
	local reason = Shipyard.equip(profile, Ships.byId[shipId] :: any)
	if reason == "ok" then
		profile.fuel = math.min(profile.fuel, Actions.fuelCapacity(profile))
	end
	return reason :: Shipyard.Reason
end

function Actions.unlockZone(profile: Profile, zoneId: string): ZoneRules.Reason
	return ZoneRules.unlock(profile, Systems.byId[zoneId], Shipyard.bestTier(profile, Ships.byId :: any))
end

---------------------------------------------------------------- 운송 계약

local function contractCtx(profile: Profile, ctx: Context): ContractBook.Context
	return {
		now = ctx.now,
		stationId = ctx.dockedAt,
		unlocked = profile.zones.unlocked,
		maxActive = Contracts.MAX_ACTIVE,
	}
end

function Actions.contractStatus(profile: Profile, contractId: string, ctx: Context): ContractBook.Reason
	return ContractBook.check(profile.contracts, Contracts.byId[contractId], contractCtx(profile, ctx))
end

function Actions.acceptContract(profile: Profile, contractId: string, ctx: Context): ContractBook.Reason
	local def = Contracts.byId[contractId]
	local reason = ContractBook.accept(profile.contracts, def, contractCtx(profile, ctx), function()
		local crate = def and Items.byId[def.itemId]
		if crate == nil then
			return false
		end
		return Cargo.add(profile.cargo, crate, Actions.stats(profile, ctx).capacity, def.amount)
	end)
	if reason == "ok" then
		tutorialEvent(profile, "contract_accept")
	end
	return reason :: ContractBook.Reason
end

-- 반환: 사유, 보상, 빠른 배달 보너스 여부
function Actions.deliverContract(
	profile: Profile,
	contractId: string,
	ctx: Context
): (ContractBook.Reason, number, boolean)
	local def = Contracts.byId[contractId]
	local item = def and Items.byId[def.itemId]
	local have = if item then Cargo.count(profile.cargo, item.id) else 0
	local reason, reward, fast = ContractBook.deliver(
		profile.contracts,
		def,
		ctx.dockedAt,
		ctx.now,
		have,
		function()
			if def and item then
				unloadItem(profile, item, def.amount)
			end
		end
	)
	if reason == "ok" then
		local paid = Wallet.earn(profile, reward)
		profile.stats.contractsDone += 1
		profile.stats.tradeVolume += paid
		recordQuest(profile, ctx, "contract", 1)
		return "ok", paid, fast
	end
	return reason :: ContractBook.Reason, 0, false
end

function Actions.abandonContract(profile: Profile, contractId: string): ContractBook.Reason
	local def = Contracts.byId[contractId]
	return ContractBook.abandon(profile.contracts, def, function()
		local item = def and Items.byId[def.itemId]
		if def and item then
			unloadItem(profile, item, def.amount)
		end
	end)
end

---------------------------------------------------------------- 보상

function Actions.claimDaily(profile: Profile, ctx: Context): (DailyReward.Reward?, number)
	local reward, streak = DailyReward.claim(profile.daily, Day.index(ctx.now), Daily.loginRewards)
	if reward then
		Wallet.earn(profile, reward.credits)
		if reward.boostMinutes then
			Boosts.add(profile.boosts, Daily.LOGIN_BOOST_KIND, reward.boostMinutes * 60, ctx.now)
		end
	end
	return reward, streak
end

function Actions.claimQuest(profile: Profile, index: number, ctx: Context): number?
	Actions.refreshDaily(profile, ctx)
	local reward = DailyQuests.claim(profile.quests, Daily.questById, index)
	if reward then
		Wallet.earn(profile, reward)
	end
	return reward
end

function Actions.tickPlaytime(profile: Profile, ctx: Context, dt: number)
	Playtime.tick(profile.playtime, Day.index(ctx.now), dt)
end

function Actions.claimPlaytime(profile: Profile, ctx: Context): number?
	if not Playtime.claim(profile.playtime, Day.index(ctx.now), Daily.PLAYTIME_GOAL_SECONDS) then
		return nil
	end
	return Wallet.earn(profile, Daily.PLAYTIME_REWARD)
end

---------------------------------------------------------------- 해적 습격(PvE)

function Actions.recordRaidHit(profile: Profile, amount: number, ctx: Context)
	local whole = math.floor(amount)
	if whole <= 0 then
		return
	end
	profile.stats.raidHits += whole
	recordQuest(profile, ctx, "raidHit", whole)
end

--[[
	습격 보상 지급. 하루 REWARDS_PER_DAY 번까지만 크레딧을 준다(다중 계정·잠수 반복 농사 방지).
	반환: 준 크레딧, 상한에 걸렸는지
]]
function Actions.grantRaidReward(
	profile: Profile,
	credits: number,
	won: boolean,
	now: number
): (number, boolean)
	local raid = profile.raid
	local today = Day.index(now)
	if raid.rewardDay ~= today then
		raid.rewardDay = today
		raid.rewardsToday = 0
	end
	if won then
		profile.stats.raidsWon += 1
	end
	if raid.rewardsToday >= Raid.REWARDS_PER_DAY then
		return 0, true
	end
	raid.rewardsToday += 1
	return Wallet.earn(profile, math.floor(credits)), false
end

-- 해적이 광석 1개를 가져간다(규칙: RaidRules). 반환: 가져간 광석 id(못 가져가면 nil)
function Actions.plunderOne(profile: Profile, ledger: RaidRules.PlunderLedger): string?
	if RaidRules.isProtected(profile) then
		return nil
	end
	if RaidRules.plunderAllowance(ledger, RaidRules.oreUnits(profile.cargo.items)) <= 0 then
		return nil
	end
	local itemId = RaidRules.pickPlunder(ledger, profile.cargo.items)
	local def = itemId and Items.byId[itemId]
	if itemId == nil or def == nil or Cargo.remove(profile.cargo, def, 1) <= 0 then
		return nil
	end
	ledger.units += 1
	ledger.value += def.value
	ledger.items[itemId] = (ledger.items[itemId] or 0) + 1
	profile.raid.plundered += 1
	return itemId
end

-- 습격을 막았을 때 빼앗긴 광석을 돌려준다. 화물칸에 안 들어가는 만큼은 기본가 크레딧으로. 반환: 돌려준 개수, 대신 준 크레딧
function Actions.returnPlunder(
	profile: Profile,
	ledger: RaidRules.PlunderLedger,
	ctx: Context
): (number, number)
	local capacity = Actions.stats(profile, ctx).capacity
	local returned, credits = 0, 0
	local ids = {}
	for itemId in ledger.items do
		table.insert(ids, itemId)
	end
	table.sort(ids)
	for _, itemId in ids do
		local def = Items.byId[itemId]
		for _ = 1, ledger.items[itemId] do
			if def and Cargo.add(profile.cargo, def, capacity, 1) then
				returned += 1
			elseif def then
				credits += def.value
			end
		end
	end
	if credits > 0 then
		Wallet.grant(profile, credits)
	end
	profile.raid.recovered += ledger.units
	table.clear(ledger.items)
	ledger.units, ledger.value = 0, 0
	return returned, credits
end

-- 신규 유저 보호 시간을 플레이 시간만큼 줄인다. 반환: 이번에 보호가 끝났는지
function Actions.tickProtection(profile: Profile, dt: number): boolean
	local raid = profile.raid
	if raid.protectionLeft <= 0 then
		return false
	end
	raid.protectionLeft = math.max(0, raid.protectionLeft - math.max(0, dt))
	return raid.protectionLeft <= 0
end

---------------------------------------------------------------- 접속 기록

-- 접속 시작. 반환: 이번이 첫 세션(신규 유저)인지, 오늘이 새로 노는 날인지
function Actions.beginSession(profile: Profile, now: number): (boolean, boolean)
	local sessions = profile.sessions
	sessions.count += 1
	if sessions.firstAt == 0 then
		sessions.firstAt = now
	end
	sessions.previousAt = sessions.lastAt -- 복귀 안내용: 이번 접속 바로 전 접속 시각(첫 접속이면 0)
	sessions.lastAt = now
	local today = Day.index(now)
	local newDay = sessions.lastDay ~= today
	if newDay then
		sessions.lastDay = today
		sessions.daysPlayed += 1
	end
	return sessions.count == 1, newDay
end

function Actions.endSession(profile: Profile, seconds: number)
	local whole = math.max(0, math.floor(seconds))
	profile.sessions.totalSeconds += whole
	profile.sessions.longestSeconds = math.max(profile.sessions.longestSeconds, whole)
end

---------------------------------------------------------------- 튜토리얼(클라이언트 확인 버튼)

Actions.CLIENT_TUTORIAL_EVENTS = table.freeze({ launch = true, open_starmap = true })

function Actions.tutorialClientEvent(profile: Profile, event: string): boolean
	if not Actions.CLIENT_TUTORIAL_EVENTS[event] then
		return false
	end
	return StepFlow.record(profile.tutorial, Tutorial.steps, event, 1, true)
end

function Actions.skipTutorial(profile: Profile)
	StepFlow.skip(profile.tutorial)
end

---------------------------------------------------------------- 꾸미기·결제

-- 꼬리 빛: 기본·해금한 빛(튜토리얼·초대)은 누구나, VIP 빛은 VIP 패스, Premium 빛은 Premium 회원일 때
function Actions.canUseTrail(profile: Profile, trailId: string, ctx: Context): boolean
	if Monetization.trails[trailId] == nil then
		return false
	end
	if trailId == "default" or profile.cosmetics.unlocked[trailId] == true then
		return true
	end
	if table.find(Monetization.PREMIUM_TRAILS, trailId) then
		return ctx.premium == true and Monetization.premium.ENABLED
	end
	return table.find(Monetization.VIP_TRAILS, trailId) ~= nil and Actions.modifiers(profile, ctx).vip
end

---------------------------------------------------------------- 편의 패스·Premium(Quality Phase 6)

function Actions.hasAutoClaim(ctx: Context): boolean
	for passKey, owned in ctx.passes do
		local pass = Monetization.allPassByKey[passKey]
		if owned and pass and (pass.effect :: any).autoClaim then
			return true
		end
	end
	return false
end

export type AutoClaim = { quests: number, playtime: boolean, credits: number }

--[[
	편의 패스 "보상 자동 받기": 다 채운 오늘의 의뢰와 10분 비행 상자를 저절로 받는다(받는 양은 손으로 받을 때와 같음).
	패스가 없으면 아무것도 안 한다. 반환: 받은 것 요약(없으면 nil)
]]
function Actions.autoClaim(profile: Profile, ctx: Context): AutoClaim?
	if not Actions.hasAutoClaim(ctx) or not profile.tutorial.done then
		return nil
	end
	local result: AutoClaim = { quests = 0, playtime = false, credits = 0 }
	for index = 1, Daily.QUESTS_PER_DAY do
		local reward = Actions.claimQuest(profile, index, ctx)
		if reward then
			result.quests += 1
			result.credits += reward
		end
	end
	local box = Actions.claimPlaytime(profile, ctx)
	if box then
		result.playtime = true
		result.credits += box
	end
	return if result.quests > 0 or result.playtime then result else nil
end

-- Premium 회원: 접속하면 오늘 출석 보상을 저절로 받는다(양은 같음). 반환: 받은 보상(이미 받았으면 nil)
function Actions.premiumDaily(profile: Profile, ctx: Context): (DailyReward.Reward?, number)
	if
		ctx.premium ~= true
		or not Monetization.premium.ENABLED
		or not Monetization.premium.AUTO_CLAIM_DAILY
	then
		return nil, 0
	end
	return Actions.claimDaily(profile, ctx)
end

function Actions.setTrail(profile: Profile, trailId: string, ctx: Context): boolean
	if not Actions.canUseTrail(profile, trailId, ctx) then
		return false
	end
	profile.cosmetics.trail = trailId
	return true
end

---------------------------------------------------------------- 첫 세션 리텐션(튜토리얼 묶음 보상·초대)

export type StageGrant = { stage: number, credits: number, trail: string? }

--[[
	튜토리얼 묶음(1~3단계)을 직접 끝낼 때마다 한 번 보상한다(건너뛰기로 끝낸 묶음은 보상 없음).
	반환: 이번에 준 보상 목록
]]
function Actions.claimStageRewards(profile: Profile): { StageGrant }
	local granted: { StageGrant } = {}
	for _, stage in StepFlow.completedStages(profile.tutorial, Tutorial.steps) do
		local key = "s" .. stage
		local reward = Tutorial.stageRewards[stage]
		if reward and not profile.onboarding.stagesRewarded[key] then
			profile.onboarding.stagesRewarded[key] = true
			local credits = Wallet.earn(profile, reward.credits)
			if reward.trail then
				profile.cosmetics.unlocked[reward.trail] = true
			end
			table.insert(granted, { stage = stage, credits = credits, trail = reward.trail })
		end
	end
	return granted
end

--[[
	친구 초대(ReferredByPlayerId)로 함께 들어왔을 때: "친구" 꼬리 빛을 연다. 꾸미기만 주고 크레딧은 없다
	(초대 수로 이득을 보는 구조를 만들지 않음). 같은 상대에게서는 한 번만 센다.
	반환: 꼬리 빛을 이번에 처음 열었는지 (재사용하는 A 의 InviteService 가 부른다)
]]
Actions.INVITE_TRAIL = "friend"

function Actions.recordInvite(profile: Profile, otherUserId: number): boolean
	if type(otherUserId) ~= "number" or otherUserId <= 0 or otherUserId % 1 ~= 0 then
		return false
	end
	local key = tostring(otherUserId)
	if not profile.invites.rewardedFrom[key] then
		profile.invites.rewardedFrom[key] = true
		profile.invites.count += 1
	end
	if profile.cosmetics.unlocked[Actions.INVITE_TRAIL] then
		return false
	end
	profile.cosmetics.unlocked[Actions.INVITE_TRAIL] = true
	return true
end

--[[
	항해 배지 지급(공유 서비스 Progress.after 가 진행이 바뀔 때마다 부른다). 규칙은 Game/Milestones.
	배지 보상은 플레이로 번 돈이라 Wallet.earn(누적 획득·순위에 들어감). 종류마다 가장 낮은 것 하나씩.
	반환: 이번에 준 배지 목록 { id, kind, target, credits }
]]
export type MilestoneGrant = { id: string, kind: string, target: number, credits: number }

function Actions.claimMilestones(profile: Profile): { MilestoneGrant }
	local granted: { MilestoneGrant } = {}
	for _, m in Milestones.ready(profile :: any, profile.milestones.done) do
		profile.milestones.done[m.id] = true
		local credits = if m.reward > 0 then Wallet.earn(profile, m.reward) else 0
		table.insert(granted, { id = m.id, kind = m.kind :: string, target = m.target, credits = credits })
	end
	return granted
end

function Actions.nextMilestones(profile: Profile): { Milestones.NextBadge }
	return Milestones.nextBadges(profile :: any, profile.milestones.done)
end

---------------------------------------------------------------- 설정(Quality Phase 5)

Actions.LANGUAGES = table.freeze({ ko = true, en = true })

-- 메뉴의 언어 버튼으로 고른 언어를 저장한다(다음 접속에도 그 언어로). 반환: 바뀌었는지
function Actions.setLanguage(profile: Profile, choice: string): boolean
	if not Actions.LANGUAGES[choice] or profile.settings.language == choice then
		return false
	end
	profile.settings.language = choice
	return true
end

-- 개발자 상품 지급(ReceiptProcessor 의 핸들러가 프로필 "사본"에 대해 부른다)
function Actions.grantProduct(profile: Profile, productKey: string, now: number): boolean
	local product = Monetization.productByKey[productKey]
	if product == nil then
		return false
	end
	if product.credits then
		-- grant: 쓸 수는 있지만 누적 획득·총 거래액(순위)에는 들어가지 않는다
		Wallet.grant(profile, product.credits)
	end
	if product.refillFuel then
		profile.fuel = Actions.fuelCapacity(profile)
	end
	if product.boostKind and product.boostSeconds then
		Boosts.add(profile.boosts, product.boostKind, product.boostSeconds, now)
	end
	return true
end

return Actions
