-- 품질 Phase 5: 일일 퀘스트 3개, 세션 목표 표시, 복귀(오프라인) 요약
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Shared = ReplicatedStorage.Shared
	local DailyQuests = require(Shared.Rewards.DailyQuests)
	local SessionGoals = require(Shared.Rewards.SessionGoals)
	local Offline = require(Shared.Economy.Offline)
	local Strings = require(Shared.Locale.Strings)
	local Remotes = require(Shared.Net.Remotes)

	local DAY = 86400
	local NOW = 20000 * DAY + 3600

	local function fresh()
		local state = { day = -1, list = {} }
		DailyQuests.ensure(state, NOW, 42)
		return state
	end

	describe("DailyQuests", function()
		it("picks 3 distinct quests with distinct events, the same on every server", function()
			local a = DailyQuests.pick(20000, 42)
			local b = DailyQuests.pick(20000, 42)
			expect(#a).to.equal(3)
			expect(table.concat(a, ",")).to.equal(table.concat(b, ","))
			local events = {}
			for _, id in a do
				local event = DailyQuests.byId[id].event
				expect(events[event]).to.equal(nil)
				events[event] = true
			end
		end)

		it("varies quests across days and players", function()
			local seen = {}
			for day = 20000, 20013 do
				seen[table.concat(DailyQuests.pick(day, 42), ",")] = true
				seen[table.concat(DailyQuests.pick(day, 7), ",")] = true
			end
			local count = 0
			for _ in seen do
				count += 1
			end
			expect(count >= 5).to.equal(true)
		end)

		it("resets on a new UTC day and keeps progress within the same day", function()
			local state = fresh()
			expect(DailyQuests.ensure(state, NOW + 60, 42)).to.equal(false)
			state.list[1].progress = 1
			expect(DailyQuests.ensure(state, NOW + DAY, 42)).to.equal(true)
			expect(state.list[1].progress).to.equal(0)
			expect(state.day).to.equal(DailyQuests.dayIndex(NOW + DAY))
		end)

		it("repairs a broken quest list", function()
			local state =
				{ day = DailyQuests.dayIndex(NOW), list = { { id = "nope", progress = 0, claimed = false } } }
			expect(DailyQuests.ensure(state, NOW, 42)).to.equal(true)
			expect(#state.list).to.equal(3)
		end)

		it("records progress only for matching events and caps at the target", function()
			local state = fresh()
			local entry = state.list[1]
			local template = DailyQuests.byId[entry.id]
			for _ = 1, template.target - 1 do
				expect(#DailyQuests.record(state, template.event)).to.equal(0)
			end
			local done = DailyQuests.record(state, template.event)
			expect(done[1]).to.equal(1)
			DailyQuests.record(state, template.event, 50)
			expect(entry.progress).to.equal(template.target)
			expect(#DailyQuests.record(state, "unknown_event")).to.equal(0)
			expect(#DailyQuests.record(state, template.event, 0 / 0)).to.equal(0)
			expect(#DailyQuests.record(state, template.event, -5)).to.equal(0)
		end)

		it("claims once, only when complete, with a fan reward that scales with income", function()
			local state = fresh()
			local entry = state.list[2]
			local template = DailyQuests.byId[entry.id]
			local ok, reward, reason = DailyQuests.claim(state, 2, 10)
			expect(ok).to.equal(false)
			expect(reason).to.equal("err.quest_incomplete")
			DailyQuests.record(state, template.event, template.target)
			expect(DailyQuests.hasClaimable(state)).to.equal(true)
			ok, reward = DailyQuests.claim(state, 2, 10)
			expect(ok).to.equal(true)
			expect(reward).to.equal(math.max(template.minimum, 10 * 60 * template.rewardMinutes))
			ok, _, reason = DailyQuests.claim(state, 2, 10)
			expect(ok).to.equal(false)
			expect(reason).to.equal("err.quest_claimed")
			expect(DailyQuests.hasClaimable(state)).to.equal(false)
			expect((DailyQuests.claim(state, 9, 10))).to.equal(false)
			expect(DailyQuests.reward("nope", 10)).to.equal(0)
		end)

		it("builds a view for the quest panel", function()
			local state = fresh()
			local rows = DailyQuests.view(state, 0)
			expect(#rows).to.equal(3)
			expect(rows[1].index).to.equal(1)
			expect(rows[1].complete).to.equal(false)
			expect(rows[1].reward >= 150).to.equal(true)
		end)

		it("has text in both languages and a guarded ClaimQuest remote", function()
			for _, template in DailyQuests.TEMPLATES do
				for _, lang in Strings.SUPPORTED do
					expect(Strings.tables[lang][template.textKey] ~= nil or template.textKey).to.equal(true)
				end
			end
			for _, key in
				{ "err.quest_claimed", "err.quest_incomplete", "msg.quest_done", "msg.quest_claimed" }
			do
				expect(Strings.tables.ko[key] ~= nil and Strings.tables.en[key] ~= nil or key).to.equal(true)
			end
			local rule = Remotes.Rules.ClaimQuest
			expect(rule).to.be.ok()
			expect((rule.args[1](2))).to.equal(true)
			expect((rule.args[1](0))).to.equal(false)
			expect((rule.args[1](4))).to.equal(false)
			expect((rule.args[1](1.5))).to.equal(false)
			expect((rule.args[1]("1"))).to.equal(false)
		end)
	end)

	describe("SessionGoals view", function()
		it("lists every goal with remaining time and done state", function()
			local rows = SessionGoals.view(6 * 60, { [1] = true }, 10)
			expect(#rows).to.equal(#SessionGoals.MILESTONES)
			expect(rows[1].done).to.equal(true)
			expect(rows[1].minutes).to.equal(5)
			expect(rows[2].done).to.equal(false)
			expect(rows[2].remaining).to.equal(9 * 60)
			expect(rows[2].reward).to.equal(SessionGoals.reward(2, 10))
		end)
	end)

	describe("Offline summary (return window)", function()
		it("explains the 8 hour, 25% rule and whether the cap was hit", function()
			local short = Offline.summary(10, 1000, 1000 + 3600)
			expect(short.amount).to.equal(9000)
			expect(short.capped).to.equal(false)
			expect(short.maxHours).to.equal(8)
			expect(short.ratePercent).to.equal(25)
			local long = Offline.summary(10, 1000, 1000 + 20 * 3600)
			expect(long.capped).to.equal(true)
			expect(long.counted).to.equal(8 * 3600)
			expect(long.away).to.equal(20 * 3600)
			expect(long.amount).to.equal(8 * 3600 * 10 * 0.25)
			expect(Offline.summary(10, 1000, 1030)).to.equal(nil)
			expect(Offline.summary(0, 1000, 99999)).to.equal(nil)
		end)
	end)
end
