-- Quality Phase 5: 리텐션(복귀 안내·HUD 오늘 패널)·다음 목표·언어 저장. 시각·크레딧은 예시 데이터.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Day = require(Engine.Util.Day)
	local RateLimiter = require(Engine.Security.RateLimiter)
	local Actions = require(Game.Actions)
	local NextGoal = require(Game.NextGoal)
	local Retention = require(Game.Retention)
	local Snapshot = require(Game.Snapshot)
	local Progression = require(Game.Config.Progression)
	local Daily = require(Game.Config.Daily)
	local Remotes = require(Game.Net.Remotes)
	local Strings = require(Game.Locale.Strings)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local DAY = 86400

	local function returning(daysAway)
		local p = H.veteran()
		Actions.beginSession(p, H.NOW - daysAway * DAY)
		Actions.beginSession(p, H.NOW)
		return p
	end

	describe("Welcome back window", function()
		it("does not show on the very first visit or during the tutorial", function()
			local p = H.profile()
			Actions.beginSession(p, H.NOW)
			expect(Retention.welcome(p, H.NOW)).to.equal(nil)
			local tut = H.profile()
			Actions.beginSession(tut, H.NOW - 2 * DAY)
			Actions.beginSession(tut, H.NOW)
			expect(Retention.welcome(tut, H.NOW)).to.equal(nil)
		end)

		it("does not show when coming back on the same day", function()
			local p = H.veteran()
			Actions.beginSession(p, H.NOW - 60)
			Actions.beginSession(p, H.NOW)
			if Day.index(H.NOW - 60) == Day.index(H.NOW) then
				expect(Retention.welcome(p, H.NOW)).to.equal(nil)
			end
		end)

		it("shows how many days, today's gift, requests, rich vein and demand", function()
			local p = returning(3)
			local info = Retention.welcome(p, H.NOW)
			expect(info).to.be.ok()
			expect(info.days).to.equal(3)
			expect(info.canClaim).to.equal(true)
			expect(info.loginCredits).to.equal(Progression.LOGIN_REWARDS[1])
			expect(info.questCount).to.equal(Daily.QUESTS_PER_DAY)
			local station, item = Actions.dailyDemand(Day.index(H.NOW))
			expect(info.demandStation).to.equal(station)
			expect(info.demandItem).to.equal(item)
			expect(info.featuredSite).to.equal(Actions.featuredSite(Day.index(H.NOW)))
		end)

		it("keeps the streak message when yesterday's gift was taken", function()
			local p = returning(1)
			Actions.claimDaily(p, H.ctx({ now = H.NOW - DAY }))
			local info = Retention.welcome(p, H.NOW)
			expect(info.streakKept).to.equal(true)
			expect(info.nextStreak).to.equal(2)
		end)

		it("shows once a day: Got it hides it until tomorrow", function()
			local p = returning(2)
			expect(Retention.ackWelcome(p, H.NOW)).to.equal(true)
			expect(Retention.welcome(p, H.NOW)).to.equal(nil)
			expect(Retention.ackWelcome(p, H.NOW)).to.equal(false)
			Actions.beginSession(p, H.NOW + DAY + 10)
			expect(Retention.welcome(p, H.NOW + DAY + 10)).to.be.ok()
		end)

		it("remembers the previous visit time in the session record", function()
			local p = H.veteran()
			Actions.beginSession(p, H.NOW - 5 * DAY)
			expect(p.sessions.previousAt).to.equal(0)
			Actions.beginSession(p, H.NOW)
			expect(p.sessions.previousAt).to.equal(H.NOW - 5 * DAY)
		end)
	end)

	describe("HUD Today panel", function()
		it("lists check-in, three requests and the 10-minute box with progress", function()
			local p = H.veteran()
			local c = H.ctx()
			Actions.refreshDaily(p, c)
			local rows = Retention.dailyPanel(p, H.NOW)
			expect(#rows).to.equal(1 + Daily.QUESTS_PER_DAY + 1)
			expect(rows[1].kind).to.equal("login")
			expect(rows[1].claimable).to.equal(true)
			expect(rows[#rows].kind).to.equal("playtime")
			expect(rows[#rows].target).to.equal(Daily.PLAYTIME_GOAL_SECONDS)
			for _, row in rows do
				expect(row.ratio >= 0 and row.ratio <= 1).to.equal(true)
				expect(Strings.has(row.textKey)).to.equal(true)
			end
		end)

		it("marks finished requests as claimable and claimed ones as done", function()
			local p = H.veteran()
			local c = H.ctx()
			Actions.refreshDaily(p, c)
			local def = Daily.questById[p.quests.ids[1]]
			p.quests.progress[1] = def.target
			local rows = Retention.dailyPanel(p, H.NOW)
			expect(rows[2].claimable).to.equal(true)
			expect(rows[2].ratio).to.equal(1)
			Actions.claimQuest(p, 1, c)
			rows = Retention.dailyPanel(p, H.NOW)
			expect(rows[2].claimed).to.equal(true)
			expect(rows[2].claimable).to.equal(false)
			Actions.claimDaily(p, c)
			expect(Retention.dailyPanel(p, H.NOW)[1].claimed).to.equal(true)
		end)
	end)

	describe("Next goal (always visible after the tutorial)", function()
		it("stays out of the way during the tutorial", function()
			expect(NextGoal.compute(H.profile(), H.NOW)).to.equal(nil)
		end)

		it("first asks to claim gifts, then points at the next purchase", function()
			local p = H.veteran()
			local claim = NextGoal.compute(p, H.NOW)
			expect(claim.kind).to.equal("claim")
			expect(claim.menu).to.equal("daily")
			Actions.claimDaily(p, H.ctx())
			p.credits = 0
			local g = NextGoal.compute(p, H.NOW)
			expect(g.kind).to.equal("upgrade")
			expect(g.ready).to.equal(false)
		end)

		it("suggests a cheap upgrade early and the Mole once savings pass 60%", function()
			local p = H.veteran()
			Actions.claimDaily(p, H.ctx())
			p.credits = 100
			local early = NextGoal.compute(p, H.NOW)
			expect(early.kind).to.equal("upgrade")
			expect(early.ready).to.equal(true)
			p.credits = math.ceil(Progression.SHIP_PRICE.mole * Progression.SAVE_FROM)
			local saving = NextGoal.compute(p, H.NOW)
			expect(saving.kind).to.equal("ship")
			expect(saving.id).to.equal("mole")
			expect(saving.ready).to.equal(false)
			p.credits = Progression.SHIP_PRICE.mole
			expect(NextGoal.compute(p, H.NOW).ready).to.equal(true)
		end)

		it("follows the same goal order as the balance simulator", function()
			local p = H.veteran()
			Actions.claimDaily(p, H.ctx())
			p.ships.owned.mole = true
			p.credits = Progression.ZONE_UNLOCK.sunset
			local zone = NextGoal.compute(p, H.NOW)
			expect(zone.kind).to.equal("zone")
			expect(zone.id).to.equal("sunset")
			expect(zone.menu).to.equal("starmap")
			Actions.unlockZone(p, "sunset")
			local warp = NextGoal.compute(p, H.NOW)
			expect(warp.kind).to.equal("warp")
			expect(warp.id).to.equal("sunset")
			p.zones.current = "sunset"
			p.credits = Progression.SHIP_PRICE.swallow
			local ship = NextGoal.compute(p, H.NOW)
			expect(ship.kind).to.equal("ship")
			expect(ship.id).to.equal("swallow")
		end)

		it("falls back to upgrades and then the closest badge when the ship tree is done", function()
			local p = H.veteran()
			Actions.claimDaily(p, H.ctx())
			for shipId in Progression.SHIP_PRICE do
				p.ships.owned[shipId] = true
			end
			for zoneId in Progression.ZONE_UNLOCK do
				p.zones.unlocked[zoneId] = true
			end
			p.zones.current = "abyss"
			p.ships.equipped = "whale"
			p.credits = 0
			expect(NextGoal.compute(p, H.NOW).kind).to.equal("upgrade")
			for axisId in p.upgrades do
				p.upgrades[axisId] = Progression.UPGRADE_MAX_LEVEL
			end
			local badge = NextGoal.compute(p, H.NOW)
			expect(badge.kind).to.equal("badge")
			expect(Strings.has(badge.args.goal)).to.equal(true)
		end)

		it("every next-goal and retention text exists in Korean and English", function()
			local ko, en = Strings.all("ko"), Strings.all("en")
			for _, list in { NextGoal.TEXT_KEYS, Retention.TEXT_KEYS } do
				for _, key in list do
					expect(ko[key] ~= nil and en[key] ~= nil).to.equal(true)
				end
			end
		end)
	end)

	describe("Saved language and new remotes", function()
		it("saves only ko / en", function()
			local p = H.profile()
			expect(Actions.setLanguage(p, "en")).to.equal(true)
			expect(p.settings.language).to.equal("en")
			expect(Actions.setLanguage(p, "en")).to.equal(false)
			expect(Actions.setLanguage(p, "fr")).to.equal(false)
			expect(Actions.setLanguage(p, "")).to.equal(false)
			expect(p.settings.language).to.equal("en")
		end)

		it("AckWelcome and SetLanguage are rate limited and validated", function()
			for _, name in { "AckWelcome", "SetLanguage" } do
				expect(Remotes.ToServer[name]).to.equal(name)
				local rule = Remotes.Rules[name]
				expect(rule).to.be.ok()
				expect(rule.capacity <= 3).to.equal(true)
				local limiter = RateLimiter.new(rule.capacity, rule.refill, function()
					return 0
				end)
				local allowed = 0
				for _ = 1, 20 do
					if RateLimiter.allow(limiter, "u") then
						allowed += 1
					end
				end
				expect(allowed).to.equal(rule.capacity)
			end
			local check = Remotes.Rules.SetLanguage.args[1]
			expect((check("ko"))).to.equal(true)
			expect((check("en"))).to.equal(true)
			expect((check("xx"))).to.equal(false)
			expect((check(5))).to.equal(false)
			expect(#Remotes.Rules.AckWelcome.args).to.equal(0)
		end)

		it("the snapshot carries next goal, Today panel, welcome and language", function()
			local p = returning(2)
			p.settings.language = "en"
			local state = Snapshot.build(p, H.docked())
			expect(state.nextGoal).to.be.ok()
			expect(#state.dailyPanel >= 2).to.equal(true)
			expect(state.welcome).to.be.ok()
			expect(state.language).to.equal("en")
		end)
	end)
end
