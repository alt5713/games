return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Text = require(ReplicatedStorage.Shared.Game.Locale.Text)

	describe("Text", function()
		it("formats numbers with thousands separators", function()
			expect(Text.number(0)).to.equal("0")
			expect(Text.number(999)).to.equal("999")
			expect(Text.number(1000)).to.equal("1,000")
			expect(Text.number(1234567)).to.equal("1,234,567")
			expect(Text.number(-2500)).to.equal("-2,500")
		end)

		it("resolves ids to names in notifications", function()
			expect(Text.format("msg.discovery", { itemId = "stardust", credits = 1000 })).to.equal(
				"새 발견! 별가루 (+1,000 크레딧)"
			)
			expect(Text.format("msg.warped", { zoneId = "frost" })).to.equal("서리 행성 도착!")
			expect(Text.format("msg.upgraded", { axisId = "power", level = 3 })).to.equal(
				"흡입 힘 3단계!"
			)
		end)

		it("describes quests", function()
			expect(Text.quest({ kind = "collectItem", target = 40, itemId = "stardust" })).to.equal(
				"별가루 40개 모으기"
			)
		end)
	end)

	describe("Strings: Korean + English table", function()
		local Strings = require(game:GetService("ReplicatedStorage").Shared.Game.Locale.Strings)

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
				expect(Text.format("msg.warped", { zoneId = "frost" })).to.equal("Arrived at Frost Planet!")
				expect(Strings.get("no.such.key")).to.equal("no.such.key")
				Strings.setLanguage("xx") -- 모르는 언어는 무시
				expect(Strings.language()).to.equal("en")
			end
		)

		it("builds bilingual world signs and carries the fan-made notice in both languages", function()
			expect(Strings.bilingual("ui.sell")).to.equal("판매 / Sell")
			expect(Strings.getIn("ko", "ui.notice")).to.equal(
				"이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다."
			)
			expect(#Strings.getIn("en", "ui.notice") > 20).to.equal(true)
			expect(Strings.getIn("en", "game.studio")).to.equal("StarRoad Game Dev Center")
		end)
	end)
end
