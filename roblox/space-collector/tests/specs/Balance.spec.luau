-- Phase 3 밸런스 목표를 고정하는 테스트(시뮬레이션 tests/balance/BalanceSim, 시드 고정이라 결과가 매번 같다).
-- 수치를 바꿔 이 테스트가 깨지면 scripts/simulate.luau 로 표를 다시 뽑아 README 밸런스 절도 고친다.
return function()
	local ServerStorage = game:GetService("ServerStorage")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Sim = require(ServerStorage.Tests.Balance.BalanceSim)
	local Ships = require(ReplicatedStorage.Shared.Game.Config.Ships)
	local Upgrades = require(ReplicatedStorage.Shared.Game.Config.Upgrades)
	local UpgradeTree = require(ReplicatedStorage.Shared.Engine.Upgrades.UpgradeTree)

	local SEEDS = 8
	local typical = Sim.runMany(SEEDS, { duration = 15 * 60, efficiency = 0.7 })
	local slow = Sim.runMany(SEEDS, { duration = 15 * 60, efficiency = 0.45 })

	local function median(reports, name)
		local value, reached = Sim.milestone(reports, name)
		return value, reached
	end

	local function medianGap(reports)
		local gaps = {}
		for _, r in reports do
			table.insert(gaps, Sim.longestPurchaseGap(r))
		end
		return Sim.median(gaps)
	end

	describe("Balance: first 10 minutes", function()
		it("every simulated player finishes the tutorial loop quickly", function()
			for _, reports in { typical, slow } do
				local sale, reached = median(reports, "firstSale")
				expect(reached).to.equal(SEEDS)
				expect(sale <= 165).to.equal(true) -- 첫 판매 2:45 이내
				local upgrade = median(reports, "firstUpgrade")
				expect(upgrade <= 180).to.equal(true) -- 첫 업그레이드 3:00 이내
				local done = median(reports, "tutorialDone")
				expect(done <= 300).to.equal(true) -- 튜토리얼 5:00 이내
			end
		end)

		it(
			"buys the second ship right after the 10-minute box (typical) and within 13 minutes (slow)",
			function()
				local typicalShip, reachedTypical = median(typical, "ship_bunny")
				expect(reachedTypical).to.equal(SEEDS)
				expect(typicalShip >= 9 * 60 and typicalShip <= 12 * 60).to.equal(true)
				local slowShip, reachedSlow = median(slow, "ship_bunny")
				expect(reachedSlow).to.equal(SEEDS)
				expect(slowShip <= 13 * 60).to.equal(true)
			end
		)

		it("never leaves more than 4 minutes without something to buy", function()
			expect(medianGap(typical) <= 240).to.equal(true)
			expect(medianGap(slow) <= 240).to.equal(true)
		end)

		it("does not max the starter ship before 5:30 (upgrades stay meaningful)", function()
			local typicalCap = median(typical, "savingFor_bunny")
			expect(typicalCap >= 5 * 60 + 30).to.equal(true) -- 조정 전 5:07
		end)
	end)

	-- Quality Phase 4: 첫 30분 — 할 일 공백 90초 이하, 급격한 난이도 벽 없음(Config/Progression.TARGETS)
	describe("Balance: first 30 minutes (no idle gaps, no walls)", function()
		local T = Sim.TARGETS
		local long = Sim.runMany(SEEDS, { duration = T.SESSION_MINUTES * 60, efficiency = 0.7 })
		local longSlow = Sim.runMany(SEEDS, { duration = T.SESSION_MINUTES * 60, efficiency = 0.45 })

		local function perRun(reports, fn)
			local values = {}
			for _, r in reports do
				table.insert(values, fn(r))
			end
			return Sim.median(values)
		end
		local function maxWait(r)
			local longest = 0
			for _, w in (Sim.purchaseWaits(r)) do
				longest = math.max(longest, w)
			end
			return longest
		end

		it("never goes more than 90 seconds without something to do", function()
			for _, reports in { long, longSlow } do
				local gap = perRun(reports, function(r)
					return (Sim.longestActivityGap(r))
				end)
				expect(gap <= T.MAX_IDLE_GAP).to.equal(true)
			end
		end)

		it("never makes a kid wait too long for the next purchase", function()
			expect(perRun(long, maxWait) <= T.MAX_PURCHASE_WAIT).to.equal(true)
			expect(perRun(longSlow, maxWait) <= T.MAX_PURCHASE_WAIT_SLOW).to.equal(true)
		end)

		it("has no sudden difficulty wall", function()
			for _, reports in { long, longSlow } do
				local jump = perRun(reports, function(r)
					return Sim.worstWaitJump((Sim.purchaseWaits(r)), T.WAIT_JUMP_FLOOR)
				end)
				expect(jump <= T.MAX_WAIT_JUMP).to.equal(true)
			end
		end)

		it("reaches the second planet within the session and keeps earning badges", function()
			local frost, reached = Sim.milestone(long, "zone_frost")
			expect(reached).to.equal(SEEDS)
			expect(frost <= 20 * 60).to.equal(true)
			local _, slowReached = Sim.milestone(longSlow, "zone_frost")
			expect(slowReached).to.equal(SEEDS)
			for _, r in long do
				expect(r.badges >= 30).to.equal(true)
			end
		end)

		it("keeps the first 15 minutes exactly as balanced before (badges are badge-only there)", function()
			local bunny = median(long, "ship_bunny")
			local before = median(typical, "ship_bunny")
			expect(bunny).to.equal(before)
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
				expect(UpgradeTree.cost(axis, 0) <= 100).to.equal(true)
			end
		end)

		it("ships get strictly better and pricier along the tree", function()
			for i = 2, #Ships.list do
				local a, b = Ships.list[i - 1], Ships.list[i]
				expect(b.price > a.price).to.equal(true)
				expect(b.baseCapacity > a.baseCapacity).to.equal(true)
				expect(b.baseRadius > a.baseRadius).to.equal(true)
				expect(b.upgradeCap > a.upgradeCap).to.equal(true)
			end
		end)
	end)
end
