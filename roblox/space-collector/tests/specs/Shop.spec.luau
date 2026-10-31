-- Quality Phase 6: 수익화 설계 — 편의 패스, VIP 외형, Premium 전용 외형·편의, 애매한 상품 기본 비활성.
-- 페이투윈·유료 가챠 금지, 게임 패스·상품 id 는 모두 0, 가격은 예시 데이터.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Benefits = require(Engine.Monetization.Benefits)
	local Validate = require(Engine.Security.Validate)
	local Day = require(Engine.Util.Day)
	local Actions = require(Game.Actions)
	local Monetization = require(Game.Config.Monetization)
	local Remotes = require(Game.Net.Remotes)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Daily = require(Game.Config.Daily)
	local Strings = require(Game.Locale.Strings)

	local NOW = 1800000000

	local function ctx(passes, premium)
		return { now = NOW, passes = passes or {}, premium = premium, atSellPad = nil }
	end

	local function everything()
		local list = {}
		for _, group in { Monetization.allPasses, Monetization.products } do
			for _, entry in group do
				table.insert(list, entry)
			end
		end
		return list
	end

	describe("Shop catalogue", function()
		it("every item is example data with id 0 and a non-pay-to-win kind", function()
			local allowed = { cosmetic = true, convenience = true, timesaver = true }
			for _, entry in everything() do
				expect(entry.example).to.equal(true)
				expect(entry.id).to.equal(0)
				expect(entry.examplePriceRobux > 0).to.equal(true)
				expect(allowed[entry.kind]).to.equal(true)
				expect(type(entry.enabled)).to.equal("boolean")
				expect(Strings.has(entry.nameKey) and Strings.has(entry.descKey)).to.equal(true)
				-- id 가 0 이라 지금은 아무것도 팔지 않는다
				expect(Monetization.isOnSale(entry)).to.equal(false)
			end
		end)

		it("keeps the questionable items switched off until the owner decides", function()
			expect(Monetization.passByKey.double_tank.enabled).to.equal(false)
			expect(Monetization.productByKey.credits_small.enabled).to.equal(false)
			expect(Monetization.productByKey.credits_large.enabled).to.equal(false)
			for _, entry in everything() do
				if not entry.enabled then
					expect(type(entry.decision)).to.equal("string")
				end
			end
			expect(Monetization.premium.UPSELL_PROMPT_ENABLED).to.equal(false)
			-- 켜고 id 를 넣어야만 판다
			expect(Monetization.isOnSale({ enabled = true, id = 123 })).to.equal(true)
			expect(Monetization.isOnSale({ enabled = false, id = 123 })).to.equal(false)
		end)

		it(
			"still honours a receipt for a switched-off product (never take money without granting)",
			function()
				local p = ProfileTemplate.new()
				expect(Actions.grantProduct(p, "credits_small", NOW)).to.equal(true)
				expect(p.credits).to.equal(Monetization.productByKey.credits_small.credits)
			end
		)

		it(
			"lets the client ask for every listed key (the server answers 'on hold' or 'coming soon')",
			function()
				for _, entry in everything() do
					expect((Validate.args(Remotes.Rules.PromptPurchase.args, entry.key))).to.equal(true)
				end
				expect((Validate.args(Remotes.Rules.PromptPurchase.args, "gacha_box"))).to.equal(false)
			end
		)

		it("sells no random boxes at all", function()
			for _, entry in everything() do
				expect(entry.key:find("box") == nil and entry.key:find("gacha") == nil).to.equal(true)
			end
		end)
	end)

	describe("Comfort pass (convenience)", function()
		it("only uses allowed convenience effects", function()
			expect(#Benefits.validateEffects(Monetization.extraPassEffects, Monetization.EXTRA_EFFECT_FIELDS)).to.equal(
				0
			)
			for field in Monetization.EXTRA_EFFECT_FIELDS do
				expect(Benefits.FORBIDDEN[field]).to.equal(nil)
			end
		end)

		it("does nothing without the pass", function()
			local p = ProfileTemplate.new()
			Actions.refreshDaily(p, ctx())
			p.quests.progress[1] = 99999
			expect(Actions.autoClaim(p, ctx())).to.equal(nil)
			expect(p.quests.claimed[1]).to.equal(false)
		end)

		it("claims finished jobs and the flight box for exactly the normal reward", function()
			local function setup()
				local p = ProfileTemplate.new()
				Actions.refreshDaily(p, ctx())
				for i = 1, #p.quests.ids do
					p.quests.progress[i] = 99999
				end
				p.playtime = { day = Day.index(NOW), seconds = Daily.PLAYTIME_GOAL_SECONDS, claimed = false }
				return p
			end
			local auto = setup()
			local result = Actions.autoClaim(auto, ctx({ comfort = true })) :: any
			expect(#result.quests).to.equal(Daily.QUESTS_PER_DAY)
			expect(result.playtime).to.equal(Daily.PLAYTIME_REWARD)
			local manual = setup()
			for i = 1, #manual.quests.ids do
				Actions.claimQuest(manual, i, ctx())
			end
			Actions.claimPlaytime(manual, ctx())
			expect(auto.credits).to.equal(manual.credits)
			expect(auto.totalEarned).to.equal(manual.totalEarned)
			-- 두 번째에는 받을 것이 없다
			expect(Actions.autoClaim(auto, ctx({ comfort = true }))).to.equal(nil)
		end)

		it("does not change ship stats", function()
			local p = ProfileTemplate.new()
			local a = Actions.stats(p, ctx())
			local b = Actions.stats(p, ctx({ comfort = true }))
			for key, value in a do
				expect(b[key]).to.equal(value)
			end
		end)
	end)

	describe("Premium (Premium Payouts friendly perks, looks and convenience only)", function()
		it("unlocks the Premium trail only for Premium members", function()
			local p = ProfileTemplate.new()
			expect(Actions.canUseTrail(p, "premium", ctx())).to.equal(false)
			expect(Actions.canUseTrail(p, "premium", ctx(nil, true))).to.equal(true)
			expect(Actions.setTrail(p, "premium", ctx(nil, false))).to.equal(false)
			expect(Actions.setTrail(p, "premium", ctx(nil, true))).to.equal(true)
			expect(p.cosmetics.trail).to.equal("premium")
		end)

		it("auto-claims the login reward with the same amount as a manual claim", function()
			local auto = ProfileTemplate.new()
			local manual = ProfileTemplate.new()
			local reward = Actions.premiumAutoDaily(auto, ctx(nil, true))
			local same = Actions.claimDaily(manual, ctx())
			expect(reward).to.be.ok()
			expect((reward :: any).credits).to.equal((same :: any).credits)
			expect(auto.credits).to.equal(manual.credits)
			expect((Actions.premiumAutoDaily(auto, ctx(nil, true)))).to.equal(nil) -- 하루 한 번
			local other = ProfileTemplate.new()
			expect((Actions.premiumAutoDaily(other, ctx(nil, false)))).to.equal(nil)
			expect(other.credits).to.equal(0)
		end)

		it("gives no stat or price advantage", function()
			local p = ProfileTemplate.new()
			local a = Actions.stats(p, ctx())
			local b = Actions.stats(p, ctx(nil, true))
			for key, value in a do
				expect(b[key]).to.equal(value)
			end
			expect(Actions.sellMultiplier(ctx(nil, true), "meadow")).to.equal(
				Actions.sellMultiplier(ctx(), "meadow")
			)
		end)
	end)

	describe("VIP looks", function()
		it("has a paint color and trails that are looks only", function()
			expect(#Monetization.VIP_PAINT).to.equal(3)
			local p = ProfileTemplate.new()
			local a = Actions.stats(p, ctx())
			local b = Actions.stats(p, ctx({ vip = true }))
			for key, value in a do
				expect(b[key]).to.equal(value)
			end
			for _, trail in Monetization.VIP_TRAILS do
				expect(Strings.has("trail." .. trail)).to.equal(true)
			end
			expect(Strings.has("trail.premium")).to.equal(true)
		end)
	end)
end
