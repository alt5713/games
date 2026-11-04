-- Quality Phase 5: 리텐션 — 항상 보이는 다음 목표(Game/NextGoal), HUD 오늘 패널·복귀 안내 창(Game/Retention),
-- 언어 저장. 모든 수치는 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Day = require(Engine.Util.Day)
	local Validate = require(Engine.Security.Validate)
	local Actions = require(Game.Actions)
	local NextGoal = require(Game.NextGoal)
	local Retention = require(Game.Retention)
	local Snapshot = require(Game.Snapshot)
	local Remotes = require(Game.Net.Remotes)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local Daily = require(Game.Config.Daily)
	local Ships = require(Game.Config.Ships)
	local Zones = require(Game.Config.Zones)
	local Strings = require(Game.Locale.Strings)
	local Progression = require(Game.Config.Progression)

	local NOW = 1800000000
	local TODAY = Day.index(NOW)

	local function graduate()
		local p = ProfileTemplate.new()
		p.tutorial.done = true
		p.tutorial.step = 8
		-- 오늘 출석·의뢰·상자를 이미 처리한 상태(받을 선물 없음)
		p.daily.lastClaimDay = TODAY
		p.daily.streak = 1
		Actions.refreshDaily(p, { now = NOW, passes = {} })
		return p
	end

	describe("NextGoal (always-visible next target)", function()
		it("stays out of the way during the tutorial", function()
			expect(NextGoal.compute(ProfileTemplate.new(), NOW)).to.equal(nil)
		end)

		it("points at gifts first", function()
			local p = graduate()
			p.daily.lastClaimDay = TODAY - 1
			local goal = NextGoal.compute(p, NOW) :: any
			expect(goal.kind).to.equal("claim")
			expect(goal.menu).to.equal("daily")
			expect(goal.ready).to.equal(true)
		end)

		it("shows the cheapest upgrade with progress, ready when affordable", function()
			local p = graduate()
			p.credits = 20
			local goal = NextGoal.compute(p, NOW) :: any
			expect(goal.kind).to.equal("upgrade")
			expect(goal.id).to.equal("radius")
			expect(goal.target).to.equal(Progression.upgradeCost("radius", 0))
			expect(math.abs(goal.ratio - 20 / goal.target) < 1e-9).to.equal(true)
			expect(goal.ready).to.equal(false)
			expect(goal.menu).to.equal("upgrades")
			p.credits = 999
			expect((NextGoal.compute(p, NOW) :: any).ready).to.equal(true)
		end)

		it("moves on to the next ship once the starter ship is maxed", function()
			local p = graduate()
			local cap = Ships.byId.sparrow.upgradeCap
			p.upgrades = { radius = cap, capacity = cap, power = cap }
			local goal = NextGoal.compute(p, NOW) :: any
			expect(goal.kind).to.equal("ship")
			expect(goal.id).to.equal("bunny")
			expect(goal.target).to.equal(Ships.byId.bunny.price)
			expect(goal.menu).to.equal("shipyard")
		end)

		it("recommends the next planet once the ship tier allows it and upgrades get pricey", function()
			local p = graduate()
			p.ships.owned.bunny = true
			p.ships.equipped = "bunny"
			p.upgrades = { radius = 6, capacity = 6, power = 6 }
			local goal = NextGoal.compute(p, NOW) :: any
			-- 가장 싼 업그레이드(반경 6→7, 465) × 7 ≥ 서리 항로 2,500 → 행성
			expect(goal.kind).to.equal("zone")
			expect(goal.id).to.equal("frost")
			expect(goal.target).to.equal(Zones.byId.frost.unlockCost)
			expect(goal.menu).to.equal("starmap")
			-- 업그레이드가 아직 싸면(반경 5→6, 321 × 7 < 2,500) 먼저 업그레이드
			p.upgrades = { radius = 5, capacity = 6, power = 6 }
			expect((NextGoal.compute(p, NOW) :: any).kind).to.equal("upgrade")
		end)

		it("falls back to the nearest badge when everything is maxed", function()
			local p = graduate()
			for _, ship in Ships.list do
				p.ships.owned[ship.id] = true
			end
			p.ships.equipped = "comet"
			for _, zone in Zones.list do
				p.zones.unlocked[zone.id] = true
			end
			p.upgrades = { radius = 25, capacity = 25, power = 25 }
			local goal = NextGoal.compute(p, NOW) :: any
			expect(goal.kind).to.equal("badge")
		end)

		it("has every text in both languages", function()
			for _, key in NextGoal.TEXT_KEYS do
				expect(Strings.has(key)).to.equal(true)
				expect(Strings.getIn("en", key) ~= Strings.getIn("ko", key)).to.equal(true)
			end
		end)
	end)

	describe("Welcome-back window", function()
		local function returning(daysAway)
			local p = graduate()
			p.daily.lastClaimDay = TODAY - daysAway
			p.sessions.lastAt = NOW - daysAway * Day.SECONDS
			p.sessions.lastDay = TODAY - daysAway
			Actions.beginSession(p, NOW)
			return p
		end

		it("remembers the previous visit when a session starts", function()
			local p = ProfileTemplate.new()
			Actions.beginSession(p, NOW - 100)
			expect(p.sessions.previousAt).to.equal(0)
			Actions.beginSession(p, NOW)
			expect(p.sessions.previousAt).to.equal(NOW - 100)
		end)

		it("does not show on a first visit, a same-day revisit or during the tutorial", function()
			local first = graduate()
			Actions.beginSession(first, NOW)
			expect(Retention.welcome(first, NOW)).to.equal(nil)
			local sameDay = graduate()
			sameDay.sessions.lastAt = NOW - 60
			Actions.beginSession(sameDay, NOW)
			expect(Retention.welcome(sameDay, NOW)).to.equal(nil)
			local learner = returning(2)
			learner.tutorial.done = false
			expect(Retention.welcome(learner, NOW)).to.equal(nil)
		end)

		it("tells how long it has been and whether the streak continues", function()
			local yesterday = Retention.welcome(returning(1), NOW) :: any
			expect(yesterday.days).to.equal(1)
			expect(yesterday.streakKept).to.equal(true)
			expect(yesterday.nextStreak).to.equal(2)
			expect(yesterday.loginCredits).to.equal(Daily.loginRewards[2].credits)
			expect(yesterday.canClaim).to.equal(true)
			local week = Retention.welcome(returning(5), NOW) :: any
			expect(week.days).to.equal(5)
			expect(week.streakKept).to.equal(false)
			expect(week.loginCredits).to.equal(Daily.loginRewards[1].credits)
			expect(week.questCount).to.equal(Daily.QUESTS_PER_DAY)
			expect(Zones.byId[week.featuredZone]).to.be.ok()
		end)

		it("shows once per day after the kid taps OK", function()
			local p = returning(2)
			expect(Retention.welcome(p, NOW)).to.be.ok()
			expect(Retention.ackWelcome(p, NOW)).to.equal(true)
			expect(Retention.welcome(p, NOW)).to.equal(nil)
			expect(Retention.ackWelcome(p, NOW)).to.equal(false)
		end)

		it("has every text in both languages", function()
			for _, key in Retention.TEXT_KEYS do
				expect(Strings.has(key)).to.equal(true)
				expect(Strings.getIn("en", key) ~= Strings.getIn("ko", key)).to.equal(true)
			end
		end)
	end)

	describe("Today panel (login + 3 jobs + flight box)", function()
		it("lists login, three jobs and the flight box with progress", function()
			local p = ProfileTemplate.new()
			Actions.refreshDaily(p, { now = NOW, passes = {} })
			local rows = Retention.dailyPanel(p, NOW)
			expect(#rows).to.equal(2 + Daily.QUESTS_PER_DAY)
			expect(rows[1].kind).to.equal("login")
			expect(rows[1].claimable).to.equal(true)
			for i = 2, 1 + Daily.QUESTS_PER_DAY do
				expect(rows[i].kind).to.equal("quest")
				expect(rows[i].index).to.equal(i - 1)
				expect(rows[i].claimable).to.equal(false)
			end
			expect(rows[#rows].kind).to.equal("playtime")
			expect(rows[#rows].ratio).to.equal(0)
		end)

		it("marks finished jobs claimable, claimed ones done, and fills the flight bar", function()
			local p = ProfileTemplate.new()
			local c = { now = NOW, passes = {} }
			Actions.refreshDaily(p, c)
			local def = Daily.questById[p.quests.ids[1]]
			p.quests.progress[1] = def.target
			p.quests.progress[2] = 999999
			p.quests.claimed[2] = true
			Actions.tickPlaytime(p, c, 60)
			Actions.tickPlaytime(p, c, 60)
			Actions.tickPlaytime(p, c, 60)
			Actions.claimDaily(p, c)
			local rows = Retention.dailyPanel(p, NOW)
			expect(rows[1].claimable).to.equal(false)
			expect(rows[1].claimed).to.equal(true)
			expect(rows[2].claimable).to.equal(true)
			expect(rows[3].claimed).to.equal(true)
			expect(rows[3].claimable).to.equal(false)
			expect(rows[3].progress <= rows[3].target).to.equal(true)
			expect(math.abs(rows[#rows].ratio - 180 / Daily.PLAYTIME_GOAL_SECONDS) < 1e-9).to.equal(true)
		end)
	end)

	describe("Saved language", function()
		it("stores auto / ko / en and ignores anything else", function()
			local p = ProfileTemplate.new()
			expect(Actions.setLanguage(p, "en")).to.equal(true)
			expect(p.settings.language).to.equal("en")
			expect(Actions.setLanguage(p, "en")).to.equal(false)
			expect(Actions.setLanguage(p, "fr")).to.equal(false)
			expect(p.settings.language).to.equal("en")
			expect(Actions.setLanguage(p, "auto")).to.equal(true)
			expect(p.settings.language).to.equal("")
		end)

		it("repairs an unknown saved language on load", function()
			local p = ProfileTemplate.new() :: any
			p.settings.language = "xx"
			expect(ProfileMigrations.prepare(p).settings.language).to.equal("")
		end)

		it("validates the new remotes", function()
			expect((Validate.args(Remotes.Rules.SetLanguage.args, "ko"))).to.equal(true)
			expect((Validate.args(Remotes.Rules.SetLanguage.args, "auto"))).to.equal(true)
			expect((Validate.args(Remotes.Rules.SetLanguage.args, "jp"))).to.equal(false)
			expect((Validate.args(Remotes.Rules.SetLanguage.args, 1))).to.equal(false)
			expect((Validate.args(Remotes.Rules.AckWelcome.args))).to.equal(true)
			expect((Validate.args(Remotes.Rules.AckWelcome.args, "x"))).to.equal(false)
		end)
	end)

	describe("Snapshot carries the retention UI", function()
		it("sends next goal, today panel, welcome and language", function()
			local p = graduate()
			p.credits = 10
			p.settings.language = "en"
			local s = Snapshot.build(p, { now = NOW, passes = {}, atSellPad = nil })
			expect(s.nextGoal).to.be.ok()
			expect(s.nextGoal.kind).to.equal("upgrade")
			expect(#s.dailyPanel).to.equal(2 + Daily.QUESTS_PER_DAY)
			expect(s.welcome).to.equal(nil)
			expect(s.language).to.equal("en")
		end)
	end)
end
