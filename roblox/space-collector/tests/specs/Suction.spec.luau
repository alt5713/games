return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Suction = require(Engine.Collect.Suction)
	local MovementGuard = require(Engine.Movement.MovementGuard)
	local Discovery = require(Engine.Collect.Discovery)
	local Items = require(ReplicatedStorage.Shared.Game.Config.Items)

	local function stats(overrides)
		local s = { radius = 10, capacity = 20, power = 2, speed = 40, pullSpeed = 1, maxTargets = 3 }
		for k, v in overrides or {} do
			s[k] = v
		end
		return s
	end

	describe("Suction", function()
		it("completes an item after its pull time", function()
			local state = Suction.newState()
			local c = { { key = "a", itemId = "stardust", distance = 3 } }
			local r1 = Suction.step(state, c, stats(), Items.byId, 0.15, 20)
			expect(#r1.completed).to.equal(0)
			expect(r1.pulling[1]).to.equal("a")
			local r2 = Suction.step(state, c, stats(), Items.byId, 0.15, 20)
			expect(#r2.completed).to.equal(1)
			expect(r2.completed[1].key).to.equal("a")
		end)

		it("ignores items outside the radius", function()
			local state = Suction.newState()
			local r = Suction.step(
				state,
				{ { key = "a", itemId = "stardust", distance = 11 } },
				stats(),
				Items.byId,
				1,
				20
			)
			expect(#r.completed).to.equal(0)
			expect(#r.pulling).to.equal(0)
		end)

		it("flags items that are too big for the current power", function()
			local state = Suction.newState()
			local r = Suction.step(
				state,
				{ { key = "r", itemId = "lost_robot", distance = 1 } },
				stats(),
				Items.byId,
				5,
				20
			)
			expect(r.tooBig).to.equal(true)
			expect(#r.completed).to.equal(0)
		end)

		it("flags a full tank instead of pulling", function()
			local state = Suction.newState()
			local r = Suction.step(
				state,
				{ { key = "c", itemId = "scrap_can", distance = 1 } },
				stats(),
				Items.byId,
				5,
				1
			)
			expect(r.full).to.equal(true)
			expect(#r.completed).to.equal(0)
		end)

		it("pulls only maxTargets nearest items at once", function()
			local state = Suction.newState()
			local c = {}
			for i = 1, 6 do
				table.insert(c, { key = "k" .. i, itemId = "stardust", distance = i })
			end
			local r = Suction.step(state, c, stats({ maxTargets = 2 }), Items.byId, 0.1, 20)
			expect(#r.pulling).to.equal(2)
			expect(r.pulling[1]).to.equal("k1")
			expect(r.pulling[2]).to.equal("k2")
		end)

		it("does not overfill when several items complete in one tick", function()
			local state = Suction.newState()
			local c = {}
			for i = 1, 3 do
				table.insert(c, { key = "k" .. i, itemId = "scrap_can", distance = i })
			end
			local r = Suction.step(state, c, stats(), Items.byId, 1, 4)
			expect(#r.completed).to.equal(2)
			expect(r.full).to.equal(true)
		end)

		it("resets progress when an item leaves the radius", function()
			local state = Suction.newState()
			local near = { { key = "a", itemId = "scrap_can", distance = 1 } }
			Suction.step(state, near, stats(), Items.byId, 0.5, 20)
			Suction.step(state, {}, stats(), Items.byId, 0.5, 20)
			expect(state.progress.a).to.equal(nil)
		end)

		it("clamps huge dt so lag spikes cannot insta-pull rare items", function()
			local state = Suction.newState()
			local c = { { key = "w", itemId = "star_whale_scale", distance = 1 } }
			local r = Suction.step(state, c, stats({ power = 5 }), Items.byId, 999, 50)
			expect(#r.completed).to.equal(0)
		end)

		it("faster pull speed completes sooner", function()
			local slow, fast = Suction.newState(), Suction.newState()
			local c = { { key = "a", itemId = "scrap_can", distance = 1 } }
			local r1 = Suction.step(slow, c, stats(), Items.byId, 0.5, 20)
			local r2 = Suction.step(fast, c, stats({ pullSpeed = 2 }), Items.byId, 0.5, 20)
			expect(#r1.completed).to.equal(0)
			expect(#r2.completed).to.equal(1)
		end)
	end)

	describe("MovementGuard", function()
		it("accepts normal movement", function()
			local t = MovementGuard.new()
			expect(MovementGuard.observe(t, 20, 0.5, 40, 1)).to.equal("ok")
		end)

		it("resets after repeated teleport-like jumps", function()
			local t = MovementGuard.new()
			expect(MovementGuard.observe(t, 500, 0.5, 40, 1)).to.equal("suspicious")
			expect(MovementGuard.observe(t, 500, 0.5, 40, 2)).to.equal("suspicious")
			expect(MovementGuard.observe(t, 500, 0.5, 40, 3)).to.equal("reset")
		end)

		it("ignores server warps during grace", function()
			local t = MovementGuard.new()
			MovementGuard.grant(t, 10, 3)
			expect(MovementGuard.observe(t, 5000, 0.5, 40, 11)).to.equal("grace")
			expect(MovementGuard.observe(t, 5000, 0.5, 40, 14)).to.equal("suspicious")
		end)

		it("treats NaN distance as a violation", function()
			local t = MovementGuard.new()
			expect(MovementGuard.observe(t, 0 / 0, 0.5, 40, 1)).to.equal("suspicious")
		end)
	end)

	describe("Discovery", function()
		it("reports the first discovery only once", function()
			local book = {}
			expect(Discovery.record(book, "stardust")).to.equal(true)
			expect(Discovery.record(book, "stardust")).to.equal(false)
			expect(book.stardust).to.equal(2)
			local found, total = Discovery.progress(book, Items.byId)
			expect(found).to.equal(1)
			expect(total).to.equal(#Items.list)
		end)
	end)
end
