--[[
	품질 Phase 5: 리텐션 — 일일 퀘스트 3개, 일일 보상 패널(도장 7칸), 복귀 안내, 늘 보이는 다음 목표, 프로필 v5
]]
return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local DailyQuests = require(Shared.Game.DailyQuests)
	local Onboarding = require(Shared.Game.Onboarding)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Remotes = require(Shared.Game.Net.Remotes)
	local Retention = require(Shared.Game.Retention)
	local Snapshot = require(Shared.Game.Snapshot)
	local Strings = require(Shared.Game.Locale.Strings)

	describe("daily quests", function()
		it(
			"three a day — one easy, one medium, one hard — the same for everyone on that UTC day",
			function()
				for day = 1, 60 do
					local keys = DailyQuests.pick(day)
					expect(#keys).to.equal(DailyQuests.COUNT)
					for tier, key in keys do
						expect(DailyQuests.byKey[key].tier).to.equal(tier)
					end
					local again = DailyQuests.pick(day)
					expect(table.concat(again, ",")).to.equal(table.concat(keys, ","))
				end
				-- 날마다 바뀐다(60일 동안 조합이 여러 가지)
				local combos = {}
				for day = 1, 60 do
					combos[table.concat(DailyQuests.pick(day), ",")] = true
				end
				local n = 0
				for _ in combos do
					n += 1
				end
				expect(n >= 6).to.equal(true)
			end
		)

		it("progress only from server-seen events, capped at the target, unknown events ignored", function()
			local q = DailyQuests.new()
			expect(DailyQuests.ensureDay(q, 100)).to.equal(true)
			expect(DailyQuests.ensureDay(q, 100)).to.equal(false)
			local first = q.list[1]
			local def = DailyQuests.byKey[first.key]
			local finished = {}
			for _ = 1, def.target + 5 do
				for _, key in DailyQuests.event(q, def.event) do
					table.insert(finished, key)
				end
			end
			expect(first.progress).to.equal(def.target)
			expect(#finished >= 1).to.equal(true)
			expect(#DailyQuests.event(q, "teleport")).to.equal(0)
			expect(#DailyQuests.event(q, def.event, -10)).to.equal(0)
		end)

		it("claim: only when done, only once; all three claimed gives a one-time bonus", function()
			local q = DailyQuests.new()
			DailyQuests.ensureDay(q, 200)
			expect((DailyQuests.claim(q, 1))).to.equal(nil)
			expect(select(2, DailyQuests.claim(q, 1))).to.equal("not_done")
			expect(select(2, DailyQuests.claim(q, 9))).to.equal("range")
			local total, bonusTotal = 0, 0
			for i, quest in q.list do
				quest.progress = DailyQuests.byKey[quest.key].target
				local embers, reason, bonus = DailyQuests.claim(q, i)
				expect(reason).to.equal(nil)
				expect(embers).to.equal(DailyQuests.byKey[quest.key].embers)
				total += embers
				bonusTotal += bonus
				expect(select(2, DailyQuests.claim(q, i))).to.equal("claimed")
			end
			expect(bonusTotal).to.equal(DailyQuests.ALL_DONE_BONUS)
			expect(total > 0).to.equal(true)
			local ready, open = DailyQuests.summary(q)
			expect(ready + open).to.equal(0)
		end)

		it("a new UTC day brings new quests; the clock going back never restores old ones", function()
			local q = DailyQuests.new()
			DailyQuests.ensureDay(q, 300)
			q.list[1].progress = 99
			expect(DailyQuests.ensureDay(q, 301)).to.equal(true)
			expect(q.list[1].progress).to.equal(0)
			expect(DailyQuests.ensureDay(q, 299)).to.equal(false)
			expect(q.day).to.equal(301)
		end)

		it(
			"damaged saved quests are cleaned; a broken list on the same day cannot be claimed twice",
			function()
				local q = DailyQuests.clean({
					day = 400,
					list = {
						{ key = "kill_5", progress = 1e9, claimed = "yes" },
						{ key = "hack", progress = 5 },
						7,
					},
				})
				expect(#q.list).to.equal(0) -- 개수가 안 맞음 → 다시 뽑기
				DailyQuests.ensureDay(q, 400)
				for i in q.list do
					expect((DailyQuests.claim(q, i))).to.equal(nil)
				end
				local good = DailyQuests.clean({
					day = 401,
					list = {
						{ key = "kill_5", progress = 1e9, claimed = false },
						{ key = "parry_5", progress = -3, claimed = true },
						{ key = "boss_try", progress = 0 / 0 },
					},
				})
				expect(good.list[1].progress).to.equal(DailyQuests.byKey.kill_5.target)
				expect(good.list[2].progress).to.equal(0)
				expect(good.list[3].progress).to.equal(0)
				expect(DailyQuests.clean("junk").day).to.equal(-1)
			end
		)

		it(
			"every quest has a name in both languages; claiming has a validated, rate-limited remote",
			function()
				for _, def in DailyQuests.POOL do
					expect(Strings.has("quest." .. def.key)).to.equal(true)
					expect(Strings.table("en")["quest." .. def.key]).to.be.ok()
					expect(def.embers > 0 and def.target > 0).to.equal(true)
				end
				expect(Remotes.ToServer.ClaimQuest).to.be.ok()
				local rule = Remotes.Rules.ClaimQuest
				expect(rule.capacity <= 3).to.equal(true)
				expect(rule.args[1](1)).to.equal(true)
				expect(rule.args[1](DailyQuests.COUNT + 1)).to.equal(false)
				expect(rule.args[1](1.5)).to.equal(false)
			end
		)
	end)

	describe("daily reward panel, welcome back and the next goal", function()
		it("stamp board: filled cells follow the stamp count, a full board shows on the 7th day", function()
			local cells = Retention.stampCells(3, true)
			expect(#cells).to.equal(#Retention.DAILY_TABLE)
			expect(cells[3].filled and cells[3].today).to.equal(true)
			expect(cells[4].filled).to.equal(false)
			local full = Retention.stampCells(7, true)
			expect(full[7].filled and full[7].today).to.equal(true)
			local fresh = Retention.stampCells(7, false) -- 다음 날: 새 판
			expect(fresh[1].filled).to.equal(false)
			expect(Retention.stampCells(0, false)[1].filled).to.equal(false)
		end)

		it("welcome back only after RETURN_DAYS days away (never for brand-new players)", function()
			local d = Retention.newDaily()
			expect(Retention.isReturning(d, 500)).to.equal(false)
			d.lastDay = 500
			expect(Retention.isReturning(d, 500 + Retention.RETURN_DAYS - 1)).to.equal(false)
			expect(Retention.isReturning(d, 500 + Retention.RETURN_DAYS)).to.equal(true)
			expect(Retention.daysAway(d, 400)).to.equal(0) -- 시계가 뒤로 가도 음수 아님
		end)

		it("after the 4 recommended goals there is always a next goal (quests → time attack)", function()
			local slot = ProfileTemplate.newSlot()
			slot.litLanterns.cloister_lantern = true
			slot.litLanterns.ante_lantern = true
			slot.midbossCleared = true
			slot.bossCleared = true
			expect(Retention.nextGoal(slot)).to.equal(nil)
			expect(Retention.nextUp(slot, 1, 0)).to.equal("goal.quest_claim")
			expect(Retention.nextUp(slot, 0, 2)).to.equal("goal.quests")
			expect(Retention.nextUp(slot, 0, 0)).to.equal("goal.time_attack")
			for _, key in { "goal.quest_claim", "goal.quests", "goal.time_attack" } do
				expect(Strings.has(key)).to.equal(true)
				expect(Onboarding.GOAL_TARGETS[key]).to.be.ok()
			end
		end)

		it(
			"snapshot: quests appear after the tutorial, nextUp is never empty, welcome passes through",
			function()
				local profile = ProfileTemplate.new()
				local ctx = { passes = {}, party = {}, inFight = false, now = 1800000000 }
				local snap = Snapshot.build(profile, ctx)
				expect(#snap.quests).to.equal(0)
				expect(snap.nextUp).to.equal(nil)
				profile.tutorial = { step = 4, done = true, lights = 0, rolls = 0 }
				DailyQuests.ensureDay(profile.quests, 20833)
				ctx.welcome = { daysAway = 5, gift = 50 }
				snap = Snapshot.build(profile, ctx)
				expect(#snap.quests).to.equal(3)
				expect(snap.nextUp).to.equal("goal.cloister")
				expect(snap.welcome.daysAway).to.equal(5)
				expect(#snap.dailyRewards).to.equal(#Retention.DAILY_TABLE)
			end
		)

		it("profile v5: older saves get an empty quest board, the version moves to 5", function()
			expect(ProfileTemplate.VERSION >= 5).to.equal(true)
			local old = {
				version = 4,
				slots = { { level = 3, embers = 10 } },
				tutorial = { step = 4, done = true, lights = 0, rolls = 0 },
			}
			local data = ProfileMigrations.prepare(old, 0)
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.quests.day).to.equal(-1)
			expect(#data.quests.list).to.equal(0)
			expect(data.slots[1].level).to.equal(3)
		end)
	end)
end
