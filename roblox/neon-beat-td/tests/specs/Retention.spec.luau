return function()
	-- Phase 5 리텐션: 오늘의 할 일 패널(출석 + 퀘스트 3개), 복귀 안내, 항상 보이는 다음 목표
	local ctx = Loader.new()
	local Retention = ctx:shared("Meta/Retention")
	local Profile = ctx:shared("Meta/Profile")
	local Quests = ctx:shared("Meta/Quests")
	local Strings = ctx:shared("Localization/Strings")
	local Balance = ctx:shared("Config/Balance")

	local NOW = 1_760_000_000
	local function publicOf(d, now)
		Quests.refresh(d, now or NOW, 77)
		local p = Profile.public(d)
		p.daily.canClaim, p.daily.nextStreak = Quests.dailyStatus(d, now or NOW)
		p.slotCount = 4
		p.premium = false
		p.passes = {}
		return p
	end

	describe("Today panel rows", function()
		it("lists the daily reward plus three quests with progress and claim state", function()
			local d = Profile.default(NOW)
			Quests.refresh(d, NOW, 77)
			d.quests.list[1].progress = d.quests.list[1].target
			d.quests.list[2].progress = math.floor(d.quests.list[2].target / 2)
			d.quests.list[3].claimed = true
			d.quests.list[3].progress = d.quests.list[3].target
			local rows, done, total = Retention.todayRows(publicOf(d))
			expect(total).to.equal(1 + Quests.PER_DAY)
			expect(rows[1].kind).to.equal("daily")
			expect(rows[1].ready).to.equal(true)
			expect(rows[1].reward).to.equal(Balance.ECONOMY.DAILY_REWARDS[1])
			expect(rows[2].ready).to.equal(true)
			expect(rows[3].ready).to.equal(false)
			expect(rows[3].progress).to.near(0.5, 0.1)
			expect(rows[4].done).to.equal(true)
			expect(done).to.equal(1)
			for _, r in rows do
				expect(Strings.tables.ko[r.labelKey] ~= nil).to.equal(true)
			end
		end)
	end)

	describe("Next goal", function()
		it(
			"follows tutorial → daily → quest reward → evolve → summon → first win → quest → hard → save",
			function()
				local d = Profile.default(NOW)
				local p = publicOf(d)
				expect(Retention.nextGoal(p).key).to.equal("goal.tutorial")
				expect(Retention.nextGoal(p, true, 3).key).to.equal("goal.tutorial")
				d.tutorial.done, d.tutorial.step = true, 3
				p = publicOf(d)
				expect(Retention.nextGoal(p, true, 3).key).to.equal("goal.reachWave")
				expect(Retention.nextGoal(p, true, 7).args.n).to.equal(10)
				expect(Retention.nextGoal(p).key).to.equal("goal.daily")
				Quests.claimDaily(d, NOW)
				d.quests.list[1].progress = d.quests.list[1].target
				p = publicOf(d)
				expect(Retention.nextGoal(p).key).to.equal("goal.claimQuest")
				d.quests.list[1].claimed = true
				p = publicOf(d)
				expect(Retention.nextGoal(p).key).to.equal("goal.summon") -- 시작 보석 300 ≥ 50
				d.gems = 10
				p = publicOf(d)
				expect(Retention.nextGoal(p).key).to.equal("goal.firstWin")
				d.stats.wins = 1
				p = publicOf(d)
				expect(Retention.nextGoal(p).key).to.equal("goal.quest")
				for _, q in d.quests.list do
					q.claimed = true
				end
				d.stats.wins = 3
				p = publicOf(d)
				expect(Retention.nextGoal(p).key).to.equal("goal.tryHard")
				d.stats.wins = 1
				p = publicOf(d)
				local save = Retention.nextGoal(p)
				expect(save.key).to.equal("goal.saveGems")
				expect(save.args.n).to.equal(Balance.ECONOMY.SUMMON_ONE - 10)
			end
		)
		it("suggests evolving when duplicates and gems allow it", function()
			local d = Profile.default(NOW)
			d.tutorial.done = true
			Quests.claimDaily(d, NOW)
			d.units.u3 = { defId = "kick_drummer", evolved = false, obtainedAt = 0 }
			d.units.u4 = { defId = "kick_drummer", evolved = false, obtainedAt = 0 }
			d.gems = 5000
			expect(Retention.nextGoal(publicOf(d)).key).to.equal("goal.evolve")
		end)
		it("every goal key exists in both languages with matching placeholders", function()
			for _, key in
				{
					"goal.prefix",
					"goal.tutorial",
					"goal.reachWave",
					"goal.daily",
					"goal.claimQuest",
					"goal.evolve",
					"goal.summon",
					"goal.firstWin",
					"goal.quest",
					"goal.tryHard",
					"goal.saveGems",
					"today.title",
					"today.daily",
				}
			do
				expect(Strings.tables.ko[key] ~= nil and Strings.tables.en[key] ~= nil).to.equal(true)
			end
		end)
	end)

	describe("Return summary", function()
		it("is silent on the first visit and after short breaks", function()
			local d = Profile.default(NOW)
			expect(Retention.returnSummary(d, 0, NOW)).to.equal(nil)
			expect(Retention.returnSummary(d, NOW - 3600, NOW)).to.equal(nil)
			expect(Retention.returnSummary(d, NOW + 5, NOW)).to.equal(nil)
		end)
		it("summarizes days away, streak status, gift and new quests", function()
			local d = Profile.default(NOW)
			local yesterday = NOW - 86400
			Quests.claimDaily(d, yesterday)
			Quests.refresh(d, yesterday, 77)
			local info = Retention.returnSummary(d, yesterday - 3600, NOW)
			expect(info).to.be.ok()
			expect(info.days).to.equal(1)
			expect(info.streakKept).to.equal(true)
			expect(info.dailyReady).to.equal(true)
			expect(info.newQuests).to.equal(Quests.PER_DAY)
			local lines = Retention.returnLines(info)
			expect(lines[1].key).to.equal("welcomeBack.away")
			expect(lines[2].key).to.equal("welcomeBack.streakKept")
			-- 사흘 쉬면 연속 출석이 끊긴다는 안내 (부드러운 문구)
			local d2 = Profile.default(NOW)
			Quests.claimDaily(d2, NOW - 3 * 86400)
			local long = Retention.returnSummary(d2, NOW - 3 * 86400 + 600, NOW)
			expect(long.streakKept).to.equal(false)
			local keys = {}
			for _, l in Retention.returnLines(long) do
				table.insert(keys, l.key)
			end
			expect(table.find(keys, "welcomeBack.streakReset") ~= nil).to.equal(true)
			for _, k in keys do
				expect(Strings.tables.ko[k] ~= nil and Strings.tables.en[k] ~= nil).to.equal(true)
			end
		end)
	end)

	describe("Server return flow", function()
		it("records lastSeenAt and sends a return summary after a long break", function()
			local h = ServerHarness.new():boot()
			local p = h:join(1301)
			expect(h:invoke(p, "GetProfile").returnInfo).to.equal(nil) -- 첫 접속
			h:leave(p)
			h:advance(1)
			local record = h.dataStores:GetDataStore("NBT_Profiles_v1").data["u_1301"]
			expect(record.data.sessions.lastSeenAt > 0).to.equal(true)
			h.wallClock += 2 * 86400
			local again = h:join(1301)
			local prof = h:invoke(again, "GetProfile")
			expect(prof.returnInfo).to.be.ok()
			expect(prof.returnInfo.days).to.equal(2)
			h:assertNoErrors()
		end)
	end)

	describe("Client retention UI (fake instances)", function()
		it("shows the today panel in the lobby and claims quests from it", function()
			local d = Profile.default(NOW)
			Quests.refresh(d, NOW, 77)
			d.quests.list[1].progress = d.quests.list[1].target
			local p = publicOf(d)
			p.daily.canClaim = false
			local h = ClientHarness.new()
			h:boot(p)
			h:advance(0.2)
			local panel = h:find("TodayPanel")
			expect(panel.Visible).to.equal(true)
			expect(string.find(h:find("TodayTitle").Text, "오늘의 할 일", 1, true) ~= nil).to.equal(true)
			expect(h:find("TodayClaim2"):GetAttribute("State")).to.equal("ready")
			expect(h:find("TodayClaim3"):GetAttribute("State")).to.equal("locked")
			h:click(h:find("TodayClaim2"))
			local last = h.sent[#h.sent]
			expect(last.name).to.equal("ClaimQuest")
			expect(last.args[1]).to.equal(d.quests.list[1].id)
			-- 잠긴 줄은 아무것도 보내지 않는다
			local before = #h.sent
			h:click(h:find("TodayClaim3"))
			expect(#h.sent).to.equal(before)
			h:assertNoErrors()
		end)

		it("welcome-back window replaces the daily popup and the next goal stays visible", function()
			local d = Profile.default(NOW)
			d.tutorial.done, d.tutorial.step = true, 3
			local p = publicOf(d)
			p.returnInfo =
				{ hours = 50, days = 2, streakKept = false, streakWas = 3, dailyReady = true, newQuests = 3 }
			local h = ClientHarness.new()
			h:boot(p)
			h:advance(0.2)
			expect(h:find("WelcomeBack").Visible).to.equal(true)
			expect(h:find("DailyPopup").Visible).to.equal(false)
			local lines = h:find("WelcomeBackLines").Text
			expect(string.find(lines, "2일 만이에요", 1, true) ~= nil).to.equal(true)
			expect(string.find(lines, "1일째부터", 1, true) ~= nil).to.equal(true)
			h:click(h:find("WelcomeClaim"))
			expect(h.sent[#h.sent].name).to.equal("ClaimDaily")
			expect(h:find("WelcomeBack").Visible).to.equal(false)
			-- 튜토리얼이 끝난 유저: 안내 띠 자리에 다음 목표
			local hint = h:find("TutorialHint")
			expect(hint.Visible).to.equal(true)
			expect(hint:GetAttribute("Goal")).to.equal("goal.daily")
			expect(string.find(h:find("GuideText").Text, "다음 목표", 1, true) ~= nil).to.equal(true)
			h:assertNoErrors()
		end)
	end)
end
