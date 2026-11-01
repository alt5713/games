-- Quality Phase 4: 진행 곡선 한곳 모음(Config/Progression)과 그것을 읽는 설정 표·항해 배지 규칙. 수치는 예시 데이터.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
	local Progression = require(Game.Config.Progression)
	local Upgrades = require(Game.Config.Upgrades)
	local Ships = require(Game.Config.Ships)
	local Systems = require(Game.Config.Systems)
	local Tutorial = require(Game.Config.Tutorial)
	local Daily = require(Game.Config.Daily)
	local Nodes = require(Game.Config.Nodes)
	local Raid = require(Game.Config.Raid)
	local Actions = require(Game.Actions)
	local Milestones = require(Game.Milestones)
	local Strings = require(Game.Locale.Strings)
	local H = require(game:GetService("ServerStorage").Tests.Specs.Helpers)

	describe("Progression is the single source of curve numbers", function()
		it("upgrade, ship, system, tutorial, daily, node and raid tables read it", function()
			for _, axis in Upgrades.list do
				expect(axis.baseCost).to.equal(Progression.UPGRADE_BASE[axis.id])
				expect(axis.growth).to.equal(Progression.UPGRADE_GROWTH[axis.id])
				expect(axis.perLevel).to.equal(Progression.UPGRADE_PER_LEVEL[axis.id])
				expect(axis.maxLevel).to.equal(Progression.UPGRADE_MAX_LEVEL)
				for level = 0, 10 do
					expect(UpgradeTree.cost(axis, level)).to.equal(Progression.upgradeCost(axis.id, level))
				end
			end
			for _, ship in Ships.list do
				expect(ship.price).to.equal(Progression.SHIP_PRICE[ship.id])
				expect(ship.upgradeCap).to.equal(Progression.SHIP_UPGRADE_CAP[ship.id])
			end
			for _, zone in Systems.list do
				expect(zone.unlockCost).to.equal(Progression.ZONE_UNLOCK[zone.id])
				expect(zone.requiresShipTier).to.equal(Progression.ZONE_TIER[zone.id])
			end
			for stage, reward in Tutorial.stageRewards do
				expect(reward.credits).to.equal(Progression.TUTORIAL_STAGE_REWARDS[stage])
			end
			for day, reward in Daily.loginRewards do
				expect(reward.credits).to.equal(Progression.LOGIN_REWARDS[day])
			end
			expect(Daily.PLAYTIME_REWARD).to.equal(Progression.PLAYTIME_REWARD)
			for _, node in Nodes.list do
				expect(node.hardness).to.equal(Progression.NODE_HARDNESS[node.rarity])
			end
			expect(Raid.POOL).to.equal(Progression.RAID_POOL)
			expect(Actions.DISCOVERY_BONUS_MULTIPLIER).to.equal(Progression.DISCOVERY_BONUS_MULTIPLIER)
		end)

		it("costs rise along the tree: ships by tier, systems by order, login days", function()
			for _, a in Ships.list do
				for _, b in Ships.list do
					if b.tier > a.tier then
						expect(b.price > a.price).to.equal(true)
					end
				end
			end
			local last = -1
			for _, zone in Systems.list do
				expect(zone.unlockCost > last).to.equal(true)
				last = zone.unlockCost
			end
			for day = 2, #Progression.LOGIN_REWARDS do
				expect(Progression.LOGIN_REWARDS[day] > Progression.LOGIN_REWARDS[day - 1]).to.equal(true)
			end
			local hard = Progression.NODE_HARDNESS
			expect(hard.common < hard.uncommon and hard.uncommon < hard.rare).to.equal(true)
			expect(hard.rare < hard.epic and hard.epic < hard.legendary).to.equal(true)
		end)

		it(
			"the next system costs less than one minute of a child's play times ten (no grind wall)",
			function()
				-- 보통 아이 30분 수입(시뮬레이션 약 1만) 기준으로 노을 성계 항로는 5분 수입보다 싸다
				expect(Progression.ZONE_UNLOCK.sunset <= 2000).to.equal(true)
				expect(Progression.SHIP_PRICE.mole < Progression.ZONE_UNLOCK.sunset).to.equal(true)
				expect(Progression.ZONE_UNLOCK.sunset < Progression.SHIP_PRICE.swallow).to.equal(true)
			end
		)
	end)

	describe("Voyage badges (Milestones)", function()
		it("have unique ids, rising targets per kind, small rewards and Korean/English goal text", function()
			local seen, last = {}, {}
			local ko, en = Strings.all("ko"), Strings.all("en")
			for _, m in Progression.MILESTONES do
				expect(seen[m.id]).to.equal(nil)
				seen[m.id] = true
				expect(m.target > (last[m.kind] or 0)).to.equal(true)
				last[m.kind] = m.target
				expect(m.reward >= 0 and m.reward <= 200).to.equal(true)
				expect(ko["goal." .. m.kind]).to.be.ok()
				expect(en["goal." .. m.kind]).to.be.ok()
			end
			for _, kind in Progression.MILESTONE_KINDS do
				expect(last[kind]).to.be.ok()
			end
		end)

		it("first-ship badges give no credits (keeps the first 10 minutes economy)", function()
			for _, track in Progression.MILESTONE_TRACKS do
				if track.badgeOnlyUntil then
					for _, m in Progression.MILESTONES do
						if m.kind == track.kind and m.target <= track.badgeOnlyUntil then
							expect(m.reward).to.equal(0)
						end
					end
				end
			end
		end)

		it("progress comes from existing records", function()
			local p = H.profile()
			p.stats.mined = 12
			p.stats.collected = 40
			p.stats.sold = 41
			p.totalEarned = 999
			p.discovery = { iron_ore = 3, blue_crystal = 1 }
			p.upgrades = { power = 2, capacity = 1, radius = 0 }
			p.stats.contractsDone = 2
			p.stats.warps = 1
			expect(Milestones.progress(p, "mine")).to.equal(12)
			expect(Milestones.progress(p, "collect")).to.equal(40)
			expect(Milestones.progress(p, "sell")).to.equal(41)
			expect(Milestones.progress(p, "earn")).to.equal(999)
			expect(Milestones.progress(p, "discover")).to.equal(2)
			expect(Milestones.progress(p, "upgrades")).to.equal(3)
			expect(Milestones.progress(p, "contracts")).to.equal(2)
			expect(Milestones.progress(p, "warps")).to.equal(1)
			expect(Milestones.progress(p, "nope")).to.equal(0)
		end)

		it("claims each badge once, one per kind per call, paying earned credits", function()
			local p = H.profile()
			p.stats.mined = 1000
			local first = Actions.claimMilestones(p)
			expect(#first).to.equal(1)
			expect(first[1].kind).to.equal("mine")
			expect(first[1].target).to.equal(Progression.MILESTONES[1].target)
			local count = 1
			while #Actions.claimMilestones(p) > 0 do
				count += 1
			end
			local expected = 0
			for _, m in Progression.MILESTONES do
				if m.kind == "mine" and m.target <= 1000 then
					expected += 1
				end
			end
			expect(count).to.equal(expected)
			expect(p.credits > 0).to.equal(true)
			expect(p.totalEarned).to.equal(p.credits)
			expect(#Actions.claimMilestones(p)).to.equal(0)
		end)

		it("shows the next badge of every kind with its progress", function()
			local p = H.profile()
			p.stats.mined = 3
			local nextOnes = Actions.nextMilestones(p)
			expect(#nextOnes).to.equal(#Progression.MILESTONE_KINDS)
			for _, n in nextOnes do
				if n.kind == "mine" then
					expect(n.progress).to.equal(3)
					expect(n.target).to.equal(Progression.MILESTONES[1].target)
				end
			end
		end)

		it("v3 save moves to v4 and marks already reached badges without paying them again", function()
			local ProfileMigrations = require(Game.Data.ProfileMigrations)
			local ProfileTemplate = require(Game.Data.ProfileTemplate)
			local old = ProfileTemplate.new() :: any
			old.version = 3
			old.milestones = nil
			old.welcome = nil
			old.settings = nil
			old.sessions.previousAt = nil
			old.sessions.lastAt = H.NOW - 3 * 86400
			old.stats.mined = 500
			old.credits = 1234
			old.totalEarned = 5000
			local p = ProfileMigrations.prepare(old)
			expect(p.version).to.equal(ProfileTemplate.VERSION)
			expect(p.sessions.previousAt).to.equal(H.NOW - 3 * 86400)
			expect(p.settings.language).to.equal("")
			expect(p.welcome.lastShownDay).to.equal(-1)
			expect(p.milestones.done[Progression.MILESTONES[1].id]).to.equal(true)
			local credits = p.credits
			for _, grant in Actions.claimMilestones(p) do
				expect(grant.target > 500 or grant.kind ~= "mine").to.equal(true)
			end
			expect(p.credits >= credits).to.equal(true)
		end)

		it("milestone message reads as a full Korean sentence", function()
			local Text = require(Game.Locale.Text)
			Strings.setLanguage("ko")
			local text = Text.format("msg.milestone", { goal = "goal.mine", target = 40, credits = 12 })
			expect(text).to.equal("항해 배지! 바위 40개 깨기 (+12 크레딧)")
		end)
	end)
end
