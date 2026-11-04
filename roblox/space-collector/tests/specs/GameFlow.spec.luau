return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Snapshot = require(Game.Snapshot)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Items = require(Game.Config.Items)
	local Daily = require(Game.Config.Daily)
	local Day = require(ReplicatedStorage.Shared.Engine.Util.Day)

	local NOW = 1800000000 -- 예시 시각

	local function ctx(overrides)
		local c = { now = NOW, passes = {}, atSellPad = nil, friendInServer = false }
		for k, v in overrides or {} do
			c[k] = v
		end
		return c
	end

	-- 오늘의 별똥별 행성이 아닌 패드(보너스 없는 가격 확인용)
	local function plainPad()
		local featured = Actions.featuredZone(Day.index(NOW))
		for _, id in { "meadow", "frost", "ember" } do
			if id ~= featured then
				return id
			end
		end
		return "meadow"
	end

	local function fill(profile, itemId, n, c)
		for _ = 1, n do
			if Actions.collect(profile, itemId, c or ctx()) == nil then
				return false
			end
		end
		return true
	end

	describe("Actions: collect", function()
		it("loads cargo, records discovery once with a bonus", function()
			local p = ProfileTemplate.new()
			local r = Actions.collect(p, "stardust", ctx())
			expect(r.newDiscovery).to.equal(true)
			expect(r.discoveryBonus).to.equal(Items.byId.stardust.value * Actions.DISCOVERY_BONUS_MULTIPLIER)
			expect(p.cargo.items.stardust).to.equal(1)
			local r2 = Actions.collect(p, "stardust", ctx())
			expect(r2.newDiscovery).to.equal(false)
		end)

		it("refuses items above the ship's power and unknown items", function()
			local p = ProfileTemplate.new()
			expect(Actions.collect(p, "lost_robot", ctx())).to.equal(nil)
			expect(Actions.collect(p, "nope", ctx())).to.equal(nil)
			expect(p.cargo.used).to.equal(0)
		end)

		it("stops at capacity and reports a full tank", function()
			local p = ProfileTemplate.new()
			expect(fill(p, "stardust", 19)).to.equal(true)
			local last = Actions.collect(p, "stardust", ctx())
			expect(last.tankFull).to.equal(true)
			expect(Actions.collect(p, "stardust", ctx())).to.equal(nil)
			expect(p.cargo.used).to.equal(20)
		end)

		it("double tank pass doubles capacity", function()
			local p = ProfileTemplate.new()
			local c = ctx({ passes = { double_tank = true } })
			expect(fill(p, "stardust", 40, c)).to.equal(true)
			expect(Actions.collect(p, "stardust", c)).to.equal(nil)
		end)
	end)

	describe("Actions: sell", function()
		it("requires being at a sell pad", function()
			local p = ProfileTemplate.new()
			fill(p, "stardust", 5)
			expect((Actions.sell(p, ctx()))).to.equal("not_at_pad")
			expect(p.cargo.used).to.equal(5)
		end)

		it("sells at a pad and pays credits", function()
			local p = ProfileTemplate.new()
			fill(p, "stardust", 5)
			local before = p.credits
			local reason, sale = Actions.sell(p, ctx({ atSellPad = plainPad() }))
			expect(reason).to.equal("ok")
			expect(sale.earned).to.equal(5 * Items.byId.stardust.value)
			expect(p.credits).to.equal(before + sale.earned)
			expect(p.cargo.used).to.equal(0)
			expect((Actions.sell(p, ctx({ atSellPad = plainPad() })))).to.equal("empty")
		end)

		it("auto sell works anywhere only with the pass", function()
			local p = ProfileTemplate.new()
			fill(p, "stardust", 3)
			expect((Actions.sell(p, ctx(), true))).to.equal("not_at_pad")
			expect((Actions.sell(p, ctx({ passes = { auto_sell = true } }), true))).to.equal("ok")
		end)

		it("applies the featured planet bonus at that planet's pad", function()
			local featured = Actions.featuredZone(Day.index(NOW))
			local p = ProfileTemplate.new()
			for _ = 1, 10 do
				Actions.collect(p, "stardust", ctx())
			end
			local _, sale = Actions.sell(p, ctx({ atSellPad = featured }))
			expect(sale.earned).to.equal(
				math.floor(Items.byId.stardust.value * Daily.FEATURED_ZONE_BONUS + 0.5) * 10
			)
		end)

		it("friend bonus raises the sale", function()
			local pad = plainPad()
			local a, b = ProfileTemplate.new(), ProfileTemplate.new()
			for _, p in { a, b } do
				p.upgrades.power = 1
				fill(p, "scrap_can", 5)
			end
			local _, plain = Actions.sell(a, ctx({ atSellPad = pad }))
			local _, bonus = Actions.sell(b, ctx({ atSellPad = pad, friendInServer = true }))
			expect(bonus.earned > plain.earned).to.equal(true)
		end)
	end)

	describe("Actions: tutorial (first 5 minutes)", function()
		it("walks through every step with real game actions", function()
			local p = ProfileTemplate.new()
			local c = ctx()
			expect(Actions.tutorialClientEvent(p, "launch")).to.equal(true)
			fill(p, "stardust", 5)
			expect(p.tutorial.step).to.equal(3)
			fill(p, "stardust", 15)
			expect(p.tutorial.step).to.equal(4)
			Actions.sell(p, ctx({ atSellPad = "meadow" }))
			expect(p.tutorial.step).to.equal(5)
			-- 첫 흡입 힘 업그레이드는 무료
			local creditsBefore = p.credits
			expect(Actions.isUpgradeFree(p, "power")).to.equal(true)
			expect(Actions.isUpgradeFree(p, "radius")).to.equal(false)
			local reason, cost = Actions.buyUpgrade(p, "power")
			expect(reason).to.equal("ok")
			expect(cost).to.equal(0)
			expect(p.credits).to.equal(creditsBefore)
			expect(p.tutorial.step).to.equal(6)
			-- 이제 tier 2(깡통 잔해)를 빨아들일 수 있다
			expect(Actions.stats(p, c).power >= 2).to.equal(true)
			expect(Actions.collect(p, "scrap_can", c)).to.be.ok()
			expect(p.tutorial.step).to.equal(7)
			expect(Actions.tutorialClientEvent(p, "open_starmap")).to.equal(true)
			expect(p.tutorial.done).to.equal(true)
		end)

		it("ignores client events other than launch/open_starmap", function()
			local p = ProfileTemplate.new()
			expect(Actions.tutorialClientEvent(p, "sell")).to.equal(false)
			Actions.skipTutorial(p)
			expect(p.tutorial.done).to.equal(true)
			expect(Actions.isUpgradeFree(p, "power")).to.equal(false)
		end)
	end)

	describe("Actions: progression loop", function()
		it("earns, upgrades, buys the next ship and unlocks the next planet", function()
			local p = ProfileTemplate.new()
			Actions.skipTutorial(p)
			p.credits = 5000
			expect((Actions.buyUpgrade(p, "radius"))).to.equal("ok")
			expect((Actions.unlockZone(p, "frost"))).to.equal("requires_ship")
			expect(Actions.buyShip(p, "bunny")).to.equal("ok")
			expect((Actions.unlockZone(p, "frost"))).to.equal("ok")
			expect((Actions.travel(p, "frost", ctx()))).to.equal("ok")
			expect(p.zones.current).to.equal("frost")
			expect(Actions.equipShip(p, "sparrow")).to.equal("ok")
			expect(Actions.ship(p).id).to.equal("sparrow")
		end)

		it("credit packs cannot skip the ship tree", function()
			local p = ProfileTemplate.new()
			expect(Actions.grantProduct(p, "credits_large", NOW)).to.equal(true)
			expect(p.totalEarned).to.equal(0)
			expect(Actions.buyShip(p, "whale")).to.equal("requires_ship")
		end)
	end)

	describe("Actions: retention loop", function()
		it("daily login pays once per day and adds a boost on day 4", function()
			local p = ProfileTemplate.new()
			local reward = Actions.claimDaily(p, ctx())
			expect(reward.credits).to.equal(Daily.loginRewards[1].credits)
			expect((Actions.claimDaily(p, ctx()))).to.equal(nil)
			for day = 1, 3 do
				Actions.claimDaily(p, ctx({ now = NOW + day * 86400 }))
			end
			expect(p.daily.streak).to.equal(4)
			expect((p.boosts.suction or 0) > NOW + 3 * 86400).to.equal(true)
		end)

		it("quests progress from play and pay once", function()
			local p = ProfileTemplate.new()
			Actions.refreshDaily(p, ctx())
			expect(#p.quests.ids).to.equal(Daily.QUESTS_PER_DAY)
			-- 모든 종류의 이벤트를 넉넉히 발생시킨다
			p.upgrades.power = 1
			for _ = 1, 12 do
				fill(p, "stardust", 10)
				fill(p, "scrap_can", 5)
				Actions.sell(p, ctx({ atSellPad = "meadow" }))
			end
			p.zones.unlocked.frost = true
			Actions.travel(p, "frost", ctx())
			Actions.travel(p, "meadow", ctx())
			Actions.recordBossHit(p, 100, ctx())
			local paid = 0
			for index = 1, Daily.QUESTS_PER_DAY do
				local reward = Actions.claimQuest(p, index, ctx())
				expect(reward).to.be.ok()
				paid += reward
				expect(Actions.claimQuest(p, index, ctx())).to.equal(nil)
			end
			expect(paid > 0).to.equal(true)
		end)

		it("playtime box unlocks after 10 minutes", function()
			local p = ProfileTemplate.new()
			for _ = 1, 9 do
				Actions.tickPlaytime(p, ctx(), 60)
			end
			expect(Actions.claimPlaytime(p, ctx())).to.equal(nil)
			Actions.tickPlaytime(p, ctx(), 60)
			expect(Actions.claimPlaytime(p, ctx())).to.equal(Daily.PLAYTIME_REWARD)
			expect(Actions.claimPlaytime(p, ctx())).to.equal(nil)
		end)
	end)

	describe("Actions: monetization", function()
		it("boost product doubles pull speed for 30 minutes", function()
			local p = ProfileTemplate.new()
			local base = Actions.stats(p, ctx()).pullSpeed
			expect(Actions.grantProduct(p, "boost_suction_30m", NOW)).to.equal(true)
			expect(Actions.stats(p, ctx()).pullSpeed).to.equal(base * 2)
			expect(Actions.stats(p, ctx({ now = NOW + 1801 })).pullSpeed).to.equal(base)
		end)

		it("VIP trails need the VIP pass", function()
			local p = ProfileTemplate.new()
			expect(Actions.setTrail(p, "gold", ctx())).to.equal(false)
			expect(Actions.setTrail(p, "gold", ctx({ passes = { vip = true } }))).to.equal(true)
			expect(Actions.setTrail(p, "default", ctx())).to.equal(true)
			expect(Actions.setTrail(p, "hacked", ctx({ passes = { vip = true } }))).to.equal(false)
		end)

		it("VIP does not change stats", function()
			local p = ProfileTemplate.new()
			local a = Actions.stats(p, ctx())
			local b = Actions.stats(p, ctx({ passes = { vip = true } }))
			for k, v in a do
				expect(b[k]).to.equal(v)
			end
		end)

		it("rejects unknown products", function()
			local p = ProfileTemplate.new()
			expect(Actions.grantProduct(p, "mystery_box", NOW)).to.equal(false)
		end)
	end)

	describe("Snapshot", function()
		it("builds a complete client state", function()
			local p = ProfileTemplate.new()
			local s = Snapshot.build(p, ctx({ passes = { auto_sell = true } }))
			expect(s.credits).to.equal(0)
			expect(s.cargo.capacity).to.equal(20)
			expect(#s.ships).to.equal(5)
			expect(#s.upgrades).to.equal(3)
			expect(#s.zones).to.equal(3)
			expect(#s.quests).to.equal(Daily.QUESTS_PER_DAY)
			expect(s.tutorial.stepId).to.equal("launch")
			expect(s.daily.canClaim).to.equal(true)
			expect(s.autoSell).to.equal(true)
			expect(s.passes.vip).to.equal(false)
			expect(s.discoveryTotal).to.equal(#Items.list)
		end)
	end)
end
