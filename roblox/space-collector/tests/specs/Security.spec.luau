return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local RateLimiter = require(ReplicatedStorage.Shared.Engine.Security.RateLimiter)
	local Validate = require(ReplicatedStorage.Shared.Engine.Security.Validate)
	local Remotes = require(ReplicatedStorage.Shared.Game.Net.Remotes)
	local RemoteGuard = require(ServerScriptService.Server.Engine.RemoteGuard)

	describe("RateLimiter", function()
		it("allows a burst up to capacity then refills", function()
			local clock = { t = 0 }
			local limiter = RateLimiter.new(2, 1, function()
				return clock.t
			end)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
			expect(RateLimiter.allow(limiter, "a")).to.equal(false)
			clock.t = 1
			expect(RateLimiter.allow(limiter, "a")).to.equal(true)
		end)
	end)

	describe("Validate", function()
		it("checks booleans, sets and numbers", function()
			expect(Validate.boolean()(true)).to.equal(true)
			expect(Validate.boolean()("true")).to.equal(false)
			expect(Validate.oneOf({ a = true })("a")).to.equal(true)
			expect(Validate.oneOf({ a = true })("__index")).to.equal(false)
			expect(Validate.number(1, 3, true)(2)).to.equal(true)
			expect(Validate.number(1, 3, true)(2.5)).to.equal(false)
			expect(Validate.number(1, 3)(0 / 0)).to.equal(false)
		end)

		it("rejects extra arguments", function()
			local ok = Validate.args({ Validate.boolean() }, true, "extra")
			expect(ok).to.equal(false)
		end)
	end)

	describe("Remotes", function()
		it("has a rule for every client request", function()
			for name in Remotes.ToServer do
				expect(Remotes.Rules[name]).to.be.ok()
			end
		end)

		it("validates known ids only", function()
			local rule = Remotes.Rules.BuyShip
			expect((Validate.args(rule.args, "bunny"))).to.equal(true)
			expect((Validate.args(rule.args, "free_ship"))).to.equal(false)
			expect((Validate.args(Remotes.Rules.Warp.args, "red_route"))).to.equal(false)
			expect((Validate.args(Remotes.Rules.ClaimQuest.args, 4))).to.equal(false)
			expect((Validate.args(Remotes.Rules.TutorialEvent.args, "sell"))).to.equal(false)
			expect((Validate.args(Remotes.Rules.TutorialEvent.args, "launch"))).to.equal(true)
		end)
	end)

	describe("RemoteGuard", function()
		local function makeGuard()
			local env = { t = 0, violations = {}, kicked = 0 }
			env.guard = RemoteGuard.new({
				now = function()
					return env.t
				end,
				onViolation = function(_player, _remote, kind)
					table.insert(env.violations, kind)
				end,
				onAbuse = function()
					env.kicked += 1
				end,
				abuseThreshold = 5,
			})
			return env
		end

		it("passes cleaned arguments to the handler", function()
			local env = makeGuard()
			local got
			local handler = RemoteGuard.wrap(
				env.guard,
				"SetSuction",
				Remotes.Rules.SetSuction,
				function(_p, on)
					got = on
				end
			)
			expect(handler({ UserId = 1 }, true)).to.equal(true)
			expect(got).to.equal(true)
		end)

		it("rejects invalid arguments and rate floods, then flags abuse", function()
			local env = makeGuard()
			local calls = 0
			local handler = RemoteGuard.wrap(
				env.guard,
				"Sell",
				{ args = {}, capacity = 1, refill = 0.01 },
				function()
					calls += 1
				end
			)
			local player = { UserId = 7 }
			handler(player)
			for _ = 1, 5 do
				handler(player)
			end
			expect(calls).to.equal(1)
			expect(env.violations[1]).to.equal("rate")
			expect(env.kicked).to.equal(1)
			local strict = RemoteGuard.wrap(env.guard, "BuyShip", Remotes.Rules.BuyShip, function() end)
			expect(strict({ UserId = 8 }, { "table" })).to.equal(false)
		end)

		it("can count rate-limit drops separately so button mashing does not kick", function()
			local env = { kicked = 0 }
			local guard = RemoteGuard.new({
				now = function()
					return 0
				end,
				onAbuse = function()
					env.kicked += 1
				end,
				abuseThreshold = 5,
				rateAbuseThreshold = 50,
			})
			local handler = RemoteGuard.wrap(
				guard,
				"Sell",
				{ args = {}, capacity = 1, refill = 0.01 },
				function() end
			)
			local player = { UserId = 9 }
			for _ = 1, 30 do
				handler(player)
			end
			expect(env.kicked).to.equal(0)
			local strict = RemoteGuard.wrap(
				guard,
				"BuyShip",
				{ args = Remotes.Rules.BuyShip.args, capacity = 100, refill = 1 },
				function() end
			)
			for _ = 1, 5 do
				strict(player, { "bad" })
			end
			expect(env.kicked).to.equal(1)
		end)

		it("contains handler errors", function()
			local env = makeGuard()
			local handler = RemoteGuard.wrap(env.guard, "Sell", Remotes.Rules.Sell, function()
				error("boom")
			end)
			expect(handler({ UserId = 1 })).to.equal(false)
			expect(env.violations[1]).to.equal("error")
		end)
	end)
end
