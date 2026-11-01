return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Balance = require(Shared.Game.Config.Balance)
	local DailyQuests = require(Shared.Game.DailyQuests)
	local LoginRewards = require(Shared.Game.LoginRewards)
	local NextGoal = require(Shared.Game.NextGoal)
	local Retention = require(Shared.Game.Retention)
	local Progress = require(Shared.Game.Progress)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Snapshot = require(Shared.Game.Snapshot)
	local Strings = require(Shared.Game.Locale.Strings)
	local Levels = require(Shared.Levels)
	local Skins = require(Shared.Game.Config.Skins)

	local DAY = 86400
	local NOW = 20000 * DAY + 3600

	local function passLevels(profile, n)
		for i = 1, n do
			profile.levels[Levels.list[i].id] =
				{ stars = 3, bestTime = 1, bestMoves = 1, bestPieces = 1, clears = 1, skipped = false }
		end
	end

	describe("daily quests", function()
		it("gives three different quests a day, the first one easy, same for everyone", function()
			for day = 19000, 19060 do
				local quests = DailyQuests.forDay(day)
				expect(#quests).to.equal(Balance.QUESTS.PER_DAY)
				expect(quests[1].easy).to.equal(true)
				local events = {}
				for _, q in quests do
					expect(events[q.event]).to.equal(nil)
					events[q.event] = true
				end
				expect(DailyQuests.forDay(day)[2].key).to.equal(quests[2].key)
			end
		end)

		it("counts only matching actions, then claims once for hint tokens", function()
			local profile = ProfileTemplate.new()
			DailyQuests.refresh(profile, NOW)
			local first = DailyQuests.byKey[profile.quests.keys[1]]
			local ok, reason = DailyQuests.claim(profile, NOW, 1)
			expect(ok).to.equal(false)
			expect(reason).to.equal("not_done")
			local finished = {}
			for _ = 1, first.target do
				for _, i in DailyQuests.record(profile, NOW, first.event) do
					table.insert(finished, i)
				end
			end
			expect(table.find(finished, 1)).to.be.ok()
			-- 넘쳐도 목표에서 멈춘다
			DailyQuests.record(profile, NOW, first.event, 50)
			expect(profile.quests.progress[1]).to.equal(first.target)
			local tokens = profile.hints.tokens
			local claimed, _, hints = DailyQuests.claim(profile, NOW, 1)
			expect(claimed).to.equal(true)
			expect(profile.hints.tokens).to.equal(tokens + hints)
			expect(hints).to.equal(Balance.QUESTS.REWARD_HINTS)
			expect(DailyQuests.claim(profile, NOW, 1)).to.equal(false)
			expect(DailyQuests.claim(profile, NOW, 9)).to.equal(false)
		end)

		it("resets the next day", function()
			local profile = ProfileTemplate.new()
			DailyQuests.record(profile, NOW, "place", 99)
			DailyQuests.refresh(profile, NOW + DAY)
			for i = 1, Balance.QUESTS.PER_DAY do
				expect(profile.quests.progress[i]).to.equal(0)
				expect(profile.quests.claimed[i]).to.equal(false)
			end
		end)

		it("every quest text exists in both languages", function()
			for _, def in DailyQuests.POOL do
				expect(Strings.has(def.textKey, "ko") and Strings.has(def.textKey, "en")).to.equal(true)
				expect(def.target >= 1).to.equal(true)
			end
		end)
	end)

	describe("check-in calendar", function()
		it("one claim a day, advancing by days claimed (missing a day loses nothing)", function()
			local profile = ProfileTemplate.new()
			expect(LoginRewards.available(profile, NOW)).to.equal(true)
			local ok, reward, slot = LoginRewards.claim(profile, NOW)
			expect(ok).to.equal(true)
			expect(slot).to.equal(1)
			expect(profile.hints.tokens).to.equal(reward.hints)
			expect(LoginRewards.claim(profile, NOW)).to.equal(false)
			-- 사흘 빠졌다 와도 2칸째
			local _, _, slot2 = LoginRewards.claim(profile, NOW + 4 * DAY)
			expect(slot2).to.equal(2)
		end)

		it("day 7 unlocks the sunset skin (cosmetic only) and the cycle repeats", function()
			local profile = ProfileTemplate.new()
			for d = 1, LoginRewards.CYCLE do
				LoginRewards.claim(profile, NOW + d * DAY)
			end
			expect(profile.unlocks.sunset).to.equal(true)
			expect(Progress.setSkin(profile, "sunset", {})).to.equal(true)
			expect(LoginRewards.nextSlot(profile)).to.equal(1)
			local fresh = ProfileTemplate.new()
			local ok, reason = Progress.setSkin(fresh, "sunset", {})
			expect(ok).to.equal(false)
			expect(reason).to.equal("need_login")
			expect(Skins.byKey.sunset.pass).to.equal(nil)
		end)

		it("rewards are only game currency or cosmetics", function()
			for _, reward in Balance.LOGIN_CALENDAR do
				for key in reward do
					expect(key == "hints" or key == "skips" or key == "unlock").to.equal(true)
				end
				if reward.unlock then
					expect(Skins.byKey[reward.unlock]).to.be.ok()
				end
			end
		end)
	end)

	describe("next goal and welcome back", function()
		it("always has a goal, in priority order", function()
			local profile = ProfileTemplate.new()
			expect(NextGoal.compute(profile, NOW).kind).to.equal("tutorial")
			profile.tutorial = { step = 3, done = true }
			expect(NextGoal.compute(profile, NOW).kind).to.equal("login")
			LoginRewards.claim(profile, NOW)
			local goal = NextGoal.compute(profile, NOW)
			expect(goal.kind).to.equal("level")
			expect(goal.levelId).to.equal(Levels.list[1].id)
			DailyQuests.record(profile, NOW, "place", 99)
			expect(NextGoal.compute(profile, NOW).kind).to.equal("quest")
			DailyQuests.claim(profile, NOW, 1)
			passLevels(profile, Levels.count)
			for i = 2, 3 do
				profile.quests.claimed[i] = true
			end
			expect(NextGoal.compute(profile, NOW).kind).to.equal("daily")
			Progress.recordDaily(profile, NOW)
			expect(NextGoal.compute(profile, NOW).kind).to.equal("sandbox")
			profile.levels[Levels.list[5].id].stars = 2
			expect(NextGoal.compute(profile, NOW).kind).to.equal("three_star")
		end)

		it("welcome back only for returning players after a few days", function()
			local days = Balance.RETENTION.RETURN_NOTICE_DAYS
			expect(
				Retention.welcomeBack({ isNew = true, newDay = true, returning = false, daysAway = 0 }, days)
			).to.equal(nil)
			expect(
				Retention.welcomeBack({ isNew = false, newDay = true, returning = false, daysAway = 1 }, days)
			).to.equal(nil)
			local w = Retention.welcomeBack(
				{ isNew = false, newDay = true, returning = false, daysAway = days },
				days
			)
			expect(w.daysAway).to.equal(days)
		end)

		it("snapshot carries quests, calendar, claimable count and next goal", function()
			local state = Snapshot.build(ProfileTemplate.new(), { now = NOW, passes = {} })
			expect(#state.quests).to.equal(Balance.QUESTS.PER_DAY)
			expect(state.login.available).to.equal(true)
			expect(state.claimable).to.equal(1)
			expect(state.nextGoal.kind).to.equal("tutorial")
			for _, key in
				{
					"goal.tutorial",
					"goal.login",
					"goal.quest",
					"goal.level",
					"goal.daily",
					"goal.three_star",
					"goal.sandbox",
				}
			do
				expect(Strings.has(key, "en")).to.equal(true)
			end
		end)
	end)
end
