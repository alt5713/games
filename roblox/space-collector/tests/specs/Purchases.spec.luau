return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local GamePassCache = require(ServerScriptService.Server.Engine.GamePassCache)
	local MockMarketplace = require(ServerStorage.Tests.Mocks.MockMarketplace)
	local Benefits = require(ReplicatedStorage.Shared.Engine.Monetization.Benefits)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Monetization = require(Game.Config.Monetization)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)

	-- 실제 서버와 같은 방식으로 상품 핸들러를 만든다(예시 id: 101..103).
	local function setup()
		local env = { profiles = { [1] = ProfileTemplate.new() }, saves = 0, saveOk = true }
		local idToKey = {}
		local handlers = {}
		for index, product in Monetization.products do
			idToKey[100 + index] = product.key
			handlers[product.key] = function(profile)
				return Actions.grantProduct(profile, product.key, 1000)
			end
		end
		env.processor = ReceiptProcessor.new({
			getProfile = function(userId)
				return env.profiles[userId]
			end,
			save = function()
				env.saves += 1
				return env.saveOk
			end,
			productKeyForId = function(id)
				return idToKey[id]
			end,
			handlers = handlers,
		})
		return env
	end

	local function receipt(id, productId)
		return { PurchaseId = id, PlayerId = 1, ProductId = productId }
	end

	describe("Receipt processing with game products", function()
		it("grants a credit pack exactly once per PurchaseId", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("P1", 102))).to.equal("PurchaseGranted")
			expect(ReceiptProcessor.process(env.processor, receipt("P1", 102))).to.equal("PurchaseGranted")
			expect(env.profiles[1].credits).to.equal(1000)
			expect(env.profiles[1].totalEarned).to.equal(0)
		end)

		it("grants a boost", function()
			local env = setup()
			ReceiptProcessor.process(env.processor, receipt("B1", 101))
			expect(env.profiles[1].boosts.suction).to.equal(1000 + 1800)
		end)

		it("keeps the grant in memory when saving fails and does not double-grant on retry", function()
			local env = setup()
			env.saveOk = false
			expect(ReceiptProcessor.process(env.processor, receipt("L1", 103))).to.equal("NotProcessedYet")
			expect(env.profiles[1].credits).to.equal(5000)
			env.saveOk = true
			expect(ReceiptProcessor.process(env.processor, receipt("L1", 103))).to.equal("PurchaseGranted")
			expect(env.profiles[1].credits).to.equal(5000)
		end)

		it("waits when the player is not loaded and rejects unknown products", function()
			local env = setup()
			expect(
				ReceiptProcessor.process(env.processor, { PurchaseId = "X", PlayerId = 99, ProductId = 101 })
			).to.equal("NotProcessedYet")
			expect(ReceiptProcessor.process(env.processor, receipt("Y", 999))).to.equal("NotProcessedYet")
			expect(#env.profiles[1].receipts).to.equal(0)
		end)
	end)

	describe("Monetization config", function()
		it("has 3 passes and 3 products with example prices", function()
			expect(#Monetization.passes).to.equal(3)
			expect(#Monetization.products).to.equal(3)
			for _, item in Monetization.passes do
				expect(item.examplePriceRobux > 0).to.equal(true)
			end
			for _, item in Monetization.products do
				expect(item.examplePriceRobux > 0).to.equal(true)
			end
		end)

		it("pass effects use only allowed fields (no paid sell multipliers)", function()
			expect(#Benefits.validateEffects(Monetization.passEffects)).to.equal(0)
			expect(#Benefits.validateEffects({ cheat = { sellMultiplier = 3 } })).to.equal(1)
		end)

		it("no paid random items: products grant fixed amounts only", function()
			for _, product in Monetization.products do
				for field in product do
					expect(field:lower():find("odds") == nil and field:lower():find("random") == nil).to.equal(
						true
					)
				end
				expect(product.credits ~= nil or product.boostKind ~= nil).to.equal(true)
			end
		end)
	end)

	describe("GamePassCache", function()
		it("caches ownership and retries failures", function()
			local market = MockMarketplace.new({ [1] = { [55] = true } })
			local cache = GamePassCache.new({ marketplace = market })
			market:failNext(1)
			local owns, known = GamePassCache.owns(cache, 1, 55)
			expect(owns).to.equal(true)
			expect(known).to.equal(true)
			GamePassCache.owns(cache, 1, 55)
			expect(market.calls).to.equal(2)
			expect(GamePassCache.owns(cache, 1, 0)).to.equal(false)
		end)
	end)
end
