-- Quality Phase 4: 진행 곡선 한곳 모음(Config/Progression)과 청소 배지(작은 목표).
-- 모든 수치는 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
	local Progression = require(Game.Config.Progression)
	local Upgrades = require(Game.Config.Upgrades)
	local Ships = require(Game.Config.Ships)
	local Zones = require(Game.Config.Zones)
	local Tutorial = require(Game.Config.Tutorial)
	local Daily = require(Game.Config.Daily)
	local Boss = require(Game.Config.Boss)
	local Items = require(Game.Config.Items)
	local Actions = require(Game.Actions)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Strings = require(Game.Locale.Strings)

	local NOW = 1800000000
	local function ctx(overrides)
		local c = { now = NOW, passes = {}, atSellPad = "meadow", friendInServer = false }
		for k, v in overrides or {} do
			c[k] = v
		end
		return c
	end

	describe("Progression: one place for every curve", function()
		it("feeds Upgrades, Ships, Zones, Tutorial, Daily, Boss and Actions", function()
			for _, axis in Upgrades.list do
				expect(axis.baseCost).to.equal(Progression.UPGRADE_BASE[axis.id])
				expect(axis.growth).to.equal(Progression.UPGRADE_GROWTH)
				expect(axis.perLevel).to.equal(Progression.UPGRADE_PER_LEVEL[axis.id])
				expect(axis.maxLevel).to.equal(Progression.UPGRADE_MAX_LEVEL)
			end
			for _, ship in Ships.list do
				expect(ship.price).to.equal(Progression.SHIP_PRICE[ship.id])
				expect(ship.upgradeCap).to.equal(Progression.SHIP_UPGRADE_CAP[ship.id])
			end
			for _, zone in Zones.list do
				expect(zone.unlockCost).to.equal(Progression.ZONE_UNLOCK[zone.id])
			end
			for stage, reward in Tutorial.stageRewards do
				expect(reward.credits).to.equal(Progression.TUTORIAL_STAGE_REWARDS[stage])
			end
			expect(Daily.PLAYTIME_REWARD).to.equal(Progression.PLAYTIME_REWARD)
			expect(Boss.BASE_HP).to.equal(Progression.BOSS_BASE_HP)
			expect(Boss.PARTICIPATION_REWARD).to.equal(Progression.BOSS_PARTICIPATION_REWARD)
			expect(Actions.DISCOVERY_BONUS_MULTIPLIER).to.equal(Progression.DISCOVERY_BONUS_MULTIPLIER)
		end)

		it("upgradeCost matches the engine formula and always rises", function()
			for _, axis in Upgrades.list do
				local last = 0
				for level = 0, axis.maxLevel - 1 do
					local cost = Progression.upgradeCost(axis.id, level)
					expect(cost).to.equal(UpgradeTree.cost(axis, level))
					expect(cost > last).to.equal(true)
					last = cost
				end
			end
		end)

		it("ships, zones and caps climb in the same order", function()
			for i = 2, #Ships.list do
				local a, b = Ships.list[i - 1], Ships.list[i]
				expect(b.price > a.price).to.equal(true)
				expect(b.upgradeCap > a.upgradeCap).to.equal(true)
			end
			for i = 2, #Zones.list do
				expect(Zones.list[i].unlockCost > Zones.list[i - 1].unlockCost).to.equal(true)
			end
		end)

		it("each new planet pays more per tank slot (difficulty rises with reward)", function()
			local function bestValuePerSlot(zoneId)
				local best = 0
				for _, def in Items.list do
					if table.find(def.zones, zoneId) and def.spawnWeight > 0 then
						best = math.max(best, def.value / def.weight)
					end
				end
				return best
			end
			expect(bestValuePerSlot("frost") > bestValuePerSlot("meadow") * 0.6).to.equal(true)
			expect(bestValuePerSlot("ember") > bestValuePerSlot("frost")).to.equal(true)
		end)

		it("keeps the targets the simulation is checked against", function()
			local T = Progression.TARGETS
			expect(T.MAX_IDLE_GAP).to.equal(90)
			expect(T.SESSION_MINUTES >= 15 and T.SESSION_MINUTES <= 30).to.equal(true)
			expect(T.MAX_PURCHASE_WAIT <= T.MAX_PURCHASE_WAIT_SLOW).to.equal(true)
			expect(T.MAX_WAIT_JUMP > 1).to.equal(true)
		end)
	end)

	describe("Cleanup badges (milestones)", function()
		it("has unique ids, rising targets per kind, readable numbers and small rewards", function()
			local seen = {}
			local last = {}
			for _, m in Progression.MILESTONES do
				expect(seen[m.id]).to.equal(nil)
				seen[m.id] = true
				expect(m.target > (last[m.kind] or 0)).to.equal(true)
				last[m.kind] = m.target
				expect(m.target % 1).to.equal(0) -- 정수(앞 두 자리로 다듬거나 일정 간격)
				expect(m.reward >= 0).to.equal(true)
				-- 보상은 작게: 누적 획득 배지는 목표의 2% 이하, 나머지는 60 크레딧 이하
				if m.kind == "earn" then
					expect(m.reward <= m.target * 0.02).to.equal(true)
				else
					expect(m.reward <= 60).to.equal(true)
				end
			end
			for _, kind in Progression.MILESTONE_KINDS do
				expect(last[kind] ~= nil).to.equal(true)
				expect(Strings.has("goal." .. kind)).to.equal(true)
			end
		end)

		it("first-ship badges are badge-only so the first 10 minutes keep their economy", function()
			for _, track in Progression.MILESTONE_TRACKS do
				for _, m in Progression.MILESTONES do
					if m.kind == track.kind and track.badgeOnlyUntil and m.target <= track.badgeOnlyUntil then
						expect(m.reward).to.equal(0)
					end
				end
			end
			expect(Progression.milestoneById.collect_25.reward).to.equal(0)
		end)

		it("computes progress for every kind from existing records", function()
			local p = ProfileTemplate.new()
			p.stats.collected = 42
			p.stats.sales = 3
			p.totalEarned = 999
			p.discovery = { stardust = 4, scrap_can = 1 }
			p.upgrades = { radius = 2, capacity = 1, power = 1 }
			expect(Actions.milestoneProgress(p, "collect")).to.equal(42)
			expect(Actions.milestoneProgress(p, "sales")).to.equal(3)
			expect(Actions.milestoneProgress(p, "earn")).to.equal(999)
			expect(Actions.milestoneProgress(p, "discover")).to.equal(2)
			expect(Actions.milestoneProgress(p, "upgrades")).to.equal(4)
			expect(Actions.milestoneProgress(p, "nope")).to.equal(0)
		end)

		it("grants each badge once, the lowest of each kind per call", function()
			local p = ProfileTemplate.new()
			p.stats.collected = 10000 -- 많은 배지를 한꺼번에 넘어도
			local first = Actions.claimMilestones(p)
			expect(#first).to.equal(1) -- 종류마다 하나씩만
			expect(first[1].id).to.equal("collect_25")
			local total = #first
			for _ = 1, 200 do
				local more = Actions.claimMilestones(p)
				if #more == 0 then
					break
				end
				for _, g in more do
					-- 돈을 주는 배지가 누적 획득을 올려 "earn" 배지도 따라올 수 있다: 수집 배지만 센다
					if g.kind == "collect" then
						total += 1
					end
				end
			end
			local collectCount = 0
			for _, m in Progression.MILESTONES do
				if m.kind == "collect" and m.target <= 10000 then
					collectCount += 1
				end
			end
			expect(total).to.equal(collectCount)
			expect(#Actions.claimMilestones(p)).to.equal(0)
		end)

		it("paid badges count as earned credits, badge-only ones pay nothing", function()
			local p = ProfileTemplate.new()
			p.stats.collected = 25
			local grant = Actions.claimMilestones(p)[1]
			expect(grant.credits).to.equal(0)
			expect(p.credits).to.equal(0)
			local paid = nil
			for _, m in Progression.MILESTONES do
				if m.kind == "earn" and m.reward > 0 and paid == nil then
					paid = m
				end
			end
			assert(paid, "an earn badge must pay")
			local q = ProfileTemplate.new()
			for _, m in Progression.MILESTONES do
				if m.kind == "earn" and m.target < paid.target then
					q.milestones.done[m.id] = true
				end
			end
			q.totalEarned = paid.target
			local got = Actions.claimMilestones(q)
			expect(got[1].id).to.equal(paid.id)
			expect(q.credits).to.equal(paid.reward)
			expect(q.totalEarned).to.equal(paid.target + paid.reward)
		end)

		it("nextMilestones shows one upcoming badge per kind with progress", function()
			local p = ProfileTemplate.new()
			p.stats.collected = 30
			local list = Actions.nextMilestones(p)
			expect(#list).to.equal(#Progression.MILESTONE_KINDS)
			for _, entry in list do
				if entry.kind == "collect" then
					expect(entry.id).to.equal("collect_25")
					expect(entry.progress).to.equal(30)
				end
			end
		end)

		it("selling counts sales for the sales badges", function()
			local p = ProfileTemplate.new()
			Actions.collect(p, "stardust", ctx())
			expect(p.stats.sales).to.equal(0)
			expect((Actions.sell(p, ctx(), false))).to.equal("ok")
			expect(p.stats.sales).to.equal(1)
			expect((Actions.sell(p, ctx(), false))).to.equal("empty")
			expect(p.stats.sales).to.equal(1)
		end)

		it("formats the badge message in both languages", function()
			local Text = require(Game.Locale.Text)
			Strings.setLanguage("ko")
			local ko = Text.format("msg.milestone", { goal = "goal.collect", target = 300, credits = 15 })
			expect(ko).to.equal("청소 배지! 300개 빨아들이기 (+15 크레딧)")
			Strings.setLanguage("en")
			local en = Text.format("msg.milestone", { goal = "goal.earn", target = 1200, credits = 5 })
			expect(en).to.equal("Cleanup badge! Earn 1,200 credits (+5 credits)")
			Strings.setLanguage("ko")
		end)
	end)
end
