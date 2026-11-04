-- 예시 데이터: 연료·시간·계약 값은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local WarpRoute = require(Engine.Travel.WarpRoute)
	local ContractBook = require(Engine.Contracts.ContractBook)
	local Benefits = require(Engine.Monetization.Benefits)
	local DailyQuests = require(Engine.Rewards.DailyQuests)

	local LINKS = { a = { "b" }, b = { "a", "c" }, c = { "b" }, island = {} }
	local SPEC = { fuelPerJump = 30, baseSeconds = 3, perJumpSeconds = 2 }

	describe("WarpRoute", function()
		it("counts jumps with BFS", function()
			expect(WarpRoute.jumps(LINKS, "a", "a")).to.equal(0)
			expect(WarpRoute.jumps(LINKS, "a", "b")).to.equal(1)
			expect(WarpRoute.jumps(LINKS, "a", "c")).to.equal(2)
			expect(WarpRoute.jumps(LINKS, "a", "island")).to.equal(nil)
		end)

		it("fuel and time scale with jumps and ship efficiency", function()
			expect(WarpRoute.fuelCost(2, SPEC, 1)).to.equal(60)
			expect(WarpRoute.fuelCost(1, SPEC, 1.5)).to.equal(20)
			expect(WarpRoute.duration(1, SPEC, 1)).to.equal(5)
			expect(WarpRoute.duration(2, SPEC, 2)).to.equal(3.5)
		end)

		it("spends fuel, waits, then arrives once", function()
			local state = WarpRoute.newState()
			local holder = { credits = 0, totalEarned = 0, fuel = 50 }
			expect(WarpRoute.begin(state, holder, "b", 60, 0, 5)).to.equal("no_fuel")
			expect(WarpRoute.begin(state, holder, "b", 30, 0, 5)).to.equal("ok")
			expect(holder.fuel).to.equal(20)
			expect(WarpRoute.begin(state, holder, "c", 1, 1, 5)).to.equal("busy")
			expect(WarpRoute.complete(state, 4.9)).to.equal(nil)
			expect(WarpRoute.complete(state, 5)).to.equal("b")
			expect(WarpRoute.complete(state, 6)).to.equal(nil)
		end)

		it("cancel refunds fuel", function()
			local state = WarpRoute.newState()
			local holder = { credits = 0, totalEarned = 0, fuel = 40 }
			WarpRoute.begin(state, holder, "b", 30, 0, 5)
			WarpRoute.cancel(state, holder, 30)
			expect(holder.fuel).to.equal(40)
			expect(WarpRoute.isWarping(state)).to.equal(false)
		end)

		it("refuels with credits, partially when short", function()
			local holder = { credits = 100, totalEarned = 0, fuel = 10 }
			local units, cost = WarpRoute.refuel(holder, 100, 2)
			expect(units).to.equal(50)
			expect(cost).to.equal(100)
			expect(holder.credits).to.equal(0)
			expect(holder.fuel).to.equal(60)
			expect((WarpRoute.refuel(holder, 60, 2))).to.equal(0)
		end)

		it("rescue fuel only when stuck", function()
			local rich = { credits = 1000, totalEarned = 0, fuel = 0 }
			expect(WarpRoute.rescueFuel(rich, 30, 2)).to.equal(0)
			local broke = { credits = 5, totalEarned = 0, fuel = 4 }
			expect(WarpRoute.rescueFuel(broke, 30, 2)).to.equal(26)
			expect(broke.fuel).to.equal(30)
			expect(WarpRoute.rescueFuel(broke, 30, 2)).to.equal(0)
		end)
	end)

	describe("ContractBook", function()
		local DELIVER = {
			id = "d1",
			kind = "deliver",
			itemId = "crate",
			amount = 3,
			from = "s1",
			to = "s2",
			reward = 100,
			cooldownSeconds = 60,
			requiresZones = { "z2" },
			bonusWithin = 30,
		}
		local SUPPLY = {
			id = "s1",
			kind = "supply",
			itemId = "ore",
			amount = 5,
			to = "s1",
			reward = 50,
			cooldownSeconds = 0,
		}
		local function ctx(station, unlocked, now)
			return { now = now or 0, stationId = station, unlocked = unlocked or { z2 = true }, maxActive = 1 }
		end

		it("checks board station, lock and active limit", function()
			local state = ContractBook.newState()
			expect(ContractBook.check(state, DELIVER, ctx("s2"))).to.equal("wrong_station")
			expect(ContractBook.check(state, DELIVER, ctx("s1", {}))).to.equal("locked")
			expect(ContractBook.check(state, nil, ctx("s1"))).to.equal("unknown")
			expect(ContractBook.accept(state, SUPPLY, ctx("s1"))).to.equal("ok")
			expect(ContractBook.check(state, DELIVER, ctx("s1"))).to.equal("full")
			expect(ContractBook.check(state, SUPPLY, ctx("s1"))).to.equal("active")
		end)

		it("deliver contracts need cargo space to accept", function()
			local state = ContractBook.newState()
			expect(ContractBook.accept(state, DELIVER, ctx("s1"), function()
				return false
			end)).to.equal("no_space")
			expect(ContractBook.activeCount(state)).to.equal(0)
		end)

		it("delivers at the right station with enough cargo, with a fast bonus", function()
			local state = ContractBook.newState()
			local loaded = 0
			ContractBook.accept(state, DELIVER, ctx("s1"), function()
				loaded = 3
				return true
			end)
			expect(ContractBook.checkDeliver(state, DELIVER, "s1", loaded)).to.equal("wrong_station")
			expect(ContractBook.checkDeliver(state, DELIVER, "s2", 2)).to.equal("missing_cargo")
			local reason, reward, fast = ContractBook.deliver(state, DELIVER, "s2", 20, loaded, function()
				loaded = 0
			end)
			expect(reason).to.equal("ok")
			expect(reward).to.equal(125)
			expect(fast).to.equal(true)
			expect(loaded).to.equal(0)
			expect(state.completed).to.equal(1)
			-- 쿨다운
			expect(ContractBook.check(state, DELIVER, ctx("s1", nil, 50))).to.equal("cooldown")
			expect(ContractBook.check(state, DELIVER, ctx("s1", nil, 81))).to.equal("ok")
		end)

		it("slow delivery pays the base reward and abandoning has no penalty", function()
			local state = ContractBook.newState()
			ContractBook.accept(state, DELIVER, ctx("s1"), function()
				return true
			end)
			local _, reward, fast = ContractBook.deliver(state, DELIVER, "s2", 31, 3, function() end)
			expect(reward).to.equal(100)
			expect(fast).to.equal(false)
			local state2 = ContractBook.newState()
			ContractBook.accept(state2, SUPPLY, ctx("s1"))
			local unloaded = false
			expect(ContractBook.abandon(state2, SUPPLY, function()
				unloaded = true
			end)).to.equal("ok")
			expect(unloaded).to.equal(false) -- supply cargo is the player's own
			expect(ContractBook.abandon(state2, SUPPLY)).to.equal("not_active")
		end)

		it("validates definitions and normalizes unknown ids", function()
			local stations = { s1 = true, s2 = true }
			expect(#ContractBook.validate({ DELIVER, SUPPLY }, stations)).to.equal(0)
			local bad = table.clone(DELIVER)
			bad.to = "s1"
			expect(#ContractBook.validate({ bad }, stations)).to.equal(1)
			local state = ContractBook.newState()
			state.active.ghost = { acceptedAt = 0 }
			state.lastDone.ghost = 1
			ContractBook.normalize(state, { d1 = DELIVER })
			expect(state.active.ghost).to.equal(nil)
			expect(state.lastDone.ghost).to.equal(nil)
		end)
	end)

	describe("Engine compatibility additions", function()
		it("Benefits.validateEffects accepts extra effects but never forbidden ones", function()
			expect(#Benefits.validateEffects({ p = { autoRoute = true } })).to.equal(1)
			expect(#Benefits.validateEffects({ p = { autoRoute = true } }, { autoRoute = true })).to.equal(0)
			local cheat = { p = { sellMultiplier = 2, power = 3 } }
			expect(#Benefits.validateEffects(cheat, { sellMultiplier = true, power = true })).to.equal(2)
		end)

		it("DailyQuests records the new C quest kinds", function()
			local pool = { { id = "m", kind = "mine", target = 2, reward = 10 } }
			local state = DailyQuests.newState()
			DailyQuests.refresh(state, 1, pool, 1)
			expect(#DailyQuests.record(state, { m = pool[1] }, "mine", 2)).to.equal(1)
		end)
	end)
end
