--[[
	폴리싱 Phase 6 테스트: 한국어 + 영어 문구 표.
	두 언어의 키와 {자리표시}가 같고, 영어에 한글이 없고, 데이터 파일의 이름(조각·스킨·작품·레벨·팁)에 영어가 모두 있다.
]]

return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Strings = require(Shared.Game.Locale.Strings)
	local Levels = require(Shared.Levels)
	local Pieces = require(Shared.Puzzle.Pieces)
	local Skins = require(Shared.Game.Config.Skins)
	local Sandbox = require(Shared.Game.Sandbox)

	local NAME_PREFIXES = { piece = true, skin = true, title = true, level = true, tip = true }

	local function placeholders(text)
		local set = {}
		for name in text:gmatch("{(%w+)}") do
			set[name] = true
		end
		local list = {}
		for name in set do
			table.insert(list, name)
		end
		table.sort(list)
		return table.concat(list, ",")
	end

	local function hasHangul(text)
		-- 한글 음절(U+AC00~U+D7A3)은 UTF-8 첫 바이트가 0xEA~0xED
		for i = 1, #text do
			local b = text:byte(i)
			if b >= 0xEA and b <= 0xED then
				return true
			end
		end
		return false
	end

	describe("Korean + English string table", function()
		it("every Korean key has English and vice versa (except data names)", function()
			for _, key in Strings.keys("ko") do
				if not Strings.has(key, "en") then
					error("missing English for " .. key)
				end
			end
			for _, key in Strings.keys("en") do
				local prefix = key:match("^(%a+)%.")
				if not NAME_PREFIXES[prefix] and not Strings.has(key, "ko") then
					error("missing Korean for " .. key)
				end
			end
		end)

		it("placeholders match between languages", function()
			for _, key in Strings.keys("ko") do
				local ko, en = placeholders(Strings.getIn("ko", key)), placeholders(Strings.getIn("en", key))
				if ko ~= en then
					error(("%s: {%s} vs {%s}"):format(key, ko, en))
				end
			end
		end)

		it("English text has no Hangul", function()
			for _, key in Strings.keys("en") do
				-- ui.language 는 "바꿀 언어 이름"이라 영어 화면에서 일부러 "한국어"를 보여 준다
				if key ~= "ui.language" and hasHangul(Strings.getIn("en", key)) then
					error("Hangul in English text " .. key)
				end
			end
		end)

		it("every level, tip, piece, skin and build title has an English name", function()
			Strings.setLanguage("en")
			local ok, err = pcall(function()
				for _, level in Levels.list do
					local name = Strings.named("level", level.id, level.name)
					assert(not hasHangul(name), "level " .. level.id)
					if level.tip then
						assert(not hasHangul(Strings.named("tip", level.id, level.tip)), "tip " .. level.id)
					end
				end
				for _, def in Pieces.list do
					assert(not hasHangul(Strings.named("piece", def.key, def.name)), "piece " .. def.key)
				end
				for _, skin in Skins.list do
					assert(not hasHangul(Strings.named("skin", skin.key, skin.name)), "skin " .. skin.key)
				end
				for key, title in Sandbox.TITLES do
					assert(not hasHangul(Strings.named("title", key, title)), "title " .. key)
				end
			end)
			Strings.setLanguage("ko")
			if not ok then
				error(err)
			end
		end)

		it("Korean mode shows the original data names", function()
			Strings.setLanguage("ko")
			local level = Levels.list[1]
			expect(Strings.named("level", level.id, level.name)).to.equal(level.name)
		end)

		it("picks the language from LocaleId and falls back safely", function()
			expect(Strings.languageFor("ko-kr")).to.equal("ko")
			expect(Strings.languageFor("KO-KR")).to.equal("ko")
			expect(Strings.languageFor("en-us")).to.equal("en")
			expect(Strings.languageFor("ja-jp")).to.equal("en")
			expect(Strings.languageFor(nil)).to.equal("en")
			Strings.setLanguage("xx")
			expect(Strings.language()).to.equal("ko")
			expect(Strings.getIn("en", "no.such.key")).to.equal("no.such.key")
			expect(Strings.formatIn("en", "ui.stars", { stars = 3 })).to.equal("3 stars")
		end)

		it("game title has both languages", function()
			Strings.setLanguage("en")
			local en = Strings.gameTitle()
			Strings.setLanguage("ko")
			expect(en).to.equal(Strings.GAME_TITLE_EN)
			expect(Strings.gameTitle()).to.equal(Strings.GAME_TITLE)
			expect(hasHangul(en)).to.equal(false)
		end)
	end)
end
