-- Phase 5: 수익화 정책(편의·외형 위주, 페이투윈·유료 가챠 금지, 가격은 예시 데이터)과
-- MarketplaceService.ProcessReceipt 멱등 처리(실제 저장 계층: SessionStore + SessionRegistry + MockDataStore).
-- 상품 id·PurchaseId·유저 id 는 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local Server = ServerScriptService.Server
	local ReceiptProcessor = require(Server.Engine.ReceiptProcessor)
	local SessionStore = require(Server.Engine.SessionStore)
	local SessionRegistry = require(Server.Engine.SessionRegistry)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)
	local Benefits = require(ReplicatedStorage.Shared.Engine.Monetization.Benefits)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Monetization = require(Game.Config.Monetization)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local Remotes = require(Game.Net.Remotes)

	local NOW = 1800000000
	local SMALL = Monetization.productByKey.credits_small.credits :: number

	--[[
		MonetizationService.init 과 같은 배선: 상품 id 는 예시로 900+순번을 붙인다.
		서버 한 대 = SessionStore(jobId) + SessionRegistry. 플레이어는 userId 로 구분한다.
	]]
	local function makeServer(ds, jobId)
		local server = { online = {} }
		server.store = SessionStore.new({
			store = ds,
			jobId = jobId,
			now = os.time,
			forceLoadAfter = 1,
			loadAttempts = 2,
		})
		server.registry = SessionRegistry.new({ store = server.store })
		local products = {}
		for index, product in Monetization.products do
			table.insert(products, { key = product.key, id = 900 + index })
		end
		server.processor = ReceiptProcessor.forProducts({
			products = products,
			grant = function(copy, key)
				return Actions.grantProduct(copy, key, NOW)
			end,
			getProfile = function(userId)
				return if server.online[userId] then SessionRegistry.get(server.registry, userId) else nil
			end,
			save = function(userId)
				return server.online[userId] == true and SessionRegistry.save(server.registry, userId)
			end,
		})
		function server.join(userId)
			local session = SessionStore.load(
				server.store,
				"player_" .. userId,
				ProfileTemplate.new,
				ProfileMigrations.prepare
			)
			assert(session, "load failed")
			SessionRegistry.add(server.registry, userId, session)
			server.online[userId] = true
			return session.data
		end
		function server.leave(userId)
			server.online[userId] = nil
			SessionRegistry.release(server.registry, userId)
		end
		function server.receipt(purchaseId, userId, productIndex)
			return ReceiptProcessor.process(
				server.processor,
				{ PurchaseId = purchaseId, PlayerId = userId, ProductId = 900 + (productIndex or 2) }
			)
		end
		return server
	end

	local function stored(ds, userId)
		return ds.data["player_" .. userId].data
	end

	describe("ProcessReceipt idempotency (end to end)", function()
		it("the same PurchaseId delivered twice grants once and is saved with the grant", function()
			local ds = MockDataStore.new()
			local server = makeServer(ds, "A")
			local profile = server.join(1)
			expect(server.receipt("P1", 1)).to.equal("PurchaseGranted")
			expect(server.receipt("P1", 1)).to.equal("PurchaseGranted")
			expect(profile.credits).to.equal(SMALL)
			expect(stored(ds, 1).credits).to.equal(SMALL)
			expect(stored(ds, 1).receipts[1]).to.equal("P1")
		end)

		it("a failed save answers NotProcessedYet; Roblox's retry grants without doubling", function()
			local ds = MockDataStore.new()
			local server = makeServer(ds, "A")
			local profile = server.join(1)
			ds:failNext(3) -- 저장 3번 모두 실패
			expect(server.receipt("P2", 1)).to.equal("NotProcessedYet")
			expect(profile.credits).to.equal(SMALL) -- 메모리에는 지급+기록이 함께 남음
			expect(server.receipt("P2", 1)).to.equal("PurchaseGranted")
			expect(profile.credits).to.equal(SMALL)
			expect(stored(ds, 1).credits).to.equal(SMALL)
		end)

		it("waits while the player is not loaded, then grants once after they join", function()
			local ds = MockDataStore.new()
			local server = makeServer(ds, "A")
			expect(server.receipt("P3", 1)).to.equal("NotProcessedYet")
			local profile = server.join(1)
			expect(server.receipt("P3", 1)).to.equal("PurchaseGranted")
			expect(profile.credits).to.equal(SMALL)
		end)

		it("a retry on another server after a lost response does not grant again", function()
			local ds = MockDataStore.new()
			local a = makeServer(ds, "A")
			a.join(1)
			expect(a.receipt("P4", 1)).to.equal("PurchaseGranted") -- 응답이 Roblox 에 못 갔다고 가정
			a.leave(1)
			local b = makeServer(ds, "B")
			local profile = b.join(1)
			expect(b.receipt("P4", 1)).to.equal("PurchaseGranted")
			expect(profile.credits).to.equal(SMALL)
		end)

		it("a server crash after granting keeps the grant (saved before answering)", function()
			local ds = MockDataStore.new()
			local a = makeServer(ds, "A")
			a.join(1)
			expect(a.receipt("P5", 1)).to.equal("PurchaseGranted")
			-- 서버 A 가 해제 없이 죽음 → B 는 잠금을 넘겨받는다
			local b = makeServer(ds, "B")
			local profile = b.join(1)
			expect(profile.credits).to.equal(SMALL)
			expect(b.receipt("P5", 1)).to.equal("PurchaseGranted")
			expect(profile.credits).to.equal(SMALL)
		end)

		it("a receipt during leave is deferred and granted once on rejoin", function()
			local ds = MockDataStore.new()
			local server = makeServer(ds, "A")
			server.join(1)
			server.leave(1)
			expect(server.receipt("P6", 1)).to.equal("NotProcessedYet")
			local profile = server.join(1)
			expect(server.receipt("P6", 1)).to.equal("PurchaseGranted")
			expect(server.receipt("P6", 1)).to.equal("PurchaseGranted")
			expect(profile.credits).to.equal(SMALL)
		end)

		it("different purchases of the same product both grant", function()
			local ds = MockDataStore.new()
			local server = makeServer(ds, "A")
			local profile = server.join(1)
			server.receipt("P7", 1)
			server.receipt("P8", 1)
			expect(profile.credits).to.equal(SMALL * 2)
			expect(#stored(ds, 1).receipts).to.equal(2)
		end)

		it("unknown or not-yet-created products are never granted", function()
			local ds = MockDataStore.new()
			local server = makeServer(ds, "A")
			local profile = server.join(1)
			expect(
				ReceiptProcessor.process(server.processor, { PurchaseId = "X", PlayerId = 1, ProductId = 0 })
			).to.equal("NotProcessedYet")
			expect(profile.credits).to.equal(0)
			local real = ReceiptProcessor.forProducts({
				products = Monetization.products :: any, -- 지금 id 는 모두 0(아직 없음)
				grant = function()
					return true
				end,
				getProfile = function()
					return profile
				end,
				save = function()
					return true
				end,
			})
			for _, product in Monetization.products do
				expect(
					ReceiptProcessor.process(real, { PurchaseId = "Z", PlayerId = 1, ProductId = product.id })
				).to.equal("NotProcessedYet")
			end
		end)
	end)

	describe("Monetization policy (convenience and cosmetics, no pay-to-win)", function()
		it("sells only cosmetic, convenience or time-saving items, all marked as example data", function()
			local allowed = { cosmetic = true, convenience = true, timesaver = true }
			expect(Monetization.PRICES_ARE_EXAMPLES).to.equal(true)
			for _, list in { Monetization.passes, Monetization.products } do
				for _, entry in list do
					expect(allowed[entry.kind]).to.equal(true)
					expect(entry.example).to.equal(true)
					expect(entry.examplePriceRobux > 0).to.equal(true)
				end
			end
		end)

		it("no pass sells sell prices, power, speed, radius, luck or drop chances", function()
			expect(#Benefits.validateEffects(Monetization.passEffects)).to.equal(0)
			for field in Benefits.FORBIDDEN do
				expect(#Benefits.validateEffects({ bad = { [field] = 2 } }, { [field] = true }) > 0).to.equal(
					true
				)
			end
		end)

		it("no paid randomness: every product grants a fixed, known amount", function()
			for _, product in Monetization.products do
				local a, b = ProfileTemplate.new(), ProfileTemplate.new()
				Actions.grantProduct(a, product.key, NOW)
				Actions.grantProduct(b, product.key, NOW)
				expect(a.credits).to.equal(b.credits)
				expect(a.boosts[product.boostKind or "none"]).to.equal(b.boosts[product.boostKind or "none"])
				expect(product.credits ~= nil or product.boostKind ~= nil).to.equal(true)
			end
		end)

		it("bought credits never enter the leaderboard (totalEarned)", function()
			local p = ProfileTemplate.new()
			Actions.grantProduct(p, "credits_large", NOW)
			expect(p.totalEarned).to.equal(0)
		end)

		it("paying cannot skip the ship tree or the upgrade caps", function()
			local p = ProfileTemplate.new()
			for _ = 1, 50 do
				Actions.grantProduct(p, "credits_large", NOW)
			end
			p.tutorial.done = true
			expect(Actions.buyShip(p, "bear")).to.equal("requires_ship")
			for _ = 1, 10 do
				Actions.buyUpgrade(p, "radius")
			end
			expect(p.upgrades.radius).to.equal(Actions.ship(p).upgradeCap)
			expect(Actions.unlockZone(p, "frost")).to.equal("requires_ship")
		end)

		it("the VIP pass changes looks only (same stats with or without it)", function()
			local p = ProfileTemplate.new()
			local plain = Actions.stats(p, { now = NOW, passes = {} })
			local vip = Actions.stats(p, { now = NOW, passes = { vip = true } })
			for key, value in plain do
				expect(vip[key]).to.equal(value)
			end
		end)

		it("auto-sell pays the normal price of the current planet (no bonus)", function()
			local p = ProfileTemplate.new()
			for _ = 1, 10 do
				Actions.collect(p, "stardust", { now = NOW, passes = {} })
			end
			local quote = Actions.quote(p, { now = NOW, passes = {} }, "meadow")
			local _, sale = Actions.sell(p, { now = NOW, passes = { auto_sell = true } }, true)
			expect(sale.earned).to.equal(quote)
		end)

		it("purchase prompts are only reachable for listed keys", function()
			local rule = Remotes.Rules.PromptPurchase
			for _, list in { Monetization.passes, Monetization.products } do
				for _, entry in list do
					expect((rule.args[1](entry.key))).to.equal(true)
				end
			end
			expect((rule.args[1]("free_credits"))).to.equal(false)
		end)
	end)
end
