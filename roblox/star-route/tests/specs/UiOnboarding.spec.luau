-- Quality Phase 3: 화면 규칙(UiRules: 터치 48px·글자 14px·Scale 배치)과 첫 3분 온보딩 안내(Onboarding).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local UiRules = require(Game.Ui.UiRules)
	local Onboarding = require(Game.Ui.Onboarding)
	local Tutorial = require(Game.Config.Tutorial)
	local Strings = require(Game.Locale.Strings)

	local function input(stepId, overrides)
		local base = {
			tutorial = { done = false, stepId = stepId, progress = 0, count = 1 },
			seated = true,
			holding = false,
			docked = false,
			cargoFull = false,
			openMenu = nil,
			idleSeconds = 0,
			sinceJoin = 30,
			hasClaim = false,
		}
		for k, v in overrides or {} do
			base[k] = v
		end
		return base
	end

	describe("UiRules", function()
		it("uses 48px touch and 14px text, and the smallest scale still keeps 48px", function()
			expect(UiRules.TOUCH_MIN).to.equal(48)
			expect(UiRules.TEXT_MIN).to.equal(14)
			expect(UiRules.BUTTON * UiRules.MIN_SCALE >= UiRules.TOUCH_MIN).to.equal(true)
		end)

		it("scales with screen height between the limits", function()
			expect(UiRules.scaleFor(100)).to.equal(UiRules.MIN_SCALE)
			expect(UiRules.scaleFor(640)).to.equal(1)
			expect(UiRules.scaleFor(5000)).to.equal(UiRules.MAX_SCALE)
			expect(UiRules.compact(360)).to.equal(true)
			expect(UiRules.compact(768)).to.equal(false)
		end)

		it("offset touch check uses the smallest scale", function()
			expect(UiRules.offsetTouchOk(130, 56, 0, 0)).to.equal(true)
			expect(UiRules.offsetTouchOk(130, 44, 0, 0)).to.equal(false)
			expect(UiRules.offsetTouchOk(0, 56, 0.36, 0)).to.equal(true)
		end)

		it("text rule: scaled text needs a min size, fixed text needs 14px", function()
			expect(UiRules.textOk(14, true)).to.equal(true)
			expect(UiRules.textOk(nil, true)).to.equal(false)
			expect(UiRules.textOk(nil, false, 12)).to.equal(false)
			expect(UiRules.textOk(nil, false, 18)).to.equal(true)
		end)

		it("only zero-offset positions count as Scale positions", function()
			expect(UiRules.isScalePosition(0, 0)).to.equal(true)
			expect(UiRules.isScalePosition(12, 0)).to.equal(false)
		end)

		it("resolves pixel size through parents, size limits, padding and UIScale", function()
			-- 창(0.58 × 0.72, 최소 320×300) → 줄(1,-8 × 0,72, 여백 16) → 버튼(0.36 × 0,56)
			local window = {
				size = { sx = 0.58, ox = 0, sy = 0.72, oy = 0 },
				minSize = { x = 320, y = 300 },
				padding = { x = 20, y = 20 },
			}
			local row = { size = { sx = 1, ox = -8, sy = 0, oy = 72 }, padding = { x = 16, y = 16 } }
			local button = { size = { sx = 0.36, ox = 0, sy = 0, oy = 56 } }
			local px = UiRules.resolve({ window, row, button }, { x = 640, y = 360 })
			expect(px.y).to.equal(56)
			expect(UiRules.touchOk(px)).to.equal(true)
			local scaled = UiRules.resolve(
				{ { size = { sx = 0, ox = 56, sy = 0, oy = 56 }, scale = UiRules.MIN_SCALE } },
				{ x = 640, y = 360 }
			)
			expect(UiRules.touchOk(scaled)).to.equal(true)
		end)
	end)

	describe("Onboarding (first 3 minutes)", function()
		it("gives a hint with a known text for every tutorial step", function()
			for _, step in Tutorial.steps do
				local h = Onboarding.hint(input(step.id))
				expect(h).to.be.ok()
				expect(table.find(Onboarding.TEXT_KEYS, h.hintKey) ~= nil).to.equal(true)
			end
		end)

		it("keeps every sentence short enough for a child (ko 16, en 28)", function()
			local ko, en = Strings.all("ko"), Strings.all("en")
			for _, key in Onboarding.TEXT_KEYS do
				expect(ko[key]).to.be.ok()
				expect(en[key]).to.be.ok()
				expect(utf8.len(ko[key]) <= Onboarding.KO_MAX).to.equal(true)
				expect(utf8.len(en[key]) <= Onboarding.EN_MAX).to.equal(true)
			end
		end)

		it("points at the launch button, then the laser, then tells when to let go", function()
			expect(Onboarding.hint(input("launch")).focus).to.equal("launch")
			local laser = Onboarding.hint(input("first_break"))
			expect(laser.focus).to.equal("laser")
			expect(laser.world).to.equal("rock")
			expect(laser.arrow).to.equal("right")
			local holding = Onboarding.hint(input("first_break", { holding = true }))
			expect(holding.hintKey).to.equal("onb.let_go")
			expect(holding.focus).to.equal(nil)
		end)

		it("asks to board again when the kid got out of the ship mid-tutorial", function()
			local h = Onboarding.hint(input("scoop", { seated = false }))
			expect(h.focus).to.equal("board")
			-- 정거장 일(판매)은 내려서도 할 수 있으니 탑승을 강요하지 않는다
			expect(Onboarding.hint(input("sell", { seated = false, docked = true })).focus).to.equal(
				"menu_market"
			)
		end)

		it("scoop points at my fragments, and back home when the cargo is full", function()
			expect(Onboarding.hint(input("scoop")).world).to.equal("fragment")
			expect(Onboarding.hint(input("scoop", { cargoFull = true })).world).to.equal("station")
		end)

		it("sell: station first, then the Market menu, then the Sell all button", function()
			expect(Onboarding.hint(input("sell")).world).to.equal("station")
			expect(Onboarding.hint(input("sell", { docked = true })).focus).to.equal("menu_market")
			local row = Onboarding.hint(input("sell", { docked = true, openMenu = "market" }))
			expect(row.focus).to.equal("row_sell_all")
			expect(row.arrow).to.equal("right")
		end)

		it("upgrade and contract open the right window, then point inside it", function()
			expect(Onboarding.hint(input("upgrade")).focus).to.equal("menu_upgrades")
			expect(Onboarding.hint(input("upgrade", { openMenu = "upgrades" })).focus).to.equal("row_power")
			expect(Onboarding.hint(input("contract", { docked = true })).focus).to.equal("menu_contracts")
			expect(Onboarding.hint(input("contract", { docked = true, openMenu = "contracts" })).focus).to.equal(
				"row_contract"
			)
			expect(Onboarding.hint(input("starmap")).focus).to.equal("menu_starmap")
		end)

		it("nudges harder after 20 seconds without progress", function()
			expect(Onboarding.hint(input("launch", { idleSeconds = 5 })).nudge).to.equal(false)
			expect(Onboarding.hint(input("launch", { idleSeconds = 25 })).nudge).to.equal(true)
		end)

		it(
			"after the tutorial, only points at Today when there is something to claim in the first 3 minutes",
			function()
				local done = { done = true }
				expect(Onboarding.hint(input(nil, { tutorial = done }))).to.equal(nil)
				local claim = Onboarding.hint(input(nil, { tutorial = done, hasClaim = true }))
				expect(claim.focus).to.equal("menu_daily")
				expect(Onboarding.hint(input(nil, { tutorial = done, hasClaim = true, sinceJoin = 400 }))).to.equal(
					nil
				)
				expect(Onboarding.hint(input(nil, { tutorial = done, hasClaim = true, openMenu = "daily" }))).to.equal(
					nil
				)
			end
		)

		it("every focus has an arrow direction and a glyph", function()
			for _, direction in Onboarding.ARROW do
				expect(Onboarding.ARROW_GLYPH[direction]).to.be.ok()
			end
		end)
	end)
end
