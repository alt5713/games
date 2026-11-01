return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Onboarding = require(Shared.Game.Onboarding)
	local Strings = require(Shared.Game.Locale.Strings)
	local UiRules = require(Shared.Game.UiRules)

	local function ctx(over)
		local base = {
			tutorialStep = 0,
			tutorialDone = false,
			onBoard = false,
			boardMode = nil,
			menuOpen = nil,
			resultOpen = false,
			hasNextLevel = false,
			selected = false,
			touch = true,
		}
		for k, v in over or {} do
			base[k] = v
		end
		return base
	end

	describe("first 3 minutes onboarding", function()
		it("walks a new player from the lobby to the first piece", function()
			expect(Onboarding.guide(ctx()).target).to.equal("menu.levels")
			expect(Onboarding.guide(ctx({ menuOpen = "levels" })).target).to.equal("levels.next")
			expect(Onboarding.guide(ctx({ menuOpen = "shop" })).target).to.equal("menu.levels")
			expect(Onboarding.guide(ctx({ onBoard = true })).target).to.equal("tray")
			expect(Onboarding.guide(ctx({ onBoard = true, selected = true })).target).to.equal("place")
			local mouse = Onboarding.guide(ctx({ onBoard = true, selected = true, touch = false }))
			expect(mouse.target).to.equal(nil)
			expect(mouse.textKey).to.equal("onb.place_mouse")
		end)

		it("follows the server tutorial steps: fill, then rotate", function()
			local fill = Onboarding.guide(ctx({ onBoard = true, selected = true, tutorialStep = 1 }))
			expect(fill.textKey).to.equal("onb.fill_all")
			local rotate = Onboarding.guide(ctx({ onBoard = true, tutorialStep = 2 }))
			expect(rotate.target).to.equal("rotate")
			expect(Onboarding.guide(ctx({ onBoard = true, tutorialStep = 2, touch = false })).textKey).to.equal(
				"onb.rotate_key"
			)
		end)

		it("points at the next level on the result screen", function()
			expect(Onboarding.guide(ctx({ resultOpen = true, hasNextLevel = true })).target).to.equal(
				"result.next"
			)
			expect(Onboarding.guide(ctx({ resultOpen = true })).target).to.equal(nil)
		end)

		it("stays quiet when the tutorial is done or in sandbox", function()
			expect(Onboarding.guide(ctx({ tutorialDone = true }))).to.equal(nil)
			expect(Onboarding.guide(ctx({ onBoard = true, boardMode = "sandbox" }))).to.equal(nil)
		end)

		it("uses short sentences that exist in Korean and English", function()
			local seen = {}
			local cases = {
				ctx(),
				ctx({ menuOpen = "levels" }),
				ctx({ onBoard = true }),
				ctx({ onBoard = true, selected = true }),
				ctx({ onBoard = true, selected = true, touch = false }),
				ctx({ onBoard = true, tutorialStep = 1 }),
				ctx({ onBoard = true, tutorialStep = 2 }),
				ctx({ onBoard = true, tutorialStep = 2, touch = false }),
				ctx({ resultOpen = true, hasNextLevel = true }),
				ctx({ resultOpen = true }),
			}
			for _, c in cases do
				local guide = Onboarding.guide(c)
				seen[guide.textKey] = true
				for _, lang in { "ko", "en" } do
					expect(Strings.has(guide.textKey, lang)).to.equal(true)
				end
				-- 아이용: 한국어 안내는 20자 안팎(공백 포함 24자 이하)
				expect(utf8.len(Strings.getIn("ko", guide.textKey)) <= 24).to.equal(true)
				if guide.target then
					expect(table.find(Onboarding.TARGETS, guide.target) ~= nil).to.equal(true)
				end
			end
			expect(Onboarding.bob(0)).to.equal(0)
		end)
	end)

	describe("UI rules", function()
		it("touch and text minimums", function()
			expect(UiRules.MIN_TOUCH >= 48).to.equal(true)
			expect(UiRules.MIN_TEXT >= 14).to.equal(true)
			expect(UiRules.touchOk(48, 48)).to.equal(true)
			expect(UiRules.touchOk(96, 40)).to.equal(false)
			expect(UiRules.resolve(0.5, 0, 375, 300, 480)).to.equal(300)
			expect(UiRules.resolve(0.5, 0, 1400, 300, 480)).to.equal(480)
		end)
	end)
end
