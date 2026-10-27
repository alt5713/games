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
end
