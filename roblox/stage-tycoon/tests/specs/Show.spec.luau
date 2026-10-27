return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Show = require(ReplicatedStorage.Shared.Performance.Show)

	local trainees = {
		t_dotori = { level = 1, copies = 0 },
		t_aurora = { level = 2, copies = 0 },
	}

	describe("Show", function()
		it("validates lineups strictly", function()
			expect(Show.validateLineup(trainees, { "t_dotori", "t_aurora" })).to.equal(true)
			expect(Show.validateLineup(trainees, { "t_dotori", "t_dotori" })).to.equal(false)
			expect(Show.validateLineup(trainees, { "t_bori" })).to.equal(false)
			expect(Show.validateLineup(trainees, { 1 })).to.equal(false)
			expect(Show.validateLineup(trainees, "t_dotori")).to.equal(false)
			expect(Show.validateLineup(trainees, { [1] = "t_dotori", [3] = "t_aurora" })).to.equal(false)
			expect(Show.validateLineup(trainees, { x = "t_dotori" })).to.equal(false)
			local many = { "t_dotori", "t_aurora", "a", "b", "c", "d" }
			expect(Show.validateLineup(trainees, many)).to.equal(false)
		end)

		it("sums lineup power", function()
			-- 1 + 20 * 1.5
			expect(Show.lineupPower(trainees, { "t_dotori", "t_aurora" })).to.equal(31)
		end)

		it("enforces the cooldown and a non-empty lineup", function()
			expect(select(2, Show.canPerform({ lineup = {}, lastShowAt = 0 }, 1000))).to.equal(
				"err.no_lineup"
			)
			expect(select(2, Show.canPerform({ lineup = { "t_dotori" }, lastShowAt = 990 }, 1000))).to.equal(
				"err.cooldown"
			)
			expect(Show.canPerform({ lineup = { "t_dotori" }, lastShowAt = 900 }, 1000)).to.equal(true)
			expect(Show.cooldownRemaining(990, 1000)).to.equal(50)
		end)

		it("computes rewards from income, power, stage tier and bonus", function()
			-- (10*30 + 20) * (1 + 0.1*10) * 1.25 * 1.2 = 320 * 2 * 1.25 * 1.2
			expect(Show.reward(10, 10, 2, 1.2)).to.equal(960)
			expect(Show.stageFactor(5)).to.equal(2)
			expect(Show.reward(0, 0, 0)).to.equal(20)
		end)
	end)
end
