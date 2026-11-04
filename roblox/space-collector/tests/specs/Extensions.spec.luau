return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local MiningNode = require(Engine.Extensions.MiningNode)
	local TradeMarket = require(Engine.Extensions.TradeMarket)
	local RaidHooks = require(Engine.Extensions.RaidHooks)
	local PriceModel = require(Engine.Economy.PriceModel)

	local function request(overrides)
		local r = {
			attackerId = 1,
			defenderId = 2,
			zoneId = "red",
			attackerConsented = true,
			defenderConsented = true,
			levelGap = 0,
		}
		for k, v in overrides or {} do
			r[k] = v
		end
		return r
	end

	describe("MiningNode (C extension interface)", function()
		afterEach(function()
			MiningNode._clear()
		end)

		it("validates node definitions", function()
			local good = {
				id = "rock",
				hardness = 2,
				pressureWindow = { 0.6, 0.8 },
				yields = { { itemId = "stardust", min = 1, max = 3 } },
				respawnSeconds = 30,
			}
			expect((MiningNode.validate(good))).to.equal(true)
			local bad = table.clone(good)
			bad.pressureWindow = { 0.9, 0.2 }
			expect((MiningNode.validate(bad))).to.equal(false)
			MiningNode.register(good)
			expect(MiningNode.get("rock").hardness).to.equal(2)
			expect(function()
				MiningNode.register(good)
			end).to.throw()
		end)

		it("is empty in game A", function()
			expect(next(MiningNode.all())).to.equal(nil)
		end)

		it("checks breaker implementations", function()
			expect(MiningNode.conformsBreaker({ tryBreak = function() end })).to.equal(true)
			expect(MiningNode.conformsBreaker({})).to.equal(false)
		end)
	end)

	describe("TradeMarket (C extension interface)", function()
		it("wraps a market into a PriceModel", function()
			local sold = {}
			local market = {
				quote = function(_self, marketId, _itemId)
					return if marketId == "red" then 20 else 10
				end,
				recordSale = function(_self, marketId, itemId, count)
					table.insert(sold, marketId .. ":" .. itemId .. ":" .. count)
				end,
				tick = function() end,
			}
			expect(TradeMarket.conforms(market)).to.equal(true)
			local model = TradeMarket.toPriceModel(market)
			expect(PriceModel.conforms(model)).to.equal(true)
			expect(model:unitPrice("ore", { marketId = "red", multiplier = 1 })).to.equal(20)
			expect(model:unitPrice("ore", { multiplier = 1.5 })).to.equal(15)
			model:onSold("ore", 3, { marketId = "red", multiplier = 1 })
			expect(sold[1]).to.equal("red:ore:3")
		end)

		it("rejects incomplete markets", function()
			expect(function()
				TradeMarket.toPriceModel({ quote = function() end } :: any)
			end).to.throw()
		end)
	end)

	describe("RaidHooks (PvE only)", function()
		afterEach(function()
			RaidHooks._reset()
		end)

		it("denies every raid by default", function()
			local ok, reason = RaidHooks.canRaid(request())
			expect(ok).to.equal(false)
			expect(reason).to.equal("pve_only")
		end)

		it("always requires both players' consent", function()
			RaidHooks.setPolicy({
				name = "test",
				maxLossRatio = 0.3,
				canRaid = function()
					return true, "ok"
				end,
			})
			local ok, reason = RaidHooks.canRaid(request({ defenderConsented = false }))
			expect(ok).to.equal(false)
			expect(reason).to.equal("no_consent")
		end)

		it("rejects policies that allow losing more than 30%", function()
			expect(function()
				RaidHooks.setPolicy({
					name = "greedy",
					maxLossRatio = 0.5,
					canRaid = function()
						return true, "ok"
					end,
				})
			end).to.throw()
			expect(RaidHooks.getPolicy().name).to.equal("disabled")
		end)
	end)
end
