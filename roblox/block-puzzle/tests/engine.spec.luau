--[[
	엔진 유틸 테스트(Phase 1 보강): RateLimiter, Day, Hash, Leaderboard, MemoryDataStore, Validate 경계값.
	space-collector 에서 가져온 모듈이라 이 프로젝트에서 따로 검사하지 않던 부분이다.
]]

return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local RateLimiter = require(Shared.Engine.Security.RateLimiter)
	local Validate = require(Shared.Engine.Security.Validate)
	local Day = require(Shared.Engine.Util.Day)
	local Hash = require(Shared.Engine.Util.Hash)
	local Leaderboard = require(ServerScriptService.Server.Engine.Leaderboard)
	local MemoryDataStore = require(ServerScriptService.Server.Engine.MemoryDataStore)
	local MockDataStore = require(script.Parent.mocks.MockDataStore)

	describe("RateLimiter", function()
		it("allows capacity calls then refills over time", function()
			local clock = { t = 0 }
			local limiter = RateLimiter.new(3, 1, function()
				return clock.t
			end)
			for _ = 1, 3 do
				expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			end
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			-- 다른 키는 따로 센다
			expect(RateLimiter.allow(limiter, "b")).to.equal(true)
			clock.t += 1
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			-- 아무리 오래 기다려도 capacity 를 넘지 않는다
			clock.t += 1000
			for _ = 1, 3 do
				expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			end
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
		end)

		it("ignores a clock that goes backwards", function()
			local clock = { t = 10 }
			local limiter = RateLimiter.new(1, 1, function()
				return clock.t
			end)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			clock.t = 0
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
		end)
	end)

	describe("Day", function()
		it("uses UTC day boundaries", function()
			expect(Day.index(0)).to.equal(0)
			expect(Day.index(86399)).to.equal(0)
			expect(Day.index(86400)).to.equal(1)
			expect(Day.secondsUntilNext(86400 - 5)).to.equal(5)
			expect(Day.secondsUntilNext(86400)).to.equal(86400)
		end)
	end)

	describe("Hash", function()
		it("is deterministic and stays in range", function()
			expect(Hash.string("daily:1")).to.equal(Hash.string("daily:1"))
			expect(Hash.string("daily:1") ~= Hash.string("daily:2")).to.equal(true)
			local a, b = Hash.rng(42), Hash.rng(42)
			for _ = 1, 200 do
				local x = Hash.int(a, 7)
				expect(x).to.equal(Hash.int(b, 7))
				expect(x >= 1 and x <= 7 and x % 1 == 0).to.equal(true)
			end
		end)

		it("zero seed still produces numbers and weights are respected", function()
			local rng = Hash.rng(0)
			expect(Hash.next(rng) > 0).to.equal(true)
			expect(Hash.weighted(rng, { 0, 0 })).to.equal(nil)
			for _ = 1, 50 do
				expect(Hash.weighted(rng, { 0, 5, 0 })).to.equal(2)
			end
		end)
	end)

	describe("Leaderboard (lower is better)", function()
		it("keeps only better records and skips known worse ones", function()
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			expect(select(2, Leaderboard.submit(board, 1, 500))).to.equal(true)
			Leaderboard.submit(board, 1, 800)
			expect(ds.data["1"]).to.equal(500)
			local calls = ds.calls
			local tried = Leaderboard.submit(board, 1, 900)
			expect(tried).to.equal(false)
			expect(ds.calls).to.equal(calls)
			Leaderboard.submit(board, 1, 300)
			expect(ds.data["1"]).to.equal(300)
			-- 0 이하는 기록하지 않는다
			expect((Leaderboard.submit(board, 2, 0))).to.equal(false)
		end)

		it("does not cache a failed write and sorts ascending", function()
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			ds:failNext(1)
			local tried, ok = Leaderboard.submit(board, 5, 400)
			expect(tried).to.equal(true)
			expect(ok).to.equal(false)
			expect(board.best[5]).to.equal(nil)
			Leaderboard.submit(board, 5, 400)
			Leaderboard.submit(board, 6, 200)
			local top = Leaderboard.top(board, 10)
			expect(top[1].userId).to.equal(6)
			expect(top[2].userId).to.equal(5)
			ds:failNext(1)
			expect(Leaderboard.top(board, 10)).to.equal(nil)
		end)
	end)

	describe("MemoryDataStore", function()
		it("copies values like a real DataStore", function()
			local store = MemoryDataStore.new()
			local value = { a = { 1 } }
			store:SetAsync("k", value)
			value.a[1] = 99
			expect(store:GetAsync("k").a[1]).to.equal(1)
			local result = store:UpdateAsync("k", function(old)
				old.a[1] = 2
				return old
			end)
			expect(result.a[1]).to.equal(2)
			-- transform 이 nil 이면 바꾸지 않는다
			store:UpdateAsync("k", function()
				return nil
			end)
			expect(store:GetAsync("k").a[1]).to.equal(2)
		end)
	end)

	describe("Validate edge cases", function()
		it("rejects NaN, infinity and non-integers", function()
			local int = Validate.number(-30, 30, true)
			expect((Validate.args({ int }, 0))).to.equal(true)
			expect((Validate.args({ int }, 0 / 0))).to.equal(false)
			expect((Validate.args({ int }, math.huge))).to.equal(false)
			expect((Validate.args({ int }, -math.huge))).to.equal(false)
			expect((Validate.args({ int }, 1.5))).to.equal(false)
			expect((Validate.args({ int }, "1"))).to.equal(false)
			expect((Validate.args({ int }))).to.equal(false)
		end)
	end)
end
