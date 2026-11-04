-- Phase 4: 첫 세션 리텐션(튜토리얼 3단계·묶음 보상, 출석, 친구 초대 꾸미기), 세션 지표, 분석 퍼널, 프로필 v2 이전.
-- 모든 수치는 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local StepFlow = require(Engine.Tutorial.StepFlow)
	local Funnel = require(Engine.Analytics.Funnel)
	local Day = require(Engine.Util.Day)
	local MetricsLogger = require(ServerScriptService.Server.Engine.MetricsLogger)
	local Actions = require(Game.Actions)
	local Snapshot = require(Game.Snapshot)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local Tutorial = require(Game.Config.Tutorial)
	local Monetization = require(Game.Config.Monetization)

	local NOW = 1800000000

	local function ctx(overrides)
		local c = { now = NOW, passes = {}, atSellPad = nil, friendInServer = false }
		for k, v in overrides or {} do
			c[k] = v
		end
		return c
	end

	local function advanceTo(profile, stepIndex)
		profile.tutorial.step = stepIndex
		profile.tutorial.progress = 0
		profile.tutorial.done = stepIndex > #Tutorial.steps
	end

	describe("Tutorial in 3 stages", function()
		it("groups the 7 steps into 3 stages with readable progress", function()
			expect(StepFlow.stageCount(Tutorial.steps)).to.equal(3)
			local state = StepFlow.newState()
			local info = StepFlow.stageInfo(state, Tutorial.steps)
			expect(info.stage).to.equal(1)
			expect(info.stepInStage).to.equal(1)
			expect(info.stepsInStage).to.equal(2)
			state.step = 4 -- 판매 단계
			info = StepFlow.stageInfo(state, Tutorial.steps)
			expect(info.stage).to.equal(2)
			expect(info.stepInStage).to.equal(2)
			expect(info.stepsInStage).to.equal(3)
			expect(#StepFlow.completedStages(state, Tutorial.steps)).to.equal(1)
		end)

		it("pays each stage reward once, and the last one unlocks the explorer trail", function()
			local p = ProfileTemplate.new()
			advanceTo(p, 3)
			local first = Actions.claimStageRewards(p)
			expect(#first).to.equal(1)
			expect(first[1].credits).to.equal(Tutorial.stageRewards[1].credits)
			expect(#Actions.claimStageRewards(p)).to.equal(0)
			advanceTo(p, #Tutorial.steps + 1)
			local rest = Actions.claimStageRewards(p)
			expect(#rest).to.equal(2)
			expect(rest[2].trail).to.equal("explorer")
			expect(p.cosmetics.unlocked.explorer).to.equal(true)
			local total = 0
			for _, reward in Tutorial.stageRewards do
				total += reward.credits
			end
			expect(p.credits).to.equal(total)
			-- 탐험가 꼬리 빛은 VIP 없이 쓸 수 있다
			expect(Actions.setTrail(p, "explorer", ctx())).to.equal(true)
		end)

		it("gives nothing for stages finished by skipping", function()
			local p = ProfileTemplate.new()
			advanceTo(p, 2)
			Actions.skipTutorial(p)
			expect(#Actions.claimStageRewards(p)).to.equal(0)
			expect(p.cosmetics.unlocked.explorer).to.equal(nil)
		end)

		it("plays through the real events and rewards all three stages", function()
			local p = ProfileTemplate.new()
			Actions.tutorialClientEvent(p, "launch")
			for _ = 1, 5 do
				Actions.collect(p, "stardust", ctx())
			end
			expect(#Actions.claimStageRewards(p)).to.equal(1)
			for _ = 1, 30 do
				Actions.collect(p, "stardust", ctx())
			end
			Actions.sell(p, ctx({ atSellPad = "meadow" }))
			Actions.buyUpgrade(p, "power")
			expect(#Actions.claimStageRewards(p)).to.equal(1)
			Actions.collect(p, "scrap_can", ctx())
			Actions.tutorialClientEvent(p, "open_starmap")
			expect(p.tutorial.done).to.equal(true)
			expect(#Actions.claimStageRewards(p)).to.equal(1)
		end)
	end)

	describe("Cosmetic-only invite bonus", function()
		it("unlocks the friend trail once and never gives credits", function()
			local p = ProfileTemplate.new()
			expect(Actions.recordInvite(p, 12345)).to.equal(true)
			expect(Actions.recordInvite(p, 12345)).to.equal(false)
			expect(Actions.recordInvite(p, 999)).to.equal(false)
			expect(p.invites.count).to.equal(2)
			expect(p.credits).to.equal(0)
			expect(p.cosmetics.unlocked.friend).to.equal(true)
			expect(Actions.setTrail(p, "friend", ctx())).to.equal(true)
		end)

		it("ignores bad referrer ids", function()
			local p = ProfileTemplate.new()
			expect(Actions.recordInvite(p, -1)).to.equal(false)
			expect(Actions.recordInvite(p, 1.5)).to.equal(false)
			expect(Actions.recordInvite(p, 0 / 0)).to.equal(false)
			expect(p.invites.count).to.equal(0)
		end)

		it("keeps VIP trails behind the VIP pass", function()
			local p = ProfileTemplate.new()
			expect(Actions.setTrail(p, "gold", ctx())).to.equal(false)
			expect(Actions.setTrail(p, "gold", ctx({ passes = { vip = true } }))).to.equal(true)
			expect(Actions.setTrail(p, "nope", ctx({ passes = { vip = true } }))).to.equal(false)
			for _, id in Monetization.UNLOCK_TRAILS do
				expect(table.find(Monetization.VIP_TRAILS, id)).to.equal(nil)
			end
		end)
	end)

	describe("Session bookkeeping", function()
		it("counts sessions, new days and the longest session", function()
			local p = ProfileTemplate.new()
			local isNew, newDay = Actions.beginSession(p, NOW)
			expect(isNew).to.equal(true)
			expect(newDay).to.equal(true)
			Actions.endSession(p, 125.7)
			isNew, newDay = Actions.beginSession(p, NOW + 600)
			expect(isNew).to.equal(false)
			expect(newDay).to.equal(Day.index(NOW + 600) ~= Day.index(NOW))
			Actions.endSession(p, 40)
			Actions.beginSession(p, NOW + 86400)
			expect(p.sessions.count).to.equal(3)
			expect(p.sessions.totalSeconds).to.equal(165)
			expect(p.sessions.longestSeconds).to.equal(125)
			expect(p.sessions.daysPlayed >= 2).to.equal(true)
			expect(p.sessions.firstAt).to.equal(NOW)
		end)
	end)

	describe("Analytics funnel helpers", function()
		it("crossed reports each session milestone once", function()
			local marks = Funnel.crossed(0, 65)
			expect(#marks).to.equal(1)
			expect(Funnel.markName(marks[1].seconds)).to.equal("1m")
			expect(#Funnel.crossed(65, 70)).to.equal(0)
			local many = Funnel.crossed(70, 700)
			expect(#many).to.equal(3) -- 3m, 5m, 10m
			expect(many[3].index).to.equal(4)
		end)

		it("onboardingPending sends steps in order, once, and stops at the skip point", function()
			local logged = {}
			local first = Funnel.onboardingPending(Tutorial.stepIds, 3, false, logged)
			expect(#first).to.equal(3) -- joined, launch, first_suck
			expect(first[1].name).to.equal("joined")
			expect(first[3].step).to.equal(3)
			expect(#Funnel.onboardingPending(Tutorial.stepIds, 3, false, logged)).to.equal(0)
			local skipped = Funnel.onboardingPending(Tutorial.stepIds, 4, true, logged)
			expect(#skipped).to.equal(1)
			expect(logged.skipped).to.equal(true)
			expect(logged.starmap).to.equal(nil)
		end)
	end)

	describe("MetricsLogger (AnalyticsService wrapper)", function()
		local function fakeService()
			local calls = {}
			local service = { calls = calls }
			for _, name in
				{ "LogOnboardingFunnelStepEvent", "LogFunnelStepEvent", "LogCustomEvent", "LogEconomyEvent" }
			do
				service[name] = function(_self, ...)
					table.insert(calls, { name = name, args = table.pack(...) })
				end
			end
			return service
		end

		it("forwards events with custom fields and economy flow types", function()
			local service = fakeService()
			local clock = 0
			local logger = MetricsLogger.new({
				service = service,
				now = function()
					return clock
				end,
				flowSource = "SRC",
				flowSink = "SNK",
			})
			local player = { UserId = 1 }
			MetricsLogger.onboarding(logger, player, 2, "launch")
			MetricsLogger.funnel(logger, player, "SessionLength", "sid", 1, "1m")
			MetricsLogger.custom(logger, player, "session_end", 300, { "new", 1 })
			MetricsLogger.economy(logger, player, true, "Credits", 40.7, 120, "Gameplay", "sell_meadow")
			MetricsLogger.economy(logger, player, false, "Credits", 50, 70, "Shop", "upgrade_radius")
			expect(#service.calls).to.equal(5)
			expect(service.calls[1].args[2]).to.equal(2)
			expect(service.calls[2].args[3]).to.equal("sid")
			local fields = service.calls[3].args[4]
			expect(fields.CustomField01).to.equal("new")
			expect(fields.CustomField02).to.equal("1")
			expect(service.calls[4].args[2]).to.equal("SRC")
			expect(service.calls[4].args[4]).to.equal(40)
			expect(service.calls[5].args[2]).to.equal("SNK")
		end)

		it("drops events over the per-minute budget and recovers next minute", function()
			local service = fakeService()
			local clock = 0
			local logger = MetricsLogger.new({
				service = service,
				now = function()
					return clock
				end,
				perMinute = 3,
			})
			local player = { UserId = 1 }
			for _ = 1, 5 do
				MetricsLogger.custom(logger, player, "spam")
			end
			expect(#service.calls).to.equal(3)
			expect(logger.dropped).to.equal(2)
			clock = 61
			MetricsLogger.custom(logger, player, "spam")
			expect(#service.calls).to.equal(4)
		end)

		it("never throws: missing service, missing methods, erroring service, bad amounts", function()
			local logger = MetricsLogger.new({ service = nil, now = os.clock })
			expect(MetricsLogger.custom(logger, {}, "x")).to.equal(false)
			local broken = MetricsLogger.new({
				service = {
					LogCustomEvent = function()
						error("analytics down")
					end,
				},
				now = os.clock,
			})
			expect(MetricsLogger.custom(broken, {}, "x")).to.equal(false)
			expect(MetricsLogger.onboarding(broken, {}, 1, "joined")).to.equal(false)
			local service = fakeService()
			local ok = MetricsLogger.new({ service = service, now = os.clock })
			expect(MetricsLogger.economy(ok, {}, true, "Credits", 0, 0, "Gameplay")).to.equal(false)
			expect(MetricsLogger.economy(ok, {}, true, "Credits", 0 / 0, 0, "Gameplay")).to.equal(false)
		end)
	end)

	describe("Profile v2 migration", function()
		local function v1Profile()
			local p = ProfileTemplate.new() :: any
			p.version = 1
			p.cosmetics = { trail = "gold" }
			p.onboarding = nil
			p.sessions = nil
			p.invites = nil
			return p
		end

		it(
			"a v1 player who finished the tutorial gets the explorer trail but no back-paid credits",
			function()
				local p = v1Profile()
				p.tutorial = { step = 8, progress = 0, done = true }
				p.totalEarned = 5000
				p.credits = 1234
				local migrated = ProfileMigrations.prepare(p)
				-- (Quality Phase 4: v3 가 생겨 "최신 버전"으로 바꿈. 이 테스트의 뜻은 v1 → 최신 이전 그대로)
				expect(migrated.version).to.equal(ProfileTemplate.VERSION)
				expect(migrated.cosmetics.trail).to.equal("gold")
				expect(migrated.cosmetics.unlocked.explorer).to.equal(true)
				expect(migrated.onboarding.funnel.starmap).to.equal(true)
				expect(migrated.onboarding.stagesRewarded.s3).to.equal(true)
				expect(#Actions.claimStageRewards(migrated)).to.equal(0)
				expect(migrated.credits).to.equal(1234)
				expect(migrated.sessions.count).to.equal(1) -- 기존 유저는 신규로 세지 않는다
			end
		)

		it("a v1 player mid-tutorial keeps their step and only finished stages are marked", function()
			local p = v1Profile()
			p.tutorial = { step = 4, progress = 0, done = false }
			local migrated = ProfileMigrations.prepare(p)
			expect(migrated.tutorial.step).to.equal(4)
			expect(migrated.onboarding.stagesRewarded.s1).to.equal(true)
			expect(migrated.onboarding.stagesRewarded.s2).to.equal(nil)
			expect(migrated.onboarding.funnel.fill_tank).to.equal(true)
			expect(migrated.onboarding.funnel.sell).to.equal(nil)
			expect(migrated.cosmetics.unlocked.explorer).to.equal(nil)
		end)

		it("a v1 player who skipped the tutorial is not treated as a graduate", function()
			local p = v1Profile()
			p.tutorial = { step = 2, progress = 0, done = true }
			local migrated = ProfileMigrations.prepare(p)
			expect(migrated.cosmetics.unlocked.explorer).to.equal(nil)
			expect(migrated.onboarding.funnel.launch).to.equal(true)
			expect(migrated.onboarding.funnel.first_suck).to.equal(nil)
			expect(migrated.onboarding.stagesRewarded.s1).to.equal(nil)
		end)

		it("an untouched v1 profile still counts as a brand-new player", function()
			local migrated = ProfileMigrations.prepare(v1Profile())
			expect(migrated.sessions.count).to.equal(0)
			expect(migrated.cosmetics.unlocked.default).to.equal(true)
			expect(type(migrated.invites.rewardedFrom)).to.equal("table")
		end)

		it("migrates version-less (v0) data all the way to v2", function()
			local migrated = ProfileMigrations.prepare({ credits = 10 })
			expect(migrated.version).to.equal(ProfileTemplate.VERSION)
			expect(migrated.credits).to.equal(10)
			expect(migrated.onboarding.funnel.joined).to.equal(true)
		end)
	end)

	describe("Snapshot additions", function()
		it("sends stage info, usable trails and tomorrow's login reward", function()
			local p = ProfileTemplate.new()
			advanceTo(p, 4)
			local snap = Snapshot.build(p, ctx())
			expect(snap.tutorial.stage).to.equal(2)
			expect(snap.tutorial.stages).to.equal(3)
			expect(snap.tutorial.stageNameKey).to.equal("tut.stage2")
			expect(snap.trails.default).to.equal(true)
			expect(snap.trails.gold).to.equal(false)
			expect(snap.daily.tomorrow).to.equal(nil)
			expect(snap.newPlayer).to.equal(true)
			Actions.claimDaily(p, ctx())
			snap = Snapshot.build(p, ctx())
			expect(snap.daily.tomorrow.credits > 0).to.equal(true)
		end)
	end)
end
