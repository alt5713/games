return function()
	local ctx = Loader.new()
	local Strings = ctx:shared("Localization/Strings")

	describe("Strings", function()
		it("ko and en tables have identical keys", function()
			for key in Strings.tables.ko do
				expect(Strings.tables.en[key] ~= nil).to.equal(true)
			end
			for key in Strings.tables.en do
				expect(Strings.tables.ko[key] ~= nil).to.equal(true)
			end
		end)
		it("interpolates arguments", function()
			expect(Strings.get("ko", "hud.wave", { n = 3 })).to.equal("웨이브 3")
			expect(Strings.get("en", "hud.waveOf", { n = 2, total = 20 })).to.equal("Wave 2/20")
		end)
		it("falls back to the key for unknown entries", function()
			expect(Strings.get("en", "nope.key")).to.equal("nope.key")
		end)
		it("maps locale ids", function()
			expect(Strings.fromLocale("ko-kr")).to.equal("ko")
			expect(Strings.fromLocale("en-us")).to.equal("en")
		end)
		it("includes the non-affiliation disclaimer in both languages", function()
			expect(Strings.get("ko", "game.disclaimer")).to.equal(
				"이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다."
			)
			expect(#Strings.get("en", "game.disclaimer") > 10).to.equal(true)
		end)
		it("never uses forbidden words", function()
			for _, lang in Strings.LANGS do
				for _, text in Strings.tables[lang] do
					local lower = string.lower(text)
					expect(string.find(lower, "offic" .. "ial", 1, true)).to.equal(nil)
					expect(string.find(text, "공" .. "식", 1, true)).to.equal(nil)
				end
			end
		end)
	end)
end
