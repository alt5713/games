--[[
	폴리싱 Phase 6 수익화: 편의·외형만, 페이투윈·유료 랜덤 금지(정책 검사기), 예시 가격 표시,
	ProcessReceipt 멱등 처리(같은 PurchaseId 는 몇 번 와도 한 번만 지급, 실패하면 다시 와도 안전)
]]
return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Account = require(Shared.Game.Account)
	local Cosmetics = require(Shared.Game.Config.Cosmetics)
	local Monetization = require(Shared.Game.Config.Monetization)
	local Policy = require(Shared.Game.MonetizationPolicy)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local Snapshot = require(Shared.Game.Snapshot)
	local Strings = require(Shared.Game.Locale.Strings)
	local MockDataStore = require(script.Parent.mocks.MockDataStore)

	local CLOAK_ID = 7001 -- 테스트용 예시 id

	local function handlers()
		local list = {}
		for _, product in Monetization.products do
			local key = product.key
			list[key] = function(copy)
				return Account.grantProduct(copy, key), nil
			end
		end
		return list
	end

	local function processorFor(env)
		return ReceiptProcessor.new({
			getProfile = function(userId)
				return if userId == 1 then env.profile else nil
			end,
			save = function()
				env.saves += 1
				if env.onSave then
					return env.onSave()
				end
				return env.saveOk
			end,
			productKeyForId = function(id)
				return if id == CLOAK_ID then "cos_cloak_dawn" else nil
			end,
			handlers = env.handlers or handlers(),
			maxReceipts = env.maxReceipts,
		})
	end

	local function receipt(id)
		return { PurchaseId = id, PlayerId = 1, ProductId = CLOAK_ID }
	end

	local function countReceipt(profile, id)
		local n = 0
		for _, r in profile.receipts do
			if r == id then
				n += 1
			end
		end
		return n
	end

	describe("catalogue policy (convenience and cosmetics only)", function()
		it("the real catalogue passes every rule", function()
			local problems = Policy.validate(Monetization, Cosmetics)
			expect(#problems).to.equal(0)
			if #problems > 0 then
				print(table.concat(problems, "\n"))
			end
		end)

		it("catches pay-to-win, paid random, stackable resources and selling reward cosmetics", function()
			local bad = {
				passes = {
					{
						key = "damage_boost",
						kind = "power",
						name = "공격력 두 배",
						desc = "x",
						examplePriceRobux = 99,
						priceStatus = "example",
					},
					{
						key = "fast_travel",
						kind = "convenience",
						name = "어디서나 이동",
						desc = "x",
						examplePriceRobux = 99,
						priceStatus = "example",
					},
				},
				products = {
					{
						key = "mystery_box",
						name = "랜덤 상자",
						desc = "x",
						examplePriceRobux = 25,
						priceStatus = "example",
						category = "cloak",
						cosmetic = "dawn_cloak",
						odds = {},
					},
					{
						key = "ember_pack",
						name = "불씨 1000개",
						desc = "x",
						examplePriceRobux = 49,
						priceStatus = "maybe",
						category = "cloak",
						cosmetic = "warden_cloak",
						amount = 1000,
					},
				},
			}
			local problems = table.concat(Policy.validate(bad, Cosmetics), "\n")
			for _, expected in
				{
					"damage_boost",
					"fast_travel",
					"유료 랜덤",
					"odds",
					"amount",
					"페이투윈",
					"priceStatus",
					"보상 외형",
				}
			do
				expect(problems:find(expected, 1, true) ~= nil).to.equal(true)
			end
		end)

		it("passes are cosmetic or allow-listed convenience, products give one chosen cosmetic", function()
			local kinds = { cosmetic = 0, convenience = 0 }
			for _, pass in Monetization.passes do
				kinds[pass.kind] += 1
			end
			expect(kinds.cosmetic >= 2).to.equal(true)
			expect(kinds.convenience).to.equal(1)
			for _, product in Monetization.products do
				local profile = ProfileTemplate.new()
				Account.grantProduct(profile, product.key)
				local n = 0
				for _ in profile.cosmetics.owned do
					n += 1
				end
				expect(n).to.equal(1)
			end
		end)

		it("undecided prices are marked and shown as example prices in the shop", function()
			local snap =
				Snapshot.build(ProfileTemplate.new(), { passes = {}, party = {}, inFight = false, now = 0 })
			for _, item in snap.shop do
				expect(item.priceStatus).to.equal("example")
				local text = Strings.format("ui.price_example", { price = item.price })
				expect(text:find("예시", 1, true) ~= nil).to.equal(true)
			end
			expect(Monetization.PRICE_NOTE:find("예시", 1, true) ~= nil).to.equal(true)
		end)
	end)

	describe("ProcessReceipt idempotency", function()
		it(
			"the same PurchaseId arriving while the first is still saving is deferred, then granted once",
			function()
				local env = { profile = ProfileTemplate.new(), saves = 0, saveOk = true }
				local processor = processorFor(env)
				local nested
				env.onSave = function()
					-- 저장하는 동안 Roblox 가 같은 영수증을 또 보냄
					if nested == nil then
						nested = ReceiptProcessor.process(processor, receipt("C1"))
					end
					return true
				end
				expect(ReceiptProcessor.process(processor, receipt("C1"))).to.equal("PurchaseGranted")
				expect(nested).to.equal("NotProcessedYet")
				expect(ReceiptProcessor.process(processor, receipt("C1"))).to.equal("PurchaseGranted")
				expect(countReceipt(env.profile, "C1")).to.equal(1)
			end
		)

		it("a handler error leaves the profile untouched and asks Roblox to retry", function()
			local env = { profile = ProfileTemplate.new(), saves = 0, saveOk = true }
			env.handlers = {
				cos_cloak_dawn = function(copy)
					copy.cosmetics.owned["cloak:dawn_cloak"] = true
					error("boom")
				end,
			}
			local processor = processorFor(env)
			expect(ReceiptProcessor.process(processor, receipt("E1"))).to.equal("NotProcessedYet")
			expect(env.profile.cosmetics.owned["cloak:dawn_cloak"]).to.equal(nil)
			expect(#env.profile.receipts).to.equal(0)
			expect(env.saves).to.equal(0)
		end)

		it("a player who left is not granted; after rejoining the same receipt is granted once", function()
			local env = { profile = nil, saves = 0, saveOk = true }
			local processor = processorFor(env)
			expect(ReceiptProcessor.process(processor, receipt("L1"))).to.equal("NotProcessedYet")
			env.profile = ProfileTemplate.new()
			expect(ReceiptProcessor.process(processor, receipt("L1"))).to.equal("PurchaseGranted")
			expect(ReceiptProcessor.process(processor, receipt("L1"))).to.equal("PurchaseGranted")
			expect(countReceipt(env.profile, "L1")).to.equal(1)
		end)

		it("buying an item already owned (race) still succeeds and owns it once", function()
			local env = { profile = ProfileTemplate.new(), saves = 0, saveOk = true }
			env.profile.cosmetics.owned["cloak:dawn_cloak"] = true
			local processor = processorFor(env)
			expect(ReceiptProcessor.process(processor, receipt("D1"))).to.equal("PurchaseGranted")
			expect(env.profile.cosmetics.owned["cloak:dawn_cloak"]).to.equal(true)
			expect(countReceipt(env.profile, "D1")).to.equal(1)
		end)

		it(
			"keeps only the newest receipts; replaying an old one is harmless (cosmetics are a set)",
			function()
				local env = { profile = ProfileTemplate.new(), saves = 0, saveOk = true, maxReceipts = 3 }
				local processor = processorFor(env)
				for i = 1, 5 do
					expect(ReceiptProcessor.process(processor, receipt("R" .. i))).to.equal("PurchaseGranted")
				end
				expect(#env.profile.receipts).to.equal(3)
				expect(env.profile.receipts[1]).to.equal("R3")
				expect(ReceiptProcessor.process(processor, receipt("R1"))).to.equal("PurchaseGranted")
				local owned = 0
				for _ in env.profile.cosmetics.owned do
					owned += 1
				end
				expect(owned).to.equal(1)
			end
		)

		it("across servers: a receipt saved by one server is not granted again by the next", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local function store(job)
				return SessionStore.new({
					store = ds,
					jobId = job,
					now = function()
						return clock.t
					end,
					retryDelay = 0,
				})
			end
			local storeA = store("A")
			local sessionA = SessionStore.load(storeA, "p", ProfileTemplate.new)
			local envA = { profile = sessionA.data, saves = 0 }
			envA.onSave = function()
				return SessionStore.save(storeA, sessionA, false)
			end
			expect(ReceiptProcessor.process(processorFor(envA), receipt("X1"))).to.equal("PurchaseGranted")
			SessionStore.save(storeA, sessionA, true)
			-- 다른 서버에서 같은 영수증이 다시 와도(Roblox 재시도) 저장된 PurchaseId 로 막힌다
			local storeB = store("B")
			local sessionB = SessionStore.load(storeB, "p", ProfileTemplate.new)
			local envB = { profile = sessionB.data, saves = 0 }
			envB.onSave = function()
				return SessionStore.save(storeB, sessionB, false)
			end
			expect(ReceiptProcessor.process(processorFor(envB), receipt("X1"))).to.equal("PurchaseGranted")
			expect(countReceipt(sessionB.data, "X1")).to.equal(1)
		end)

		it(
			"if this server lost the session lock, the save fails and the next server grants it once",
			function()
				local ds = MockDataStore.new()
				local clock = { t = 1000 }
				local function store(job)
					return SessionStore.new({
						store = ds,
						jobId = job,
						now = function()
							return clock.t
						end,
						retryDelay = 0,
						lockTimeout = 60,
					})
				end
				local storeA = store("A")
				local sessionA = SessionStore.load(storeA, "p", ProfileTemplate.new)
				clock.t += 120 -- A 가 멈춘 사이 B 가 잠금을 가져감
				local storeB = store("B")
				local sessionB = SessionStore.load(storeB, "p", ProfileTemplate.new)
				local envA = { profile = sessionA.data, saves = 0 }
				envA.onSave = function()
					return SessionStore.save(storeA, sessionA, false)
				end
				expect(ReceiptProcessor.process(processorFor(envA), receipt("Y1"))).to.equal(
					"NotProcessedYet"
				)
				local envB = { profile = sessionB.data, saves = 0 }
				envB.onSave = function()
					return SessionStore.save(storeB, sessionB, false)
				end
				expect(ReceiptProcessor.process(processorFor(envB), receipt("Y1"))).to.equal(
					"PurchaseGranted"
				)
				expect(ReceiptProcessor.process(processorFor(envB), receipt("Y1"))).to.equal(
					"PurchaseGranted"
				)
				expect(countReceipt(sessionB.data, "Y1")).to.equal(1)
				expect(ds.data.p.data.cosmetics.owned["cloak:dawn_cloak"]).to.equal(true)
			end
		)
	end)
	describe(
		"quality phase 6: VIP looks, Premium hook, disabled candidates, in-game-currency wish",
		function()
			local EmberWish = require(Shared.Game.EmberWish)
			local Hash = require(Shared.Engine.Util.Hash)
			local Remotes = require(Shared.Game.Net.Remotes)

			it(
				"the VIP pass only unlocks looks; candidates stay off and out of the shop and the remote list",
				function()
					local vip = Monetization.passByKey.vip_cosmetics
					expect(vip).to.be.ok()
					expect(vip.kind).to.equal("cosmetic")
					expect(vip.id).to.equal(0)
					expect(vip.priceStatus).to.equal("example")
					local unlocks = 0
					for _, item in Cosmetics.list do
						if item.source == "pass:vip_cosmetics" then
							unlocks += 1
						end
					end
					expect(unlocks).to.equal(3)
					for _, candidate in Monetization.candidates do
						expect(candidate.enabled).to.equal(false)
						expect(candidate.id).to.equal(0)
						expect(Monetization.DECISIONS[candidate.key]).to.be.ok()
						expect(Monetization.passByKey[candidate.key]).to.equal(nil)
						expect(Remotes.Rules.PromptPurchase.args[1](candidate.key)).to.equal(false)
					end
					local snap = Snapshot.build(
						ProfileTemplate.new(),
						{ passes = {}, party = {}, inFight = false, now = 0 }
					)
					for _, item in snap.shop do
						expect(Monetization.passByKey[item.key] or Monetization.productByKey[item.key]).to.be.ok()
					end
				end
			)

			it(
				"Premium members get a member-only look (never sold); everyone else sees only a note",
				function()
					expect(Monetization.PREMIUM.upsell).to.equal(false) -- 아이 대상: 가입 유도 버튼 기본 꺼짐
					expect(Cosmetics.owns({}, {}, "cloak", "premium_aurora_cloak")).to.equal(false)
					expect(Cosmetics.owns({}, { premium = true }, "cloak", "premium_aurora_cloak")).to.equal(
						true
					)
					local premiumSnap = Snapshot.build(
						ProfileTemplate.new(),
						{ passes = { premium = true }, party = {}, inFight = false, now = 0 }
					)
					expect(premiumSnap.premium).to.equal(true)
					for _, product in Monetization.products do
						expect(product.cosmetic ~= "premium_aurora_cloak").to.equal(true)
					end
					expect(Strings.has("ui.premium_note")).to.equal(true)
				end
			)

			it(
				"the policy catches selling Premium/wish looks, a Robux wish, and switched-off items without a reason",
				function()
					local catalog = {
						passes = {},
						products = {
							{
								key = "cos_cloak_cloud",
								name = "구름 망토",
								desc = "x",
								examplePriceRobux = 20,
								priceStatus = "example",
								category = "cloak",
								cosmetic = "wish_cloud_cloak",
							},
							{
								key = "wish_ticket",
								name = "소원 티켓",
								desc = "x",
								examplePriceRobux = 20,
								priceStatus = "example",
								category = "cloak",
								cosmetic = "premium_aurora_cloak",
								enabled = false,
							},
						},
						candidates = {
							{
								key = "teleport_anywhere",
								kind = "convenience",
								name = "어디든",
								desc = "x",
								examplePriceRobux = 9,
								priceStatus = "example",
								enabled = true,
							},
						},
						EMBER_WISH = { enabled = false, currency = "robux", cost = 0, source = "wish" },
						DECISIONS = {},
					}
					local problems = table.concat(Policy.validate(catalog, Cosmetics), "\n")
					for _, expected in
						{
							"cos_cloak_cloud: 외형 wish_cloud_cloak 의 출처가 이 상품이 아님",
							"유료 랜덤으로 보이는 이름(소원)",
							"wish_ticket: 꺼 둔 상품인데",
							"teleport_anywhere: 결정 전에는 enabled = false",
							"teleport_anywhere: 허용 목록에 없는 편의",
							"게임 재화(불씨)가 아닌",
							"뽑기 비용이 0 이하",
							"꺼 둔 뽑기인데",
						}
					do
						expect(problems:find(expected, 1, true) ~= nil).to.equal(true)
					end
				end
			)

			it(
				"ember wish: off by default; when on it costs embers, never repeats a look, equal odds, stops when complete",
				function()
					expect(Monetization.EMBER_WISH.enabled).to.equal(false)
					expect(Monetization.EMBER_WISH.currency).to.equal("embers")
					local profile = ProfileTemplate.new()
					local slot = profile.slots[1]
					slot.embers = 10000
					local rng = Hash.rng(5)
					expect(select(2, EmberWish.pull(profile, slot, rng))).to.equal("off")
					expect(slot.embers).to.equal(10000)
					local pool = EmberWish.pool()
					expect(#pool >= 2).to.equal(true)
					expect(EmberWish.odds(profile.cosmetics.owned)).to.equal(1 / #pool)
					local seen = {}
					for i = 1, #pool do
						local item = EmberWish.pull(profile, slot, rng, true)
						expect(item).to.be.ok()
						expect(item.source).to.equal("wish")
						local id = item.category .. ":" .. item.key
						expect(seen[id]).to.equal(nil)
						seen[id] = true
						expect(slot.embers).to.equal(10000 - i * Monetization.EMBER_WISH.cost)
					end
					local spent = slot.embers
					expect(select(2, EmberWish.pull(profile, slot, rng, true))).to.equal("all_owned")
					expect(slot.embers).to.equal(spent) -- 다 모으면 불씨를 안 씀
					local poor = ProfileTemplate.new()
					poor.slots[1].embers = Monetization.EMBER_WISH.cost - 1
					expect(select(2, EmberWish.pull(poor, poor.slots[1], rng, true))).to.equal("embers")
					expect(poor.slots[1].embers).to.equal(Monetization.EMBER_WISH.cost - 1)
					expect(Remotes.Rules.EmberWish).to.be.ok()
					expect(#Remotes.Rules.EmberWish.args).to.equal(0)
				end
			)

			it(
				"nothing sold for Robux gives embers, so a wish can never be bought with real money",
				function()
					for _, product in Monetization.products do
						local profile = ProfileTemplate.new()
						Account.grantProduct(profile, product.key)
						expect(profile.slots[1].embers).to.equal(0)
						expect(profile.slots[1].banked).to.equal(0)
					end
					expect(#Policy.validate(Monetization, Cosmetics)).to.equal(0)
				end
			)
		end
	)
end
