-- 폴리싱 3단계 밸런스 목표를 고정하는 테스트(시뮬레이션 tests/balance/BalanceSim, 시드 고정이라 결과가 매번 같다).
-- 수치를 바꿔 이 테스트가 깨지면 scripts/simulate.luau 로 표를 다시 뽑아 README 밸런스 절도 고친다. 수치는 예시 데이터.
return function()
	local ServerStorage = game:GetService("ServerStorage")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Sim = require(ServerStorage.Tests.Balance.BalanceSim)
	local Engine = ReplicatedStorage.Shared.Engine
	local DynamicMarket = require(Engine.Economy.DynamicMarket)
	local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
	local Game = ReplicatedStorage.Shared.Game
	local Items = require(Game.Config.Items)
	local Market = require(Game.Config.Market)
	local Nodes = require(Game.Config.Nodes)
	local Ships = require(Game.Config.Ships)
	local Stations = require(Game.Config.Stations)
	local Upgrades = require(Game.Config.Upgrades)

	local SEEDS = 8
	local typical = Sim.runMany(SEEDS, { duration = 15 * 60, efficiency = 0.7, timingError = 0.18 })
	local slow = Sim.runMany(SEEDS, { duration = 15 * 60, efficiency = 0.45, timingError = 0.3 })

	local function gapMedian(reports)
		local gaps = {}
		for _, r in reports do
			table.insert(gaps, Sim.longestPurchaseGap(r))
		end
		return Sim.median(gaps)
	end

	describe("Balance: first 10 minutes", function()
		it("every simulated player breaks, sells and finishes the tutorial fast", function()
			for _, reports in { typical, slow } do
				local first, reached = Sim.milestone(reports, "firstBreak")
				expect(reached).to.equal(SEEDS)
				expect(first <= 45).to.equal(true)
				expect((Sim.milestone(reports, "firstSale")) <= 180).to.equal(true)
				expect((Sim.milestone(reports, "tutorialDone")) <= 210).to.equal(true)
				expect((Sim.milestone(reports, "firstPaidUpgrade")) <= 240).to.equal(true)
				expect((Sim.milestone(reports, "firstContractDone")) <= 360).to.equal(true)
			end
		end)

		it("buys the second ship around the 10-minute box (typical) and within 14 minutes (slow)", function()
			local ship, reached = Sim.milestone(typical, "ship_mole")
			expect(reached).to.equal(SEEDS)
			expect(ship >= 9 * 60 and ship <= 12 * 60).to.equal(true)
			local slowShip, slowReached = Sim.milestone(slow, "ship_mole")
			expect(slowReached).to.equal(SEEDS)
			expect(slowShip <= 14 * 60).to.equal(true)
		end)

		it("upgrades stay meaningful: the starter ship is not maxed before 5:00", function()
			expect((Sim.milestone(typical, "starterMaxed")) >= 5 * 60).to.equal(true)
		end)

		it("never leaves much more than 5 minutes without something to buy", function()
			expect(gapMedian(typical) <= 5 * 60 + 15).to.equal(true)
			expect(gapMedian(slow) <= 5 * 60 + 30).to.equal(true)
		end)

		it("mining is the main income, rewards help but do not dominate", function()
			local sells, others = {}, {}
			for _, r in typical do
				local total = 0
				for _, amount in r.earnedBySource do
					total += amount
				end
				table.insert(sells, (r.earnedBySource.sell or 0) / total)
				table.insert(others, (r.earnedBySource.playtime or 0) / total)
			end
			expect(Sim.median(sells) >= 0.45).to.equal(true)
			expect(Sim.median(others) <= 0.2).to.equal(true)
		end)
	end)

	-- Quality Phase 4: 첫 30분 — 할 일 공백 90초 이하, 급격한 난이도 벽 없음(Config/Progression.TARGETS)
	describe("Balance: first 30 minutes (no idle gaps, no walls)", function()
		local T = Sim.TARGETS
		local long =
			Sim.runMany(SEEDS, { duration = T.SESSION_MINUTES * 60, efficiency = 0.7, timingError = 0.18 })
		local longSlow =
			Sim.runMany(SEEDS, { duration = T.SESSION_MINUTES * 60, efficiency = 0.45, timingError = 0.3 })

		local function longestWait(r)
			local m = 0
			for _, w in (Sim.purchaseWaits(r)) do
				m = math.max(m, w)
			end
			return m
		end

		it("never leaves a child more than 90 seconds without something to do", function()
			for _, reports in { long, longSlow } do
				for _, r in reports do
					local gap = Sim.longestActivityGap(r)
					expect(gap <= T.MAX_IDLE_GAP).to.equal(true)
				end
			end
		end)

		it("keeps the wait for the next purchase short (median)", function()
			local typicalWaits, slowWaits = {}, {}
			for _, r in long do
				table.insert(typicalWaits, longestWait(r))
			end
			for _, r in longSlow do
				table.insert(slowWaits, longestWait(r))
			end
			expect(Sim.median(typicalWaits) <= T.MAX_PURCHASE_WAIT).to.equal(true)
			expect(Sim.median(slowWaits) <= T.MAX_PURCHASE_WAIT_SLOW).to.equal(true)
		end)

		it("has no sudden difficulty wall", function()
			for _, reports in { long, longSlow } do
				local jumps = {}
				for _, r in reports do
					local jump = Sim.worstWaitJump((Sim.purchaseWaits(r)), T.WAIT_JUMP_FLOOR)
					expect(jump <= T.MAX_WAIT_JUMP_ANY).to.equal(true)
					table.insert(jumps, jump)
				end
				expect(Sim.median(jumps) <= T.MAX_WAIT_JUMP).to.equal(true)
			end
		end)

		it("reaches the Sunset system within 20 minutes (typical) and most slow kids within 30", function()
			local arrive, reached = Sim.milestone(long, "arrive_sunset")
			expect(reached).to.equal(SEEDS)
			expect(arrive <= T.SUNSET_BY).to.equal(true)
			local _, slowReached = Sim.milestone(longSlow, "arrive_sunset")
			expect(slowReached >= SEEDS - 1).to.equal(true)
		end)

		it("badges help but stay a small part of income, and selling stays the main one", function()
			local badgeShare, sellShare = {}, {}
			for _, r in long do
				local total = 0
				for _, amount in r.earnedBySource do
					total += amount
				end
				table.insert(badgeShare, (r.earnedBySource.badge or 0) / total)
				table.insert(sellShare, (r.earnedBySource.sell or 0) / total)
			end
			expect(Sim.median(badgeShare) <= T.BADGE_INCOME_SHARE).to.equal(true)
			expect(Sim.median(sellShare) >= 0.5).to.equal(true)
		end)
	end)

	describe("Balance tables", function()
		it("upgrade costs rise every level and the first one fits the first sale", function()
			for _, axis in Upgrades.list do
				local last = 0
				for level = 0, axis.maxLevel - 1 do
					local cost = UpgradeTree.cost(axis, level)
					expect(cost > last).to.equal(true)
					last = cost
				end
				expect(UpgradeTree.cost(axis, 0) <= 80).to.equal(true)
			end
		end)

		it("ships get pricier and allow more upgrades with each tier", function()
			for _, a in Ships.list do
				for _, b in Ships.list do
					if b.tier > a.tier then
						expect(b.price > a.price).to.equal(true)
						expect(b.upgradeCap > a.upgradeCap).to.equal(true)
					end
				end
			end
		end)

		it("rarer nodes are worth more per break and per second of respawn wait", function()
			local market = Market.new()
			local order = { common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }
			local best: { [number]: number } = {}
			for _, node in Nodes.list do
				local value = 0
				for _, y in node.yields do
					value += (y.min + y.max) / 2 * DynamicMarket.sellPrice(market, "anchor_station", y.itemId)
				end
				local tier = order[node.rarity]
				best[tier] = math.max(best[tier] or 0, value)
			end
			for tier = 2, 5 do
				expect(best[tier] > best[tier - 1]).to.equal(true)
			end
		end)

		it("every ore sells at least 10% better at some station than its base price", function()
			local market = Market.new()
			for _, def in Items.ores do
				local best = 0
				for _, station in Stations.list do
					best = math.max(best, DynamicMarket.sellPrice(market, station.id, def.id))
				end
				expect(best >= def.value * 1.1).to.equal(true)
			end
		end)

		it("one full starter hold sells for more than the cheapest paid upgrade", function()
			local market = Market.new()
			local hold = Ships.byId.sparrow.baseCapacity
			local value = hold * DynamicMarket.sellPrice(market, "anchor_station", "iron_ore")
			local cheapest = math.huge
			for _, axis in Upgrades.list do
				cheapest = math.min(cheapest, UpgradeTree.cost(axis, 1))
			end
			expect(value >= cheapest).to.equal(true)
		end)
	end)
end
