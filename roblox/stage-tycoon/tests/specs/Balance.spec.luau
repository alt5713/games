-- Phase 3: 첫 10분 진행 곡선·비용 표가 목표(BalanceSim.TARGETS, 예시 데이터)를 지키는지 검증
return function()
	local ServerStorage = game:GetService("ServerStorage")
	local BalanceSim = require(ServerStorage.Tests.Sim.BalanceSim)

	describe("Balance simulation", function()
		local run = BalanceSim.run({ seconds = 600 })
		local rows = BalanceSim.costTable()

		it("meets every first-10-minute target", function()
			local problems = BalanceSim.check(run, rows)
			expect(table.concat(problems, "; ")).to.equal("")
		end)

		it("reaches the small theater and keeps income rising every few minutes", function()
			expect(run.tierReachedAt[2]).to.be.ok()
			local previous = 0
			for _, minute in run.minutes do
				if minute.minute % 3 == 0 then
					expect(minute.perSecond > previous).to.equal(true)
					previous = minute.perSecond
				end
			end
		end)

		it("keeps production a meaningful share of income (shows do not dominate)", function()
			local long = BalanceSim.run({ seconds = 3600 })
			expect(long.sources.shows < long.sources.income * 1.5).to.equal(true)
		end)

		it("lists every purchasable building once in the cost table", function()
			local seen = {}
			for _, row in rows do
				expect(seen[row.id]).to.equal(nil)
				seen[row.id] = true
				expect(row.cost > 0).to.equal(true)
			end
		end)

		it("slows down without shows but still progresses (shows are optional)", function()
			local quiet = BalanceSim.run({ seconds = 600, doShows = false })
			expect(#quiet.purchases >= 5).to.equal(true)
			expect(#quiet.purchases <= #run.purchases).to.equal(true)
		end)
	end)

	describe("Balance until the first rebirth (Phase 4 quality)", function()
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local Rebirth = require(ReplicatedStorage.Shared.Economy.Rebirth)
		local untilRebirth = BalanceSim.run({ seconds = 45 * 60, stopAtRebirth = true })

		it("reaches the first rebirth in 20-30 minutes with no purchase gap over 90 seconds", function()
			expect(table.concat(BalanceSim.checkRebirth(untilRebirth), "; ")).to.equal("")
			expect(BalanceSim.maxGap(untilRebirth) <= BalanceSim.TARGETS.maxGapUntilRebirth).to.equal(true)
		end)

		it("keeps the rebirth formula 1,000,000 x 5^n (verified against the curve, not changed)", function()
			expect(Rebirth.cost(0)).to.equal(1000000)
			expect(Rebirth.cost(1)).to.equal(5000000)
		end)

		it("still lets a slower player (collect every 30s, no shows) rebirth within an hour", function()
			local slow =
				BalanceSim.run({ seconds = 3600, stopAtRebirth = true, collectEvery = 30, doShows = false })
			expect(slow.firstRebirthAt ~= nil).to.equal(true)
			expect(slow.firstRebirthAt > untilRebirth.firstRebirthAt).to.equal(true)
		end)

		it("buys every tier 3 item before the rebirth button opens (no dead stretch)", function()
			local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)
			local bought = {}
			for _, p in untilRebirth.purchases do
				bought[p.id] = true
			end
			for _, b in Buildings.list do
				if b.tier <= 3 and b.cost < Rebirth.cost(0) and b.cost > 0 then
					expect(bought[b.id] or b.id).to.equal(true)
				end
			end
		end)
	end)
end
