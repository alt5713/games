--[[
	밸런스 시뮬레이터 (순수 로직, 예시 데이터 검증용).
	게임과 같은 공유 모듈(Income·BuildRules·Show·Gacha·SessionGoals·DailyLogin)로 새 유저의 첫 세션을 1초 단위로 재생한다.

	가정한 "보통 신규 유저" 행동 (README 밸런스 절 참고)
	  - collectEvery 초마다 수집기를 비운다(기본 10초 — 수집 패드/HUD 버튼).
	  - 살 수 있는 건물 중 가장 싼 것을 바로 산다(BuildRules.available 순서).
	  - 연습생이 없고 다음 건물을 바로 못 사면 팬 뽑기 1회(첫 연습생 = 일반 등급으로 가정).
	  - 라인업이 있으면 쿨다운마다 공연한다.
	  - 1일차 출석 보상을 접속 직후 받는다. 세션 목표(5/15/30/60분)는 자동 지급.
	  - 튜토리얼 3단계(건설 → 수집 → 공연) 보상을 받는다.
	  - 게임 패스·Premium·리버스·합동 공연 없음(배수 1).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Buildings = require(Shared.Config.Buildings)
local BuildRules = require(Shared.Tycoon.BuildRules)
local Income = require(Shared.Economy.Income)
local Show = require(Shared.Performance.Show)
local Gacha = require(Shared.Trainees.Gacha)
local Catalog = require(Shared.Trainees.Catalog)
local SessionGoals = require(Shared.Rewards.SessionGoals)
local DailyLogin = require(Shared.Rewards.DailyLogin)
local ProfileTemplate = require(Shared.Data.ProfileTemplate)
local Tutorial = require(Shared.Onboarding.Tutorial)
local Rebirth = require(Shared.Economy.Rebirth)

local BalanceSim = {}

export type Options = {
	seconds: number?,
	collectEvery: number?,
	doShows: boolean?,
	claimDaily: boolean?,
	-- 리버스 버튼이 켜지면 바로 리버스하는 유저(품질 Phase 4). 첫 리버스 시각을 기록하고 그 시점에 멈춘다.
	stopAtRebirth: boolean?,
}

export type Purchase = { t: number, id: string, cost: number, perSecondAfter: number }

function BalanceSim.run(options: Options?)
	local opts = options or {}
	local seconds = opts.seconds or 600
	local collectEvery = opts.collectEvery or 10
	local doShows = opts.doShows ~= false
	local claimDaily = opts.claimDaily ~= false

	local profile = ProfileTemplate.new()
	local START = 1_000_000 -- 임의의 시작 시각(UTC 자정 이후)
	local purchases: { Purchase } = {}
	local minutes = {}
	local sources = { income = 0, shows = 0, goals = 0, daily = 0, tutorial = 0 }
	local firstShowAt: number? = nil
	local firstDrawAt: number? = nil
	local claimedGoals = {}
	local firstRebirthAt: number? = nil

	local function bank(amount: number, source: string)
		profile.fans += amount
		profile.lifetimeFans += amount
		sources[source] += amount
	end

	local function tutorial(event: string)
		local advanced, reward = Tutorial.advance(profile.tutorial, event)
		if advanced then
			bank(reward, "tutorial")
		end
	end

	if claimDaily then
		local _, _, reward = DailyLogin.claim(profile.daily, START, 0)
		bank(reward, "daily")
	end

	for t = 1, seconds do
		local now = START + t
		BuildRules.updateConstruction(profile, now)
		local result = Income.step(profile.owned, profile.dropperTimers, 1, 1)
		local perSecond = Income.perSecond(profile.owned)
		profile.pending =
			Income.addToCollector(profile.pending, result.earned, Income.collectorCap(perSecond))
		if t % collectEvery == 0 and profile.pending > 0 then
			bank(profile.pending, "income")
			profile.pending = 0
			tutorial("collect")
		end

		for _, index in SessionGoals.due(t, claimedGoals) do
			bank(SessionGoals.reward(index, perSecond), "goals")
		end

		if opts.stopAtRebirth and Rebirth.canRebirth(profile) then
			firstRebirthAt = t
			break
		end

		-- 살 수 있는 만큼 산다
		local bought = true
		while bought do
			bought = false
			for _, id in BuildRules.available(profile) do
				if BuildRules.check(profile, id) then
					local cost = Buildings.byId[id].cost
					BuildRules.purchase(profile, id, now)
					table.insert(purchases, {
						t = t,
						id = id,
						cost = cost,
						perSecondAfter = Income.perSecond(profile.owned),
					})
					bought = true
					tutorial("build")
					break
				end
			end
		end

		-- 첫 연습생
		if doShows and next(profile.trainees) == nil then
			local price = Gacha.standardCost(perSecond, 0)
			if profile.fans >= price then
				profile.fans -= price
				Catalog.add(profile.trainees, Catalog.byRarity.common[1].id)
				table.insert(profile.lineup, Catalog.byRarity.common[1].id)
				firstDrawAt = t
			end
		end

		if doShows and Show.canPerform(profile, now) then
			local power = Show.lineupPower(profile.trainees, profile.lineup)
			local reward = Show.reward(perSecond, power, BuildRules.stageTier(profile.owned))
			profile.lastShowAt = now
			bank(reward, "shows")
			firstShowAt = firstShowAt or t
			tutorial("show")
		end

		if t % 60 == 0 then
			table.insert(minutes, {
				minute = t // 60,
				perSecond = Income.perSecond(profile.owned),
				lifetime = profile.lifetimeFans,
				owned = #purchases,
				tier = BuildRules.stageTier(profile.owned),
			})
		end
	end

	local tierReachedAt = {}
	for _, p in purchases do
		local building = Buildings.byId[p.id]
		if building.kind == "stage" then
			tierReachedAt[building.tier] = p.t + (building.buildSeconds or 0)
		end
	end
	local maxGap, lastT = 0, 0
	for _, p in purchases do
		maxGap = math.max(maxGap, p.t - lastT)
		lastT = p.t
	end

	return {
		purchases = purchases,
		minutes = minutes,
		sources = sources,
		firstShowAt = firstShowAt,
		firstDrawAt = firstDrawAt,
		tierReachedAt = tierReachedAt,
		maxGap = maxGap,
		finalPerSecond = Income.perSecond(profile.owned),
		firstRebirthAt = firstRebirthAt,
	}
end

--[[
	건물별 비용 표: 산 직후 초당 팬(배수 1), 초당 팬 증가분, 회수 시간(비용 ÷ 증가분, 무대는 해당 없음),
	직전 상태 초당 팬으로 모으는 데 걸리는 시간.
]]
function BalanceSim.costTable()
	local owned = {}
	for _, id in Buildings.STARTER do
		owned[id] = true
	end
	local rows = {}
	for _, building in Buildings.list do
		if owned[building.id] then
			continue
		end
		local before = Income.perSecond(owned)
		owned[building.id] = true
		local after = Income.perSecond(owned)
		local delta = after - before
		table.insert(rows, {
			id = building.id,
			tier = building.tier,
			kind = building.kind,
			cost = building.cost,
			perSecondAfter = after,
			delta = delta,
			payback = if delta > 0 then building.cost / delta else nil,
			saveTime = if before > 0 then building.cost / before else nil,
			buildSeconds = building.buildSeconds,
		})
	end
	return rows
end

-- 첫 10분 목표(예시 데이터). Balance.spec 과 scripts/balance.luau 가 같은 값을 쓴다.
BalanceSim.TARGETS = {
	firstPurchaseBy = 20, -- 첫 구매까지 (초)
	minPurchasesIn10 = 8, -- 10분 안 구매 수
	maxGapIn10 = 90, -- 10분 안 구매 간격 최대 (초)
	tier2Earliest = 3 * 60, -- 소극장 완공 시각 범위 (초)
	tier2Latest = 6 * 60,
	firstShowBy = 180, -- 첫 공연까지 (초)
	maxPaybackSeconds = 600, -- 드로퍼·배수 건물 회수 시간 상한 (초, 배수 1 기준)
	-- 품질 Phase 4: 첫 리버스까지
	firstRebirthEarliest = 20 * 60, -- 첫 리버스 가능 시각 범위 (초)
	firstRebirthLatest = 30 * 60,
	maxGapUntilRebirth = 90, -- 첫 리버스까지 구매(리버스 포함) 간격 최대 (초)
}

-- 첫 리버스 목표 검사 (stopAtRebirth = true 로 돌린 결과)
function BalanceSim.checkRebirth(run): { string }
	local T = BalanceSim.TARGETS
	local problems = {}
	local at = run.firstRebirthAt
	if at == nil or at < T.firstRebirthEarliest or at > T.firstRebirthLatest then
		table.insert(problems, ("first rebirth at %s"):format(tostring(at)))
	end
	local gap, last = 0, 0
	for _, p in run.purchases do
		gap = math.max(gap, p.t - last)
		last = p.t
	end
	if at then
		gap = math.max(gap, at - last)
	end
	if gap > T.maxGapUntilRebirth then
		table.insert(problems, ("purchase gap %ds before first rebirth"):format(gap))
	end
	return problems
end

-- 구매(와 첫 리버스) 사이 가장 긴 공백 (초)
function BalanceSim.maxGap(run): number
	local gap, last = 0, 0
	for _, p in run.purchases do
		gap = math.max(gap, p.t - last)
		last = p.t
	end
	if run.firstRebirthAt then
		gap = math.max(gap, run.firstRebirthAt - last)
	end
	return gap
end

function BalanceSim.check(run, costRows): { string }
	local T = BalanceSim.TARGETS
	local problems = {}
	local first = run.purchases[1]
	if first == nil or first.t > T.firstPurchaseBy then
		table.insert(problems, "first purchase too late")
	end
	local count = 0
	local gap, last = 0, 0
	for _, p in run.purchases do
		if p.t <= 600 then
			count += 1
			gap = math.max(gap, p.t - last)
			last = p.t
		end
	end
	gap = math.max(gap, math.min(600, run.purchases[count + 1] and run.purchases[count + 1].t or 600) - last)
	if count < T.minPurchasesIn10 then
		table.insert(problems, ("only %d purchases in 10 min"):format(count))
	end
	if gap > T.maxGapIn10 then
		table.insert(problems, ("purchase gap %ds in first 10 min"):format(gap))
	end
	local tier2 = run.tierReachedAt[2]
	if tier2 == nil or tier2 < T.tier2Earliest or tier2 > T.tier2Latest then
		table.insert(problems, ("tier 2 at %s"):format(tostring(tier2)))
	end
	if run.firstShowAt == nil or run.firstShowAt > T.firstShowBy then
		table.insert(problems, "first show too late")
	end
	for _, row in costRows do
		if row.payback and row.payback > T.maxPaybackSeconds then
			table.insert(problems, ("%s payback %ds"):format(row.id, math.floor(row.payback)))
		end
	end
	return problems
end

return BalanceSim
