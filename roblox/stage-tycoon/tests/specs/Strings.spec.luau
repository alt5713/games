return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Strings = require(ReplicatedStorage.Shared.Locale.Strings)
	local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)

	describe("Strings", function()
		it("has the same keys in every language", function()
			for _, lang in Strings.SUPPORTED do
				for _, other in Strings.SUPPORTED do
					for key in Strings.tables[lang] do
						expect(Strings.tables[other][key] ~= nil or key).to.equal(true)
					end
				end
			end
		end)

		it("covers dynamic keys (build failure reasons, rarities, placeholders)", function()
			local Catalog = require(ReplicatedStorage.Shared.Trainees.Catalog)
			for _, lang in Strings.SUPPORTED do
				for _, reason in { "unknown", "owned", "locked", "constructing", "funds" } do
					expect(Strings.tables[lang]["err." .. reason] ~= nil or reason).to.equal(true)
				end
				for _, rarity in Catalog.RARITIES do
					expect(Strings.tables[lang]["r." .. rarity] ~= nil or rarity).to.equal(true)
				end
			end
			-- 자리표시자 이름이 언어마다 같아야 한다
			for key, text in Strings.tables.ko do
				local function names(value)
					local list = {}
					for name in value:gmatch("{(%w+)}") do
						table.insert(list, name)
					end
					table.sort(list)
					return table.concat(list, ",")
				end
				expect(names(text) == names(Strings.tables.en[key] or "") or key).to.equal(true)
			end
		end)

		it("keeps the non-affiliation notice word for word", function()
			expect(Strings.tables.ko["ui.notice"]).to.equal(
				"이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다."
			)
		end)

		it("names every building", function()
			for _, b in Buildings.list do
				expect(Strings.tables.ko[b.nameKey] ~= nil).to.equal(true)
			end
		end)

		it("formats placeholders and falls back", function()
			expect(Strings.format("ui.per_second", "en", { value = "5K" })).to.equal("5K/s")
			expect(Strings.get("missing.key", "en")).to.equal("missing.key")
			expect(Strings.normalizeLanguage("ko-kr")).to.equal("ko")
			expect(Strings.normalizeLanguage("fr-fr")).to.equal("en")
		end)

		it("never uses forbidden wording", function()
			-- 금지어를 소스에 그대로 쓰지 않도록 조각으로 만든다.
			local banned = { "offi" .. "cial", "공" .. "식" }
			for _, lang in Strings.SUPPORTED do
				for key, text in Strings.tables[lang] do
					local lower = string.lower(text)
					for _, word in banned do
						expect(lower:find(word, 1, true) == nil or key).to.equal(true)
					end
				end
			end
		end)
	end)
end
