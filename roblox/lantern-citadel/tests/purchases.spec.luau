return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Account = require(Shared.Game.Account)
	local Cosmetics = require(Shared.Game.Config.Cosmetics)
	local GamePassCache = require(ServerScriptService.Server.Engine.GamePassCache)
	local Monetization = require(Shared.Game.Config.Monetization)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local MockMarketplace = require(script.Parent.mocks.MockMarketplace)

	local CLOAK_ID, BLADE_ID = 7001, 7002 -- 테스트용 예시 id

	local function setup()
		local env = { profile = ProfileTemplate.new(), saveOk = true, saves = 0 }
		local handlers = {}
		for _, product in Monetization.products do
			local key = product.key
			handlers[key] = function(copy)
				return Account.grantProduct(copy, key), nil
			end
		end
		env.processor = ReceiptProcessor.new({
			getProfile = function(userId)
				return if userId == 1 then env.profile else nil
			end,
			save = function()
				env.saves += 1
				return env.saveOk
			end,
			productKeyForId = function(id)
				return if id == CLOAK_ID
					then "cos_cloak_dawn"
					elseif id == BLADE_ID then "cos_weapon_starlight"
					else nil
			end,
			handlers = handlers,
		})
		return env
	end

	local function receipt(id, product)
		return { PurchaseId = id, PlayerId = 1, ProductId = product }
	end

	describe("ProcessReceipt (single callback + PurchaseId dedupe)", function()
		it("grants the exact chosen cosmetic once per PurchaseId", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("P1", CLOAK_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(ReceiptProcessor.process(env.processor, receipt("P1", CLOAK_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(env.profile.cosmetics.owned["cloak:dawn_cloak"]).to.equal(true)
			local count = 0
			for _, id in env.profile.receipts do
				if id == "P1" then
					count += 1
				end
			end
			expect(count).to.equal(1)
		end)

		it("save failure → NotProcessedYet, the retry does not grant twice", function()
			local env = setup()
			env.saveOk = false
			expect(ReceiptProcessor.process(env.processor, receipt("S1", BLADE_ID))).to.equal(
				"NotProcessedYet"
			)
			env.saveOk = true
			expect(ReceiptProcessor.process(env.processor, receipt("S1", BLADE_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(#env.profile.receipts).to.equal(1)
		end)

		it("unknown product or offline player is not granted", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("U1", 9))).to.equal("NotProcessedYet")
			local offline = ReceiptProcessor.process(
				env.processor,
				{ PurchaseId = "U2", PlayerId = 2, ProductId = CLOAK_ID }
			)
			expect(offline).to.equal("NotProcessedYet")
			expect(#env.profile.receipts).to.equal(0)
		end)

		it("the only receipt callback assignment in src is in MonetizationService", function()
			local fs = LUNE_FS
			local found = {}
			local function walk(dir)
				for _, entry in fs.readDir(dir) do
					local path = dir .. "/" .. entry
					if fs.isDir(path) then
						walk(path)
					elseif entry:match("%.luau$") then
						local text = fs.readFile(path)
						if text:find("ProcessReceipt%s*=") then
							table.insert(found, entry)
						end
					end
				end
			end
			walk("src")
			expect(#found).to.equal(1)
			expect(found[1]).to.equal("MonetizationService.luau")
		end)
	end)

	describe("no pay-to-win, no paid random", function()
		it("every product grants exactly one fixed cosmetic and nothing else", function()
			for _, product in Monetization.products do
				expect(Cosmetics.get(product.category, product.cosmetic)).to.be.ok()
				local profile = ProfileTemplate.new()
				local before = ProfileTemplate.new()
				expect(Account.grantProduct(profile, product.key)).to.equal(true)
				-- 슬롯(능력치·불씨·레벨)과 기록은 그대로
				expect(profile.slots[1].level).to.equal(before.slots[1].level)
				expect(profile.slots[1].embers).to.equal(0)
				expect(profile.slots[1].banked).to.equal(0)
				expect(profile.records.bestTenths).to.equal(0)
				local ownedCount = 0
				for _ in profile.cosmetics.owned do
					ownedCount += 1
				end
				expect(ownedCount).to.equal(1)
			end
		end)

		it("catalogue contains no stat, skip, revive, ember or random items", function()
			local banned = {
				"hp",
				"damage",
				"stamina",
				"flask",
				"skip",
				"revive",
				"ember",
				"random",
				"box",
				"gacha",
				"luck",
			}
			for _, list in { Monetization.passes, Monetization.products } do
				for _, def in list do
					for field in def do
						for _, word in banned do
							expect(tostring(field):lower():find(word, 1, true)).to.equal(nil)
						end
					end
					for _, word in banned do
						expect(def.key:lower():find(word, 1, true)).to.equal(nil)
					end
					expect(def.examplePriceRobux > 0).to.equal(true)
				end
			end
		end)

		it("boss and mid-boss reward cosmetics are not sold", function()
			local rewards = 0
			for _, item in Cosmetics.list do
				if Cosmetics.isReward(item) then
					rewards += 1
				end
			end
			expect(rewards >= 2).to.equal(true)
			for _, item in Cosmetics.list do
				if not Cosmetics.isReward(item) then
					continue
				end
				for _, product in Monetization.products do
					expect(product.cosmetic == item.key and product.category == item.category).to.equal(false)
				end
			end
		end)
	end)

	describe("passes: skin packs and extra save slots", function()
		it("skin packs unlock only their own cosmetics", function()
			local owned = {}
			expect(Cosmetics.owns(owned, {}, "weapon", "moon_blade")).to.equal(false)
			expect(Cosmetics.owns(owned, { weapon_skin_pack = true }, "weapon", "moon_blade")).to.equal(true)
			expect(Cosmetics.owns(owned, { weapon_skin_pack = true }, "lantern", "mint_flame")).to.equal(
				false
			)
			expect(Cosmetics.owns(owned, { lantern_skin_pack = true }, "lantern", "mint_flame")).to.equal(
				true
			)
			expect(Cosmetics.owns(owned, {}, "weapon", "default")).to.equal(true)
		end)

		it("equip refuses cosmetics you do not own", function()
			local profile = ProfileTemplate.new()
			expect(select(2, Account.equip(profile, {}, "cloak", "dawn_cloak"))).to.equal("not_owned")
			Account.grantProduct(profile, "cos_cloak_dawn")
			expect(Account.equip(profile, {}, "cloak", "dawn_cloak")).to.equal(true)
			expect(profile.cosmetics.cloak).to.equal("dawn_cloak")
			expect(select(2, Account.equip(profile, {}, "cloak", "nope"))).to.equal("unknown")
		end)

		it("extra slots need the pass and start a fresh character", function()
			local profile = ProfileTemplate.new()
			profile.slots[1].level = 5
			expect(select(2, Account.selectSlot(profile, 2, {}, 0))).to.equal("locked")
			expect(Account.selectSlot(profile, 3, { extra_save_slots = true }, 0)).to.equal(true)
			expect(#profile.slots).to.equal(3)
			expect(Account.activeSlot(profile).level).to.equal(1)
			expect(Account.selectSlot(profile, 1, {}, 0)).to.equal(true)
			expect(Account.activeSlot(profile).level).to.equal(5)
			expect(select(2, Account.selectSlot(profile, 4, { extra_save_slots = true }, 0))).to.equal(
				"range"
			)
		end)

		it("GamePassCache caches ownership and retries failures", function()
			local market = MockMarketplace.new({ [1] = { [77] = true } })
			local cache = GamePassCache.new({ marketplace = market, attempts = 2 })
			market:failNext(1)
			local owns, known = GamePassCache.owns(cache, 1, 77)
			expect(owns).to.equal(true)
			expect(known).to.equal(true)
			GamePassCache.owns(cache, 1, 77)
			expect(market.calls).to.equal(2)
			expect(GamePassCache.owns(cache, 1, 0)).to.equal(false)
		end)

		it("boss clear gives the reward cloak once and counts kills", function()
			local profile = ProfileTemplate.new()
			local slot = profile.slots[1]
			expect(Account.onBossCleared(profile, slot)).to.equal(true)
			expect(Account.onBossCleared(profile, slot)).to.equal(false)
			expect(slot.bossKills).to.equal(2)
			expect(profile.cosmetics.owned["cloak:warden_cloak"]).to.equal(true)
		end)
	end)
end
