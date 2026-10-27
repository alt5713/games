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
end
