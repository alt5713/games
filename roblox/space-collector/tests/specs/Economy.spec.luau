return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Wallet = require(Engine.Economy.Wallet)
	local Cargo = require(Engine.Cargo.Cargo)
	local PriceModel = require(Engine.Economy.PriceModel)
	local Seller = require(Engine.Economy.Seller)
	local Items = require(ReplicatedStorage.Shared.Game.Config.Items)

	describe("Wallet", function()
		it("earns and spends valid integer amounts", function()
			local h = { credits = 0, totalEarned = 0 }
			expect(Wallet.earn(h, 100)).to.equal(100)
			expect(Wallet.spend(h, 40)).to.equal(true)
			expect(h.credits).to.equal(60)
			expect(h.totalEarned).to.equal(100)
		end)

		it("rejects negative, fractional, NaN and infinite amounts", function()
			local h = { credits = 10, totalEarned = 10 }
			for _, bad in { -1, 0.5, 0 / 0, math.huge } do
				expect(Wallet.earn(h, bad)).to.equal(0)
				expect(Wallet.spend(h, bad)).to.equal(false)
			end
			expect(h.credits).to.equal(10)
		end)

		it("never goes below zero", function()
			local h = { credits = 5, totalEarned = 5 }
			expect(Wallet.spend(h, 6)).to.equal(false)
			expect(h.credits).to.equal(5)
		end)

		it("caps at MAX_CREDITS", function()
			local h = { credits = Wallet.MAX_CREDITS - 5, totalEarned = 0 }
			expect(Wallet.earn(h, 100)).to.equal(5)
			expect(h.credits).to.equal(Wallet.MAX_CREDITS)
		end)

		it("grant adds credits without counting toward totalEarned", function()
			local h = { credits = 0, totalEarned = 0 }
			expect(Wallet.grant(h, 1000)).to.equal(1000)
			expect(h.credits).to.equal(1000)
			expect(h.totalEarned).to.equal(0)
		end)
	end)

	describe("Cargo", function()
		local dust = Items.byId.stardust
		local can = Items.byId.scrap_can

		it("adds items until capacity", function()
			local c = Cargo.new()
			for _ = 1, 3 do
				expect(Cargo.add(c, dust, 3)).to.equal(true)
			end
			expect(Cargo.add(c, dust, 3)).to.equal(false)
			expect(c.used).to.equal(3)
			expect(c.items.stardust).to.equal(3)
		end)

		it("respects item weight", function()
			local c = Cargo.new()
			expect(Cargo.add(c, can, 3)).to.equal(true) -- weight 2
			expect(Cargo.add(c, can, 3)).to.equal(false)
			expect(Cargo.isFull(c, 3, 1)).to.equal(false)
			expect(Cargo.add(c, dust, 3)).to.equal(true)
			expect(Cargo.isFull(c, 3, 1)).to.equal(true)
		end)

		it("clears and returns contents", function()
			local c = Cargo.new()
			Cargo.add(c, dust, 10, 4)
			local sold = Cargo.clear(c)
			expect(sold.stardust).to.equal(4)
			expect(c.used).to.equal(0)
			expect(next(c.items)).to.equal(nil)
		end)

		it("normalizes unknown items and bad counts", function()
			local c = { items = { stardust = 3, hacked = 99, scrap_can = -2 }, used = 0 }
			Cargo.normalize(c, Items.byId)
			expect(c.items.hacked).to.equal(nil)
			expect(c.items.scrap_can).to.equal(nil)
			expect(c.used).to.equal(3)
		end)
	end)

	describe("Seller", function()
		it("sells all cargo at fixed prices with multiplier", function()
			local h = { credits = 0, totalEarned = 0, cargo = Cargo.new() }
			Cargo.add(h.cargo, Items.byId.stardust, 100, 10) -- 2 each
			Cargo.add(h.cargo, Items.byId.scrap_can, 100, 2) -- 10 each
			local model = PriceModel.fixed(Items.byId)
			expect(Seller.quote(h.cargo, model, { multiplier = 1 })).to.equal(40)
			local result = Seller.sellAll(h, model, { multiplier = 1.5 })
			expect(result.earned).to.equal(3 * 10 + 15 * 2)
			expect(result.itemCount).to.equal(12)
			expect(h.credits).to.equal(60)
			expect(h.cargo.used).to.equal(0)
		end)

		it("does nothing on empty cargo", function()
			local h = { credits = 0, totalEarned = 0, cargo = Cargo.new() }
			local result = Seller.sellAll(h, PriceModel.fixed(Items.byId), { multiplier = 1 })
			expect(result.earned).to.equal(0)
		end)

		it("cannot be double-sold", function()
			local h = { credits = 0, totalEarned = 0, cargo = Cargo.new() }
			Cargo.add(h.cargo, Items.byId.stardust, 100, 5)
			local model = PriceModel.fixed(Items.byId)
			Seller.sellAll(h, model, { multiplier = 1 })
			Seller.sellAll(h, model, { multiplier = 1 })
			expect(h.credits).to.equal(10)
		end)

		it("calls onSold on custom price models", function()
			local calls = 0
			local model = {
				unitPrice = function()
					return 7
				end,
				onSold = function(_self, _itemId, count)
					calls += count
				end,
			}
			expect(PriceModel.conforms(model)).to.equal(true)
			local h = { credits = 0, totalEarned = 0, cargo = Cargo.new() }
			Cargo.add(h.cargo, Items.byId.stardust, 100, 3)
			local result = Seller.sellAll(h, model, { multiplier = 1 })
			expect(result.earned).to.equal(21)
			expect(calls).to.equal(3)
		end)
	end)
end
