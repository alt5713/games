-- Phase 4: 튜토리얼·세션 지표·꾸미기·초대 보너스·분석 이벤트
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = ReplicatedStorage.Shared
	local Tutorial = require(Shared.Onboarding.Tutorial)
	local SessionMetrics = require(Shared.Analytics.SessionMetrics)
	local CosmeticCatalog = require(Shared.Cosmetics.Catalog)
	local InviteBonus = require(Shared.Social.InviteBonus)
	local ProfileTemplate = require(Shared.Data.ProfileTemplate)
	local Strings = require(Shared.Locale.Strings)
	local Analytics = require(ServerScriptService.Server.Lib.Analytics)

	describe("Tutorial", function()
		it("has exactly three steps with text in every language", function()
			expect(#Tutorial.STEPS).to.equal(3)
			for _, step in Tutorial.STEPS do
				for _, lang in Strings.SUPPORTED do
					expect(Strings.tables[lang][step.textKey]).to.be.ok()
				end
			end
		end)

		it("advances only on the current step, in order, and pays each reward once", function()
			local state = ProfileTemplate.new().tutorial
			expect((Tutorial.advance(state, "collect"))).to.equal(false)
			local ok, reward = Tutorial.advance(state, "build")
			expect(ok).to.equal(true)
			expect(reward).to.equal(Tutorial.STEPS[1].reward)
			expect((Tutorial.advance(state, "build"))).to.equal(false)
			expect((Tutorial.advance(state, "collect"))).to.equal(true)
			expect(state.done).to.equal(false)
			expect((Tutorial.advance(state, "show"))).to.equal(true)
			expect(state.done).to.equal(true)
			expect((Tutorial.advance(state, "show"))).to.equal(false)
			expect(Tutorial.current(state)).to.equal(nil)
		end)

		it("builds a view model for the banner", function()
			local state = { step = 1, done = false }
			local view = Tutorial.view(state)
			expect(view.active).to.equal(true)
			expect(view.index).to.equal(2)
			expect(view.total).to.equal(3)
			expect(view.textKey).to.equal("tut.collect")
			expect(Tutorial.view({ step = 3, done = true }).active).to.equal(false)
		end)
	end)

	describe("SessionMetrics", function()
		local DAY = 86400

		it("detects new users, new days and day numbers", function()
			local profile = ProfileTemplate.new()
			local first = SessionMetrics.begin(profile, 10 * DAY + 100)
			expect(first.isNewUser).to.equal(true)
			expect(first.isNewDay).to.equal(true)
			expect(first.dayNumber).to.equal(1)
			local again = SessionMetrics.begin(profile, 10 * DAY + 5000)
			expect(again.isNewUser).to.equal(false)
			expect(again.isNewDay).to.equal(false)
			local nextDay = SessionMetrics.begin(profile, 11 * DAY + 10)
			expect(nextDay.isNewDay).to.equal(true)
			expect(nextDay.dayNumber).to.equal(2)
			expect(profile.playtime.sessions).to.equal(3)
			expect(profile.playtime.activeDays).to.equal(2)
		end)

		it("accrues time without double counting and clamps bad clocks", function()
			local playtime = ProfileTemplate.new().playtime
			expect(SessionMetrics.accrue(playtime, 100, 160)).to.equal(60)
			expect(SessionMetrics.accrue(playtime, 160, 100)).to.equal(0)
			SessionMetrics.accrue(playtime, 0, 10 * DAY)
			expect(playtime.seconds).to.equal(60 + SessionMetrics.MAX_SESSION_SECONDS)
		end)

		it("buckets session lengths and reports milestones once", function()
			expect(SessionMetrics.bucket(30)).to.equal("0-5m")
			expect(SessionMetrics.bucket(10 * 60)).to.equal("5-15m")
			expect(SessionMetrics.bucket(90 * 60)).to.equal("60m+")
			local reached = {}
			local due = SessionMetrics.milestonesDue(16 * 60, reached)
			expect(#due).to.equal(2)
			expect(#SessionMetrics.milestonesDue(16 * 60, reached)).to.equal(0)
		end)
	end)

	describe("Cosmetics and invite bonus", function()
		it("grants once and equips only owned or free items", function()
			local cosmetics = ProfileTemplate.new().cosmetics
			expect(CosmeticCatalog.equip(cosmetics, "friend_lightstick")).to.equal(false)
			expect(CosmeticCatalog.grant(cosmetics, InviteBonus.COSMETIC_ID)).to.equal(true)
			expect(CosmeticCatalog.grant(cosmetics, InviteBonus.COSMETIC_ID)).to.equal(false)
			expect(CosmeticCatalog.equip(cosmetics, "friend_lightstick")).to.equal(true)
			expect(CosmeticCatalog.equip(cosmetics, "default")).to.equal(true)
			expect(CosmeticCatalog.equip(cosmetics, "nope")).to.equal(false)
			expect(CosmeticCatalog.grant(cosmetics, "nope")).to.equal(false)
		end)

		it("has names for every cosmetic in every language", function()
			for _, item in CosmeticCatalog.list do
				for _, lang in Strings.SUPPORTED do
					expect(Strings.tables[lang][item.nameKey]).to.be.ok()
				end
			end
		end)

		it("reads the referrer safely from join data", function()
			expect(InviteBonus.referrer({ ReferredByPlayerId = 42 }, 7)).to.equal(42)
			expect(InviteBonus.referrer({ ReferredByPlayerId = 7 }, 7)).to.equal(nil)
			expect(InviteBonus.referrer({ ReferredByPlayerId = 0 }, 7)).to.equal(nil)
			expect(InviteBonus.referrer({ ReferredByPlayerId = 1.5 }, 7)).to.equal(nil)
			expect(InviteBonus.referrer({}, 7)).to.equal(nil)
			expect(InviteBonus.referrer(nil, 7)).to.equal(nil)
		end)

		it("is cosmetic only (invite cosmetic exists and has no stats)", function()
			local item = CosmeticCatalog.get(InviteBonus.COSMETIC_ID)
			expect(item).to.be.ok()
			expect(item.source).to.equal("invite")
			expect((item :: any).multiplier).to.equal(nil)
		end)
	end)

	describe("Analytics", function()
		local function mockService()
			local calls = {}
			return {
				calls = calls,
				LogOnboardingFunnelStepEvent = function(_, player, step, name)
					table.insert(calls, { "onboarding", player, step, name })
				end,
				LogCustomEvent = function(_, player, name, value, fields)
					table.insert(calls, { "custom", player, name, value, fields })
				end,
			}
		end

		it("logs onboarding steps once each, in order", function()
			local service = mockService()
			local analytics = Analytics.new({ service = service, now = os.clock })
			local player = {}
			expect(Analytics.onboardingStep(analytics, player, 2)).to.equal(false)
			expect(Analytics.onboardingStep(analytics, player, 1)).to.equal(true)
			expect(Analytics.onboardingStep(analytics, player, 1)).to.equal(false)
			expect(Analytics.onboardingStep(analytics, player, 2)).to.equal(true)
			expect(#service.calls).to.equal(2)
			expect(service.calls[2][4]).to.equal("FirstBuild")
		end)

		it("maps labels to custom fields and respects the per-minute budget", function()
			local service = mockService()
			local clock = { t = 0 }
			local analytics = Analytics.new({
				service = service,
				now = function()
					return clock.t
				end,
				budgetPerMinute = 2,
			})
			Analytics.custom(analytics, {}, Analytics.Events.SessionLength, 300, { "5-15m", "new" })
			expect(service.calls[1][5].CustomField01).to.equal("5-15m")
			expect(service.calls[1][5].CustomField02).to.equal("new")
			Analytics.custom(analytics, {}, Analytics.Events.DailyClaim, 1)
			expect(Analytics.custom(analytics, {}, Analytics.Events.DailyClaim, 1)).to.equal(false)
			expect(analytics.dropped).to.equal(1)
			clock.t = 61
			expect(Analytics.custom(analytics, {}, Analytics.Events.DailyClaim, 1)).to.equal(true)
		end)

		it("survives a failing service and a missing service", function()
			local logged = {}
			local analytics = Analytics.new({
				service = {
					LogOnboardingFunnelStepEvent = function()
						error("down")
					end,
					LogCustomEvent = function()
						error("down")
					end,
				} :: any,
				now = os.clock,
				log = function(message)
					table.insert(logged, message)
				end,
			})
			expect(Analytics.custom(analytics, {}, "X", 1)).to.equal(false)
			expect(#logged).to.equal(1)
			local none = Analytics.new({ now = os.clock })
			expect(Analytics.onboardingStep(none, {}, 1)).to.equal(false)
		end)
	end)

	describe("Tutorial hints (Phase 3 quality)", function()
		local ctx = { hasTrainee = false, canAffordNext = false, sessionSeconds = 10 }

		it("points at the right thing for each step", function()
			local state = { step = 0, done = false }
			expect(Tutorial.hint(Tutorial.view(state), ctx).target).to.equal("pad")
			Tutorial.advance(state, "build")
			expect(Tutorial.hint(Tutorial.view(state), ctx).target).to.equal("collector")
			Tutorial.advance(state, "collect")
			expect(Tutorial.hint(Tutorial.view(state), ctx).target).to.equal("trainees_button")
			local withTrainee = table.clone(ctx)
			withTrainee.hasTrainee = true
			local hint = Tutorial.hint(Tutorial.view(state), withTrainee)
			expect(hint.target).to.equal("show_button")
			expect(hint.textKey).to.equal("tut.hint.perform")
		end)

		it("keeps pointing at affordable pads for the first 3 minutes after the tutorial", function()
			local done = Tutorial.view({ step = 3, done = true })
			expect(Tutorial.hint(done, ctx)).to.equal(nil)
			local affordable = { hasTrainee = true, canAffordNext = true, sessionSeconds = 60 }
			expect(Tutorial.hint(done, affordable).textKey).to.equal("tut.hint.next")
			affordable.sessionSeconds = Tutorial.POST_HINT_SECONDS + 1
			expect(Tutorial.hint(done, affordable)).to.equal(nil)
			expect(Tutorial.hint(nil, ctx)).to.equal(nil)
		end)

		it("uses short hint sentences in both languages", function()
			for _, key in
				{ "tut.hint.build", "tut.hint.collect", "tut.hint.draw", "tut.hint.perform", "tut.hint.next" }
			do
				expect(utf8.len(Strings.get(key, "ko")) <= 16 or key).to.equal(true)
				expect(#Strings.get(key, "en") <= 32 or key).to.equal(true)
			end
		end)
	end)
end
