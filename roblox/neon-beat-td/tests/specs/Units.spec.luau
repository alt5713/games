return function()
	local ctx = Loader.new()
	local UnitDefs = ctx:shared("Units/UnitDefs")
	local Targeting = ctx:shared("Units/Targeting")
	local Placement = ctx:shared("Units/Placement")
	local Path = ctx:shared("Sim/Path")

	describe("UnitDefs", function()
		it("every unit has MAX_LEVEL levels with growing power and cost", function()
			for _, def in UnitDefs.list do
				expect(#def.levels).to.equal(UnitDefs.MAX_LEVEL)
				for lvl = 2, UnitDefs.MAX_LEVEL do
					local a, b = def.levels[lvl - 1], def.levels[lvl]
					expect(b.damage >= a.damage).to.equal(true)
					expect(b.range >= a.range).to.equal(true)
					expect(b.cooldown <= a.cooldown).to.equal(true)
					expect(b.income >= a.income).to.equal(true)
					expect(b.cost > 0).to.equal(true)
				end
			end
		end)
		it("indexes are unique", function()
			local seen = {}
			for _, def in UnitDefs.list do
				expect(seen[def.index]).to.equal(nil)
				seen[def.index] = true
			end
		end)
		it("evolved stats are stronger", function()
			local def = UnitDefs.byId.kick_drummer
			local base = UnitDefs.stats(def, 3, false)
			local evo = UnitDefs.stats(def, 3, true)
			expect(evo.damage).to.near(base.damage * UnitDefs.EVOLVED_DAMAGE)
			expect(evo.range > base.range).to.equal(true)
			expect(def.levels[3].damage).to.equal(base.damage) -- 원본 불변
		end)
		it("sell value is 70% of total spent", function()
			local def = UnitDefs.byId.synth_caster
			local spent = def.levels[1].cost + def.levels[2].cost
			expect(UnitDefs.sellValue(def, 2)).to.equal(math.floor(spent * 0.7))
		end)
	end)

	describe("Targeting", function()
		local function e(id, distance, hp, x)
			return { id = id, distance = distance, hp = hp, alive = true, pos = Vector3.new(x, 0, 0) }
		end
		local enemies = { e(1, 10, 50, 10), e(2, 20, 5, 20), e(3, 15, 80, 15), e(4, 99, 1, 99) }
		local origin = Vector3.new(15, 0, 3)

		it("selects by mode within range", function()
			expect(Targeting.select(enemies, origin, 10, "first").id).to.equal(2)
			expect(Targeting.select(enemies, origin, 10, "last").id).to.equal(1)
			expect(Targeting.select(enemies, origin, 10, "strongest").id).to.equal(3)
			expect(Targeting.select(enemies, origin, 10, "weakest").id).to.equal(2)
			expect(Targeting.select(enemies, origin, 10, "closest").id).to.equal(3)
		end)
		it("ignores out of range and dead enemies", function()
			expect(Targeting.select(enemies, Vector3.new(500, 0, 0), 10, "first")).to.equal(nil)
			local dead = { { id = 9, distance = 1, hp = 1, alive = false, pos = origin } }
			expect(Targeting.select(dead, origin, 10, "first")).to.equal(nil)
		end)
		it("finds splash victims", function()
			expect(#Targeting.within(enemies, Vector3.new(15, 0, 0), 5.5)).to.equal(3)
		end)
		it("validates modes", function()
			expect(Targeting.isMode("first")).to.equal(true)
			expect(Targeting.isMode("random")).to.equal(false)
			expect(Targeting.isMode(nil)).to.equal(false)
		end)
	end)

	describe("Placement", function()
		local area = {
			bounds = { minX = -10, maxX = 110, minZ = -30, maxZ = 30 },
			path = Path.new({ Vector3.new(0, 0, 0), Vector3.new(100, 0, 0) }),
			pathWidth = 6,
			blocked = { { center = Vector3.new(50, 0, 20), radius = 3 } },
		}
		it("accepts a valid spot", function()
			expect(Placement.validate(area, {}, 10, 10, 1.5)).to.equal(true)
		end)
		it("rejects the path, bounds, blocked zones and overlaps", function()
			local _, r1 = Placement.validate(area, {}, 10, 3, 1.5)
			expect(r1).to.equal("on_path")
			local _, r2 = Placement.validate(area, {}, 10, 29.5, 1.5)
			expect(r2).to.equal("out_of_bounds")
			local _, r3 = Placement.validate(area, {}, 50, 21, 1.5)
			expect(r3).to.equal("blocked")
			local _, r4 =
				Placement.validate(area, { { pos = Vector3.new(10, 0, 10), radius = 1.5 } }, 11, 11, 1.5)
			expect(r4).to.equal("overlap")
		end)
		it("rejects NaN / infinity / non-numbers", function()
			local nan = 0 / 0
			for _, bad in { nan, math.huge, -math.huge, "10", nil } do
				local ok, reason = Placement.validate(area, {}, bad, 10, 1.5)
				expect(ok).to.equal(false)
				expect(reason).to.equal("bad_position")
			end
		end)
	end)
end
