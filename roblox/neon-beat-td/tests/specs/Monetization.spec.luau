return function()
	local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted
	local RETRY = Enum.ProductPurchaseDecision.NotProcessedYet

	local function setup()
		local ds = Mocks.DataStoreService.new()
		local clock = Mocks.Clock.new(5000)
		local ctx = Loader.new()
		local DataService = ctx:server("Services/DataService")
		local ReceiptProcessor = ctx:server("Services/ReceiptProcessor")
		local Config = ctx:shared("Monetization/Config")
		local data = DataService.new({ dataStoreService = ds, jobId = "job", now = clock.now })
		local inGame = { [1] = true }
		local granted = {}
		-- 테스트용 상품 ID 매핑 (실제 Config 의 ID 는 0 플레이스홀더)
		local products = {
			[1001] = Config.productByKey("gems_small"),
			[1002] = Config.productByKey("revive_token"),
			[1003] = Config.productByKey("summon_ticket_10"),
		}
		local receiptStore = ds:GetDataStore(ReceiptProcessor.STORE_NAME)
		local processor = ReceiptProcessor.new({
			data = data,
			receiptStore = receiptStore,
			isPlayerInGame = function(uid)
				return inGame[uid] == true
			end,
			now = clock.now,
			productById = function(id)
				return products[id]
			end,
			onGranted = function(uid, product)
				table.insert(granted, { uid = uid, key = product.key })
			end,
		})
		data:load(1)
		return processor, data, ds, inGame, granted, receiptStore
	end

	local function receipt(purchaseId, productId, userId)
		return {
			PlayerId = userId or 1,
			ProductId = productId or 1001,
			PurchaseId = purchaseId,
			CurrencySpent = 49,
		}
	end

	describe("ReceiptProcessor", function()
		it("grants a product once and records the receipt", function()
			local p, data, _, _, granted, store = setup()
			local before = data:get(1).gems
			expect(p:process(receipt("A1"))).to.equal(GRANTED)
			expect(data:get(1).gems).to.equal(before + 100)
			expect(#granted).to.equal(1)
			expect(store.data["A1"]).to.be.ok()
			expect(table.find(data:get(1).purchaseHistory, "A1") ~= nil).to.equal(true)
		end)

		it("never grants the same PurchaseId twice (same server)", function()
			local p, data = setup()
			p:process(receipt("A1"))
			local after = data:get(1).gems
			expect(p:process(receipt("A1"))).to.equal(GRANTED)
			expect(data:get(1).gems).to.equal(after)
		end)

		it("never grants when another server already recorded it", function()
			local p, data, _, _, _, store = setup()
			store.data["B7"] = { userId = 1, productId = 1001, time = 1 }
			local before = data:get(1).gems
			expect(p:process(receipt("B7"))).to.equal(GRANTED)
			expect(data:get(1).gems).to.equal(before)
		end)

		it("profile record prevents double grant when the global write failed", function()
			local p, data, _, _, _, store = setup()
			p:process(receipt("C3"))
			store.data["C3"] = nil -- 전역 기록 유실 시뮬레이션
			local after = data:get(1).gems
			expect(p:process(receipt("C3"))).to.equal(GRANTED)
			expect(data:get(1).gems).to.equal(after)
			expect(store.data["C3"]).to.be.ok() -- 다시 기록됨
		end)

		it("returns NotProcessedYet when the player is not in this server", function()
			local p, _, _, inGame = setup()
			inGame[1] = nil
			expect(p:process(receipt("D1"))).to.equal(RETRY)
		end)

		it("returns NotProcessedYet when the profile is not loaded", function()
			local p, _, _, inGame = setup()
			inGame[2] = true
			expect(p:process(receipt("D2", 1001, 2))).to.equal(RETRY)
		end)

		it("rolls back and retries when the save fails, then grants exactly once", function()
			local p, data = setup()
			local before = data:get(1).gems
			-- 저장 단계만 실패시키기 위해 save 를 교체
			local origSave = data.save
			data.save = function()
				return false, "datastore_error"
			end
			expect(p:process(receipt("E5"))).to.equal(RETRY)
			expect(data:get(1).gems).to.equal(before)
			expect(table.find(data:get(1).purchaseHistory, "E5")).to.equal(nil)
			data.save = origSave
			expect(p:process(receipt("E5"))).to.equal(GRANTED)
			expect(data:get(1).gems).to.equal(before + 100)
		end)

		it("returns NotProcessedYet when the receipt store is unavailable", function()
			local p, data, ds = setup()
			local before = data:get(1).gems
			ds.failNext = 1
			expect(p:process(receipt("F1"))).to.equal(RETRY)
			expect(data:get(1).gems).to.equal(before)
		end)

		it("does not grant unknown products or malformed receipts", function()
			local p, data = setup()
			local before = data:get(1).gems
			expect(p:process(receipt("G1", 9999))).to.equal(RETRY)
			expect(p:process({ PlayerId = "1", ProductId = 1001, PurchaseId = "G2" })).to.equal(RETRY)
			expect(p:process({ PlayerId = 1, ProductId = 1001, PurchaseId = "" })).to.equal(RETRY)
			expect(p:process(nil)).to.equal(RETRY)
			expect(data:get(1).gems).to.equal(before)
		end)

		it("rejects concurrent processing of the same PurchaseId", function()
			local p = setup()
			p.inFlight["H1"] = true
			expect(p:process(receipt("H1"))).to.equal(RETRY)
		end)

		it("grants consumables: revive tokens and summon tickets", function()
			local p, data = setup()
			p:process(receipt("I1", 1002))
			p:process(receipt("I2", 1003))
			expect(data:get(1).reviveTokens).to.equal(1)
			expect(data:get(1).summonTickets).to.equal(10)
		end)
	end)

	describe("MonetizationService", function()
		local function svcSetup()
			local ctx = Loader.new()
			local Config = ctx:shared("Monetization/Config")
			local MonetizationService = ctx:server("Services/MonetizationService")
			-- 테스트용으로 패스 ID 설정
			Config.passByKey("speed2x").id = 501
			Config.passByKey("gems2x").id = 503
			local market = Mocks.MarketplaceService.new()
			local players = Mocks.Players.new()
			local changes = {}
			local processed = {}
			local svc = MonetizationService.new({
				marketplace = market,
				players = players,
				processor = {
					process = function(_, r)
						table.insert(processed, r)
						return "decision"
					end,
				},
				onChanged = function(player, reason)
					table.insert(changes, { player = player, reason = reason })
				end,
			})
			return svc, market, players, changes, processed, MonetizationService, Config
		end

		it("caches pass ownership on join", function()
			local svc, market, players = svcSetup()
			market.owned["1:501"] = true
			svc:start()
			local p = players:add(Mocks.Players.newPlayer(1))
			expect(svc:owns(p, "speed2x")).to.equal(true)
			expect(svc:owns(p, "gems2x")).to.equal(false)
			local calls = market.ownCalls
			svc:owns(p, "speed2x")
			expect(market.ownCalls).to.equal(calls) -- 캐시 사용
		end)

		it("treats ownership lookup failures as not owned", function()
			local svc, market, players = svcSetup()
			market.failOwnership = true
			svc:start()
			local p = players:add(Mocks.Players.newPlayer(1))
			expect(svc:owns(p, "speed2x")).to.equal(false)
		end)

		it("updates the cache when a pass purchase finishes", function()
			local svc, market, players, changes = svcSetup()
			svc:start()
			local p = players:add(Mocks.Players.newPlayer(1))
			market.PromptGamePassPurchaseFinished:Fire(p, 501, false)
			expect(svc:owns(p, "speed2x")).to.equal(false)
			market.PromptGamePassPurchaseFinished:Fire(p, 501, true)
			expect(svc:owns(p, "speed2x")).to.equal(true)
			expect(changes[#changes].reason).to.equal("pass:speed2x")
		end)

		it("registers ProcessReceipt exactly once", function()
			local svc, market, _, _, processed = svcSetup()
			svc:start()
			expect(market.ProcessReceipt({ PurchaseId = "x" })).to.equal("decision")
			expect(#processed).to.equal(1)
			expect(function()
				svc:start()
			end).to.throw("already registered")
		end)

		it("validates purchase prompts", function()
			local svc, market, players = svcSetup()
			svc:start()
			local p = players:add(Mocks.Players.newPlayer(1))
			expect(svc:prompt(p, "pass", "speed2x")).to.equal(true)
			expect(market.prompts[1].id).to.equal(501)
			expect(select(2, svc:prompt(p, "pass", "extraSlots"))).to.equal("not_configured")
			expect(select(2, svc:prompt(p, "product", "gems_small"))).to.equal("not_configured")
			expect(select(2, svc:prompt(p, "pass", "nope"))).to.equal("bad_key")
			expect(select(2, svc:prompt(p, "hack", "x"))).to.equal("bad_kind")
			expect(select(2, svc:prompt(p, "pass", 5))).to.equal("bad_key")
		end)

		it("detects Premium and applies the small gem bonus", function()
			local svc, market, players, changes = svcSetup()
			svc:start()
			local normal = players:add(Mocks.Players.newPlayer(1))
			local premium =
				players:add(Mocks.Players.newPlayer(2, { MembershipType = Enum.MembershipType.Premium }))
			expect(svc:isPremium(normal)).to.equal(false)
			expect(svc:isPremium(premium)).to.equal(true)
			expect(svc:applyGemBonuses(normal, 100)).to.equal(100)
			expect(svc:applyGemBonuses(premium, 100)).to.equal(110)
			expect(svc:prompt(normal, "premium")).to.equal(true)
			expect(market.prompts[#market.prompts].kind).to.equal("premium")
			expect(select(2, svc:prompt(premium, "premium"))).to.equal("already_premium")
			players.PlayerMembershipChanged:Fire(normal)
			expect(changes[#changes].reason).to.equal("membership")
		end)

		it("stacks 2x gems pass with Premium", function()
			local svc, market, players = svcSetup()
			market.owned["2:503"] = true
			svc:start()
			local p =
				players:add(Mocks.Players.newPlayer(2, { MembershipType = Enum.MembershipType.Premium }))
			expect(svc:applyGemBonuses(p, 60)).to.equal(132)
		end)
	end)

	describe("Monetization Config", function()
		local Config = Loader.new():shared("Monetization/Config")
		it("ships with placeholder ids (0) to be filled in Creator Hub", function()
			for _, p in Config.passes do
				expect(p.id).to.equal(0)
			end
			for _, p in Config.products do
				expect(p.id).to.equal(0)
			end
		end)
		it("keys are unique and prices positive", function()
			local seen = {}
			for _, list in { Config.passes, Config.products } do
				for _, p in list do
					expect(seen[p.key]).to.equal(nil)
					seen[p.key] = true
					expect(p.price > 0).to.equal(true)
				end
			end
		end)
		it("placeholder id 0 never matches a lookup", function()
			expect(Config.productById(0)).to.equal(nil)
			expect(Config.passById(0)).to.equal(nil)
		end)
		it("every pass/product has localized names", function()
			local Strings = Loader.new():shared("Localization/Strings")
			for _, p in Config.passes do
				expect(Strings.tables.ko[p.nameKey] ~= nil and Strings.tables.en[p.descKey] ~= nil).to.equal(
					true
				)
			end
			for _, p in Config.products do
				expect(Strings.tables.ko[p.nameKey] ~= nil).to.equal(true)
			end
		end)
	end)
end
