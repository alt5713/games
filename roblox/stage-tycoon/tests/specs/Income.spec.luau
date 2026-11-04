return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Income = require(ReplicatedStorage.Shared.Economy.Income)

	describe("Income", function()
		it("computes per-second income from droppers and line multipliers", function()
			local owned = { stage_practice = true, dropper_mic = true }
			expect(Income.perSecond(owned)).to.be.near(0.5)
			owned.conveyor_basic = true
			owned.dropper_speaker = true
			-- (1/2 + 3/2) * 1.25
			expect(Income.perSecond(owned)).to.be.near(2.5)
			expect(Income.perSecond(owned, 2)).to.be.near(5)
		end)

		it("drops discrete tickets on the dropper interval", function()
			local owned = { dropper_mic = true }
			local timers = {}
			local r1 = Income.step(owned, timers, 1.5)
			expect(r1.earned).to.equal(0)
			local r2 = Income.step(owned, timers, 1)
			expect(r2.drops.dropper_mic).to.equal(1)
			expect(r2.earned).to.equal(1)
			expect(timers.dropper_mic).to.be.near(0.5)
		end)

		it("matches the continuous model over a long run", function()
			local owned = { dropper_mic = true, conveyor_basic = true, dropper_speaker = true }
			local timers = {}
			local total = 0
			for _ = 1, 600 do
				total += Income.step(owned, timers, 1, 3).earned
			end
			expect(total).to.be.near(Income.perSecond(owned, 3) * 600, 1e-6)
		end)

		it("caps the collector and reports overflow", function()
			local pending, overflow = Income.addToCollector(90, 20, 100)
			expect(pending).to.equal(100)
			expect(overflow).to.equal(10)
			pending, overflow = Income.addToCollector(10, 20, 100)
			expect(pending).to.equal(30)
			expect(overflow).to.equal(0)
			expect(Income.collectorCap(0)).to.equal(Income.MIN_COLLECTOR_CAP)
		end)

		it("rejects negative dt", function()
			expect(function()
				Income.step({}, {}, -1)
			end).to.throw()
		end)
	end)
end
