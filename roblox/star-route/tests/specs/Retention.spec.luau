-- 예시 데이터: 프로필·유저 id·시각·보상은 모두 테스트용 예시 데이터다.
-- 폴리싱 4단계(Creator Rewards 대응): 튜토리얼 3단계 묶음 보상, 출석·내일 예고, 친구 초대(꾸미기만),
-- 접속 기록, 온보딩 퍼널(AnalyticsService 로 보내는 단계 계산).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local MetricsLogger = require(ServerScriptService.Server.Engine.MetricsLogger)
	local Engine = ReplicatedStorage.Shared.Engine
	local Funnel = require(Engine.Analytics.Funnel)
	local StepFlow = require(Engine.Tutorial.StepFlow)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Daily = require(Game.Config.Daily)
	local Monetization = require(Game.Config.Monetization)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Snapshot = require(Game.Snapshot)
	local Tutorial = require(Game.Config.Tutorial)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	-- 실제 행동으로 튜토리얼을 끝까지(GameFlow 와 같은 순서)
	local function playTutorial(p)
		local docked = H.docked()
		Actions.tutorialClientEvent(p, "launch")
		Actions.mine(p, "rock_iron", 0.7, H.ctx(), H.roll(0))
		H.load(p, "iron_ore", 4)
		Actions.sellAll(p, docked)
		Actions.buyUpgrade(p, "power")
		Actions.acceptContract(p, "c01_iron", docked)
		Actions.tutorialClientEvent(p, "open_starmap")
	end

	describe("Retention: three-stage tutorial", function()
		it("groups the 7 steps into 3 stages, each with a reward and a name", function()
			expect(StepFlow.stageCount(Tutorial.steps)).to.equal(3)
			expect(#Tutorial.stageRewards).to.equal(3)
			expect(#Tutorial.stageNameKeys).to.equal(3)
			expect(#Tutorial.stepIds).to.equal(#Tutorial.steps)
			local info = StepFlow.stageInfo(H.profile().tutorial, Tutorial.steps)
			expect(info.stage).to.equal(1)
			expect(info.stepInStage).to.equal(1)
			expect(info.stepsInStage).to.equal(3)
		end)

		it("real play pays every stage once and the last stage unlocks the comet trail", function()
			local p = H.profile()
			playTutorial(p)
			expect(p.tutorial.done).to.equal(true)
			local before = p.credits
			local grants = Actions.claimStageRewards(p)
			expect(#grants).to.equal(3)
			local total = 0
			for _, g in grants do
				total += g.credits
			end
			expect(total).to.equal(50 + 100 + 150)
			expect(p.credits).to.equal(before + total)
			expect(p.cosmetics.unlocked.comet).to.equal(true)
			expect(#Actions.claimStageRewards(p)).to.equal(0)
			expect(Actions.setTrail(p, "comet", H.ctx())).to.equal(true) -- VIP 없이 쓸 수 있음
		end)

		it("stages finished by skipping give nothing", function()
			local p = H.profile()
			Actions.tutorialClientEvent(p, "launch")
			Actions.mine(p, "rock_iron", 0.7, H.ctx(), H.roll(0))
			H.load(p, "iron_ore", 4) -- 1단계 끝
			Actions.skipTutorial(p)
			local grants = Actions.claimStageRewards(p)
			expect(#grants).to.equal(1)
			expect(grants[1].stage).to.equal(1)
			expect(p.cosmetics.unlocked.comet).to.equal(nil)
		end)

		it("the snapshot shows the stage label data and the stage reward", function()
			local p = H.profile()
			Actions.tutorialClientEvent(p, "launch")
			local snap = Snapshot.build(p, H.ctx())
			expect(snap.tutorial.stage).to.equal(1)
			expect(snap.tutorial.stages).to.equal(3)
			expect(snap.tutorial.stepInStage).to.equal(2)
			expect(snap.tutorial.stageNameKey).to.equal("tut.stage1")
			expect(snap.tutorial.stageReward.credits).to.equal(50)
		end)
	end)

	describe("Retention: daily return", function()
		it("tomorrow's login reward is shown only after today's claim", function()
			local p = H.veteran()
			expect(Snapshot.build(p, H.ctx()).daily.tomorrow).to.equal(nil)
			Actions.claimDaily(p, H.ctx())
			local tomorrow = Snapshot.build(p, H.ctx()).daily.tomorrow
			expect(tomorrow.credits).to.equal(Daily.loginRewards[2].credits)
		end)

		it(
			"login rewards grow over the week and the 10-minute box matches the daily engagement length",
			function()
				for i = 2, #Daily.loginRewards do
					expect(Daily.loginRewards[i].credits >= Daily.loginRewards[i - 1].credits).to.equal(true)
				end
				expect(Daily.PLAYTIME_GOAL_SECONDS).to.equal(600)
			end
		)

		it("sessions count new players, new days and total time", function()
			local p = H.profile()
			local newPlayer, newDay = Actions.beginSession(p, H.NOW)
			expect(newPlayer).to.equal(true)
			expect(newDay).to.equal(true)
			Actions.endSession(p, 300.7)
			local again, sameDay = Actions.beginSession(p, H.NOW + 60)
			expect(again).to.equal(false)
			expect(sameDay).to.equal(false)
			Actions.endSession(p, 100)
			local _, nextDay = Actions.beginSession(p, H.NOW + 86400)
			expect(nextDay).to.equal(true)
			expect(p.sessions.daysPlayed).to.equal(2)
			expect(p.sessions.totalSeconds).to.equal(400)
			expect(p.sessions.longestSeconds).to.equal(300)
		end)
	end)

	describe("Retention: friend invites (cosmetic only)", function()
		it("unlocks the friend trail once and never gives credits", function()
			local p = H.veteran()
			local credits = p.credits
			expect(Actions.recordInvite(p, 12345)).to.equal(true)
			expect(Actions.recordInvite(p, 12345)).to.equal(false)
			expect(Actions.recordInvite(p, 999)).to.equal(false) -- 이미 열림, 횟수만 셈
			expect(p.invites.count).to.equal(2)
			expect(p.credits).to.equal(credits)
			expect(Actions.canUseTrail(p, "friend", H.ctx())).to.equal(true)
		end)

		it("ignores bad referrer ids", function()
			local p = H.veteran()
			for _, bad in { 0, -5, 1.5, 0 / 0 } do
				expect(Actions.recordInvite(p, bad)).to.equal(false)
			end
			expect(p.invites.count).to.equal(0)
			expect(p.cosmetics.unlocked.friend).to.equal(nil)
		end)

		it("keeps VIP trails behind the VIP pass and unlock trails behind unlocking", function()
			local p = H.veteran()
			for _, trailId in Monetization.VIP_TRAILS do
				expect(Actions.canUseTrail(p, trailId, H.ctx())).to.equal(false)
				expect(Actions.canUseTrail(p, trailId, H.ctx({ passes = { vip = true } }))).to.equal(true)
			end
			for _, trailId in Monetization.UNLOCK_TRAILS do
				expect(Actions.canUseTrail(p, trailId, H.ctx({ passes = { vip = true } }))).to.equal(false)
			end
			local snap = Snapshot.build(p, H.ctx())
			expect(snap.trails.default).to.equal(true)
			expect(snap.trails.comet).to.equal(false)
		end)
	end)

	describe("Retention: onboarding funnel", function()
		it("sends joined and finished steps in order, once, even after reconnecting", function()
			local p = H.profile()
			local function pending()
				local reached = if p.tutorial.done and p.tutorial.step > #Tutorial.steps
					then #Tutorial.steps + 1
					else p.tutorial.step
				return Funnel.onboardingPending(Tutorial.stepIds, reached, false, p.onboarding.funnel)
			end
			local first = pending()
			expect(#first).to.equal(1)
			expect(first[1].name).to.equal("joined")
			Actions.tutorialClientEvent(p, "launch")
			Actions.mine(p, "rock_iron", 0.7, H.ctx(), H.roll(0))
			local second = pending()
			expect(#second).to.equal(2)
			expect(second[1].name).to.equal("launch")
			expect(second[2].step).to.equal(3)
			-- 저장 → 재접속(같은 프로필 다시 로드)해도 다시 보내지 않는다
			local reloaded = ProfileMigrations.prepare(ProfileTemplate.copy(p))
			p = reloaded
			expect(#pending()).to.equal(0)
		end)

		it("logs through the analytics wrapper with fields and a per-minute budget", function()
			local calls = {}
			local service = {}
			for _, name in { "LogOnboardingFunnelStepEvent", "LogCustomEvent", "LogEconomyEvent" } do
				service[name] = function(_self, ...)
					table.insert(calls, { name = name, args = table.pack(...) })
				end
			end
			local logger = MetricsLogger.new({
				service = service,
				now = function()
					return 0
				end,
				perMinute = 3,
			})
			local player = { UserId = 1 }
			MetricsLogger.onboarding(logger, player, 2, "launch")
			MetricsLogger.custom(logger, player, "warp_arrive", 1, { "sunset" })
			MetricsLogger.economy(logger, player, true, "Credits", 50, 150, "Gameplay", "sell_iron_ore")
			MetricsLogger.custom(logger, player, "over_budget", 1)
			expect(#calls).to.equal(3)
			expect(calls[1].name).to.equal("LogOnboardingFunnelStepEvent")
			expect(calls[2].args[2]).to.equal("warp_arrive")
		end)
	end)

	describe("Retention: v2 → v3 migration", function()
		it("a v2 graduate gets v3 fields without re-sending the funnel or stage credits", function()
			local v2 = ProfileTemplate.new() :: any
			v2.version = 2
			v2.onboarding = nil
			v2.invites = nil
			v2.cosmetics = { trail = "gold" }
			v2.tutorial = { step = #Tutorial.steps + 1, progress = 0, done = true }
			local p = ProfileMigrations.prepare(v2)
			expect(p.version).to.equal(ProfileTemplate.VERSION)
			expect(p.cosmetics.unlocked.default).to.equal(true)
			expect(p.cosmetics.trail).to.equal("gold")
			for _, id in Tutorial.stepIds do
				expect(p.onboarding.funnel[id]).to.equal(true)
			end
			expect(#Actions.claimStageRewards(p)).to.equal(0)
			expect(p.invites.count).to.equal(0)
		end)

		it("a v2 player mid-tutorial keeps the step and only finished stages are marked", function()
			local v2 = ProfileTemplate.new() :: any
			v2.version = 2
			v2.onboarding = nil
			v2.tutorial = { step = 4, progress = 0, done = false } -- 1단계(3걸음) 끝, 판매 차례
			local p = ProfileMigrations.prepare(v2)
			expect(p.tutorial.step).to.equal(4)
			expect(p.onboarding.stagesRewarded.s1).to.equal(true)
			expect(p.onboarding.stagesRewarded.s2).to.equal(nil)
			expect(p.onboarding.funnel.scoop).to.equal(true)
			expect(p.onboarding.funnel.sell).to.equal(nil)
		end)

		it("a v2 player who skipped the tutorial is not reported as skipping again", function()
			local v2 = ProfileTemplate.new() :: any
			v2.version = 2
			v2.onboarding = nil
			v2.tutorial = { step = 2, progress = 0, done = true }
			local p = ProfileMigrations.prepare(v2)
			expect(p.onboarding.funnel.skipped).to.equal(true)
			expect(p.onboarding.funnel.launch).to.equal(true)
		end)

		it("drops unknown unlocked trails on load", function()
			local p = ProfileTemplate.new() :: any
			p.cosmetics.unlocked.hacked = true
			p.cosmetics.unlocked.gold = true -- VIP 빛은 해금 목록에 들어갈 수 없다
			p.cosmetics.trail = "nope"
			local loaded = ProfileMigrations.prepare(p)
			expect(loaded.cosmetics.unlocked.hacked).to.equal(nil)
			expect(loaded.cosmetics.unlocked.gold).to.equal(nil)
			expect(loaded.cosmetics.trail).to.equal("default")
		end)
	end)
end
