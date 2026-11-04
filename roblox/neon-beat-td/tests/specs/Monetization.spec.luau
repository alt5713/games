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
			[1001] = Config.productByKey("confetti_10"),
			[1002] = Config.productByKey("glow_mint"),
			[1003] = Config.productByKey("tip_small"),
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
			local before = data:get(1).charges.confetti
			expect(p:process(receipt("A1"))).to.equal(GRANTED)
			expect(data:get(1).charges.confetti).to.equal(before + 10)
			expect(#granted).to.equal(1)
			expect(store.data["A1"]).to.be.ok()
			expect(table.find(data:get(1).purchaseHistory, "A1") ~= nil).to.equal(true)
		end)

		it("never grants the same PurchaseId twice (same server)", function()
			local p, data = setup()
			p:process(receipt("A1"))
			local after = data:get(1).charges.confetti
			expect(p:process(receipt("A1"))).to.equal(GRANTED)
			expect(data:get(1).charges.confetti).to.equal(after)
		end)

		it("never grants when another server already recorded it", function()
			local p, data, _, _, _, store = setup()
			store.data["B7"] = { userId = 1, productId = 1001, time = 1 }
			local before = data:get(1).charges.confetti
			expect(p:process(receipt("B7"))).to.equal(GRANTED)
			expect(data:get(1).charges.confetti).to.equal(before)
		end)

		it("profile record prevents double grant when the global write failed", function()
			local p, data, _, _, _, store = setup()
			p:process(receipt("C3"))
			store.data["C3"] = nil -- 전역 기록 유실 시뮬레이션
			local after = data:get(1).charges.confetti
			expect(p:process(receipt("C3"))).to.equal(GRANTED)
			expect(data:get(1).charges.confetti).to.equal(after)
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
			local before = data:get(1).charges.confetti
			-- 저장 단계만 실패시키기 위해 save 를 교체
			local origSave = data.save
			data.save = function()
				return false, "datastore_error"
			end
			expect(p:process(receipt("E5"))).to.equal(RETRY)
			expect(data:get(1).charges.confetti).to.equal(before)
			expect(table.find(data:get(1).purchaseHistory, "E5")).to.equal(nil)
			data.save = origSave
			expect(p:process(receipt("E5"))).to.equal(GRANTED)
			expect(data:get(1).charges.confetti).to.equal(before + 10)
		end)

		it("returns NotProcessedYet when the receipt store is unavailable", function()
			local p, data, ds = setup()
			local before = data:get(1).charges.confetti
			ds.failNext = 1
			expect(p:process(receipt("F1"))).to.equal(RETRY)
			expect(data:get(1).charges.confetti).to.equal(before)
		end)

		it("does not grant unknown products or malformed receipts", function()
			local p, data = setup()
			local before = data:get(1).charges.confetti
			expect(p:process(receipt("G1", 9999))).to.equal(RETRY)
			expect(p:process({ PlayerId = "1", ProductId = 1001, PurchaseId = "G2" })).to.equal(RETRY)
			expect(p:process({ PlayerId = 1, ProductId = 1001, PurchaseId = "" })).to.equal(RETRY)
			expect(p:process(nil)).to.equal(RETRY)
			expect(data:get(1).charges.confetti).to.equal(before)
		end)

		it("rejects concurrent processing of the same PurchaseId", function()
			local p = setup()
			p.inFlight["H1"] = true
			expect(p:process(receipt("H1"))).to.equal(RETRY)
		end)

		it(
			"grants cosmetics once; an already-owned cosmetic receipt is recorded without re-granting",
			function()
				local p, data, _, _, granted = setup()
				expect(p:process(receipt("I1", 1002))).to.equal(GRANTED)
				expect(data:get(1).cosmetics.owned.glow_mint).to.equal(true)
				-- 다른 기기에서 동시에 산 경우: 이미 가진 외형 → 기록만 하고 Granted (재시도 루프 방지)
				expect(p:process(receipt("I2", 1002))).to.equal(GRANTED)
				expect(table.find(data:get(1).purchaseHistory, "I2") ~= nil).to.equal(true)
				expect(#granted).to.equal(2)
			end
		)

		it("tips grant nothing but are still recorded idempotently", function()
			local p, data = setup()
			local snapshot = Mocks.DataStoreService.deepCopy(data:get(1))
			expect(p:process(receipt("T1", 1003))).to.equal(GRANTED)
			expect(p:process(receipt("T1", 1003))).to.equal(GRANTED)
			local d = data:get(1)
			expect(d.gems).to.equal(snapshot.gems)
			expect(d.charges.confetti).to.equal(snapshot.charges.confetti)
			expect(#d.purchaseHistory).to.equal(#snapshot.purchaseHistory + 1)
		end)

		it("rolls back cosmetics too when the save fails", function()
			local p, data = setup()
			local origSave = data.save
			data.save = function()
				return false, "datastore_error"
			end
			expect(p:process(receipt("R1", 1002))).to.equal(RETRY)
			expect(data:get(1).cosmetics.owned.glow_mint).to.equal(nil)
			data.save = origSave
			expect(p:process(receipt("R1", 1002))).to.equal(GRANTED)
			expect(data:get(1).cosmetics.owned.glow_mint).to.equal(true)
		end)

		it("idempotency under a random storm of retries, duplicates and failures", function()
			local p, data, ds = setup()
			local rng = 99
			local function rand(n)
				rng = (rng * 48271) % 2147483647
				return rng % n
			end
			local ids = {}
			for i = 1, 25 do
				ids[i] = "S" .. i
			end
			local origSave = data.save
			local granted = {}
			for _ = 1, 400 do
				local id = ids[rand(#ids) + 1]
				local roll = rand(10)
				data.save = if roll == 0
					then function()
						return false, "datastore_error"
					end
					else origSave
				if roll == 1 then
					ds.failNext = 1 -- 영수증 저장소 장애
				end
				if p:process(receipt(id, 1001)) == GRANTED then
					granted[id] = true
				end
				ds.failNext = 0
			end
			data.save = origSave
			-- Roblox 는 Granted 를 받을 때까지 재시도한다: 남은 것을 마저 처리
			for _, id in ids do
				if not granted[id] then
					expect(p:process(receipt(id, 1001))).to.equal(GRANTED)
					granted[id] = true
				end
			end
			-- 25건 구매 = 정확히 25 × 10회
			expect(data:get(1).charges.confetti).to.equal(25 * 10)
		end)

		it("same PurchaseId arriving on two coroutines at once is granted once", function()
			local p, data, ds = setup()
			local store = ds:GetDataStore("NBT_Receipts_v1")
			local inner = store.GetAsync
			store.GetAsync = function(s, k)
				coroutine.yield() -- 네트워크 대기
				return inner(s, k)
			end
			local results = {}
			local a = coroutine.create(function()
				results.a = p:process(receipt("CC1", 1001))
			end)
			local b = coroutine.create(function()
				results.b = p:process(receipt("CC1", 1001))
			end)
			coroutine.resume(a)
			coroutine.resume(b)
			for _ = 1, 5 do
				for _, co in { a, b } do
					if coroutine.status(co) == "suspended" then
						coroutine.resume(co)
					end
				end
			end
			store.GetAsync = inner
			expect(data:get(1).charges.confetti).to.equal(10)
			-- 한쪽은 in_flight 로 재시도 요청 → 나중 재시도도 중복 지급 없음
			expect(results.a == GRANTED or results.b == GRANTED).to.equal(true)
			expect(p:process(receipt("CC1", 1001))).to.equal(GRANTED)
			expect(data:get(1).charges.confetti).to.equal(10)
		end)
	end)

	describe("MonetizationService", function()
		local function svcSetup()
			local ctx = Loader.new()
			local Config = ctx:shared("Monetization/Config")
			local MonetizationService = ctx:server("Services/MonetizationService")
			-- 테스트용으로 패스 ID 설정
			Config.passByKey("speed2x").id = 501
			Config.passByKey("neonPack").id = 503
			Config.productByKey("glow_mint").id = 601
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
			expect(svc:owns(p, "neonPack")).to.equal(false)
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
			expect(select(2, svc:prompt(p, "pass", "loadoutPresets"))).to.equal("not_configured")
			expect(select(2, svc:prompt(p, "product", "confetti_10"))).to.equal("not_configured")
			-- 예전 페이투윈 상품 키는 더 이상 존재하지 않는다
			expect(select(2, svc:prompt(p, "pass", "extraSlots"))).to.equal("bad_key")
			expect(select(2, svc:prompt(p, "product", "gems_small"))).to.equal("bad_key")
			expect(select(2, svc:prompt(p, "pass", "nope"))).to.equal("bad_key")
			expect(select(2, svc:prompt(p, "hack", "x"))).to.equal("bad_kind")
			expect(select(2, svc:prompt(p, "pass", 5))).to.equal("bad_key")
		end)

		it("Premium gives a cosmetic name tag only", function()
			local svc, market, players, changes = svcSetup()
			svc:start()
			local normal = players:add(Mocks.Players.newPlayer(1))
			local premium =
				players:add(Mocks.Players.newPlayer(2, { MembershipType = Enum.MembershipType.Premium }))
			expect(svc:isPremium(normal)).to.equal(false)
			expect(svc:isPremium(premium)).to.equal(true)
			expect(#svc:entitledCosmetics(normal)).to.equal(0)
			expect(svc:entitledCosmetics(premium)[1]).to.equal("tag_premium")
			expect(svc.applyGemBonuses).to.equal(nil) -- 보석 배율 혜택 폐지
			expect(svc:prompt(normal, "premium")).to.equal(true)
			expect(market.prompts[#market.prompts].kind).to.equal("premium")
			expect(select(2, svc:prompt(premium, "premium"))).to.equal("already_premium")
			players.PlayerMembershipChanged:Fire(normal)
			expect(changes[#changes].reason).to.equal("membership")
		end)

		it("cosmetic pass unlocks its cosmetics; one-time cosmetics cannot be re-bought", function()
			local svc, market, players = svcSetup()
			market.owned["3:503"] = true
			svc.ownsCosmetic = function(_, id)
				return id == "glow_mint"
			end
			svc:start()
			local p = players:add(Mocks.Players.newPlayer(3))
			local list = svc:entitledCosmetics(p)
			expect(#list).to.equal(3)
			expect(select(2, svc:prompt(p, "product", "glow_mint"))).to.equal("already_owned")
		end)
	end)

	describe("Monetization Config", function()
		local Config = Loader.new():shared("Monetization/Config")
		local Cosmetics = Loader.new():shared("Meta/Cosmetics")
		it(
			"fair monetization: only convenience and cosmetics are sold (no pay-to-win, no paid gacha)",
			function()
				for _, pass in Config.passes do
					expect(pass.category == "convenience" or pass.category == "cosmetic").to.equal(true)
					for _, id in pass.cosmetics or {} do
						expect(Cosmetics.byId[id] ~= nil).to.equal(true)
					end
				end
				for _, product in Config.products do
					expect(product.category == "cosmetic" or product.category == "support").to.equal(true)
					for key in product.grant do
						expect(key == "cosmetic" or key == "charges" or key == "tip").to.equal(true)
					end
					for _, banned in Config.FORBIDDEN_GRANTS do
						expect((product.grant :: any)[banned]).to.equal(nil)
					end
					if product.grant.cosmetic then
						expect(Cosmetics.byId[product.grant.cosmetic] ~= nil).to.equal(true)
					end
					if product.grant.charges then
						for key in product.grant.charges do
							expect(key).to.equal("confetti") -- 보기만 하는 이펙트
						end
					end
				end
			end
		)
		it("summoning is only possible with free gems (never sold)", function()
			local sources = Loader.sources()
			local summonSrc = sources["./src/shared/Meta/Summon.luau"]
			expect(summonSrc ~= nil).to.equal(true)
			for _, product in Config.products do
				expect(string.find(product.key, "gem", 1, true)).to.equal(nil)
				expect(string.find(product.key, "summon", 1, true)).to.equal(nil)
				expect(string.find(product.key, "revive", 1, true)).to.equal(nil)
			end
		end)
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
