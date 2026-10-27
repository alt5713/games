-- 예시 데이터: 시세·화물·크레딧은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local DynamicMarket = require(Engine.Economy.DynamicMarket)
	local Day = require(Engine.Util.Day)
	local Actions = require(Game.Actions)
	local Items = require(Game.Config.Items)
	local Market = require(Game.Config.Market)
	local Stations = require(Game.Config.Stations)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	describe("Market: station prices", function()
		it("the same ore sells for different prices at different stations", function()
			local market = Market.new()
			local anchor = DynamicMarket.sellPrice(market, "anchor_station", "sunset_copper")
			local sunset = DynamicMarket.sellPrice(market, "sunset_station", "sunset_copper")
			expect(anchor).to.equal(20) -- 16 × 1.25
			expect(sunset).to.equal(14) -- 16 × 0.9
		end)

		it("heavy selling at one station lowers only that station's price, then it recovers", function()
			local market = Market.new()
			local before = DynamicMarket.sellPrice(market, "anchor_station", "star_amber")
			market:recordSale("anchor_station", "star_amber", 10) -- rare impact 0.025 × 10 = 25%
			local after = DynamicMarket.sellPrice(market, "anchor_station", "star_amber")
			expect(after < before).to.equal(true)
			expect(DynamicMarket.sellPrice(market, "abyss_station", "star_amber")).to.equal(36)
			market:tick(240 * 20)
			expect(DynamicMarket.sellPrice(market, "anchor_station", "star_amber")).to.equal(before)
		end)

		it("daily demand is deterministic per day and picks a real station/ore", function()
			local day = Day.index(H.NOW)
			local s1, i1 = Actions.dailyDemand(day)
			local s2, i2 = Actions.dailyDemand(day)
			expect(s1).to.equal(s2)
			expect(i1).to.equal(i2)
			expect(Stations.byId[s1] ~= nil).to.equal(true)
			expect(Items.byId[i1].kind).to.equal("ore")
		end)
	end)

	describe("Actions: selling", function()
		it("requires being docked at a station", function()
			local p = H.veteran()
			H.load(p, "iron_ore", 3)
			expect((Actions.sellItem(p, H.ctx(), "iron_ore", 3))).to.equal("not_docked")
			expect((Actions.sellAll(p, H.ctx()))).to.equal("not_docked")
			expect(p.cargo.items.iron_ore).to.equal(3)
		end)

		it("sells one item type, pays credits and adds trade volume", function()
			local p = H.veteran()
			H.load(p, "blue_crystal", 5)
			local credits = p.credits
			local c = H.docked("abyss_station")
			local reason, sale = Actions.sellItem(p, c, "blue_crystal", 2)
			expect(reason).to.equal("ok")
			expect(sale.count).to.equal(2)
			expect(sale.unitPrice).to.equal(9) -- 7 × 1.3 = 9.1
			expect(p.credits - credits).to.equal(sale.earned)
			expect(p.stats.tradeVolume).to.equal(sale.earned)
			expect(p.cargo.items.blue_crystal).to.equal(3)
			-- the sale moved this server's market
			expect(c.market.pressure.abyss_station.blue_crystal > 0).to.equal(true)
		end)

		it("clamps the count to what the cargo holds and refuses empty", function()
			local p = H.veteran()
			H.load(p, "iron_ore", 2)
			local reason, sale = Actions.sellItem(p, H.docked(), "iron_ore", 50)
			expect(reason).to.equal("ok")
			expect(sale.count).to.equal(2)
			expect((Actions.sellItem(p, H.docked(), "iron_ore", 1))).to.equal("empty")
		end)

		it("never sells contract cargo", function()
			local p = H.veteran()
			p.cargo.items.crate_letter = 2
			p.cargo.used = 2
			expect((Actions.sellItem(p, H.docked(), "crate_letter", 2))).to.equal("contract_cargo")
			expect((Actions.sellAll(p, H.docked()))).to.equal("empty")
			expect(p.cargo.items.crate_letter).to.equal(2)
		end)

		it("sell all sells ores and goods, keeps crates, counts one sell for quests", function()
			local p = H.veteran()
			local c = H.docked()
			H.load(p, "iron_ore", 4, c)
			H.load(p, "blue_crystal", 3, c)
			p.cargo.items.crate_seed = 1
			p.cargo.used += 2
			Actions.refreshDaily(p, c)
			p.quests.ids = { "sell_3", "earn_1500", "mine_10" }
			p.quests.progress = { 0, 0, 0 }
			p.quests.claimed = { false, false, false }
			local reason, total = Actions.sellAll(p, c)
			expect(reason).to.equal("ok")
			expect(total.count).to.equal(7)
			expect(p.cargo.items.crate_seed).to.equal(1)
			expect(p.cargo.used).to.equal(2)
			expect(p.quests.progress[1]).to.equal(1)
			expect(p.quests.progress[2]).to.equal(total.earned)
		end)

		it("friend bonus raises the payout by 10%", function()
			local a, b = H.veteran(), H.veteran()
			H.load(a, "meteor_gold", 1)
			H.load(b, "meteor_gold", 1)
			local _, plain = Actions.sellItem(a, H.docked(), "meteor_gold", 1)
			local _, bonus = Actions.sellItem(b, H.docked(nil, { friendInServer = true }), "meteor_gold", 1)
			expect(bonus.earned).to.equal(math.floor(plain.earned * 1.1 + 0.5))
		end)

		it("records the station's prices as last seen", function()
			local p = H.veteran()
			H.load(p, "iron_ore", 1)
			Actions.sellItem(p, H.docked("sunset_station"), "iron_ore", 1)
			expect(p.lastPrices.sunset_station.iron_ore ~= nil).to.equal(true)
			expect(p.lastPricesAt.sunset_station).to.equal(H.NOW)
		end)
	end)

	describe("Actions: buying goods", function()
		it("buys goods only where they are sold", function()
			local p = H.veteran()
			p.credits = 1000
			expect((Actions.buyGood(p, H.docked("abyss_station"), "supply_tea", 1))).to.equal("not_sold_here")
			expect((Actions.buyGood(p, H.docked(), "iron_ore", 1))).to.equal("unknown_item")
			expect((Actions.buyGood(p, H.ctx(), "supply_tea", 1))).to.equal("not_docked")
		end)

		it("charges the buy price, loads cargo, raises the price and records cost", function()
			local p = H.veteran()
			p.credits = 1000
			local c = H.docked()
			local unit = DynamicMarket.buyPrice(c.market, "anchor_station", "supply_tea")
			local reason, n, cost = Actions.buyGood(p, c, "supply_tea", 5)
			expect(reason).to.equal("ok")
			expect(n).to.equal(5)
			expect(cost >= unit * 5).to.equal(true) -- 1개마다 시세가 오르며 산다
			expect(p.credits).to.equal(1000 - cost)
			expect(p.cargo.items.supply_tea).to.equal(5)
			expect(p.cargoCost.supply_tea).to.equal(cost)
			expect(DynamicMarket.buyPrice(c.market, "anchor_station", "supply_tea") > unit).to.equal(true)
		end)

		it("limits the amount by free cargo space and credits", function()
			local p = H.veteran()
			p.credits = 100000
			local _, n = Actions.buyGood(p, H.docked(), "supply_tea", 200)
			expect(n).to.equal(12) -- 24 capacity / weight 2
			expect((Actions.buyGood(p, H.docked(), "supply_tea", 1))).to.equal("no_space")
			local poor = H.veteran()
			poor.credits = 60
			local _, m = Actions.buyGood(poor, H.docked(), "supply_tea", 10)
			expect(m).to.equal(2)
			local broke = H.veteran()
			expect((Actions.buyGood(broke, H.docked(), "supply_tea", 1))).to.equal("no_credits")
		end)

		it("resold goods count only their profit toward trade volume", function()
			local p = H.veteran()
			p.credits = 1000
			Actions.buyGood(p, H.docked("anchor_station"), "supply_tea", 4)
			local cost = p.cargoCost.supply_tea
			local _, sale = Actions.sellItem(p, H.docked("abyss_station"), "supply_tea", 4)
			expect(sale.earned > cost).to.equal(true) -- the trade route is profitable
			expect(p.stats.tradeVolume).to.equal(sale.earned - cost)
			expect(p.cargoCost.supply_tea).to.equal(nil)
		end)

		it("buying and selling back at the same station always loses money", function()
			local p = H.veteran()
			p.credits = 1000
			local c = H.docked("anchor_station")
			Actions.buyGood(p, c, "supply_tea", 5)
			Actions.sellItem(p, c, "supply_tea", 5)
			expect(p.credits < 1000).to.equal(true)
			expect(p.stats.tradeVolume).to.equal(0)
		end)

		it("partial resale splits the recorded cost", function()
			local p = H.veteran()
			p.credits = 1000
			Actions.buyGood(p, H.docked("sunset_station"), "repair_parts", 4)
			local cost = p.cargoCost.repair_parts
			Actions.sellItem(p, H.docked("anchor_station"), "repair_parts", 1)
			expect(p.cargoCost.repair_parts).to.equal(cost - math.floor(cost / 4 + 0.5))
		end)
	end)
end
