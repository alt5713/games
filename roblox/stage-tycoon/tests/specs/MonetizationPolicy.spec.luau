-- Phase 5: 수익화 정책(편의·외형만, 페이투윈·유료 뽑기 금지)과 실제 지급 함수의 ProcessReceipt 멱등성
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = ReplicatedStorage.Shared
	local Config = require(Shared.Monetization.Config)
	local Grants = require(Shared.Monetization.Grants)
	local CosmeticCatalog = require(Shared.Cosmetics.Catalog)
	local Gacha = require(Shared.Trainees.Gacha)
	local BuildRules = require(Shared.Tycoon.BuildRules)
	local ProfileTemplate = require(Shared.Data.ProfileTemplate)
	local Strings = require(Shared.Locale.Strings)
	local ReceiptProcessor = require(ServerScriptService.Server.Lib.ReceiptProcessor)

	describe("Monetization policy", function()
		it("sells only convenience or cosmetic items", function()
			for _, map in { Config.GamePasses, Config.Products } do
				for key, item in map do
					expect(Config.ALLOWED_CATEGORIES[item.category]).to.equal(true)
					-- 재화·배수·뽑기를 암시하는 키 금지
					for _, banned in { "fan", "double", "draw", "lucky", "gacha", "multiplier" } do
						expect(string.find(key, banned, 1, true)).to.equal(nil)
					end
				end
			end
		end)

		it("keeps undecided prices as sample data with ids unset", function()
			for _, map in { Config.GamePasses, Config.Products } do
				for _, item in map do
					expect(item.priceSample > 0).to.equal(true)
					expect(item.id).to.equal(0)
				end
			end
			expect(Strings.tables.ko["ui.price_sample"]:find("예시", 1, true)).to.be.ok()
		end)

		it("has no paid gacha pool", function()
			local count = 0
			for _ in Gacha.POOLS do
				count += 1
			end
			expect(count).to.equal(1)
			expect(Gacha.POOLS.standard).to.be.ok()
		end)

		it("maps every cosmetic pass to at least one cosmetic", function()
			for key, pass in Config.GamePasses do
				if pass.category == "cosmetic" then
					local found = false
					for _, item in CosmeticCatalog.list do
						found = found or item.passKey == key
					end
					expect(found).to.equal(true)
				end
			end
		end)

		it("gives pass and premium cosmetics only while entitled", function()
			local cosmetics = ProfileTemplate.new().cosmetics
			local none = { passes = {}, premium = false }
			local vip = { passes = { vip_lights = true }, premium = false }
			expect(CosmeticCatalog.equip(cosmetics, "vip_gold", none)).to.equal(false)
			expect(CosmeticCatalog.equip(cosmetics, "vip_gold", vip)).to.equal(true)
			expect(CosmeticCatalog.activeColor(cosmetics, vip)).to.be.ok()
			-- 패스가 사라지면 기본 조명으로 돌아간다(장착 값은 남아도 보이지 않음)
			expect(CosmeticCatalog.activeColor(cosmetics, none)).to.equal(nil)
			expect(CosmeticCatalog.grant(cosmetics, "vip_gold")).to.equal(false)
			expect(CosmeticCatalog.equip(cosmetics, "premium_aurora", { passes = {}, premium = true })).to.equal(
				true
			)
		end)
	end)

	describe("Grants", function()
		local function constructing()
			local profile = ProfileTemplate.new()
			for _, id in { "conveyor_basic", "dropper_speaker", "upgrade_mirror", "dropper_dance" } do
				profile.owned[id] = true
			end
			profile.fans = 1e6
			assert(BuildRules.purchase(profile, "stage_small_theater", 0))
			return profile
		end

		it("finishes the stage under construction", function()
			local profile = constructing()
			expect(Grants.buildBoost(profile, 0)).to.equal("finished")
			expect(profile.owned.stage_small_theater).to.equal(true)
			expect(profile.boostTokens).to.equal(0)
		end)

		it("stores a token when nothing is being built and uses it on the next stage", function()
			local profile = ProfileTemplate.new()
			local fansBefore = profile.fans
			expect(Grants.buildBoost(profile, 0)).to.equal("stored")
			expect(profile.boostTokens).to.equal(1)
			expect(profile.fans).to.equal(fansBefore) -- 재화로 바꿔 주지 않는다
			for _, id in { "conveyor_basic", "dropper_speaker", "upgrade_mirror", "dropper_dance" } do
				profile.owned[id] = true
			end
			profile.fans = 1e6
			expect(Grants.applyStoredBoost(profile)).to.equal(nil) -- 건설 중이 아니면 쓰지 않음
			BuildRules.purchase(profile, "stage_small_theater", 0)
			expect(Grants.applyStoredBoost(profile)).to.equal("stage_small_theater")
			expect(profile.boostTokens).to.equal(0)
			expect(profile.construction).to.equal(nil)
		end)

		it("records fireworks without touching fans", function()
			local profile = ProfileTemplate.new()
			expect(Grants.fireworks(profile)).to.equal(true)
			expect(profile.stats.fireworks).to.equal(1)
			expect(profile.fans).to.equal(0)
		end)
	end)

	describe("ProcessReceipt idempotency with real grants", function()
		local BOOST_ID, FIREWORKS_ID = 1001, 1002

		local function setup()
			local env = { profile = ProfileTemplate.new(), saveOk = true, saves = 0, effects = 0 }
			env.processor = ReceiptProcessor.new({
				getProfile = function()
					return env.profile
				end,
				save = function()
					env.saves += 1
					return env.saveOk
				end,
				productKeyForId = function(id)
					return if id == BOOST_ID
						then "build_boost"
						elseif id == FIREWORKS_ID then "cheer_fireworks"
						else nil
				end,
				handlers = {
					build_boost = function(profile)
						Grants.buildBoost(profile, 0)
						return true
					end,
					cheer_fireworks = function(profile)
						Grants.fireworks(profile)
						return true, function()
							env.effects += 1
						end
					end,
				},
			})
			return env
		end

		local function receipt(id, product)
			return { PurchaseId = id, PlayerId = 1, ProductId = product }
		end

		it("grants a repeated PurchaseId only once", function()
			local env = setup()
			for _ = 1, 3 do
				expect(ReceiptProcessor.process(env.processor, receipt("p1", BOOST_ID))).to.equal(
					"PurchaseGranted"
				)
			end
			expect(env.profile.boostTokens).to.equal(1)
		end)

		it("retries after a failed save without double granting", function()
			local env = setup()
			env.saveOk = false
			expect(ReceiptProcessor.process(env.processor, receipt("p2", FIREWORKS_ID))).to.equal(
				"NotProcessedYet"
			)
			expect(env.profile.stats.fireworks).to.equal(1)
			env.saveOk = true
			expect(ReceiptProcessor.process(env.processor, receipt("p2", FIREWORKS_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(env.profile.stats.fireworks).to.equal(1)
			expect(env.effects).to.equal(1) -- 연출도 한 번만
		end)

		it("treats different PurchaseIds as separate purchases", function()
			local env = setup()
			ReceiptProcessor.process(env.processor, receipt("a", BOOST_ID))
			ReceiptProcessor.process(env.processor, receipt("b", BOOST_ID))
			expect(env.profile.boostTokens).to.equal(2)
		end)

		it("refuses unknown products (removed fan packs, paid draws)", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("x", 9999))).to.equal("NotProcessedYet")
			expect(#env.profile.receipts).to.equal(0)
		end)
	end)

	describe("Monetization design (Phase 6 quality)", function()
		local RS = game:GetService("ReplicatedStorage")
		local Proposed = require(RS.Shared.Monetization.Proposed)
		local Premium = require(RS.Shared.Monetization.Premium)
		local Titles = require(RS.Shared.Cosmetics.Titles)

		it("keeps every pass and product on placeholder id 0 (example data, no real payments)", function()
			for _, map in { Config.GamePasses, Config.Products, Config.ProposedPasses } do
				for key, item in map do
					expect(item.id == 0 or key).to.equal(true)
					expect(item.priceSample > 0).to.equal(true)
				end
			end
		end)

		it("designs the requested double-fans pass only as a disabled proposal", function()
			local pass = Config.ProposedPasses.double_fans
			expect(pass).to.be.ok()
			expect(Config.GamePasses.double_fans).to.equal(nil) -- 상점 목록에 없음
			expect(Config.FeatureFlags.doubleFansPass).to.equal(false)
			expect(Config.isProposedEnabled("double_fans")).to.equal(false)
			-- 보유하고 있어도 플래그가 꺼져 있으면 배수 1
			expect(Proposed.fanMultiplier({ double_fans = true })).to.equal(1)
			-- 플래그를 켜도 ID 가 0 이면 여전히 비활성
			expect(Config.isProposedEnabled("double_fans", { doubleFansPass = true })).to.equal(false)
			expect(Config.isProposedEnabled("nope")).to.equal(false)
			expect(table.isfrozen(Config.FeatureFlags)).to.equal(true)
		end)

		it("keeps the paid catalog convenience/cosmetic only (no paid gacha, no currency)", function()
			for _, map in { Config.GamePasses, Config.Products } do
				for key, item in map do
					expect(Config.ALLOWED_CATEGORIES[item.category] == true or key).to.equal(true)
				end
			end
		end)

		it("gives Premium only convenience and cosmetic perks", function()
			for _, perk in Premium.PERKS do
				expect(perk.kind == "convenience" or perk.kind == "cosmetic").to.equal(true)
			end
			expect(Premium.collectorCapMultiplier(true)).to.equal(Config.PREMIUM_COLLECTOR_CAP_MULTIPLIER)
			expect(Premium.collectorCapMultiplier(false)).to.equal(1)
		end)

		it(
			"highlights Premium gently: after the tutorial, after 10 minutes, once, never for members",
			function()
				local base =
					{ isPremium = false, tutorialDone = true, sessionSeconds = 700, shownThisSession = false }
				expect(Premium.shouldHighlight(base)).to.equal(true)
				for field, value in
					{ isPremium = true, tutorialDone = false, sessionSeconds = 60, shownThisSession = true }
				do
					local context = table.clone(base)
					context[field] = value
					expect(Premium.shouldHighlight(context) == false or field).to.equal(true)
				end
			end
		)

		it("picks one name tag by priority (VIP > Premium > friend), looks only", function()
			local none = { owned = {}, equipped = "default" }
			local friend = { owned = { friend_lightstick = true }, equipped = "default" }
			expect(Titles.forPlayer(none, { passes = {}, premium = false })).to.equal(nil)
			expect(Titles.forPlayer(friend, { passes = {}, premium = false }).id).to.equal("friend")
			expect(Titles.forPlayer(friend, { passes = {}, premium = true }).id).to.equal("premium")
			expect(Titles.forPlayer(friend, { passes = { vip_lights = true }, premium = true }).id).to.equal(
				"vip"
			)
			for _, title in Titles.list do
				expect(Strings.tables.ko[title.textKey] ~= nil and Strings.tables.en[title.textKey] ~= nil).to.equal(
					true
				)
			end
		end)
	end)
end
