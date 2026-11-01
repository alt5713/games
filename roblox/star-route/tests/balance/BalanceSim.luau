--!nonstrict
--[[
	밸런스 시뮬레이터: 첫 N분 동안 "보통 플레이어" 한 명이 닻별 성계(초록, 시작 성계)에서 노는 모습을 흉내 낸다.
	게임 규칙은 실제 코드(Game/Actions, 엔진 NodeField·PressureBreaker·DynamicMarket, 설정 표)를 그대로 쓰고,
	월드(비행·노드 위치)만 단순한 모형으로 대신한다. scripts/simulate.luau 와 Balance.spec 이 쓴다.

	가정(모두 예시 데이터, README 밸런스 절에 같이 적음)
	  - 혼자 있는 서버, 시세는 서버 하나(판매·매입이 시세를 움직이고 반감기 4분으로 회복)
	  - 비행: 최고 속도 × 조종 효율(보통 0.7, 느림 0.45). 정거장 ↔ 채굴 장소는 장소 offset 거리,
	    장소 안에서 노드 사이 이동은 평균 NODE_HOP 스터드
	  - 레이저: 초록 칸 가운데를 노리고 떼며, 떼는 시각이 정규분포 오차(보통 0.18초, 느림 0.3초)를 가진다.
	    실패하면 다시 누른다(과열이면 LASER_COOLDOWN 쉼)
	  - 조각 수거: 깬 뒤 SCOOP_SECONDS 동안 화물칸에 들어가는 만큼 싣는다
	  - 화물칸에 가장 작은 광석도 안 들어가면 정거장으로 돌아가 모두 판다(정박·판매 SELL_PAUSE 초)
	  - 정거장에서: 출석 1일차 → 끝난 의뢰 받기 → 받을 수 있는 계약 받기·끝난 계약 내기 →
	    업그레이드(튜토리얼 무료 레이저 → 화물칸 → 레이저 → 수거 범위 순, 가장 싼 것) → 모두 배 상한이면 두더지호 저축
	  - 10분 비행 상자는 10:00 이 되는 순간 받는다(HUD 버튼). 성계 지도(튜토리얼 마지막)는 계약을 받은 뒤 바로 연다
	  - 노랑 성계로 가지 않으므로 해적 습격은 없다. 오늘의 광맥·수요는 날짜에 따라 다르다(시드마다 다른 날)
	  - 튜토리얼 3단계 묶음 보상(50·100·150)은 진행이 바뀐 직후 받는다
	  - 게임 패스·부스트·친구 보너스 없음
	Quality Phase 4 — 첫 30분까지 이어서(Config/Progression.TARGETS 가 목표)
	  - 다음 큰 목표 순서: 두더지호 → 노을 성계 항로 → 제비호. 업그레이드는 가장 싼 것을 사되,
	    큰 목표 값의 SAVE_FROM(60%) 넘게 모였으면 업그레이드를 멈추고 모은다(거의 다 모았으면 참는다)
	  - 노을 성계를 열면 연료를 채우고 워프해 그 성계 채굴 장소·정거장에서 같은 방식으로 논다
	    (신규 보호 20분 동안은 약탈이 없고, 해적 습격 시각은 서버마다 달라 시뮬레이션에서는 뺀다)
	  - 항해 배지(Config/Progression.MILESTONES)는 서버 Progress.after 처럼 진행이 바뀔 때마다 받는다
	  - "할 일" 기록(activities): 판매(정거장에 돌아와 화물을 돈으로 바꿈 — 이 게임의 핵심 동사)·구매·의뢰·출석·
	    계약 받기/완료·튜토리얼 묶음 보상·새 광석 발견·배지·비행 상자·새 성계 도착
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage.Shared.Engine
local Game = ReplicatedStorage.Shared.Game

local NodeField = require(Engine.Mining.NodeField)
local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
local Actions = require(Game.Actions)
local Contracts = require(Game.Config.Contracts)
local Daily = require(Game.Config.Daily)
local Items = require(Game.Config.Items)
local Market = require(Game.Config.Market)
local Nodes = require(Game.Config.Nodes)
local ProfileTemplate = require(Game.Data.ProfileTemplate)
local Ships = require(Game.Config.Ships)
local Progression = require(Game.Config.Progression)
local Sites = require(Game.Config.Sites)
local Systems = require(Game.Config.Systems)
local Tuning = require(Game.Config.Tuning)
local Upgrades = require(Game.Config.Upgrades)
local WarpRoute = require(Engine.Travel.WarpRoute)

local BalanceSim = {}

BalanceSim.SYSTEM = "anchor"
BalanceSim.STATION = "anchor_station"
BalanceSim.NEXT_SHIP = "mole"
BalanceSim.NODE_HOP = 35
BalanceSim.SCOOP_SECONDS = 1.5
BalanceSim.SELL_PAUSE = 4
BalanceSim.UPGRADE_ORDER = { "capacity", "power", "radius" }
-- 다음 큰 목표(순서대로)와 "거의 다 모았으면 참기" 기준: HUD 다음 목표(Game/NextGoal)와 같은 값(Config/Progression)
-- 30분 안에는 두더지호 → 노을 성계 → 제비호까지만 닿는다(그 뒤 목표는 30분 밖)
BalanceSim.GOALS = Progression.GOAL_ORDER
BalanceSim.SAVE_FROM = Progression.SAVE_FROM

local function lcg(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 16807) % 2147483647
		return (state - 1) / 2147483646
	end
end

local function gaussian(rand)
	local u1 = math.max(1e-9, rand())
	local u2 = rand()
	return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end

local function fmtTime(seconds: number?): string
	if seconds == nil then
		return "-"
	end
	local s = math.floor(seconds + 0.5)
	return ("%d:%02d"):format(s // 60, s % 60)
end
BalanceSim.fmtTime = fmtTime

export type Options = {
	seed: number?,
	duration: number?,
	efficiency: number?,
	timingError: number?,
	launchDelay: number?,
}

function BalanceSim.run(options: Options?)
	local opts = options or {}
	local seed = opts.seed or 1
	local rand = lcg(seed * 7919 + 13)
	local duration = opts.duration or 600
	local efficiency = opts.efficiency or 0.7
	local timingError = opts.timingError or 0.18
	local launchDelay = opts.launchDelay or 8
	local now0 = 1800000000 + seed * 86400 -- 시드마다 다른 날(오늘의 광맥·수요가 바뀜)

	local profile = ProfileTemplate.new()
	local market = Market.new()
	local t = 0
	local report = {
		milestones = {},
		purchases = {},
		activities = {},
		trips = 0,
		breaks = 0,
		fails = 0,
		earnedBySource = {},
	}
	local function act(what: string)
		table.insert(report.activities, { t = t, what = what })
	end
	local function mark(name: string)
		if report.milestones[name] == nil then
			report.milestones[name] = t
		end
	end
	local function earn(source: string, amount: number)
		report.earnedBySource[source] = (report.earnedBySource[source] or 0) + amount
	end
	local function station(): string
		return Systems.info[profile.zones.current].station
	end
	local function ctx(docked: boolean)
		return {
			now = now0 + math.floor(t),
			passes = {},
			friendInServer = false,
			dockedAt = if docked then station() else nil,
			market = market,
		}
	end
	local function advance(seconds: number)
		local step = math.max(0, seconds)
		t += step
		market:tick(step)
		Actions.tickPlaytime(profile, ctx(false), step)
		Actions.tickProtection(profile, step)
		-- 튜토리얼 묶음 보상(서버 Progress.after 와 같은 규칙)
		for _, grant in Actions.claimStageRewards(profile) do
			earn("tutorial", grant.credits)
			act("stage")
		end
		-- 항해 배지(서버 Progress.after 와 같은 규칙)
		for _, grant in Actions.claimMilestones(profile) do
			earn("badge", grant.credits)
			act("badge")
		end
		-- 10분 비행 상자는 어디서나 받을 수 있다(HUD 버튼)
		if t >= Daily.PLAYTIME_GOAL_SECONDS and report.milestones.playtimeBox == nil then
			local box = Actions.claimPlaytime(profile, ctx(false))
			if box then
				earn("playtime", box)
				mark("playtimeBox")
				act("playtime")
			end
		end
	end

	-- 채굴 장소(지금 성계): 가장 가까운 곳부터. 성계를 옮기면 다시 만든다
	local sites = {}
	local fields = {}
	local sitesZone = nil
	local day = math.floor(now0 / 86400)
	local function loadSites()
		if sitesZone == profile.zones.current then
			return
		end
		sitesZone = profile.zones.current
		sites = {}
		for _, site in Sites.list do
			if site.system == sitesZone then
				local distance = math.sqrt(site.offset[1] ^ 2 + site.offset[3] ^ 2)
				table.insert(sites, { def = site, distance = distance })
			end
		end
		table.sort(sites, function(a, b)
			return a.distance < b.distance
		end)
		for _, entry in sites do
			if fields[entry.def.id] == nil then
				local weights = Actions.nodeWeights(entry.def.id, day)
				fields[entry.def.id] = NodeField.new(entry.def.id, entry.def.slots, weights)
				NodeField.fill(fields[entry.def.id], t, rand, weights)
			end
		end
	end
	loadSites()

	local function speed(): number
		return Actions.stats(profile, ctx(false)).speed * efficiency
	end
	local function fly(distance: number)
		advance(distance / speed())
	end
	local function capacityLeft(): number
		return Actions.freeCapacity(profile, ctx(false))
	end

	local function buy(kind: string, id: string, cost: number)
		table.insert(report.purchases, { t = t, kind = kind, id = id, cost = cost })
		act("buy_" .. kind)
	end

	-- 정거장에서 하는 일(판매 → 보상 → 계약 → 업그레이드·배)
	local function deliverContracts(c)
		for _, def in Contracts.list do
			if profile.contracts.active[def.id] then
				local ok, paid = Actions.deliverContract(profile, def.id, c)
				if ok == "ok" then
					earn("contract", paid)
					mark("firstContractDone")
					act("contract_done")
				end
			end
		end
	end

	local function acceptContracts(c)
		for _, def in Contracts.list do
			if def.kind == "supply" and def.to == station() then
				if Actions.acceptContract(profile, def.id, c) == "ok" then
					mark("contractAccepted")
					act("contract_accept")
				end
			end
		end
		if next(profile.contracts.active) ~= nil and not profile.tutorial.done then
			Actions.tutorialClientEvent(profile, "open_starmap")
		end
		if profile.tutorial.done then
			mark("tutorialDone")
		end
	end

	-- 다음 큰 목표(아직 이루지 못한 첫 목표)와 그 값
	local function nextGoal()
		for _, goal in BalanceSim.GOALS do
			if goal.kind == "ship" and not profile.ships.owned[goal.id] then
				return goal, Ships.byId[goal.id].price
			elseif goal.kind == "zone" and not profile.zones.unlocked[goal.id] then
				return goal, Systems.byId[goal.id].unlockCost
			end
		end
		return nil, math.huge
	end

	local function buyGoal()
		local goal, price = nextGoal()
		if goal == nil or profile.credits < price then
			return false
		end
		if goal.kind == "ship" then
			if Actions.buyShip(profile, goal.id) == "ok" then
				buy("ship", goal.id, price)
				mark("ship_" .. goal.id)
				return true
			end
		elseif Actions.unlockZone(profile, goal.id) == "ok" then
			buy("zone", goal.id, price)
			mark("zone_" .. goal.id)
			return true
		end
		return false
	end

	local function buyUpgrades()
		-- 튜토리얼 무료 먼저, 그다음 우선순위 순으로 살 수 있는 가장 싼 것(큰 목표를 거의 다 모았으면 참는다)
		while true do
			local _, goalPrice = nextGoal()
			local saving = profile.credits >= goalPrice * BalanceSim.SAVE_FROM
			local ship = Actions.ship(profile)
			local best, bestCost = nil, math.huge
			for _, axisId in BalanceSim.UPGRADE_ORDER do
				local free = Actions.isUpgradeFree(profile, axisId)
				local status, cost = UpgradeTree.check(profile, Upgrades.byId[axisId], ship, free)
				local price = if free then 0 else cost
				if
					status == "ok"
					and price < bestCost
					and (not saving or price <= 0 or ship.id == Ships.STARTER)
				then
					best, bestCost = axisId, price
				end
			end
			if best == nil then
				break
			end
			local free = Actions.isUpgradeFree(profile, best)
			local reason, cost = Actions.buyUpgrade(profile, best)
			if reason ~= "ok" then
				break
			end
			buy("upgrade", best, cost)
			mark(if free then "freeUpgrade" else "firstPaidUpgrade")
		end
		-- 시작 배 업그레이드가 모두 상한이면 다음 배
		local ship = Actions.ship(profile)
		local allCapped = true
		for _, axisId in BalanceSim.UPGRADE_ORDER do
			local status = UpgradeTree.check(profile, Upgrades.byId[axisId], ship, false)
			if status ~= "ship_cap" and status ~= "max_level" then
				allCapped = false
			end
		end
		if allCapped and ship.id == Ships.STARTER then
			mark("starterMaxed")
		end
		local bought = buyGoal()
		while bought do
			bought = buyGoal()
		end
	end

	-- 새 성계가 열렸으면 연료를 채우고 워프한다(지금 성계에서 다음 성계로)
	local function maybeWarp()
		local target = nil
		for _, link in Systems.links[profile.zones.current] do
			local def = Systems.byId[link]
			if profile.zones.unlocked[link] and def.order > Systems.byId[profile.zones.current].order then
				target = link
			end
		end
		if target == nil then
			return
		end
		local _, fuel = Actions.warpCost(profile, target)
		if profile.fuel < fuel then
			Actions.refuel(profile, ctx(true))
		end
		local state = WarpRoute.newState()
		if Actions.beginWarp(profile, target, t, state) ~= "ok" then
			return
		end
		advance(math.max(0, state.completesAt - t))
		if Actions.completeWarp(profile, state, t, ctx(false)) then
			mark("arrive_" .. target)
			act("arrive")
			loadSites()
		end
	end

	-- 정거장에서 하는 일(계약 내기 → 판매 → 보상 → 업그레이드·배 → 계약 받기·성계 지도)
	local function atStation()
		deliverContracts(ctx(true))
		local before = profile.credits
		if Actions.sellAll(profile, ctx(true)) == "ok" then
			mark("firstSale")
			earn("sell", profile.credits - before)
			act("sell")
		end
		advance(BalanceSim.SELL_PAUSE)
		local c = ctx(true)
		local reward = Actions.claimDaily(profile, c)
		if reward then
			earn("daily", reward.credits)
			act("daily")
		end
		for index = 1, Daily.QUESTS_PER_DAY do
			local got = Actions.claimQuest(profile, index, c)
			if got then
				earn("quest", got)
				mark("firstQuest")
				act("quest")
			end
		end
		buyUpgrades()
		acceptContracts(ctx(true))
		maybeWarp()
	end

	-- 한 번 출항: 가까운 장소에서 깰 수 있는 노드를 깨며 화물칸을 채운다
	local function trip()
		report.trips += 1
		local power = Actions.stats(profile, ctx(false)).power
		-- 장소 고르기: 시작 배는 가장 가까운 장소(깰 바위가 있으면), 그 뒤 배는 지금 레이저로 깰 수 있는 바위의
		-- 등장 가중치 × 기대 값이 가장 큰 곳(두더지호를 사면 구리 바위가 많은 이끼 달 궤도로). 거리는 조금 깎는다
		local target, bestScore = nil, -1
		for _, entry in sites do
			local score, weightSum = 0, 0
			for nodeId, weight in entry.def.nodes do
				local node = Nodes.byId[nodeId]
				weightSum += weight
				if node and node.hardness <= power + 1e-9 then
					local value = 0
					for _, y in node.yields do
						value += Items.byId[y.itemId].value * (y.min + y.max) / 2
					end
					score += weight * value
				end
			end
			score = score / math.max(1, weightSum) / (1 + entry.distance / 2000)
			-- 시작 배(참새호)는 튜토리얼이 가리킨 가장 가까운 장소에서 깰 수 있으면 거기(아이는 익숙한 곳에 머문다)
			if Actions.ship(profile).id == Ships.STARTER and score > 0 and target == nil then
				target, bestScore = entry, math.huge
			end
			if score > bestScore then
				target, bestScore = entry, score
			end
		end
		target = target or sites[1]
		local field = fields[target.def.id]
		fly(target.distance)
		local smallest = math.huge
		for _, def in Items.ores do
			smallest = math.min(smallest, def.weight)
		end
		local guard = 0
		while capacityLeft() >= smallest and t < duration and guard < 200 do
			guard += 1
			NodeField.fill(field, t, rand, Actions.nodeWeights(target.def.id, day))
			-- 깰 수 있는 노드 중 가장 비싼 것(희귀하면 먼저)
			local pick, pickNode, pickValue = nil, nil, -1
			power = Actions.stats(profile, ctx(false)).power
			for _, slot in field.slots do
				local node = slot.nodeId and Nodes.byId[slot.nodeId]
				if node and node.hardness <= power + 1e-9 then
					local value = 0
					for _, y in node.yields do
						value += Items.byId[y.itemId].value * (y.min + y.max) / 2
					end
					if value > pickValue then
						pick, pickNode, pickValue = slot, node, value
					end
				end
			end
			if pick == nil then
				advance(2) -- 리스폰 기다림
				continue
			end
			fly(BalanceSim.NODE_HOP)
			-- 레이저: 초록 칸 가운데를 노리고 뗀다
			local c = ctx(false)
			local lo, hi = Actions.laserWindow(profile, pickNode.id, c)
			local aim = (lo + hi) / 2 / Actions.BREAKER.chargeRate
			local verdict, yields
			repeat
				local hold = math.max(0.05, aim + gaussian(rand) * timingError)
				advance(hold + 0.25)
				verdict, yields =
					Actions.mine(profile, pickNode.id, hold * Actions.BREAKER.chargeRate, c, rand)
				if verdict ~= "ok" then
					report.fails += 1
					if verdict == "too_strong" then
						advance(Tuning.LASER_COOLDOWN)
					end
				end
			until verdict == "ok" or t >= duration
			if verdict ~= "ok" then
				break
			end
			report.breaks += 1
			mark("firstBreak")
			NodeField.breakSlot(field, pick.key, t, pickNode.respawnSeconds)
			advance(BalanceSim.SCOOP_SECONDS)
			for itemId, count in yields do
				for _ = 1, count do
					local before = profile.credits
					local result = Actions.collect(profile, itemId, ctx(false))
					if result then
						mark("firstCollect")
						if result.discoveryBonus > 0 then
							earn("discovery", profile.credits - before)
							act("discovery")
						end
					end
				end
			end
			if capacityLeft() < smallest then
				mark("firstCargoFull")
			end
		end
		fly(target.distance)
	end

	-- 시작: 출항 버튼(튜토리얼 1단계)
	advance(launchDelay)
	Actions.tutorialClientEvent(profile, "launch")
	mark("launch")
	while t < duration do
		trip()
		atStation()
	end
	report.credits = profile.credits
	report.totalEarned = profile.totalEarned
	report.upgrades = table.clone(profile.upgrades)
	report.profile = profile
	report.duration = duration
	return report
end

function BalanceSim.runMany(count: number, options: Options?)
	local reports = {}
	for seed = 1, count do
		local opts = table.clone(options or {})
		opts.seed = seed
		table.insert(reports, BalanceSim.run(opts))
	end
	return reports
end

function BalanceSim.median(values: { number }): number?
	if #values == 0 then
		return nil
	end
	local sorted = table.clone(values)
	table.sort(sorted)
	local mid = (#sorted + 1) / 2
	return (sorted[math.floor(mid)] + sorted[math.ceil(mid)]) / 2
end

-- 반환: 중앙값(도달한 것만), 도달 수, 최소, 최대
function BalanceSim.milestone(reports, name: string): (number?, number, number?, number?)
	local values = {}
	for _, r in reports do
		local v = r.milestones[name]
		if v then
			table.insert(values, v)
		end
	end
	if #values == 0 then
		return nil, 0, nil, nil
	end
	table.sort(values)
	return BalanceSim.median(values), #values, values[1], values[#values]
end

-- 가장 긴 "살 것이 없던" 구간(출항부터 첫 구매, 구매 사이, 마지막 구매부터 끝)
function BalanceSim.longestPurchaseGap(report): number
	local last = report.milestones.launch or 0
	local gap = 0
	for _, p in report.purchases do
		gap = math.max(gap, p.t - last)
		last = p.t
	end
	return math.max(gap, report.duration - last)
end

-- "할 일" 사이 가장 긴 공백(초). from~to 범위(기본: 출항 ~ 끝). 두 번째 값: 공백이 시작된 시각
function BalanceSim.longestActivityGap(report, from: number?, to: number?): (number, number)
	local start = from or report.milestones.launch or 0
	local finish = math.min(to or report.duration, report.duration)
	local last = start
	local longest, at = 0, start
	for _, a in report.activities do
		if a.t >= start and a.t <= finish then
			if a.t - last > longest then
				longest, at = a.t - last, last
			end
			last = a.t
		end
	end
	if finish - last > longest then
		longest, at = finish - last, last
	end
	return longest, at
end

-- 구매 사이 기다림 목록(첫 유료 업그레이드부터). 두 번째 값: 각 기다림 끝에 산 것(마지막은 "end")
function BalanceSim.purchaseWaits(report, to: number?): ({ number }, { string })
	local waits, labels = {}, {}
	local last = report.milestones.firstPaidUpgrade
	if last == nil then
		return waits, labels
	end
	local finish = to or report.duration
	for _, p in report.purchases do
		if p.t > last and p.t <= finish then
			table.insert(waits, p.t - last)
			table.insert(labels, p.kind .. ":" .. p.id)
			last = p.t
		end
	end
	table.insert(waits, finish - last)
	table.insert(labels, "end")
	return waits, labels
end

-- "벽" 지표: 어떤 기다림이 그때까지 겪은 가장 긴 기다림보다 몇 배 긴지의 최댓값
-- (짧은 기다림은 floor 로 올려서 셈: 1초 뒤 30초 기다림을 30배 벽으로 보지 않게)
function BalanceSim.worstWaitJump(waits: { number }, floor: number): number
	local worst = 1
	local longest = floor
	for i, wait in waits do
		if i > 1 then
			worst = math.max(worst, wait / longest)
		end
		longest = math.max(longest, wait)
	end
	return worst
end

BalanceSim.TARGETS = Progression.TARGETS

return BalanceSim
