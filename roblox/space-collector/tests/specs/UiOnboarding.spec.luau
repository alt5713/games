-- Quality Phase 3: 화면 규칙(Ui/UiRules: 터치 48px·글자 14px·Scale 배치·픽셀 크기 계산)과
-- 첫 3분 온보딩 안내(Ui/Onboarding: 단계 → 짧은 문장·가리킬 버튼·화살표).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local UiRules = require(Game.Ui.UiRules)
	local Onboarding = require(Game.Ui.Onboarding)
	local Strings = require(Game.Locale.Strings)
	local Tutorial = require(Game.Config.Tutorial)

	local function size(sx, ox, sy, oy)
		return { sx = sx, ox = ox, sy = sy, oy = oy }
	end

	describe("UiRules", function()
		it("keeps the base button at 48px or more on the smallest scale", function()
			expect(UiRules.TOUCH_MIN >= 48).to.equal(true)
			expect(UiRules.BUTTON * UiRules.MIN_SCALE >= UiRules.TOUCH_MIN).to.equal(true)
			expect(UiRules.TEXT_MIN >= 14).to.equal(true)
			expect(UiRules.TEXT_MAX > UiRules.TEXT_MIN).to.equal(true)
		end)

		it("scales with screen height inside the limits and flags short screens as compact", function()
			expect(UiRules.scaleFor(360)).to.equal(UiRules.MIN_SCALE)
			expect(UiRules.scaleFor(640)).to.equal(1)
			expect(UiRules.scaleFor(2000)).to.equal(UiRules.MAX_SCALE)
			expect(UiRules.compact(360)).to.equal(true)
			expect(UiRules.compact(768)).to.equal(false)
			for _, viewport in UiRules.TEST_VIEWPORTS do
				local scale = UiRules.scaleFor(viewport.y)
				expect(scale >= UiRules.MIN_SCALE and scale <= UiRules.MAX_SCALE).to.equal(true)
			end
		end)

		it("offset touch check uses the smallest scale", function()
			expect(UiRules.offsetTouchOk(130, 56, 0, 0)).to.equal(true)
			expect(UiRules.offsetTouchOk(130, 44, 0, 0)).to.equal(false)
			expect(UiRules.offsetTouchOk(0, 56, 0.36, 0)).to.equal(true)
			expect(UiRules.touchOk({ x = 48, y = 48 })).to.equal(true)
			expect(UiRules.touchOk({ x = 47, y = 60 })).to.equal(false)
		end)

		it("text check needs a minimum for scaled text", function()
			expect(UiRules.textOk(14, true)).to.equal(true)
			expect(UiRules.textOk(nil, true)).to.equal(false)
			expect(UiRules.textOk(10, true)).to.equal(false)
			expect(UiRules.textOk(nil, false, 18)).to.equal(true)
			expect(UiRules.textOk(nil, false, 12)).to.equal(false)
		end)

		it("only zero-offset positions count as Scale positions", function()
			expect(UiRules.isScalePosition(0, 0)).to.equal(true)
			expect(UiRules.isScalePosition(12, 0)).to.equal(false)
		end)

		it("resolves pixel size through Scale, Offset, constraints, padding and UIScale", function()
			local viewport = { x = 640, y = 360 }
			-- 창: 화면의 55% × 70%, 최소 320×300, UIScale 0.86, 안쪽 여백 10
			local window = {
				size = size(0.55, 0, 0.7, 0),
				minSize = { x = 320, y = 300 },
				scale = 0.86,
				padding = { x = 20, y = 20 },
			}
			local resolvedWindow = UiRules.resolve({ window }, viewport)
			expect(math.abs(resolvedWindow.x - 352 * 0.86) < 1e-6).to.equal(true)
			expect(math.abs(resolvedWindow.y - 300 * 0.86) < 1e-6).to.equal(true)
			-- 줄 버튼: 부모 폭의 36%, 높이 56
			local button = { size = size(0.36, 0, 0, 56) }
			local px = UiRules.resolve({ window, button }, viewport)
			expect(math.abs(px.x - 0.36 * 332 * 0.86) < 1e-6).to.equal(true)
			expect(math.abs(px.y - 56 * 0.86) < 1e-6).to.equal(true)
			expect(UiRules.touchOk(px)).to.equal(true)
			-- 격자 칸 크기가 버튼 크기보다 먼저
			local cell = { size = size(0, 10, 0, 10), cell = size(0, 110, 0, 56), scale = 1 }
			local grid = UiRules.resolve({ { size = size(0, 300, 0, 300), scale = 0.86 }, cell }, viewport)
			expect(math.abs(grid.x - 110 * 0.86) < 1e-6).to.equal(true)
			-- 최대 크기 제한
			local capped = UiRules.resolve({ { size = size(1, 0, 1, 0), maxSize = { x = 720, y = 620 } } }, {
				x = 1920,
				y = 1080,
			})
			expect(capped.x).to.equal(720)
			expect(capped.y).to.equal(620)
		end)
	end)

	describe("Onboarding (first 3 minutes)", function()
		local function input(overrides)
			local base = {
				tutorial = { done = false, stepId = "launch", progress = 0, count = 1 },
				cargoFull = false,
				atSellPad = false,
				sucking = false,
				openMenu = nil,
				idleSeconds = 0,
				sinceJoin = 10,
				hasClaim = false,
			}
			for k, v in overrides or {} do
				base[k] = v
			end
			return base
		end
		local function step(id)
			return { done = false, stepId = id, progress = 0, count = 1 }
		end

		it("has a hint for every tutorial step", function()
			for _, def in Tutorial.steps do
				local hint = Onboarding.hint(input({ tutorial = step(def.id) }))
				expect(hint).to.be.ok()
			end
		end)

		it("points at the right button for each moment", function()
			expect((Onboarding.hint(input()) :: any).focus).to.equal("launch")
			local suck = Onboarding.hint(input({ tutorial = step("first_suck") })) :: any
			expect(suck.focus).to.equal("suck")
			expect(suck.world).to.equal("item")
			local flying = Onboarding.hint(input({ tutorial = step("first_suck"), sucking = true })) :: any
			expect(flying.focus).to.equal(nil)
			expect(flying.hintKey).to.equal("onb.fly_close")
			local goPad = Onboarding.hint(input({ tutorial = step("sell") })) :: any
			expect(goPad.world).to.equal("pad")
			local sell = Onboarding.hint(input({ tutorial = step("sell"), atSellPad = true })) :: any
			expect(sell.focus).to.equal("sell")
			expect(sell.arrow).to.equal("right")
			local menu = Onboarding.hint(input({ tutorial = step("upgrade") })) :: any
			expect(menu.focus).to.equal("menu_upgrades")
			expect(menu.arrow).to.equal("left")
			local row = Onboarding.hint(input({ tutorial = step("upgrade"), openMenu = "upgrades" })) :: any
			expect(row.focus).to.equal("row_power")
			local big = Onboarding.hint(input({ tutorial = step("big_item") })) :: any
			expect(big.world).to.equal("big_item")
			local bigFull = Onboarding.hint(input({ tutorial = step("big_item"), cargoFull = true })) :: any
			expect(bigFull.world).to.equal("pad")
			expect((Onboarding.hint(input({ tutorial = step("starmap") })) :: any).focus).to.equal(
				"menu_starmap"
			)
		end)

		it("nudges harder when the kid has been stuck for a while", function()
			expect((Onboarding.hint(input({ idleSeconds = 5 })) :: any).nudge).to.equal(false)
			expect((Onboarding.hint(input({ idleSeconds = Onboarding.NUDGE_SECONDS })) :: any).nudge).to.equal(
				true
			)
		end)

		it("after the tutorial, points at today's gifts only in the first 3 minutes", function()
			local done = { done = true }
			expect(Onboarding.hint(input({ tutorial = done }))).to.equal(nil)
			local gift = Onboarding.hint(input({ tutorial = done, hasClaim = true, sinceJoin = 60 })) :: any
			expect(gift.focus).to.equal("menu_daily")
			expect(Onboarding.hint(input({ tutorial = done, hasClaim = true, sinceJoin = 400 }))).to.equal(
				nil
			)
			expect(Onboarding.hint(input({ tutorial = done, hasClaim = true, openMenu = "daily" }))).to.equal(
				nil
			)
		end)

		it("keeps every sentence short in both languages", function()
			for _, key in Onboarding.TEXT_KEYS do
				expect(Strings.has(key)).to.equal(true)
				local ko = Strings.getIn("ko", key)
				local en = Strings.getIn("en", key)
				expect(utf8.len(ko) <= Onboarding.KO_MAX).to.equal(true)
				expect(#en <= Onboarding.EN_MAX).to.equal(true)
				expect(en ~= ko).to.equal(true)
			end
		end)

		it("every arrow direction has a glyph", function()
			for _, direction in Onboarding.ARROW do
				expect(Onboarding.ARROW_GLYPH[direction]).to.be.ok()
			end
		end)
	end)
end
