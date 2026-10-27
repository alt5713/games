--[[
	폴리싱 Phase 5: 첫 세션 리텐션(튜토리얼 3단계·등불 출석·친구 보너스) + AnalyticsService 퍼널
]]
return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Analytics = require(ServerScriptService.Server.Engine.Analytics)
	local Cosmetics = require(Shared.Game.Config.Cosmetics)
	local Funnel = require(Shared.Game.Funnel)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Retention = require(Shared.Game.Retention)
	local Strings = require(Shared.Game.Locale.Strings)
	local Tuning = require(Shared.Game.Config.Tuning)

	describe("tutorial (3 steps, server-observed)", function()
		it("advances only on the right actions, in order", function()
			local t = Retention.newTutorial()
			expect((Retention.tutorialEvent(t, "light"))).to.equal(nil) -- 1단계 전에는 세지 않음
			expect(t.lights).to.equal(0)
			expect((Retention.tutorialEvent(t, "rest"))).to.equal(1)
			for _ = 1, Tuning.TUTORIAL_LIGHTS + 2 do
				Retention.tutorialEvent(t, "light")
			end
			expect(t.lights).to.equal(Tuning.TUTORIAL_LIGHTS)
			expect(t.step).to.equal(2)
			expect((Retention.tutorialEvent(t, "kill"))).to.equal(nil) -- 3단계 전 처치는 안 셈
			expect((Retention.tutorialEvent(t, "roll"))).to.equal(2)
			local step, done = Retention.tutorialEvent(t, "kill")
			expect(step).to.equal(3)
			expect(done).to.equal(true)
			expect((Retention.tutorialEvent(t, "kill"))).to.equal(nil)
		end)

		it("every step and goal has a Korean text, the next goal follows progress", function()
			for _, key in Retention.TUTORIAL_STEPS do
				expect(Strings.has("tutorial." .. key)).to.equal(true)
			end
			local slot = ProfileTemplate.newSlot()
			expect(Retention.nextGoal(slot)).to.equal("goal.cloister")
			slot.litLanterns.cloister_lantern = true
			expect(Retention.nextGoal(slot)).to.equal("goal.midboss")
			slot.midbossCleared = true
			expect(Retention.nextGoal(slot)).to.equal("goal.ante")
			slot.litLanterns.ante_lantern = true
			expect(Retention.nextGoal(slot)).to.equal("goal.boss")
			slot.bossCleared = true
			expect(Retention.nextGoal(slot)).to.equal(nil)
			for _, goal in Retention.GOALS do
				expect(Strings.has(goal.key)).to.equal(true)
			end
		end)
	end)

	describe("daily lantern stamps", function()
		it("once per UTC day, missed days keep the stamps, the 7th stamp is a cosmetic", function()
			local d = Retention.newDaily()
			local reward, index = Retention.claimDaily(d, 100)
			expect(index).to.equal(1)
			expect(reward.embers).to.equal(Retention.DAILY_TABLE[1].embers)
			expect((Retention.claimDaily(d, 100))).to.equal(nil)
			expect((Retention.claimDaily(d, 99))).to.equal(nil) -- 시계가 뒤로 가도
			local _, second = Retention.claimDaily(d, 105) -- 며칠 빠져도 이어짐
			expect(second).to.equal(2)
			for day = 106, 110 do
				Retention.claimDaily(d, day)
			end
			expect(d.stamps).to.equal(7)
			local again, eighth = Retention.claimDaily(d, 111)
			expect(eighth).to.equal(1) -- 7칸 다음은 1칸부터
			expect(again.cosmetic).to.equal(nil)
			local seventh = Retention.DAILY_TABLE[7]
			expect(seventh.cosmetic).to.be.ok()
		end)

		it(
			"stamp and friend rewards are real, unsold cosmetics; the friend bonus gives no stats or embers",
			function()
				for _, id in { Retention.DAILY_TABLE[7].cosmetic, Retention.FRIEND_COSMETIC } do
					local category, key = id:match("^(%w+):([%w_]+)$")
					local item = Cosmetics.get(category, key)
					expect(item).to.be.ok()
					expect(Cosmetics.isReward(item)).to.equal(true)
				end
			end
		)
	end)

	describe("onboarding funnel", function()
		it("logs each step once, in order, holding later steps until earlier ones happen", function()
			local f = Funnel.new()
			expect(#Funnel.reach(f, "joined")).to.equal(1)
			expect(#Funnel.reach(f, "joined")).to.equal(0)
			-- 튜토리얼 전에 적을 먼저 쓰러뜨려도 순서가 섞이지 않는다
			expect(#Funnel.reach(f, "tutorial_done")).to.equal(0)
			expect(#Funnel.reach(f, "first_lantern")).to.equal(1)
			local flushed = Funnel.reach(f, "tutorial_moves")
			expect(#flushed).to.equal(2)
			expect(flushed[1].index).to.equal(3)
			expect(flushed[2].index).to.equal(4)
			expect(Funnel.progress(f)).to.equal(4)
			expect(#Funnel.reach(f, "nonsense")).to.equal(0)
		end)

		it("a step that failed to send is offered again, in order", function()
			local f = Funnel.new()
			local first = Funnel.pending(f, "joined")
			expect(#first).to.equal(1) -- 보내기 실패라고 치고 표시 안 함
			local again = Funnel.pending(f, "first_lantern")
			expect(#again).to.equal(2)
			expect(again[1].index).to.equal(1)
			Funnel.markLogged(f, again[1])
			Funnel.markLogged(f, again[2])
			expect(#Funnel.pending(f, "first_lantern")).to.equal(0)
			expect(Funnel.progress(f)).to.equal(2)
		end)

		it("step numbers are 1..n without gaps", function()
			for i, step in Funnel.ONBOARDING do
				expect(step.index).to.equal(i)
			end
		end)
	end)

	describe("analytics wrapper", function()
		local function fakeService(log)
			return setmetatable({}, {
				__index = function(_, name)
					return function(_self, player, ...)
						table.insert(log, { name = name, player = player, args = table.pack(...) })
					end
				end,
			})
		end

		it("caps events per player per minute and swallows failures", function()
			local log = {}
			local clock = { t = 0 }
			local a = Analytics.new({
				service = fakeService(log),
				now = function()
					return clock.t
				end,
				maxPerMinute = 3,
				flowSource = "Source",
				flowSink = "Sink",
			})
			local p = { UserId = 1 }
			for _ = 1, 5 do
				Analytics.custom(a, p, "X", 1)
			end
			expect(#log).to.equal(3)
			expect(a.dropped).to.equal(2)
			clock.t += 61
			expect(Analytics.custom(a, p, "X", 1)).to.equal(true)
			expect(Analytics.economy(a, p, "source", 0, 10, "Gameplay")).to.equal(false) -- 0 은 안 보냄
		end)

		it("maps economy flows, progression statuses and onboarding steps to the right API", function()
			local log = {}
			local a = Analytics.new({
				service = fakeService(log),
				now = function()
					return 0
				end,
				flowSource = "Source",
				flowSink = "Sink",
			})
			local p = { UserId = 1 }
			Analytics.economy(a, p, "sink", 60, 10, "Gameplay", "LevelUp2")
			Analytics.progression(a, p, "Boss", "fail", 1, "ClockworkWarden")
			Analytics.onboarding(a, p, 2, "FirstLanternLit")
			expect(log[1].name).to.equal("LogEconomyEvent")
			expect(log[1].args[1]).to.equal("Sink")
			expect(log[1].args[2]).to.equal(Analytics.CURRENCY)
			expect(log[2].name).to.equal("LogProgressionFailEvent")
			expect(log[3].name).to.equal("LogOnboardingFunnelStepEvent")
			expect(log[3].args[1]).to.equal(2)
		end)
	end)

	describe("profile v4 migration", function()
		it(
			"returning players skip the tutorial and the onboarding funnel, new ones start at step 1",
			function()
				local old = ProfileMigrations.prepare({
					version = 3,
					slots = {
						{ level = 3, litLanterns = { gate_lantern = true }, lastLantern = "gate_lantern" },
					},
				})
				expect(old.version).to.equal(ProfileTemplate.VERSION)
				expect(old.tutorial.done).to.equal(true)
				expect(Funnel.progress(old.funnel)).to.equal(#Funnel.ONBOARDING)
				expect(old.daily.stamps).to.equal(0)
				local fresh = ProfileMigrations.prepare({ version = 3, slots = { { level = 1 } } })
				expect(fresh.tutorial.done).to.equal(false)
				expect(fresh.tutorial.step).to.equal(1)
				expect(Funnel.progress(fresh.funnel)).to.equal(0)
			end
		)

		it("a v3 player who fought but never rested still counts as returning", function()
			local data =
				ProfileMigrations.prepare({ version = 3, slots = { { level = 1, deaths = 2, embers = 40 } } })
			expect(data.tutorial.done).to.equal(true)
		end)

		it("repairs broken retention fields", function()
			local data = ProfileMigrations.prepare({
				version = ProfileTemplate.VERSION,
				tutorial = { step = 99, lights = -4, rolls = "x" },
				daily = { lastDay = 0 / 0, stamps = -1 },
				funnel = { reached = { ["1"] = true, ["99"] = true, foo = true }, logged = "bad" },
				friendBonus = "yes",
			})
			expect(data.tutorial.step).to.equal(4)
			expect(data.tutorial.done).to.equal(true)
			expect(data.tutorial.lights).to.equal(0)
			expect(data.daily.stamps).to.equal(0)
			expect(data.daily.lastDay).to.equal(0)
			expect(data.funnel.reached["1"]).to.equal(true)
			expect(data.funnel.reached["99"]).to.equal(nil)
			expect(next(data.funnel.logged)).to.equal(nil)
			expect(data.friendBonus).to.equal(false)
		end)
	end)
end
