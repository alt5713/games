return function()
	-- Phase 6 수익화 설계: 편의 패스 · VIP 외형 · Premium Payouts 친화 훅 · 애매한 상품 비활성 플래그
	-- (페이투윈·유료 가챠 금지, ID 0 + 예시 데이터)
	local ctx = Loader.new()
	local Config = ctx:shared("Monetization/Config")
	local Cosmetics = ctx:shared("Meta/Cosmetics")
	local Strings = ctx:shared("Localization/Strings")
	local sources = Loader.sources()

	describe("Catalog", function()
		it("adds a VIP cosmetic pack that only unlocks cosmetics", function()
			local vip = Config.passByKey("vipLook")
			expect(vip).to.be.ok()
			expect(vip.category).to.equal("cosmetic")
			expect(vip.enabled).to.equal(true)
			expect(#vip.cosmetics).to.equal(3)
			for _, id in vip.cosmetics do
				local c = Cosmetics.byId[id]
				expect(c).to.be.ok()
				expect(c.source).to.equal("pass:vipLook")
			end
			expect(Strings.tables.ko[vip.nameKey] ~= nil and Strings.tables.en[vip.descKey] ~= nil).to.equal(
				true
			)
		end)
		it("keeps ambiguous products disabled by default and lists them as pending decisions", function()
			local pending = Config.pendingDecisions()
			table.sort(pending)
			expect(table.concat(pending, ",")).to.equal("glow_neonfest,tip_small")
			for _, key in pending do
				local p = Config.productByKey(key) or Config.passByKey(key)
				expect(p.enabled).to.equal(false)
				expect(type((p :: any).decision)).to.equal("string")
			end
			for _, p in Config.enabledProducts() do
				expect(p.enabled).to.equal(true)
				expect(p.key ~= "tip_small").to.equal(true)
			end
			expect(#Config.enabledPasses()).to.equal(#Config.passes)
		end)
		it("every price and id line in the config is labelled (예시 데이터 / TODO id)", function()
			local src = sources["./src/shared/Monetization/Config.luau"]
			local prices, ids = 0, 0
			for line in string.gmatch(src, "[^\n]+") do
				if string.match(line, "^%s*price = %d+") then
					prices += 1
					expect(string.find(line, "예시 데이터", 1, true) ~= nil).to.equal(true)
				end
				if string.match(line, "^%s*id = %d+") then
					ids += 1
					expect(string.match(line, "^%s*id = 0,") ~= nil).to.equal(true)
					expect(string.find(line, "TODO", 1, true) ~= nil).to.equal(true)
				end
			end
			expect(prices).to.equal(#Config.passes + #Config.products)
			expect(ids).to.equal(#Config.passes + #Config.products)
			expect(Config.EXAMPLE_DATA_LABEL).to.equal("예시 데이터")
		end)
		it("no random boxes: nothing sold grants a random result (paid gacha ban)", function()
			for _, product in Config.products do
				for key in product.grant do
					expect(key == "cosmetic" or key == "charges" or key == "tip").to.equal(true)
				end
				local lower = string.lower(product.key)
				for _, banned in
					{ "box", "crate", "random", "gacha", "lucky", "chest", "gem", "summon", "ticket" }
				do
					expect(string.find(lower, banned, 1, true)).to.equal(nil)
				end
			end
		end)
		it("Premium perks are cosmetics and convenience only", function()
			for _, id in Config.PREMIUM.cosmetics do
				expect(Cosmetics.byId[id]).to.be.ok()
				expect(Cosmetics.byId[id].source).to.equal("premium")
			end
			for key, value in Config.PREMIUM do
				expect(key == "cosmetics" or key == "presetSlot" or key == "keepCosmeticsAfterLapse").to.equal(
					true
				)
				expect(type(value) == "table" or type(value) == "boolean").to.equal(true)
			end
		end)
	end)

	describe("MonetizationService hooks", function()
		local function service()
			local c = Loader.new()
			local Cfg = c:shared("Monetization/Config")
			local MonetizationService = c:server("Services/MonetizationService")
			MonetizationService._resetForTests()
			local market = Mocks.MarketplaceService.new()
			local players = Mocks.Players.new()
			local svc = MonetizationService.new({
				marketplace = market,
				players = players,
				processor = {
					process = function()
						return "ok"
					end,
				},
			})
			return svc, market, players, Cfg
		end

		it("refuses to prompt disabled products even when an id is set", function()
			local svc, market, players, Cfg = service()
			Cfg.productByKey("tip_small").id = 7777
			Cfg.productByKey("glow_neonfest").id = 7778
			svc:start()
			local p = players:add(Mocks.Players.newPlayer(10))
			expect(select(2, svc:prompt(p, "product", "tip_small"))).to.equal("disabled")
			expect(select(2, svc:prompt(p, "product", "glow_neonfest"))).to.equal("disabled")
			expect(#market.prompts).to.equal(0)
		end)

		it("Premium members get Premium cosmetics and preset slot 1; the pass unlocks every slot", function()
			local svc, market, players, Cfg = service()
			Cfg.passByKey("loadoutPresets").id = 5101
			market.owned["12:5101"] = true
			svc:start()
			local normal = players:add(Mocks.Players.newPlayer(11))
			local premium =
				players:add(Mocks.Players.newPlayer(13, { MembershipType = Enum.MembershipType.Premium }))
			local passOwner = players:add(Mocks.Players.newPlayer(12))
			local list = svc:entitledCosmetics(premium)
			expect(list[1]).to.equal("tag_premium")
			expect(table.find(list, "glow_premium") ~= nil).to.equal(true)
			expect(svc:canUsePreset(normal, 1)).to.equal(false)
			expect(svc:canUsePreset(premium, 1)).to.equal(true)
			expect(svc:canUsePreset(premium, 2)).to.equal(false)
			expect(svc:canUsePreset(passOwner, 3)).to.equal(true)
		end)
	end)

	describe("Disabled products and receipts", function()
		it("a receipt for a disabled product that was already paid is still granted exactly once", function()
			local ds = Mocks.DataStoreService.new()
			local clock = Mocks.Clock.new(9000)
			local c = Loader.new()
			local DataService = c:server("Services/DataService")
			local ReceiptProcessor = c:server("Services/ReceiptProcessor")
			local Cfg = c:shared("Monetization/Config")
			local data = DataService.new({ dataStoreService = ds, jobId = "job", now = clock.now })
			data:load(1)
			local processor = ReceiptProcessor.new({
				data = data,
				receiptStore = ds:GetDataStore(ReceiptProcessor.STORE_NAME),
				isPlayerInGame = function()
					return true
				end,
				now = clock.now,
				productById = function(id)
					return if id == 4242 then Cfg.productByKey("glow_neonfest") else nil
				end,
			})
			local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted
			local r = { PlayerId = 1, ProductId = 4242, PurchaseId = "p-1", CurrencySpent = 79 }
			expect(processor:process(r)).to.equal(GRANTED)
			expect(processor:process(r)).to.equal(GRANTED)
			expect(data:get(1).cosmetics.owned.glow_neonfest).to.equal(true)
			local count = 0
			for _, id in data:get(1).purchaseHistory do
				if id == "p-1" then
					count += 1
				end
			end
			expect(count).to.equal(1)
		end)
	end)

	describe("Server + client flow", function()
		it("a Premium player can save preset 1 without the pass but not preset 2", function()
			local h = ServerHarness.new():boot()
			local p = h:join(1401, { MembershipType = Enum.MembershipType.Premium })
			expect(h:invoke(p, "GetProfile").premiumPreset).to.equal(true)
			h:fire(p, "LoadoutPreset", "save", 1)
			expect(h:invoke(p, "GetProfile").presets[1] ~= nil).to.equal(true)
			local before = #h:messages(p, "Notify")
			h:fire(p, "LoadoutPreset", "save", 2)
			local notes = h:messages(p, "Notify")
			expect(#notes).to.equal(before + 1)
			expect(notes[#notes][1]).to.equal("notify.passRequired")
			-- Premium 외형이 지급됨
			local owned = h:invoke(p, "GetProfile").cosmetics.owned
			expect(owned.tag_premium).to.equal(true)
			expect(owned.glow_premium).to.equal(true)
			h:assertNoErrors()
		end)

		it("the shop lists the VIP pack and hides disabled products", function()
			local Profile = ctx:shared("Meta/Profile")
			local Quests = ctx:shared("Meta/Quests")
			local d = Profile.default(1_760_000_000)
			Quests.refresh(d, 1_760_000_000, 77)
			local pub = Profile.public(d)
			pub.daily.canClaim, pub.daily.nextStreak = false, 1
			pub.slotCount, pub.premium, pub.passes = 4, false, {}
			local h = ClientHarness.new()
			h:boot(pub)
			h:click(h:find("shop"))
			h:advance(0.1)
			local texts = {}
			for _, inst in h:find("Menu"):GetDescendants() do
				if inst.ClassName == "TextLabel" then
					table.insert(texts, inst.Text)
				end
			end
			local all = table.concat(texts, "\n")
			expect(string.find(all, "VIP 외형 팩", 1, true) ~= nil).to.equal(true)
			expect(string.find(all, "개발 응원하기", 1, true)).to.equal(nil)
			expect(string.find(all, "네온 페스트", 1, true)).to.equal(nil)
			expect(string.find(all, "예시 데이터", 1, true) ~= nil).to.equal(true)
			h:assertNoErrors()
		end)
	end)
end
