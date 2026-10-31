return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local RateLimiter = require(ReplicatedStorage.Shared.Security.RateLimiter)
	local Validate = require(ReplicatedStorage.Shared.Security.Validate)
	local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
	local RemoteGuard = require(ServerScriptService.Server.Lib.RemoteGuard)

	describe("RateLimiter", function()
		it("allows a burst up to capacity then refills over time", function()
			local clock = { t = 0 }
			local limiter = RateLimiter.new(3, 1, function()
				return clock.t
			end)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			expect(RateLimiter.allow(limiter, "b")).to.equal(true)
			clock.t = 1
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			clock.t = 100
			for _ = 1, 3 do
				expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			end
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
		end)

		it("ignores clocks that go backwards", function()
			local clock = { t = 10 }
			local limiter = RateLimiter.new(1, 1, function()
				return clock.t
			end)
			RateLimiter.allow(limiter, "a")
			clock.t = 0
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
		end)
	end)

	describe("Validate", function()
		it("checks strings, sets and numbers", function()
			expect(Validate.string(4)("abcd")).to.equal(true)
			expect(Validate.string(4)("abcde")).to.equal(false)
			expect(Validate.string()("")).to.equal(false)
			expect(Validate.string()(5)).to.equal(false)
			expect(Validate.oneOf({ a = true })("a")).to.equal(true)
			expect(Validate.oneOf({ a = true })("__index")).to.equal(false)
			expect(Validate.number(0, 10, true)(3)).to.equal(true)
			expect(Validate.number(0, 10, true)(3.5)).to.equal(false)
			expect(Validate.number(0, 10)(0 / 0)).to.equal(false)
			expect(Validate.number(0, 10)(math.huge)).to.equal(false)
		end)

		it("accepts only dense arrays within the length limit", function()
			local v = Validate.array(Validate.string(), 3)
			expect(v({ "a", "b" })).to.equal(true)
			expect(v({})).to.equal(true)
			expect(v({ "a", "b", "c", "d" })).to.equal(false)
			expect(v({ [1] = "a", [3] = "c" })).to.equal(false)
			expect(v({ a = "x" })).to.equal(false)
			expect(v({ "a", 5 })).to.equal(false)
			expect(v("a")).to.equal(false)
		end)

		it("rejects extra arguments", function()
			expect(Validate.args({}, nil)).to.equal(false)
			expect(Validate.args({})).to.equal(true)
			expect(Validate.args({ Validate.string() }, "x", "y")).to.equal(false)
			local ok, clean = Validate.args({ Validate.string() }, "x")
			expect(ok).to.equal(true)
			expect(clean[1]).to.equal("x")
		end)
	end)

	describe("Remote rules", function()
		it("defines a rule for every client-to-server remote", function()
			for name in Remotes.ToServer do
				expect(Remotes.Rules[name] ~= nil or name).to.equal(true)
			end
		end)

		it("validates building ids and lineups", function()
			expect(Validate.args(Remotes.Rules.Purchase.args, "conveyor_basic")).to.equal(true)
			expect(Validate.args(Remotes.Rules.Purchase.args, "free_money")).to.equal(false)
			expect(Validate.args(Remotes.Rules.Purchase.args, { "conveyor_basic" })).to.equal(false)
			expect(Validate.args(Remotes.Rules.SetLineup.args, { "t_dotori" })).to.equal(true)
			expect(Validate.args(Remotes.Rules.SetLineup.args, { "t_dotori", "x" })).to.equal(false)
		end)
	end)

	describe("RemoteGuard", function()
		local function setup(threshold)
			local env = { clock = 0, violations = {}, abused = {}, calls = {} }
			env.guard = RemoteGuard.new({
				now = function()
					return env.clock
				end,
				onViolation = function(player, remote, kind)
					table.insert(env.violations, { player.UserId, remote, kind })
				end,
				onAbuse = function(player)
					table.insert(env.abused, player.UserId)
				end,
				abuseThreshold = threshold or 5,
				abuseWindow = 60,
			})
			env.handler = RemoteGuard.wrap(env.guard, "Purchase", Remotes.Rules.Purchase, function(_, id)
				table.insert(env.calls, id)
			end)
			return env
		end

		local player = { UserId = 42 }

		it("passes valid requests through", function()
			local env = setup()
			expect(env.handler(player, "conveyor_basic")).to.equal(true)
			expect(env.calls[1]).to.equal("conveyor_basic")
			expect(#env.violations).to.equal(0)
		end)

		it("blocks invalid arguments before the handler runs", function()
			local env = setup()
			expect(env.handler(player, "nope")).to.equal(false)
			expect(env.handler(player, 123)).to.equal(false)
			expect(env.handler(player, "conveyor_basic", "extra")).to.equal(false)
			expect(#env.calls).to.equal(0)
			expect(env.violations[1][3]).to.equal("invalid")
		end)

		it("rate limits spam and flags abuse once", function()
			local env = setup(3)
			for _ = 1, 10 do
				env.handler(player, "conveyor_basic")
			end
			expect(#env.calls).to.equal(Remotes.Rules.Purchase.capacity)
			expect(env.violations[1][3]).to.equal("rate")
			expect(#env.abused).to.equal(1)
			expect(RemoteGuard.violationCount(env.guard, player)).to.equal(5)
		end)

		it("isolates handler errors", function()
			local env = setup()
			local failing = RemoteGuard.wrap(env.guard, "Collect", Remotes.Rules.Collect, function()
				error("boom")
			end)
			expect(failing(player)).to.equal(false)
			expect(env.violations[1][3]).to.equal("error")
		end)

		it("forgets players on leave", function()
			local env = setup()
			env.handler(player, "nope")
			RemoteGuard.forget(env.guard, player)
			expect(RemoteGuard.violationCount(env.guard, player)).to.equal(0)
		end)
	end)

	describe("Remote rules coverage (Phase 8 quality)", function()
		it("registers a rate limit and validators for every client-to-server remote", function()
			for name in Remotes.ToServer do
				local rule = Remotes.Rules[name]
				expect(rule ~= nil or name).to.equal(true)
				expect(rule.capacity >= 1).to.equal(true)
				expect(rule.refill > 0).to.equal(true)
				for _, validator in rule.args do
					expect(type(validator)).to.equal("function")
				end
			end
			for name in Remotes.Rules do
				expect(Remotes.ToServer[name] ~= nil or name).to.equal(true)
			end
		end)

		it("never shares a name between directions", function()
			for name in Remotes.ToClient do
				expect(Remotes.ToServer[name] == nil or name).to.equal(true)
			end
		end)

		it("accepts only known setting keys with boolean values", function()
			local rule = Remotes.Rules.SetSetting
			expect((Validate.args(rule.args, "sfx", false))).to.equal(true)
			expect((Validate.args(rule.args, "reducedMotion", true))).to.equal(true)
			expect((Validate.args(rule.args, "fans", true))).to.equal(false)
			expect((Validate.args(rule.args, "sfx", "false"))).to.equal(false)
			expect((Validate.args(rule.args, "sfx", 1))).to.equal(false)
			expect((Validate.args(rule.args, "sfx", true, "extra"))).to.equal(false)
			expect((Validate.args(rule.args, "sfx"))).to.equal(false)
		end)

		it("validates quest claims and building purchases strictly", function()
			expect((Validate.args(Remotes.Rules.ClaimQuest.args, 3))).to.equal(true)
			expect((Validate.args(Remotes.Rules.ClaimQuest.args, 0 / 0))).to.equal(false)
			expect((Validate.args(Remotes.Rules.ClaimQuest.args, math.huge))).to.equal(false)
			expect((Validate.args(Remotes.Rules.Purchase.args, "dropper_photo"))).to.equal(true)
			expect((Validate.args(Remotes.Rules.Purchase.args, "__index"))).to.equal(false)
			expect((Validate.args(Remotes.Rules.Purchase.args, string.rep("a", 500)))).to.equal(false)
		end)

		it("rate limits ClaimQuest spam through RemoteGuard", function()
			local clock = { t = 0 }
			local guard = RemoteGuard.new({
				now = function()
					return clock.t
				end,
			})
			local calls = 0
			local handler = RemoteGuard.wrap(guard, "ClaimQuest", Remotes.Rules.ClaimQuest, function()
				calls += 1
			end)
			local player = { UserId = 1 }
			for _ = 1, 10 do
				handler(player, 1)
			end
			expect(calls).to.equal(Remotes.Rules.ClaimQuest.capacity)
			expect(RemoteGuard.violationCount(guard, player)).to.equal(10 - Remotes.Rules.ClaimQuest.capacity)
		end)

		it("has strings for every setting key", function()
			local Strings = require(ReplicatedStorage.Shared.Locale.Strings)
			for key in Remotes.SETTINGS do
				for _, lang in Strings.SUPPORTED do
					expect(Strings.tables[lang]["ui.setting." .. key] ~= nil or key).to.equal(true)
				end
			end
		end)

		it("server re-checks purchases: a validated id still fails without funds or prerequisites", function()
			local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)
			local ProfileTemplate = require(ReplicatedStorage.Shared.Data.ProfileTemplate)
			local profile = ProfileTemplate.new()
			local ok, reason = BuildRules.purchase(profile, "dropper_photo", 0)
			expect(ok).to.equal(false)
			expect(reason).to.equal("locked")
			ok, reason = BuildRules.purchase(profile, "conveyor_basic", 0)
			expect(ok).to.equal(false)
			expect(reason).to.equal("funds")
			expect(profile.fans).to.equal(0)
		end)
	end)
end
