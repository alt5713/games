-- 예시 데이터: 영수증·상품 id·유저 id 는 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local GamePassCache = require(ServerScriptService.Server.Engine.GamePassCache)
	local MockMarketplace = require(ServerStorage.Tests.Mocks.MockMarketplace)
	local Engine = ReplicatedStorage.Shared.Engine
	local Boosts = require(Engine.Monetization.Boosts)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Monetization = require(Game.Config.Monetization)
	local Ships = require(Game.Config.Ships)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local IDS = { fuel_refill = 1001, credits_pack = 1002, market_intel = 1003 }

	-- MonetizationService 와 같은 방식으로 처리기를 만든다(실제 서비스는 Roblox API 가 필요)
	local function setup(saveOk)
		local profile = H.veteran()
		local saves = 0
		local handlers = {}
		for _, product in Monetization.products do
			handlers[product.key] = function(copy)
				return Actions.grantProduct(copy, product.key, H.NOW), nil
			end
		end
		local processor = ReceiptProcessor.new({
			getProfile = function(userId)
				return if userId == 7 then profile else nil
			end,
			save = function()
				saves += 1
				return saveOk == nil or saveOk()
			end,
			productKeyForId = function(productId)
				for key, id in IDS do
					if id == productId then
						return key
					end
				end
				return nil
			end,
			handlers = handlers,
		})
		return processor, profile, function()
			return saves
		end
	end

	local function receipt(purchaseId, product)
		return { PurchaseId = purchaseId, PlayerId = 7, ProductId = IDS[product] }
	end

	describe("ProcessReceipt (single callback, PurchaseId dedupe)", function()
		it("credit pack grants spendable credits that never count toward rankings", function()
			local processor, profile = setup()
			expect(ReceiptProcessor.process(processor, receipt("r1", "credits_pack"))).to.equal(
				"PurchaseGranted"
			)
			expect(profile.credits).to.equal(1500)
			expect(profile.totalEarned).to.equal(0)
			expect(profile.stats.tradeVolume).to.equal(0)
		end)

		it("the same PurchaseId is never granted twice", function()
			local processor, profile = setup()
			ReceiptProcessor.process(processor, receipt("r1", "credits_pack"))
			expect(ReceiptProcessor.process(processor, receipt("r1", "credits_pack"))).to.equal(
				"PurchaseGranted"
			)
			expect(profile.credits).to.equal(1500)
			expect(#profile.receipts).to.equal(1)
		end)

		it("a failed save returns NotProcessedYet and the retry does not double grant", function()
			local ok = false
			local processor, profile = setup(function()
				return ok
			end)
			expect(ReceiptProcessor.process(processor, receipt("r9", "credits_pack"))).to.equal(
				"NotProcessedYet"
			)
			expect(profile.credits).to.equal(1500) -- granted in memory together with the receipt record
			ok = true
			expect(ReceiptProcessor.process(processor, receipt("r9", "credits_pack"))).to.equal(
				"PurchaseGranted"
			)
			expect(profile.credits).to.equal(1500)
		end)

		it("fuel refill fills the current ship's tank", function()
			local processor, profile = setup()
			profile.fuel = 3
			ReceiptProcessor.process(processor, receipt("r2", "fuel_refill"))
			expect(profile.fuel).to.equal(Actions.fuelCapacity(profile))
		end)

		it("market intel adds 30 minutes that stack", function()
			local processor, profile = setup()
			ReceiptProcessor.process(processor, receipt("r3", "market_intel"))
			ReceiptProcessor.process(processor, receipt("r4", "market_intel"))
			expect(Boosts.remaining(profile.boosts, "intel", H.NOW)).to.equal(60 * 60)
			expect(Actions.intelActive(profile, H.NOW)).to.equal(true)
		end)

		it("unknown products and offline players are not processed yet", function()
			local processor, profile = setup()
			expect(ReceiptProcessor.process(processor, { PurchaseId = "x", PlayerId = 7, ProductId = 42 })).to.equal(
				"NotProcessedYet"
			)
			expect(ReceiptProcessor.process(processor, { PurchaseId = "y", PlayerId = 8, ProductId = 1002 })).to.equal(
				"NotProcessedYet"
			)
			expect(profile.credits).to.equal(0)
		end)

		it("a grant that throws leaves the profile untouched", function()
			local processor, profile = setup()
			processor.options.handlers.credits_pack = function(copy)
				copy.credits = 99999
				error("boom")
			end
			expect(ReceiptProcessor.process(processor, receipt("r5", "credits_pack"))).to.equal(
				"NotProcessedYet"
			)
			expect(profile.credits).to.equal(0)
			expect(#profile.receipts).to.equal(0)
		end)
	end)

	describe("Game passes", function()
		it("pass ownership is cached and API failures are retried, not cached", function()
			local market = MockMarketplace.new({ [7] = { [55] = true } })
			local cache = GamePassCache.new({ marketplace = market, attempts = 2 })
			market:failNext(2)
			local owns, known = GamePassCache.owns(cache, 7, 55)
			expect(owns).to.equal(false)
			expect(known).to.equal(false)
			expect((GamePassCache.owns(cache, 7, 55))).to.equal(true)
			local calls = market.calls
			GamePassCache.owns(cache, 7, 55)
			expect(market.calls).to.equal(calls)
		end)

		it("cargo pass changes capacity only; auto route and VIP change no stats", function()
			local p = H.veteran()
			local base = Actions.stats(p, H.ctx())
			local plus = Actions.stats(p, H.ctx({ passes = { cargo_plus = true } }))
			expect(plus.capacity).to.equal(math.floor(base.capacity * 1.5))
			expect(plus.power).to.equal(base.power)
			expect(plus.speed).to.equal(base.speed)
			local other = Actions.stats(p, H.ctx({ passes = { auto_route = true, vip = true } }))
			for key, value in base do
				expect(other[key]).to.equal(value)
			end
			expect(Actions.hasAutoRoute(H.ctx({ passes = { auto_route = true } }))).to.equal(true)
			expect(Actions.hasAutoRoute(H.ctx())).to.equal(false)
		end)

		it("VIP trails need the VIP pass", function()
			local p = H.veteran()
			expect(Actions.setTrail(p, "gold", H.ctx())).to.equal(false)
			expect(Actions.setTrail(p, "gold", H.ctx({ passes = { vip = true } }))).to.equal(true)
			expect(Actions.setTrail(p, "nope", H.ctx({ passes = { vip = true } }))).to.equal(false)
		end)

		it("bought credits cannot skip the ship tree or upgrade caps", function()
			local p = H.veteran()
			p.credits = 1000000
			expect(Actions.buyShip(p, "whale")).to.equal("requires_ship")
			expect(Actions.buyShip(p, "swallow")).to.equal("requires_zone")
			for _ = 1, 10 do
				Actions.buyUpgrade(p, "power")
			end
			expect(p.upgrades.power).to.equal(Ships.byId.sparrow.upgradeCap)
		end)
	end)
end
