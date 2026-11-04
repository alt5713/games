-- Quality Phase 6: 수익화 설계(결정 대기 상품 끔, 편의 패스 자동 받기, VIP 도색, Premium 외형·편의). 가격·id 는 예시 데이터.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Benefits = require(Engine.Monetization.Benefits)
	local Actions = require(Game.Actions)
	local Snapshot = require(Game.Snapshot)
	local Monetization = require(Game.Config.Monetization)
	local Daily = require(Game.Config.Daily)
	local Remotes = require(Game.Net.Remotes)
	local Strings = require(Game.Locale.Strings)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local function finishQuest(p, index)
		local def = Daily.questById[p.quests.ids[index]]
		p.quests.progress[index] = def.target
		return def.reward
	end

	describe("Shop design", function()
		it("keeps every price and id as example data (id 0, nothing on sale yet)", function()
			expect(Monetization.PRICES_ARE_EXAMPLES).to.equal(true)
			for _, list in { Monetization.allPasses, Monetization.products } do
				for _, entry in list do
					expect(entry.id).to.equal(0)
					expect(entry.example).to.equal(true)
					expect(Monetization.isOnSale(entry)).to.equal(false)
					expect(type(entry.enabled)).to.equal("boolean")
				end
			end
		end)

		it("turns off the borderline items until the owner decides (each has a decision id)", function()
			local off = {}
			for _, list in { Monetization.allPasses, Monetization.products } do
				for _, entry in list do
					if not entry.enabled then
						expect(type(entry.decision)).to.equal("string")
						off[entry.key] = entry.decision
					end
				end
			end
			expect(off.cargo_plus).to.equal("D3")
			expect(off.credits_pack).to.equal("D2")
			expect(off.market_intel).to.equal("D4")
			-- 확실한 편의·외형 상품은 켜져 있다
			expect(Monetization.allPassByKey.auto_route.enabled).to.equal(true)
			expect(Monetization.allPassByKey.vip.enabled).to.equal(true)
			expect(Monetization.allPassByKey.comfort.enabled).to.equal(true)
			expect(Monetization.productByKey.fuel_refill.enabled).to.equal(true)
		end)

		it("an old receipt for a turned-off product is still granted (never lose a purchase)", function()
			local p = H.profile()
			expect(Actions.grantProduct(p, "credits_pack", H.NOW)).to.equal(true)
			expect(p.credits > 0).to.equal(true)
			expect(p.totalEarned).to.equal(0)
		end)

		it("the comfort pass only has allowed convenience effects", function()
			expect(#Benefits.validateEffects(Monetization.extraPassEffects, Monetization.EXTRA_EFFECT_FIELDS)).to.equal(
				0
			)
			for _, pass in Monetization.extraPasses do
				expect(pass.kind).to.equal("convenience")
				for field in pass.effect do
					expect(Benefits.FORBIDDEN[field]).to.equal(nil)
				end
			end
			-- 금지 효과는 허용 목록에 넣어도 거부된다
			expect(#Benefits.validateEffects({ x = { sellMultiplier = 2 } }, { sellMultiplier = true }) > 0).to.equal(
				true
			)
		end)

		it("the shop texts exist in Korean and English and say example price / decision pending", function()
			local ko, en = Strings.all("ko"), Strings.all("en")
			for _, pass in Monetization.extraPasses do
				expect(ko[pass.nameKey] ~= nil and en[pass.descKey] ~= nil).to.equal(true)
			end
			for _, key in
				{
					"shop.pending_price",
					"shop.premium_title",
					"shop.premium_perks",
					"shop.premium_note",
					"shop.premium_active",
					"shop.premium_member_only",
					"trail.premium",
					"trail.premium.how",
				}
			do
				expect(ko[key] ~= nil and en[key] ~= nil).to.equal(true)
			end
			Strings.setLanguage("ko")
			expect(
				string.find(Strings.format("shop.pending_price", { price = 199 }), "예시", 1, true) ~= nil
			).to.equal(true)
		end)

		it("comfort pass and new keys are purchasable only through the validated list", function()
			local check = Remotes.Rules.PromptPurchase.args[1]
			expect((check("comfort"))).to.equal(true)
			expect((check("free_credits"))).to.equal(false)
			expect((Remotes.Rules.SetTrail.args[1]("premium"))).to.equal(true)
		end)
	end)

	describe("Comfort pass: auto-claim", function()
		it("does nothing without the pass", function()
			local p = H.veteran()
			local c = H.ctx()
			Actions.refreshDaily(p, c)
			finishQuest(p, 1)
			expect(Actions.autoClaim(p, c)).to.equal(nil)
			expect(p.quests.claimed[1] == true).to.equal(false)
		end)

		it("claims finished requests and the flight box with the same amounts as by hand", function()
			local p = H.veteran()
			local c = H.ctx({ passes = { comfort = true } })
			Actions.refreshDaily(p, c)
			local reward = finishQuest(p, 2)
			for _ = 1, Daily.PLAYTIME_GOAL_SECONDS // 5 do
				Actions.tickPlaytime(p, c, 5) -- 서버 루프처럼 5초씩
			end
			local got = Actions.autoClaim(p, c)
			expect(got).to.be.ok()
			expect(got.quests).to.equal(1)
			expect(got.playtime).to.equal(true)
			expect(got.credits).to.equal(reward + Daily.PLAYTIME_REWARD)
			expect(p.credits).to.equal(reward + Daily.PLAYTIME_REWARD)
			expect(p.quests.claimed[1] == true).to.equal(false) -- 안 끝난 의뢰는 그대로
			expect(Actions.autoClaim(p, c)).to.equal(nil) -- 두 번 받지 않음
		end)

		it("waits until the tutorial is done (tutorial rewards stay hands-on)", function()
			local p = H.profile()
			local c = H.ctx({ passes = { comfort = true } })
			Actions.refreshDaily(p, c)
			finishQuest(p, 1)
			expect(Actions.autoClaim(p, c)).to.equal(nil)
		end)

		it("changes no stats", function()
			local plain = Actions.stats(H.veteran(), H.ctx())
			local comfy = Actions.stats(H.veteran(), H.ctx({ passes = { comfort = true } }))
			for key, value in plain do
				expect(comfy[key]).to.equal(value)
			end
		end)
	end)

	describe("Roblox Premium perks (looks and comfort only)", function()
		it("the Starfield trail is for Premium members only", function()
			local p = H.veteran()
			expect(Actions.canUseTrail(p, "premium", H.ctx())).to.equal(false)
			expect(Actions.setTrail(p, "premium", H.ctx())).to.equal(false)
			expect(Actions.canUseTrail(p, "premium", H.ctx({ premium = true }))).to.equal(true)
			expect(Actions.setTrail(p, "premium", H.ctx({ premium = true }))).to.equal(true)
		end)

		it("auto check-in gives exactly the normal daily gift, once a day", function()
			local p = H.veteran()
			expect((Actions.premiumDaily(p, H.ctx()))).to.equal(nil)
			local reward, streak = Actions.premiumDaily(p, H.ctx({ premium = true }))
			expect(reward.credits).to.equal(Daily.loginRewards[1].credits)
			expect(streak).to.equal(1)
			expect((Actions.premiumDaily(p, H.ctx({ premium = true })))).to.equal(nil)
		end)

		it("gives no stats and never prompts to subscribe until decided", function()
			local plain = Actions.stats(H.veteran(), H.ctx())
			local member = Actions.stats(H.veteran(), H.ctx({ premium = true }))
			for key, value in plain do
				expect(member[key]).to.equal(value)
			end
			expect(Monetization.premium.UPSELL_PROMPT_ENABLED).to.equal(false)
			expect(Monetization.premium.UPSELL_DECISION).to.equal("D5")
		end)

		it("the snapshot tells the shop whether perks are active", function()
			local state = Snapshot.build(H.veteran(), H.ctx({ premium = true, passes = { comfort = true } }))
			expect(state.premium).to.equal(true)
			expect(state.autoClaim).to.equal(true)
			expect(state.passes.comfort).to.equal(true)
			expect(state.trails.premium).to.equal(true)
		end)

		it("VIP paint color is part of the cosmetics table", function()
			expect(#Monetization.VIP_PAINT).to.equal(3)
			expect(Monetization.trails[Monetization.premium.TRAIL]).to.be.ok()
		end)
	end)
end
