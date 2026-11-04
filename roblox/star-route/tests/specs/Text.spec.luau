-- 폴리싱 6단계: 한국어 + 영어 문자열 표(같은 키·같은 자리표시), 언어 고르기, 두 언어 표지판, 알림 문구 조립.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local Strings = require(Game.Locale.Strings)
	local Text = require(Game.Locale.Text)

	local function placeholders(text)
		local set = {}
		for name in string.gmatch(text, "{(%w+)}") do
			set[name] = true
		end
		return set
	end

	local function sameSet(a, b)
		for k in a do
			if not b[k] then
				return false
			end
		end
		for k in b do
			if not a[k] then
				return false
			end
		end
		return true
	end

	describe("Strings: Korean + English table", function()
		afterEach(function()
			Strings.setLanguage("ko")
		end)

		it("has an English line for every Korean key with the same placeholders", function()
			local ko, en = Strings.all("ko"), Strings.all("en")
			for key, text in ko do
				expect(type(en[key])).to.equal("string")
				expect(#en[key] > 0).to.equal(true)
				if not sameSet(placeholders(text), placeholders(en[key])) then
					error("placeholder mismatch for " .. key)
				end
			end
			for key in en do
				expect(ko[key] ~= nil).to.equal(true)
			end
		end)

		it("keeps Hangul out of the English table (except the language switch label)", function()
			for key, text in Strings.all("en") do
				if key ~= "ui.language" and string.find(text, "[\234-\237][\128-\191][\128-\191]") then
					error("Korean text left in English table: " .. key)
				end
			end
		end)

		it(
			"switches language, falls back to Korean, and picks the language from the Roblox locale",
			function()
				expect(Strings.languageFor("ko-kr")).to.equal("ko")
				expect(Strings.languageFor("en-us")).to.equal("en")
				expect(Strings.languageFor("ja-jp")).to.equal("en")
				expect(Strings.languageFor(nil)).to.equal("en")
				Strings.setLanguage("en")
				expect(Strings.language()).to.equal("en")
				expect(Strings.get("ui.sell")).to.equal("Sell")
				expect(Text.format("msg.warped", { zoneId = "sunset" })).to.equal("Arrived at Sunset System!")
				expect(Text.format("msg.sold", { itemId = "iron_ore", count = 3, credits = 1200 })).to.equal(
					"Sold 3 Gray Iron Ore for 1,200 credits!"
				)
				expect(Strings.get("no.such.key")).to.equal("no.such.key")
				Strings.setLanguage("xx") -- 모르는 언어는 무시
				expect(Strings.language()).to.equal("en")
			end
		)

		it("builds bilingual world signs and keeps the studio name", function()
			expect(Strings.bilingual("ui.market")).to.equal("교역소 / Market")
			expect(Strings.bilingual("ui.undiscovered")).to.equal("???")
			expect(Strings.getIn("en", "game.studio")).to.equal("StarRoad Game Dev Center")
			expect(Strings.getIn("ko", "game.studio")).to.equal("StarRoad 게임개발센터")
		end)

		it("formats Korean notifications with names and thousands separators", function()
			expect(Text.format("msg.sold", { itemId = "iron_ore", count = 3, credits = 1200 })).to.equal(
				"회색 철광석 3개를 1,200 크레딧에 팔았어요!"
			)
			expect(Text.format("msg.trail_unlocked", { trailId = "comet" })).to.equal(
				"새 엔진 불꽃 '혜성빛'을(를) 얻었어요! 상점에서 바꿀 수 있어요."
			)
			expect(Text.number(1234567)).to.equal("1,234,567")
			expect(Text.number(-2500)).to.equal("-2,500")
		end)
	end)
end
