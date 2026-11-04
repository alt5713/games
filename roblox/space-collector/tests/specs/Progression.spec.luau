return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
	local ShipStats = require(Engine.Ships.ShipStats)
	local Shipyard = require(Engine.Ships.Shipyard)
	local ZoneRules = require(Engine.Zones.ZoneRules)
	local Config = ReplicatedStorage.Shared.Game.Config
	local Ships = require(Config.Ships)
	local Upgrades = require(Config.Upgrades)
	local Zones = require(Config.Zones)
	local ProfileTemplate = require(ReplicatedStorage.Shared.Game.Data.ProfileTemplate)

	describe("UpgradeTree", function()
		it("costs grow with level", function()
			local axis = Upgrades.byId.radius
			expect(UpgradeTree.cost(axis, 0)).to.equal(50)
			expect(UpgradeTree.cost(axis, 1) > UpgradeTree.cost(axis, 0)).to.equal(true)
			expect(UpgradeTree.cost(axis, 10) > UpgradeTree.cost(axis, 9)).to.equal(true)
		end)

		it("buys a level and charges the cost", function()
			local p = ProfileTemplate.new()
			p.credits = 1000
			local reason, cost, level = UpgradeTree.buy(p, Upgrades.byId.radius, Ships.byId.sparrow)
			expect(reason).to.equal("ok")
			expect(cost).to.equal(50)
			expect(level).to.equal(1)
			expect(p.credits).to.equal(950)
		end)

		it("refuses without credits and does not change state", function()
			local p = ProfileTemplate.new()
			local reason = UpgradeTree.buy(p, Upgrades.byId.radius, Ships.byId.sparrow)
			expect(reason).to.equal("no_credits")
			expect(p.upgrades.radius).to.equal(0)
		end)

		it("is capped by the ship's upgradeCap", function()
			local p = ProfileTemplate.new()
			p.credits = 10 ^ 9
			for _ = 1, Ships.byId.sparrow.upgradeCap do
				expect((UpgradeTree.buy(p, Upgrades.byId.capacity, Ships.byId.sparrow))).to.equal("ok")
			end
			expect((UpgradeTree.buy(p, Upgrades.byId.capacity, Ships.byId.sparrow))).to.equal("ship_cap")
			expect((UpgradeTree.buy(p, Upgrades.byId.capacity, Ships.byId.bunny))).to.equal("ok")
		end)

		it("is capped by the axis maxLevel", function()
			local p = ProfileTemplate.new()
			p.credits = 10 ^ 12
			p.upgrades.radius = Upgrades.byId.radius.maxLevel
			expect((UpgradeTree.buy(p, Upgrades.byId.radius, Ships.byId.comet))).to.equal("max_level")
		end)

		it("free purchase costs nothing", function()
			local p = ProfileTemplate.new()
			local reason, cost = UpgradeTree.buy(p, Upgrades.byId.power, Ships.byId.sparrow, true)
			expect(reason).to.equal("ok")
			expect(cost).to.equal(0)
		end)

		it("rejects unknown axes", function()
			local p = ProfileTemplate.new()
			expect((UpgradeTree.buy(p, nil, Ships.byId.sparrow))).to.equal("unknown_axis")
		end)
	end)

	describe("ShipStats", function()
		it("adds upgrade levels to ship base stats", function()
			local stats =
				ShipStats.compute(Ships.byId.sparrow, { radius = 2, capacity = 1, power = 1 }, Upgrades.byId)
			expect(stats.radius).to.equal(12)
			expect(stats.capacity).to.equal(26)
			expect(stats.power).to.equal(2)
		end)

		it("ignores levels above the ship cap but keeps them for bigger ships", function()
			local levels = { radius = 8, capacity = 0, power = 0 }
			local small = ShipStats.compute(Ships.byId.sparrow, levels, Upgrades.byId)
			local big = ShipStats.compute(Ships.byId.bunny, levels, Upgrades.byId)
			expect(small.radius).to.equal(10 + 5)
			expect(big.radius).to.equal(13 + 8)
		end)

		it("applies capacity and pull speed multipliers", function()
			local mods = ShipStats.defaultModifiers()
			mods.capacityMultiplier = 2
			mods.pullSpeedMultiplier = 2
			local base = ShipStats.compute(Ships.byId.sparrow, {}, Upgrades.byId)
			local boosted = ShipStats.compute(Ships.byId.sparrow, {}, Upgrades.byId, mods)
			expect(boosted.capacity).to.equal(base.capacity * 2)
			expect(boosted.pullSpeed).to.equal(base.pullSpeed * 2)
		end)

		it("power reaches tier 3 only on the second ship", function()
			local maxed = { power = 25 }
			expect(ShipStats.compute(Ships.byId.sparrow, maxed, Upgrades.byId).power < 3).to.equal(true)
			expect(ShipStats.compute(Ships.byId.bunny, maxed, Upgrades.byId).power >= 3).to.equal(true)
		end)
	end)

	describe("Shipyard", function()
		it("requires the previous ship", function()
			local p = ProfileTemplate.new()
			p.credits = 10 ^ 9
			expect(Shipyard.buy(p, Ships.byId.bear)).to.equal("requires_ship")
			expect(Shipyard.buy(p, Ships.byId.bunny)).to.equal("ok")
			expect(p.ships.equipped).to.equal("bunny")
			expect(p.credits).to.equal(10 ^ 9 - Ships.byId.bunny.price)
		end)

		it("requires the zone", function()
			local p = ProfileTemplate.new()
			p.credits = 10 ^ 9
			p.ships.owned.bunny = true
			expect(Shipyard.buy(p, Ships.byId.bear)).to.equal("requires_zone")
			p.zones.unlocked.frost = true
			expect(Shipyard.buy(p, Ships.byId.bear)).to.equal("ok")
		end)

		it("cannot buy twice or equip unowned ships", function()
			local p = ProfileTemplate.new()
			p.credits = 10 ^ 9
			expect(Shipyard.buy(p, Ships.byId.sparrow)).to.equal("owned")
			expect(Shipyard.equip(p, Ships.byId.whale)).to.equal("not_owned")
		end)

		it("swaps between owned ships", function()
			local p = ProfileTemplate.new()
			p.credits = Ships.byId.bunny.price
			Shipyard.buy(p, Ships.byId.bunny)
			expect(Shipyard.equip(p, Ships.byId.sparrow)).to.equal("ok")
			expect(p.ships.equipped).to.equal("sparrow")
			expect(Shipyard.bestTier(p, Ships.byId)).to.equal(2)
		end)

		it("ship tree forms a single chain from the starter", function()
			for _, def in Ships.list do
				for _, req in def.requires do
					expect(Ships.byId[req]).to.be.ok()
					expect(Ships.byId[req].tier < def.tier).to.equal(true)
				end
			end
			expect(Ships.byId[Ships.STARTER].price).to.equal(0)
		end)
	end)

	describe("ZoneRules", function()
		it("unlocks in order with ship tier and credits", function()
			local p = ProfileTemplate.new()
			p.credits = 100000
			expect(ZoneRules.unlock(p, Zones.byId.ember, 5)).to.equal("requires_zone")
			expect(ZoneRules.unlock(p, Zones.byId.frost, 1)).to.equal("requires_ship")
			expect(ZoneRules.unlock(p, Zones.byId.frost, 2)).to.equal("ok")
			expect(p.credits).to.equal(100000 - 2500)
			expect(ZoneRules.unlock(p, Zones.byId.frost, 2)).to.equal("unlocked")
		end)

		it("only travels to unlocked zones", function()
			local p = ProfileTemplate.new()
			expect(ZoneRules.travel(p, Zones.byId.frost)).to.equal("locked")
			expect(ZoneRules.travel(p, Zones.byId.meadow)).to.equal("same_zone")
			p.zones.unlocked.frost = true
			expect(ZoneRules.travel(p, Zones.byId.frost)).to.equal("ok")
			expect(p.zones.current).to.equal("frost")
		end)

		it("config has 3 PvE zones and passes validation", function()
			expect(#Zones.list).to.equal(3)
			expect(#ZoneRules.validateCatalog(Zones.byId)).to.equal(0)
		end)

		it("rejects pvp zones in the PvE engine", function()
			local bad = { red = { id = "red", pvp = true } }
			expect(#ZoneRules.validateCatalog(bad)).to.equal(1)
		end)
	end)
end
