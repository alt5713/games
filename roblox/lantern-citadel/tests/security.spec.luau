return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local MoveCheck = require(Shared.Engine.Security.MoveCheck)
	local RemoteGuard = require(ServerScriptService.Server.Engine.RemoteGuard)
	local Remotes = require(Shared.Game.Net.Remotes)

	local function guardWith(clock)
		local violations = {}
		local guard = RemoteGuard.new({
			now = function()
				return clock.t
			end,
			onViolation = function(_player, remote, kind)
				table.insert(violations, remote .. ":" .. kind)
			end,
		})
		return guard, violations
	end

	describe("remote validation", function()
		it("every ToServer remote has a rule", function()
			for name in Remotes.ToServer do
				expect(Remotes.Rules[name]).to.be.ok()
			end
		end)

		it("Action accepts only known action names and nothing extra", function()
			local clock = { t = 0 }
			local guard, violations = guardWith(clock)
			local calls = {}
			local handler = RemoteGuard.wrap(guard, "Action", Remotes.Rules.Action, function(_p, action)
				table.insert(calls, action)
			end)
			local player = { UserId = 1 }
			expect(handler(player, "light")).to.equal(true)
			clock.t += 1
			expect(handler(player, "teleport")).to.equal(false)
			expect(handler(player, 5)).to.equal(false)
			expect(handler(player, "light", { damage = 9999 })).to.equal(false)
			expect(#calls).to.equal(1)
			expect(#violations).to.equal(3)
		end)

		it("rate limits action spam", function()
			local clock = { t = 0 }
			local guard, violations = guardWith(clock)
			local handler = RemoteGuard.wrap(guard, "Action", Remotes.Rules.Action, function() end)
			local player = { UserId = 1 }
			local accepted = 0
			for _ = 1, 50 do
				if handler(player, "light") then
					accepted += 1
				end
			end
			expect(accepted).to.equal(Remotes.Rules.Action.capacity)
			expect(violations[#violations]).to.equal("Action:rate")
		end)

		it("rejects non-integer slots and unknown cosmetics", function()
			local clock = { t = 0 }
			local guard = guardWith(clock)
			local slot = RemoteGuard.wrap(guard, "SelectSlot", Remotes.Rules.SelectSlot, function() end)
			local equip = RemoteGuard.wrap(guard, "Equip", Remotes.Rules.Equip, function() end)
			local player = { UserId = 1 }
			expect(slot(player, 1.5)).to.equal(false)
			expect(slot(player, 4)).to.equal(false)
			expect(slot(player, 2)).to.equal(true)
			expect(equip(player, "cloak", "dawn_cloak")).to.equal(true)
			expect(equip(player, "hat", "dawn_cloak")).to.equal(false)
			expect(equip(player, "cloak", string.rep("a", 500))).to.equal(false)
		end)
	end)

	describe("movement sanity check", function()
		it("allows walking and rolling speed, rewinds sustained teleporting", function()
			local state = MoveCheck.new(0, 0, 0)
			local dt = 1 / 30
			local z = 0
			for _ = 1, 30 do
				z += 34 * dt
				expect(MoveCheck.step(state, 0, 0, z, dt, 48, 6)).to.equal("ok")
			end
			local verdict
			for i = 1, 6 do
				verdict = MoveCheck.step(state, 0, 0, z + i * 20, dt, 48, 6)
			end
			expect(verdict).to.equal("rewind")
			expect(state.goodZ).to.equal(z)
		end)

		it("one lag spike is only suspect and falling is allowed", function()
			local state = MoveCheck.new(0, 50, 0)
			expect(MoveCheck.step(state, 0, 50, 20, 1 / 30, 48, 6)).to.equal("suspect")
			expect(MoveCheck.step(state, 0, 45, 20.5, 1 / 30, 48, 6)).to.equal("ok")
			expect(MoveCheck.step(state, 0, 0, 20.5, 0.25, 48, 6)).to.equal("ok")
		end)

		it("server teleports reset the reference point", function()
			local state = MoveCheck.new(0, 0, 0)
			MoveCheck.teleport(state, 500, 0, 500)
			expect(MoveCheck.step(state, 500, 0, 500.5, 1 / 30, 48, 6)).to.equal("ok")
		end)
	end)
end
