-- 예시 데이터: 압력·노드·화물은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Day = require(Engine.Util.Day)
	local NodeField = require(Engine.Mining.NodeField)
	local Actions = require(Game.Actions)
	local Items = require(Game.Config.Items)
	local Nodes = require(Game.Config.Nodes)
	local Sites = require(Game.Config.Sites)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	describe("Actions.mine (pressure gauge)", function()
		it("breaks a node released inside the green window and rolls its yields", function()
			local p = H.veteran()
			local verdict, yields = Actions.mine(p, "rock_iron", 0.7, H.ctx(), H.roll(0))
			expect(verdict).to.equal("ok")
			expect(yields.iron_ore).to.equal(3)
			expect(p.stats.mined).to.equal(1)
		end)

		it("too early, too late and too hard break nothing", function()
			local p = H.veteran()
			expect((Actions.mine(p, "rock_iron", 0.2, H.ctx(), H.roll(0)))).to.equal("too_weak")
			expect((Actions.mine(p, "rock_iron", 0.99, H.ctx(), H.roll(0)))).to.equal("too_strong")
			expect((Actions.mine(p, "rock_copper", 0.7, H.ctx(), H.roll(0)))).to.equal("too_hard")
			expect(p.stats.mined).to.equal(0)
		end)

		it("laser upgrades unlock harder rocks", function()
			local p = H.veteran()
			p.credits = 10000
			Actions.buyUpgrade(p, "power")
			Actions.buyUpgrade(p, "power") -- 1.6 + 0.4 = 2.0
			expect((Actions.mine(p, "rock_copper", 0.7, H.ctx(), H.roll(0)))).to.equal("ok")
		end)

		it("the tutorial's first break has a wider window", function()
			local fresh = H.profile()
			fresh.tutorial.step = 2 -- first_break
			local lo = Actions.laserWindow(fresh, "rock_iron", H.ctx())
			local vet = H.veteran()
			local vlo = Actions.laserWindow(vet, "rock_iron", H.ctx())
			expect(lo < vlo).to.equal(true)
			expect((Actions.mine(fresh, "rock_iron", 0.4, H.ctx(), H.roll(0)))).to.equal("ok")
			expect(fresh.tutorial.step).to.equal(3)
		end)

		it("reports the window and breakability per node for the client gauge", function()
			local p = H.veteran()
			local lo, hi, ok = Actions.laserWindow(p, "rock_pearl", H.ctx())
			expect(ok).to.equal(false)
			expect(hi).to.equal(Nodes.byId.rock_pearl.pressureWindow[2])
			expect(lo > 0).to.equal(true)
		end)
	end)

	describe("Actions.collect (scooping fragments)", function()
		it("loads ore, rewards a first discovery once", function()
			local p = H.veteran()
			local r = Actions.collect(p, "blue_crystal", H.ctx())
			expect(r.newDiscovery).to.equal(true)
			expect(r.discoveryBonus).to.equal(
				Items.byId.blue_crystal.value * Actions.DISCOVERY_BONUS_MULTIPLIER
			)
			expect(Actions.collect(p, "blue_crystal", H.ctx()).newDiscovery).to.equal(false)
			expect(p.stats.collected).to.equal(2)
			expect(p.stats.tradeVolume).to.equal(0) -- discovery bonus is not trade
		end)

		it("refuses contract cargo, goods and unknown ids as fragments", function()
			local p = H.veteran()
			expect(Actions.collect(p, "crate_letter", H.ctx())).to.equal(nil)
			expect(Actions.collect(p, "star_cell", H.ctx())).to.equal(nil)
			expect(Actions.collect(p, "nope", H.ctx())).to.equal(nil)
		end)

		it("stops at cargo capacity and reports full", function()
			local p = H.veteran()
			expect(H.load(p, "iron_ore", 23)).to.equal(true)
			local last = Actions.collect(p, "iron_ore", H.ctx())
			expect(last.cargoFull).to.equal(true)
			expect(Actions.collect(p, "iron_ore", H.ctx())).to.equal(nil)
			expect(p.cargo.used).to.equal(24)
		end)

		it("the cargo pass multiplies capacity by 1.5", function()
			local p = H.veteran()
			local c = H.ctx({ passes = { cargo_plus = true } })
			expect(Actions.stats(p, c).capacity).to.equal(36)
			expect(H.load(p, "iron_ore", 36, c)).to.equal(true)
		end)
	end)

	describe("Node fields and today's vein", function()
		it("featured site triples rare node weights, other sites unchanged", function()
			local day = Day.index(H.NOW)
			local featured = Actions.featuredSite(day)
			local site = Sites.byId[featured]
			for _, w in Actions.nodeWeights(featured, day) do
				local rarity = Nodes.byId[w.nodeId].rarity
				local base = site.nodes[w.nodeId]
				if rarity == "common" or rarity == "uncommon" then
					expect(w.weight).to.equal(base)
				else
					expect(w.weight).to.equal(base * Sites.FEATURED_RARE_BOOST)
				end
			end
			for _, other in Sites.list do
				if other.id ~= featured then
					for _, w in Actions.nodeWeights(other.id, day) do
						expect(w.weight).to.equal(other.nodes[w.nodeId])
					end
				end
			end
		end)

		it("a site's field spawns only that site's nodes and respawns after breaking", function()
			local site = Sites.byId.anchor_belt
			local field = NodeField.new(site.id, site.slots, Actions.nodeWeights(site.id, 0))
			local seed = 0
			local function roll()
				seed = (seed + 0.37) % 1
				return seed
			end
			local spawned = NodeField.fill(field, 0, roll)
			expect(#spawned).to.equal(site.slots)
			for _, slot in spawned do
				expect(site.nodes[slot.nodeId] ~= nil).to.equal(true)
			end
			local slot = spawned[1]
			local node = Nodes.byId[slot.nodeId]
			NodeField.breakSlot(field, slot.key, 10, node.respawnSeconds)
			expect(#NodeField.fill(field, 10 + node.respawnSeconds - 1, roll)).to.equal(0)
			expect(#NodeField.fill(field, 10 + node.respawnSeconds, roll)).to.equal(1)
		end)
	end)
end
