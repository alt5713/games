--[[
	폴리싱 Phase 4 테스트: 첫 세션 리텐션(튜토리얼 3단계), 세션 지표, 온보딩 퍼널, 친구 초대 보너스(외형만),
	AnalyticsService 래퍼. 값은 모두 테스트용 예시 데이터다.
]]

return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Retention = require(Shared.Game.Retention)
	local Progress = require(Shared.Game.Progress)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local Skins = require(Shared.Game.Config.Skins)
	local Tuning = require(Shared.Game.Config.Tuning)
	local Strings = require(Shared.Game.Locale.Strings)
	local Analytics = require(ServerScriptService.Server.Engine.Analytics)

	local DAY = 86400
	local NOW = 20000 * DAY + 3600

	describe("tutorial (3 steps)", function()
		it("advances place -> clear -> rotated place and rewards once", function()
			local profile = ProfileTemplate.new()
			expect(Retention.tutorialText(profile)).to.equal("tut.step1")
			expect(Retention.tutorialEvent(profile, "clear").advanced).to.equal(false) -- 순서가 틀림
			expect(Retention.tutorialEvent(profile, "place", false).step).to.equal(1)
			expect(Retention.tutorialText(profile)).to.equal("tut.step2")
			expect(Retention.tutorialEvent(profile, "place", true).advanced).to.equal(false)
			expect(Retention.tutorialEvent(profile, "clear").step).to.equal(2)
			expect(Retention.tutorialEvent(profile, "place", false).advanced).to.equal(false)
			local last = Retention.tutorialEvent(profile, "place", true)
			expect(last.done).to.equal(true)
			expect(last.rewardHints).to.equal(Tuning.TUTORIAL_REWARD_HINTS)
			expect(profile.hints.tokens).to.equal(Tuning.TUTORIAL_REWARD_HINTS)
			expect(Retention.tutorialText(profile)).to.equal(nil)
			expect(Retention.tutorialEvent(profile, "place", true).advanced).to.equal(false)
			expect(profile.hints.tokens).to.equal(Tuning.TUTORIAL_REWARD_HINTS)
		end)

		it("has text for every step and matches the migration step count", function()
			expect(Retention.TUTORIAL_STEPS).to.equal(3)
			expect(ProfileMigrations.TUTORIAL_STEPS).to.equal(Retention.TUTORIAL_STEPS)
			for _, step in Retention.TUTORIAL do
				expect(Strings.has(step.text)).to.equal(true)
			end
		end)

		it("clearing level 3 no longer skips the tutorial by itself", function()
			local profile = ProfileTemplate.new()
			local Levels = require(Shared.Levels)
			local level = Levels.list[3]
			Progress.recordClear(
				profile,
				level,
				{ stars = 3, piecesOk = true, movesOk = true, timeOk = true, hintCapped = false },
				{ pieces = 2, moves = 2, time = 5, hintsUsed = 0 }
			)
			expect(profile.tutorial.done).to.equal(false)
		end)
	end)

	describe("session metrics", function()
		it("counts sessions, play days and returning players", function()
			local profile = ProfileTemplate.new()
			local first = Retention.beginSession(profile, NOW)
			expect(first.isNew).to.equal(true)
			expect(first.newDay).to.equal(true)
			expect(profile.stats.daysPlayed).to.equal(1)
			local again = Retention.beginSession(profile, NOW + 60)
			expect(again.isNew).to.equal(false)
			expect(again.newDay).to.equal(false)
			expect(profile.stats.daysPlayed).to.equal(1)
			local back = Retention.beginSession(profile, NOW + Retention.LAPSED_DAYS * DAY)
			expect(back.returning).to.equal(true)
			expect(back.daysAway).to.equal(Retention.LAPSED_DAYS)
			expect(profile.stats.daysPlayed).to.equal(2)
			expect(profile.stats.sessions).to.equal(3)
		end)

		it("reports reaching 10 minutes once per day and resets at UTC midnight", function()
			local profile = ProfileTemplate.new()
			expect(Retention.addPlayTime(profile, NOW, 300).reachedTenMinutesToday).to.equal(false)
			expect(Retention.addPlayTime(profile, NOW, 299).reachedTenMinutesToday).to.equal(false)
			expect(Retention.addPlayTime(profile, NOW, 1).reachedTenMinutesToday).to.equal(true)
			expect(Retention.addPlayTime(profile, NOW, 100).reachedTenMinutesToday).to.equal(false)
			expect(profile.stats.tenMinuteDays).to.equal(1)
			local tomorrow = Retention.addPlayTime(profile, NOW + DAY, 30)
			expect(tomorrow.todaySeconds).to.equal(30)
			expect(profile.stats.playSeconds).to.equal(730)
		end)

		it("ignores negative, NaN and huge time slices", function()
			local profile = ProfileTemplate.new()
			Retention.addPlayTime(profile, NOW, -50)
			Retention.addPlayTime(profile, NOW, 0 / 0)
			expect(profile.stats.playSeconds).to.equal(0)
			Retention.addPlayTime(profile, NOW, 10 ^ 9)
			expect(profile.stats.playSeconds).to.equal(3600)
		end)
	end)

	describe("onboarding funnel", function()
		it("logs each step exactly once, even out of order", function()
			local profile = ProfileTemplate.new()
			expect(Retention.onboardingStep(profile, "joined").step).to.equal(1)
			expect(Retention.onboardingStep(profile, "joined")).to.equal(nil)
			-- 레벨 3을 튜토리얼(돌려서 놓기)보다 먼저 깨는 흔한 순서
			expect(Retention.onboardingStep(profile, "level3_clear").step).to.equal(5)
			expect(Retention.onboardingStep(profile, "tutorial_done").step).to.equal(4)
			expect(Retention.onboardingStep(profile, "tutorial_done")).to.equal(nil)
			expect(Retention.onboardingStep(profile, "nope")).to.equal(nil)
		end)

		it("migrated v1 players are not new users and skip the onboarding funnel", function()
			local count = 0
			for _ in Retention.ONBOARDING do
				count += 1
			end
			expect(ProfileMigrations.ONBOARDING_ALL).to.equal(2 ^ count - 1)
			local data = ProfileMigrations.prepare({ version = 1, createdAt = NOW - 30 * DAY, levels = {} })
			expect(data.stats.sessions).to.equal(1)
			expect(Retention.beginSession(data, NOW).isNew).to.equal(false)
			for key in Retention.ONBOARDING do
				expect(Retention.onboardingStep(data, key)).to.equal(nil)
			end
			expect(Retention.acceptReferral(data, 1, 2, false)).to.equal(false)
			-- 새로 만든 프로필은 신규 유저
			local fresh = ProfileTemplate.new()
			expect(Retention.beginSession(fresh, NOW).isNew).to.equal(true)
		end)

		it("steps are numbered 1..n without gaps", function()
			local seen = {}
			for _, def in Retention.ONBOARDING do
				seen[def.step] = true
			end
			for i = 1, #seen do
				expect(seen[i]).to.equal(true)
			end
		end)

		it("daily funnel session id changes per day", function()
			expect(Retention.dailyFunnelSession(5, NOW)).to.equal(Retention.dailyFunnelSession(5, NOW + 60))
			expect(Retention.dailyFunnelSession(5, NOW) ~= Retention.dailyFunnelSession(5, NOW + DAY)).to.equal(
				true
			)
		end)
	end)

	describe("friend invite bonus (cosmetic only)", function()
		it("rewards a new user who came through an invite, once", function()
			local profile = ProfileTemplate.new()
			expect(Retention.acceptReferral(profile, 10, 20, true)).to.equal(true)
			expect(profile.invite.referredBy).to.equal(20)
			expect(Retention.acceptReferral(profile, 10, 30, true)).to.equal(false)
			local old = ProfileTemplate.new()
			expect(Retention.acceptReferral(old, 10, 20, false)).to.equal(false)
			expect(Retention.acceptReferral(ProfileTemplate.new(), 10, 10, true)).to.equal(false)
		end)

		it("credits the inviter once per friend", function()
			local profile = ProfileTemplate.new()
			local first, counted = Retention.creditInviter(profile, 1)
			expect(first).to.equal(true)
			expect(counted).to.equal(true)
			first, counted = Retention.creditInviter(profile, 1)
			expect(counted).to.equal(false)
			first, counted = Retention.creditInviter(profile, 2)
			expect(first).to.equal(false)
			expect(counted).to.equal(true)
			expect(profile.invite.referrals).to.equal(2)
		end)

		it("only unlocks an appearance (friend skin), nothing that affects play", function()
			local profile = ProfileTemplate.new()
			local before = table.clone(profile.hints)
			Retention.creditInviter(profile, 1)
			expect(profile.hints.tokens).to.equal(before.tokens)
			expect(profile.skipTokens).to.equal(0)
			local skin = Skins.byKey.friend
			expect(skin.unlock).to.equal("invite")
			expect(skin.pass).to.equal(nil)
			expect(Progress.setSkin(ProfileTemplate.new(), "friend", {})).to.equal(false)
			expect(Progress.setSkin(profile, "friend", {})).to.equal(true)
			-- 패스로는 살 수 없다(스킨 팩이 있어도 초대가 필요)
			expect(Progress.setSkin(ProfileTemplate.new(), "friend", { skin_pack = true })).to.equal(false)
		end)
	end)

	describe("Analytics wrapper", function()
		it("calls the real method names and counts failures", function()
			local calls = {}
			local backend = {}
			for _, name in
				{
					"LogOnboardingFunnelStepEvent",
					"LogFunnelStepEvent",
					"LogCustomEvent",
					"LogProgressionStartEvent",
					"LogProgressionCompleteEvent",
					"LogProgressionFailEvent",
				}
			do
				backend[name] = function(_self, _player, ...)
					table.insert(calls, { name, ... })
				end
			end
			local a = Analytics.new(backend)
			local player = { UserId = 1 }
			expect(Analytics.onboarding(a, player, 1, "Joined")).to.equal(true)
			expect(Analytics.funnel(a, player, "DailyPuzzle", "s", 2, "FirstPiecePlaced")).to.equal(true)
			expect(Analytics.custom(a, player, "SessionLengthSeconds", 42)).to.equal(true)
			expect(Analytics.progression(a, player, "Complete", "Campaign", 3, "t03")).to.equal(true)
			expect(#calls).to.equal(4)
			expect(calls[4][1]).to.equal("LogProgressionCompleteEvent")
			expect(calls[3][3]).to.equal(42)
			backend.LogCustomEvent = function()
				error("down")
			end
			expect(Analytics.custom(a, player, "X")).to.equal(false)
			expect(a.failed).to.equal(1)
		end)

		it("is a no-op without a backend", function()
			local a = Analytics.new(nil)
			expect(Analytics.custom(a, {}, "X")).to.equal(false)
			expect(a.sent).to.equal(0)
		end)
	end)
end
