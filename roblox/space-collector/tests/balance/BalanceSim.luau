--!nonstrict
--[[
	밸런스 시뮬레이터: 첫 N분 동안 "보통 아이" 한 명이 풀빛 행성에서 노는 모습을 흉내 낸다.
	게임 규칙은 실제 코드(Game/Actions, Engine/Collect/Suction, 설정 표)를 그대로 쓰고,
	월드(물체 위치·비행)만 단순한 2D 모형으로 대신한다. scripts/simulate.luau 와 Balance.spec 이 쓴다.

	가정(모두 예시 데이터, README 밸런스 절에 같이 적음)
	  - 혼자 있는 서버, 풀빛 행성(반지름 260), 물체 최대 70개, 1.5초마다 6개씩 다시 생김(Tuning)
	  - 조종 효율 efficiency(기본 0.7): 최고 속도의 70%로, 가장 가까운 "빨 수 있는" 물체로 곧장 간다
	  - 탱크가 차거나 더 실을 수 있는 물체가 없으면 정거장 패드로 돌아가 판다(판매 후 sellPause 초 쉼)
	  - 판매 직후 패드에서 업그레이드를 산다: 튜토리얼 무료 힘 → 가장 싼 것부터. 모든 축이 배 상한이면 다음 배를 모은다
	  - 튜토리얼 3단계 묶음 보상(30·60·100)은 진행이 바뀐 직후 받는다
	  - 첫 접속: 출석 1일차 보상을 받고, 끝난 오늘의 의뢰는 패드에서 받는다. 10분 비행 보상은 10:00 에 받는다
	  - 거대 잔해 이벤트: 혼자서는 못 깨므로 참가 보상만(bossParticipation=true 일 때 5:00)
	  - 오늘의 별똥별 보너스가 없는 날(보수적), 친구 보너스 없음, 게임 패스·부스트 없음
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage.Shared.Engine
local Game = ReplicatedStorage.Shared.Game

local Suction = require(Engine.Collect.Suction)
local Day = require(Engine.Util.Day)
local Actions = require(Game.Actions)
local ProfileTemplate = require(Game.Data.ProfileTemplate)
local Items = require(Game.Config.Items)
local Ships = require(Game.Config.Ships)
local Upgrades = require(Game.Config.Upgrades)
local Zones = require(Game.Config.Zones)
local Tuning = require(Game.Config.Tuning)
local Boss = require(Game.Config.Boss)
local Daily = require(Game.Config.Daily)

local BalanceSim = {}

BalanceSim.ZONE = "meadow"

-- 풀빛 행성이 "오늘의 별똥별"이 아닌 날(보너스 없는 보수적 기준)
local function plainDay(): number
	local base = 1800000000
	for i = 0, 30 do
		local now = base + i * 86400
		if Actions.featuredZone(Day.index(now)) ~= BalanceSim.ZONE then
			return now
		end
	end
	return base
end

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
	dt: number?,
	efficiency: number?,
	sellPause: number?,
	launchDelay: number?,
	bossParticipation: boolean?,
}

function BalanceSim.run(options: Options?)
	local opts = options or {}
	local rand = lcg(opts.seed or 1)
	local duration = opts.duration or 600
	local dt = opts.dt or Tuning.SUCTION_TICK
	local efficiency = opts.efficiency or 0.7
	local sellPause = opts.sellPause or 3
	local launchDelay = opts.launchDelay or 6
	local now0 = plainDay()

	local zone = Zones.byId[BalanceSim.ZONE]
	local radius = Zones.visuals[BalanceSim.ZONE].radius

	-- 물체 생성 가중치(CollectService 와 같은 규칙)
	local pool, totalWeight = {}, 0
	for _, def in Items.list do
		if def.spawnWeight > 0 and table.find(def.zones, BalanceSim.ZONE) then
			table.insert(pool, def)
			totalWeight += def.spawnWeight
		end
	end
	local function pick()
		local roll = rand() * totalWeight
		for _, def in pool do
			roll -= def.spawnWeight
			if roll <= 0 then
				return def
			end
		end
		return pool[#pool]
	end

	local items = {}
	local nextKey = 0
	local function spawnOne()
		nextKey += 1
		local angle = rand() * math.pi * 2
		local dist = math.sqrt(rand()) * (radius - 50) + 40
		table.insert(items, {
			key = ("i%05d"):format(nextKey),
			def = pick(),
			x = math.cos(angle) * dist,
			z = math.sin(angle) * dist,
		})
	end
	for _ = 1, zone.maxItems do
		spawnOne()
	end

	local profile = ProfileTemplate.new()
	local suction = Suction.newState()
	local x, z = 0, -22 -- spawnCFrame: 패드 가운데에서 살짝 앞
	local mode = "launch"
	local pauseUntil = 0
	local t = 0
	local nextSpawn = Tuning.SPAWN_TICK
	local nextPlaytime = 5
	local nextSample = 60

	local report = {
		milestones = {},
		purchases = {},
		samples = {},
		trips = 0,
		collected = 0,
		bossReward = 0,
		dailyReward = 0,
		questRewards = 0,
		playtimeReward = 0,
		discoveryBonus = 0,
		saleIncome = 0,
		stageRewards = 0,
	}
	local function mark(name: string)
		if report.milestones[name] == nil then
			report.milestones[name] = t
		end
	end

	local function ctx(atPad: boolean)
		return {
			now = now0 + math.floor(t),
			passes = {},
			friendInServer = false,
			atSellPad = if atPad then BalanceSim.ZONE else nil,
		}
	end

	local smallest = math.huge
	for _, def in Items.list do
		smallest = math.min(smallest, def.weight)
	end

	local function shopAtPad()
		-- 튜토리얼 무료 업그레이드부터
		if Actions.isUpgradeFree(profile, "power") then
			local reason, cost, level = Actions.buyUpgrade(profile, "power")
			if reason == "ok" then
				table.insert(report.purchases, { t = t, what = "power " .. level, cost = cost })
				mark("firstUpgrade")
			end
		end
		while true do
			local ship = Actions.ship(profile)
			local best, bestCost = nil, math.huge
			for _, axis in Upgrades.list do
				local level = profile.upgrades[axis.id] or 0
				if level < ship.upgradeCap and level < axis.maxLevel then
					local cost = math.floor(axis.baseCost * axis.growth ^ level + 0.5)
					if cost < bestCost then
						best, bestCost = axis, cost
					end
				end
			end
			if best then
				if profile.credits < bestCost then
					break
				end
				local reason, cost, level = Actions.buyUpgrade(profile, best.id)
				if reason ~= "ok" then
					break
				end
				table.insert(report.purchases, { t = t, what = best.id .. " " .. level, cost = cost })
				mark("firstUpgrade")
			else
				-- 모든 축이 배 상한: 다음 배를 모은다
				local nextShip = nil
				for _, def in Ships.list do
					if def.tier == ship.tier + 1 then
						nextShip = def
					end
				end
				if nextShip == nil or profile.credits < nextShip.price then
					if nextShip then
						mark("savingFor_" .. nextShip.id)
					end
					break
				end
				if Actions.buyShip(profile, nextShip.id) ~= "ok" then
					break
				end
				table.insert(
					report.purchases,
					{ t = t, what = "ship " .. nextShip.id, cost = nextShip.price }
				)
				mark("ship_" .. nextShip.id)
			end
		end
	end

	-- 튜토리얼 묶음 보상(서버 Progress.after 와 같은 시점: 진행이 바뀐 직후)
	local function claimStages()
		for _, grant in Actions.claimStageRewards(profile) do
			report.stageRewards += grant.credits
			mark("stage" .. grant.stage)
		end
	end

	local function claimQuests()
		for index = 1, Daily.QUESTS_PER_DAY do
			local reward = Actions.claimQuest(profile, index, ctx(true))
			if reward then
				report.questRewards += reward
			end
		end
	end

	while t < duration do
		t += dt
		-- 물체 다시 생김
		if t >= nextSpawn then
			nextSpawn += Tuning.SPAWN_TICK
			for _ = 1, math.min(Tuning.SPAWN_PER_TICK, zone.maxItems - #items) do
				spawnOne()
			end
		end
		if t >= nextPlaytime then
			nextPlaytime += 5
			Actions.tickPlaytime(profile, ctx(false), 5)
			-- 목표를 채우면 바로 상자를 연다(HUD 버튼이 반짝임)
			local box = Actions.claimPlaytime(profile, ctx(false))
			if box then
				report.playtimeReward = box
				mark("playtimeBox")
			end
		end
		if t >= nextSample then
			table.insert(report.samples, {
				t = nextSample,
				credits = profile.credits,
				totalEarned = profile.totalEarned,
				upgrades = (profile.upgrades.radius or 0)
					+ (profile.upgrades.capacity or 0)
					+ (profile.upgrades.power or 0),
				ship = profile.ships.equipped,
			})
			nextSample += 60
		end
		if opts.bossParticipation ~= false and report.bossReward == 0 then
			if t >= Boss.FIRST_DELAY_SECONDS + Boss.DURATION_SECONDS then
				report.bossReward = Actions.grantBossReward(profile, Boss.PARTICIPATION_REWARD, false)
				mark("boss")
			end
		end

		if mode == "launch" then
			if t >= launchDelay then
				Actions.tutorialClientEvent(profile, "launch")
				claimStages()
				local reward = Actions.claimDaily(profile, ctx(false))
				report.dailyReward = if reward then reward.credits else 0
				mark("launch")
				mode = "collect"
			end
		elseif t >= pauseUntil and mode == "collect" then -- pauseUntil 전: 판매·상점 화면을 보는 중
			local c = ctx(false)
			local stats = Actions.stats(profile, c)
			local free = stats.capacity - profile.cargo.used
			-- 빨 수 있는 가장 가까운 물체
			local target, targetDist = nil, math.huge
			for _, item in items do
				if item.def.tier <= stats.power and item.def.weight <= free then
					local d = math.sqrt((item.x - x) ^ 2 + (item.z - z) ^ 2)
					if d < targetDist then
						target, targetDist = item, d
					end
				end
			end
			if free < smallest or target == nil then
				mark("firstTankFull")
				Actions.notifyTankFull(profile)
				claimStages()
				mode = "return"
			else
				if targetDist > stats.radius * 0.5 then
					local step = math.min(targetDist - stats.radius * 0.5, stats.speed * efficiency * dt)
					x += (target.x - x) / targetDist * step
					z += (target.z - z) / targetDist * step
				end
				local candidates = {}
				local byKey = {}
				for _, item in items do
					local d = math.sqrt((item.x - x) ^ 2 + (item.z - z) ^ 2)
					if d <= stats.radius then
						table.insert(candidates, { key = item.key, itemId = item.def.id, distance = d })
						byKey[item.key] = item
					end
				end
				local result = Suction.step(suction, candidates, stats, Items.byId, dt, free)
				for _, done in result.completed do
					local outcome = Actions.collect(profile, done.itemId, c)
					if outcome then
						report.collected += 1
						report.discoveryBonus += outcome.discoveryBonus
						mark("firstCollect")
						if Items.byId[done.itemId].tier >= 2 then
							mark("firstTier2")
						end
						local item = byKey[done.key]
						table.remove(items, table.find(items, item))
						if profile.tutorial.step > 0 and not profile.tutorial.done then
							-- 큰 물체 단계가 끝나면 성계 지도를 연다(튜토리얼 마지막 단계)
							Actions.tutorialClientEvent(profile, "open_starmap")
						end
						claimStages()
						if profile.tutorial.done then
							mark("tutorialDone")
						end
					end
				end
			end
		elseif t >= pauseUntil and mode == "return" then
			local d = math.sqrt(x * x + z * z)
			local reach = Tuning.SELL_RANGE - 4
			if d > reach then
				local step = math.min(d - reach, Actions.stats(profile, ctx(false)).speed * efficiency * dt)
				x -= x / d * step
				z -= z / d * step
			else
				local reason, sale = Actions.sell(profile, ctx(true), false)
				if reason == "ok" and sale then
					report.trips += 1
					report.saleIncome += sale.earned
					mark("firstSale")
				end
				claimStages()
				claimQuests()
				shopAtPad()
				claimStages()
				pauseUntil = t + sellPause
				mode = "collect"
			end
		end
	end

	report.profile = profile
	report.duration = duration
	return report
end

-- 여러 시드의 중앙값(시간 이정표는 도달 못 한 경우 nil 로 계산에서 뺌)
function BalanceSim.runMany(count: number, options: Options?)
	local reports = {}
	for seed = 1, count do
		local opts = table.clone(options or {})
		opts.seed = seed * 7919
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

function BalanceSim.milestone(reports, name: string): (number?, number, number?, number?)
	local values = {}
	for _, r in reports do
		if r.milestones[name] then
			table.insert(values, r.milestones[name])
		end
	end
	local lo, hi = nil, nil
	for _, v in values do
		lo = if lo == nil then v else math.min(lo, v)
		hi = if hi == nil then v else math.max(hi, v)
	end
	return BalanceSim.median(values), #values, lo, hi
end

-- 판매 후 업그레이드 사이 가장 긴 간격(초): "살 게 없어 심심한 구간" 지표
function BalanceSim.longestPurchaseGap(report): number
	local last = report.milestones.firstUpgrade
	if last == nil then
		return report.duration
	end
	local longest = 0
	for _, p in report.purchases do
		longest = math.max(longest, p.t - last)
		last = p.t
	end
	return math.max(longest, report.duration - last)
end

return BalanceSim
