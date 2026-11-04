-- 예시 데이터: 이 스펙의 가격·정거장·아이템은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local DynamicMarket = require(Engine.Economy.DynamicMarket)
	local TradeMarket = require(Engine.Extensions.TradeMarket)
	local Seller = require(Engine.Economy.Seller)
	local Cargo = require(Engine.Cargo.Cargo)

	local function config()
		return {
			items = {
				ore = { base = 10, impact = 0.01 },
				gem = { base = 100, impact = 0.05 },
				tea = { base = 30, impact = 0.02 },
			},
			stations = {
				a = { factors = { ore = 1, gem = 1, tea = 0.8 }, sells = { tea = true } },
				b = { factors = { ore = 1.5, gem = 0.9, tea = 1.4 } },
			},
			minMultiplier = 0.5,
			maxMultiplier = 1.6,
			recoveryHalfLife = 100,
			buySpread = 0.2,
		}
	end

	local ORE = { id = "ore", weight = 1 }
	local CRATE = { id = "crate", weight = 2 }

	describe("DynamicMarket", function()
		it("implements the TradeMarket interface and validates its config", function()
			local m = DynamicMarket.new(config())
			expect(TradeMarket.conforms(m)).to.equal(true)
			expect(#DynamicMarket.validate(config())).to.equal(0)
			local bad = config()
			bad.buySpread = 0
			bad.stations.b.sells = { nope = true }
			expect(#DynamicMarket.validate(bad)).to.equal(2)
		end)

		it("prices differ by station factor and untraded items are 0", function()
			local m = DynamicMarket.new(config())
			expect(DynamicMarket.sellPrice(m, "a", "ore")).to.equal(10)
			expect(DynamicMarket.sellPrice(m, "b", "ore")).to.equal(15)
			expect(DynamicMarket.sellPrice(m, "a", "crate")).to.equal(0)
			expect(DynamicMarket.sellPrice(m, "zzz", "ore")).to.equal(0)
		end)

		it("selling lowers the price, buying raises it", function()
			local m = DynamicMarket.new(config())
			m:recordSale("b", "ore", 20)
			expect(DynamicMarket.sellPrice(m, "b", "ore")).to.equal(12) -- 15 × 0.8
			expect(DynamicMarket.trend(m, "b", "ore")).to.equal(-1)
			expect(DynamicMarket.sellPrice(m, "a", "ore")).to.equal(10) -- other station unchanged
			DynamicMarket.recordPurchase(m, "a", "tea", 10)
			expect(DynamicMarket.sellPrice(m, "a", "tea")).to.equal(29) -- 24 × 1.2 = 28.8
			expect(DynamicMarket.trend(m, "a", "tea")).to.equal(1)
		end)

		it("clamps the supply multiplier between min and max", function()
			local m = DynamicMarket.new(config())
			m:recordSale("a", "gem", 1000)
			expect(DynamicMarket.supplyMultiplier(m, "a", "gem")).to.equal(0.5)
			expect(DynamicMarket.sellPrice(m, "a", "gem")).to.equal(50)
			DynamicMarket.recordPurchase(m, "a", "gem", 5000)
			expect(DynamicMarket.supplyMultiplier(m, "a", "gem")).to.equal(1.6)
		end)

		it("recovers toward the base price over time (half-life)", function()
			local m = DynamicMarket.new(config())
			m:recordSale("a", "gem", 4) -- pressure 0.2 → 80
			expect(DynamicMarket.sellPrice(m, "a", "gem")).to.equal(80)
			m:tick(100) -- half-life → 0.1
			expect(DynamicMarket.sellPrice(m, "a", "gem")).to.equal(90)
			m:tick(5000)
			expect(DynamicMarket.sellPrice(m, "a", "gem")).to.equal(100)
			expect(m.pressure.a.gem).to.equal(nil)
		end)

		it("buy price is always above the sell price (no same-station loop)", function()
			local m = DynamicMarket.new(config())
			local buy = DynamicMarket.buyPrice(m, "a", "tea")
			local sell = DynamicMarket.sellPrice(m, "a", "tea")
			expect(buy > sell).to.equal(true)
			expect(DynamicMarket.buyPrice(m, "b", "tea")).to.equal(0) -- b does not sell tea
			expect(DynamicMarket.canBuy(m, "a", "ore")).to.equal(false)
		end)

		it("applies and expires station events", function()
			local m = DynamicMarket.new(config())
			DynamicMarket.setEvent(m, "a", "ore", 1.5, 60, "demand")
			expect(DynamicMarket.sellPrice(m, "a", "ore")).to.equal(15)
			DynamicMarket.setEvent(m, "a", DynamicMarket.ALL, 0.9, 30, "raid")
			expect(DynamicMarket.sellPrice(m, "a", "ore")).to.equal(14) -- 13.5 → 14
			m:tick(31)
			expect(DynamicMarket.sellPrice(m, "a", "ore")).to.equal(15)
			m:tick(30)
			expect(DynamicMarket.sellPrice(m, "a", "ore")).to.equal(10)
			expect(next(DynamicMarket.activeEvents(m, "a"))).to.equal(nil)
		end)

		it("plugs into Seller through the PriceModel wrapper", function()
			local m = DynamicMarket.new(config())
			local model = DynamicMarket.priceModel(m)
			local holder = { credits = 0, totalEarned = 0, cargo = Cargo.new() }
			Cargo.add(holder.cargo, ORE, 100, 10)
			local result = Seller.sellItem(holder, model, { marketId = "b", multiplier = 1 }, ORE, 4)
			expect(result.earned).to.equal(60)
			expect(holder.cargo.items.ore).to.equal(6)
			expect(holder.cargo.used).to.equal(6)
			-- onSold recorded the sale → price dropped
			expect(DynamicMarket.sellPrice(m, "b", "ore") < 15).to.equal(true)
		end)
	end)

	describe("Seller.sellItem / Cargo.remove", function()
		it("never sells more than the cargo holds and keeps other cargo", function()
			local m = DynamicMarket.new(config())
			local model = DynamicMarket.priceModel(m)
			local holder = { credits = 0, totalEarned = 0, cargo = Cargo.new() }
			Cargo.add(holder.cargo, ORE, 100, 3)
			Cargo.add(holder.cargo, CRATE, 100, 2)
			local result = Seller.sellItem(holder, model, { marketId = "a", multiplier = 1 }, ORE, 99)
			expect(result.itemCount).to.equal(3)
			expect(holder.cargo.items.ore).to.equal(nil)
			expect(holder.cargo.items.crate).to.equal(2)
			expect(holder.cargo.used).to.equal(4)
		end)

		it("refuses items the market does not buy without touching cargo", function()
			local m = DynamicMarket.new(config())
			local model = DynamicMarket.priceModel(m)
			local holder = { credits = 0, totalEarned = 0, cargo = Cargo.new() }
			Cargo.add(holder.cargo, CRATE, 100, 2)
			local result = Seller.sellItem(holder, model, { marketId = "a", multiplier = 1 }, CRATE, 2)
			expect(result.earned).to.equal(0)
			expect(holder.cargo.items.crate).to.equal(2)
		end)

		it("Cargo.remove ignores bad counts", function()
			local cargo = Cargo.new()
			Cargo.add(cargo, ORE, 100, 2)
			expect(Cargo.remove(cargo, ORE, -1)).to.equal(0)
			expect(Cargo.remove(cargo, ORE, 0 / 0)).to.equal(0)
			expect(Cargo.remove(cargo, ORE, 1.7)).to.equal(1)
			expect(Cargo.count(cargo, "ore")).to.equal(1)
		end)
	end)
end
