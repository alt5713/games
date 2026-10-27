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
