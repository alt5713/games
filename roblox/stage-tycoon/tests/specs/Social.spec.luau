return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local JointShow = require(ReplicatedStorage.Shared.Social.JointShow)
	local Leaderboard = require(ServerScriptService.Server.Lib.Leaderboard)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)

	local friends = { ["1:2"] = true, ["1:3"] = true, ["1:4"] = true, ["1:5"] = true }
	local function isFriend(a, b)
		return friends[math.min(a, b) .. ":" .. math.max(a, b)] == true
	end

	describe("JointShow", function()
		it("counts only friends who performed within the window", function()
			local recent = { [2] = 100, [3] = 60, [9] = 100, [1] = 100 }
			local partners = JointShow.partners(recent, 1, 110, isFriend)
			expect(#partners).to.equal(1)
			expect(partners[1]).to.equal(2)
		end)

		it("caps partners and the multiplier", function()
			local recent = { [2] = 100, [3] = 100, [4] = 100, [5] = 100 }
			local partners = JointShow.partners(recent, 1, 100, isFriend)
			expect(#partners).to.equal(JointShow.MAX_PARTNERS)
			expect(JointShow.multiplier(#partners)).to.be.near(1.3)
			expect(JointShow.multiplier(10)).to.be.near(1.3)
			expect(JointShow.multiplier(0)).to.equal(1)
		end)

		it("prunes stale entries", function()
			local recent = { [2] = 100, [3] = 10 }
			JointShow.prune(recent, 100)
			expect(recent[2]).to.equal(100)
			expect(recent[3]).to.equal(nil)
		end)
	end)

	describe("Leaderboard", function()
		it("encodes huge numbers as order-preserving integers", function()
			local values = { 1, 999, 1000, 1e6, 2.5e9, 1e15, 1e30, 1e300 }
			local last = -1
			for _, v in values do
				local encoded = Leaderboard.encode(v)
				expect(encoded % 1).to.equal(0)
				expect(encoded > last).to.equal(true)
				last = encoded
				expect(Leaderboard.decode(encoded) / v).to.be.near(1, 1e-6)
			end
			expect(Leaderboard.encode(0)).to.equal(0)
			expect(Leaderboard.encode(0 / 0)).to.equal(0)
		end)

		it("submits only on change and returns the sorted top list", function()
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			expect(Leaderboard.submit(board, 1, 5000)).to.equal(true)
			expect(Leaderboard.submit(board, 1, 5000)).to.equal(false)
			Leaderboard.submit(board, 2, 1e12)
			Leaderboard.submit(board, 3, 10)
			local top = Leaderboard.top(board, 2)
			expect(#top).to.equal(2)
			expect(top[1].userId).to.equal(2)
			expect(top[1].rank).to.equal(1)
			expect(top[2].userId).to.equal(1)
			expect(top[1].fans).to.be.near(1e12, 1e4)
		end)

		it("survives store failures", function()
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			ds:failNext(1)
			local attempted, ok = Leaderboard.submit(board, 1, 100)
			expect(attempted).to.equal(true)
			expect(ok).to.equal(false)
			expect(Leaderboard.submit(board, 1, 100)).to.equal(true)
			ds:failNext(1)
			expect(Leaderboard.top(board, 10)).to.equal(nil)
		end)
	end)
end
