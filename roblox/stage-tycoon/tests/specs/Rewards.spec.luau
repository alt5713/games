return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local DailyLogin = require(ReplicatedStorage.Shared.Rewards.DailyLogin)
	local SessionGoals = require(ReplicatedStorage.Shared.Rewards.SessionGoals)

	local DAY = 86400

	describe("DailyLogin", function()
		it("allows one claim per UTC day", function()
			local state = { lastClaimDay = -1, streak = 0 }
			local ok, day, reward = DailyLogin.claim(state, 10 * DAY + 5, 0)
			expect(ok).to.equal(true)
			expect(day).to.equal(1)
			expect(reward).to.equal(100)
			expect(DailyLogin.claim(state, 10 * DAY + 999, 0)).to.equal(false)
		end)

		it("continues the streak on consecutive days and resets after a gap", function()
			local state = { lastClaimDay = -1, streak = 0 }
			DailyLogin.claim(state, 10 * DAY, 0)
			DailyLogin.claim(state, 11 * DAY, 0)
			expect(state.streak).to.equal(2)
			DailyLogin.claim(state, 13 * DAY, 0)
			expect(state.streak).to.equal(1)
		end)

		it("cycles every 7 days with a day-7 bonus", function()
			expect(DailyLogin.cycleDay(7)).to.equal(7)
			expect(DailyLogin.cycleDay(8)).to.equal(1)
			expect(DailyLogin.reward(7, 0)).to.equal(700 * 3)
			expect(DailyLogin.reward(2, 10)).to.equal(2400)
		end)

		it("previews the next streak without changing state", function()
			local state = { lastClaimDay = 9, streak = 4 }
			expect(DailyLogin.nextStreak(state, 10 * DAY)).to.equal(5)
			expect(DailyLogin.nextStreak(state, 12 * DAY)).to.equal(1)
			expect(state.streak).to.equal(4)
		end)
	end)

	describe("SessionGoals", function()
		it("reports each milestone once", function()
			local claimed = {}
			expect(#SessionGoals.due(100, claimed)).to.equal(0)
			local due = SessionGoals.due(16 * 60, claimed)
			expect(#due).to.equal(2)
			expect(#SessionGoals.due(16 * 60, claimed)).to.equal(0)
			expect(SessionGoals.nextIn(16 * 60)).to.equal(14 * 60)
			expect(SessionGoals.nextIn(99999)).to.equal(nil)
		end)

		it("scales rewards with income and a floor", function()
			expect(SessionGoals.reward(1, 0)).to.equal(100)
			expect(SessionGoals.reward(1, 10)).to.equal(1200)
			expect(SessionGoals.reward(99, 10)).to.equal(0)
		end)
	end)
end
