return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Day = require(Shared.Engine.Util.Day)
	local Hash = require(Shared.Engine.Util.Hash)
	local RateLimiter = require(Shared.Engine.Security.RateLimiter)
	local Validate = require(Shared.Engine.Security.Validate)
	local MemoryDataStore = require(ServerScriptService.Server.Engine.MemoryDataStore)
	local RemoteGuard = require(ServerScriptService.Server.Engine.RemoteGuard)
	local Snapshot = require(Shared.Game.Snapshot)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Monetization = require(Shared.Game.Config.Monetization)
	local Strings = require(Shared.Game.Locale.Strings)

	describe("rate limiter (token bucket)", function()
		it("allows a burst up to capacity, then refills over time", function()
			local clock = { t = 0 }
			local limiter = RateLimiter.new(3, 2, function()
				return clock.t
			end)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			-- 다른 키는 따로 센다
			expect(RateLimiter.allow(limiter, "b")).to.equal(true)
			clock.t += 0.5 -- 토큰 1개
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			clock.t += 100 -- 아무리 오래 쉬어도 capacity 까지만
			for _ = 1, 3 do
				expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			end
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
		end)

		it("a clock going backwards never adds tokens, reset forgets a key", function()
			local clock = { t = 10 }
			local limiter = RateLimiter.new(1, 1, function()
				return clock.t
			end)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			clock.t = 5
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			RateLimiter.reset(limiter, "a")
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
		end)
	end)

	describe("argument validators", function()
		it("numbers: range, NaN, integers", function()
			local v = Validate.number(1, 3, true)
			expect((v(2))).to.equal(true)
			expect((v(0))).to.equal(false)
			expect((v(4))).to.equal(false)
			expect((v(1.5))).to.equal(false)
			expect((v(0 / 0))).to.equal(false)
			expect((v("2"))).to.equal(false)
			expect((v(math.huge))).to.equal(false)
		end)

		it("strings and allow-lists reject empty, long or unknown values", function()
			local s = Validate.string(4)
			expect((s("abcd"))).to.equal(true)
			expect((s(""))).to.equal(false)
			expect((s("abcde"))).to.equal(false)
			local one = Validate.oneOf({ light = true })
			expect((one("light"))).to.equal(true)
			expect((one("heavy"))).to.equal(false)
			expect((one(string.rep("x", 200)))).to.equal(false)
			expect((Validate.boolean()(true))).to.equal(true)
			expect((Validate.boolean()(1))).to.equal(false)
		end)

		it("arrays must be dense, short and made of valid items", function()
			local arr = Validate.array(Validate.number(0, 9, true), 3)
			local ok, clean = arr({ 1, 2, 3 })
			expect(ok).to.equal(true)
			expect(#clean).to.equal(3)
			expect((arr({ 1, 2, 3, 4 }))).to.equal(false)
			expect((arr({ [1] = 1, [3] = 3 }))).to.equal(false)
			expect((arr({ a = 1 }))).to.equal(false)
			expect((arr({ 1, "x" }))).to.equal(false)
		end)

		it("args rejects extra arguments, including a trailing nil", function()
			local schema = { Validate.boolean() }
			expect((Validate.args(schema, true))).to.equal(true)
			expect((Validate.args(schema, true, 1))).to.equal(false)
			expect((Validate.args(schema, true, nil))).to.equal(false)
			expect((Validate.args({}, nil))).to.equal(false)
			expect((Validate.args({}))).to.equal(true)
		end)
	end)

	describe("remote guard abuse handling", function()
		it("kicks once after the abuse threshold and forgets a player who left", function()
			local clock = { t = 0 }
			local kicks = 0
			local guard = RemoteGuard.new({
				now = function()
					return clock.t
				end,
				abuseThreshold = 5,
				abuseWindow = 60,
				onAbuse = function()
					kicks += 1
				end,
			})
			local handler = RemoteGuard.wrap(guard, "Guard", {
				args = { Validate.boolean() },
				capacity = 100,
				refill = 100,
			}, function() end)
			local player = { UserId = 7 }
			for _ = 1, 12 do
				handler(player, "bad")
			end
			expect(kicks).to.equal(1)
			expect(RemoteGuard.violationCount(guard, player)).to.equal(12)
			RemoteGuard.forget(guard, player)
			expect(RemoteGuard.violationCount(guard, player)).to.equal(0)
		end)

		it("a handler error is reported, not thrown", function()
			local reports = {}
			local guard = RemoteGuard.new({
				now = function()
					return 0
				end,
				onViolation = function(_p, _r, kind)
					table.insert(reports, kind)
				end,
			})
			local handler = RemoteGuard.wrap(guard, "X", { args = {}, capacity = 5, refill = 1 }, function()
				error("boom")
			end)
			expect(handler({ UserId = 1 })).to.equal(false)
			expect(reports[1]).to.equal("error")
		end)
	end)

	describe("deterministic hash and day index", function()
		it("same seed gives the same sequence, values stay in range", function()
			local a, b = Hash.rng(Hash.string("seed")), Hash.rng(Hash.string("seed"))
			for _ = 1, 50 do
				local x = Hash.next(a)
				expect(x).to.equal(Hash.next(b))
				expect(x >= 0 and x < 1).to.equal(true)
			end
			local r = Hash.rng(0)
			for _ = 1, 50 do
				local n = Hash.int(r, 4)
				expect(n >= 1 and n <= 4).to.equal(true)
			end
			expect(Hash.weighted(r, { 0, 0 })).to.equal(nil)
			expect(Hash.weighted(r, { 0, 5 })).to.equal(2)
		end)

		it("UTC day boundaries", function()
			expect(Day.index(0)).to.equal(0)
			expect(Day.index(86399)).to.equal(0)
			expect(Day.index(86400)).to.equal(1)
			expect(Day.secondsUntilNext(86400 - 10)).to.equal(10)
		end)
	end)

	describe("memory datastore (Studio fallback)", function()
		it("stores copies and supports UpdateAsync cancel and sorted pages", function()
			local ds = MemoryDataStore.new()
			local value = { n = 1 }
			ds:SetAsync("k", value)
			value.n = 99
			expect(ds:GetAsync("k").n).to.equal(1)
			expect(ds:UpdateAsync("k", function()
				return nil
			end)).to.equal(nil)
			expect(ds:GetAsync("k").n).to.equal(1)
			ds:SetAsync("a", 30)
			ds:SetAsync("b", 10)
			local page = ds:GetSortedAsync(true, 5):GetCurrentPage()
			expect(page[1].key).to.equal("b")
			expect(#page).to.equal(2)
		end)
	end)

	describe("client snapshot", function()
		it("summarises progress, shop and slots without leaking receipts", function()
			local profile = ProfileTemplate.new()
			profile.slots[1].embers = 40
			profile.receipts = { "R-secret" }
			local snap = Snapshot.build(profile, { passes = {}, party = {}, inFight = false, now = 0 })
			expect(snap.embers).to.equal(40)
			expect(snap.receipts).to.equal(nil)
			expect(#snap.shop).to.equal(#Monetization.passes + #Monetization.products)
			expect(#snap.slots).to.equal(Monetization.EXTRA_SLOTS)
			expect(snap.slots[2].locked).to.equal(true)
			for _, item in snap.shop do
				expect(item.ready).to.equal(false) -- id 가 아직 0(예시)
			end
		end)
	end)

	describe("strings", function()
		it("formats placeholders, one decimal for fractions, keeps unknown keys visible", function()
			expect(Strings.format("msg.run_time", { time = 61.27 })).to.equal("기록 61.3초")
			expect(Strings.format("msg.level_up", { level = 3 })).to.equal(
				"더 강해졌어요! 등불지기 레벨 3"
			)
			expect(Strings.format("msg.level_up", {})).to.equal(
				"더 강해졌어요! 등불지기 레벨 {level}"
			)
			expect(Strings.get("no.such.key")).to.equal("no.such.key")
		end)
	end)
end
