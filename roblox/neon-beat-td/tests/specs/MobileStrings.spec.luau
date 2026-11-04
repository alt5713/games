return function()
	-- 모바일 터치 크기 + 한국어/영어 문자열 표 정적 검사 (클라이언트 코드는 엔진 밖에서 실행할 수 없으므로 소스를 검사)
	local ctx = Loader.new()
	local Layout = ctx:shared("UI/Layout")
	local Strings = ctx:shared("Localization/Strings")
	local Config = ctx:shared("Monetization/Config")
	local Onboarding = ctx:shared("Meta/Onboarding")
	local Cosmetics = ctx:shared("Meta/Cosmetics")
	local Targeting = ctx:shared("Units/Targeting")
	local Quests = ctx:shared("Meta/Quests")
	local GameConfig = ctx:shared("Config/GameConfig")
	local sources = Loader.sources()

	local function clientFiles()
		local out = {}
		for path, src in sources do
			if string.find(path, "/src/client/", 1, true) then
				out[path] = src
			end
		end
		return out
	end

	describe("Mobile touch targets", function()
		it("the standard button height stays ≥ 48px at the smallest touch UI scale", function()
			expect(Layout.isTouchSafe(Layout.BUTTON_H)).to.equal(true)
			expect(Layout.isTouchSafe(Layout.TAP_BUTTON - 12)).to.equal(true)
			expect(Layout.isTouchSafe(40)).to.equal(false)
		end)

		it("phones never shrink the UI below the touch minimum scale", function()
			for _, vp in { Vector2.new(667, 375), Vector2.new(844, 390), Vector2.new(568, 320) } do
				local s = Layout.scale(vp, 1, true)
				expect(s >= Layout.TOUCH_MIN_SCALE).to.equal(true)
				expect(Layout.BUTTON_H * s >= Layout.MIN_TOUCH).to.equal(true)
			end
			-- 데스크톱은 그대로 더 작아질 수 있다
			expect(Layout.scale(Vector2.new(640, 360), 1, false)).to.near(Layout.MIN_SCALE)
		end)

		it("every Make.button in client code uses a touch-safe size", function()
			local checked = 0
			for path, src in clientFiles() do
				local pos = 1
				while true do
					local s, e = string.find(src, "Make%.button%(", pos)
					if not s then
						break
					end
					-- 호출 블록: 다음 "})" 까지
					local close = string.find(src, "}%)", e) or #src
					local block = string.sub(src, e, close)
					pos = close
					local w, h = string.match(block, "Size = UDim2%.fromOffset%(([^,]+),%s*([^%)]+)%)")
					local yOffset = string.match(block, "Size = UDim2%.new%([^,]+,[^,]+,%s*0,%s*([^%)]+)%)")
					local height = h or yOffset
					if height == nil then
						-- 크기를 지정하지 않았거나 행(row) 높이를 채우는 버튼: Menu.action 은 행 높이를 보장한다
						local filler = string.find(block, "UDim2.new(0.3, 0, 1, 0)", 1, true) ~= nil
							or string.find(block, "UDim2.fromOffset(size, size)", 1, true) ~= nil
						expect(filler or string.find(block, "Size", 1, true) == nil).to.equal(true)
					else
						height = string.gsub(height, "%s", "")
						local n = tonumber(height)
						if n then
							expect(Layout.isTouchSafe(n)).to.equal(true)
						else
							local ok = height == "Layout.BUTTON_H"
								or height == "Layout.TAP_BUTTON-12"
								or height == "size"
							if not ok then
								error(path .. ": unknown button height expression " .. height)
							end
						end
						if w then
							local nw = tonumber((string.gsub(w, "%s", "")))
							if nw then
								expect(Layout.isTouchSafe(nw)).to.equal(true)
							end
						end
					end
					checked += 1
				end
			end
			expect(checked >= 15).to.equal(true)
		end)

		it("menu rows with actions are tall enough for touch", function()
			local src = sources["./src/client/Controllers/Menu.luau"]
			expect(string.find(src, "Layout.BUTTON_H + 12", 1, true) ~= nil).to.equal(true)
		end)
	end)

	describe("Korean + English string table", function()
		local function has(key)
			return Strings.tables.ko[key] ~= nil and Strings.tables.en[key] ~= nil
		end

		it("every literal key used in code exists in both languages", function()
			local missing = {}
			local patterns = {
				'[%.:]t%("([%w_%.]+)"', -- Store.t("x") / t("x")
				'[^%w]t%("([%w_%.]+)"',
				'"Notify",%s*[%w_]+,%s*"([%w_%.]+)"',
				'Strings%.get%([^,]+,%s*"([%w_%.]+)"',
			}
			for path, src in sources do
				for _, pat in patterns do
					for key in string.gmatch(src, pat) do
						-- "menu." .. x 처럼 접두어만 있는 경우는 아래 동적 키 테스트가 검사
						local prefixOnly = string.sub(key, -1) == "." or key == "shop.category"
						if string.find(key, ".", 1, true) and not prefixOnly and not has(key) then
							table.insert(missing, path .. ": " .. key)
						end
					end
				end
			end
			if #missing > 0 then
				error("missing strings:\n" .. table.concat(missing, "\n"))
			end
		end)

		it(
			"dynamic keys (menu tabs, rarities, modes, maps, quests, beat, cosmetics, shop, targeting) exist",
			function()
				local keys = {}
				for _, tab in { "shop", "summon", "units", "cosmetics", "quests", "settings", "close" } do
					table.insert(keys, "menu." .. tab)
				end
				for _, r in { "common", "rare", "epic", "legendary" } do
					table.insert(keys, "rarity." .. r)
				end
				for _, m in GameConfig.MODES do
					table.insert(keys, "mode." .. m)
				end
				for _, m in GameConfig.MAPS do
					table.insert(keys, "map." .. m)
				end
				for _, k in Quests.KINDS do
					table.insert(keys, "quest." .. k)
				end
				for _, j in { "perfect", "good", "miss" } do
					table.insert(keys, "beat." .. j)
				end
				for _, k in Cosmetics.KINDS do
					table.insert(keys, "cosmetics.kind." .. k)
				end
				for _, c in Cosmetics.list do
					if not string.find(c.source, ":", 1, true) and c.source ~= "premium" then
						table.insert(keys, "cosmetics.source." .. c.source)
					end
				end
				for _, c in { "Convenience", "Cosmetic", "Support" } do
					table.insert(keys, "shop.category" .. c)
				end
				for _, s in Onboarding.STEPS do
					table.insert(keys, s.key)
				end
				for _, mode in Targeting.MODES do
					table.insert(keys, "target." .. mode)
				end
				for _, p in Config.passes do
					table.insert(keys, p.nameKey)
					table.insert(keys, p.descKey)
				end
				for _, p in Config.products do
					table.insert(keys, p.nameKey)
				end
				local missing = {}
				for _, key in keys do
					if not has(key) then
						table.insert(missing, key)
					end
				end
				expect(table.concat(missing, ", ")).to.equal("")
			end
		)

		it("no empty strings and placeholders match between languages", function()
			for key, ko in Strings.tables.ko do
				local en = Strings.tables.en[key]
				expect(#ko > 0 and #en > 0).to.equal(true)
				local function placeholders(text)
					local set = {}
					for name in string.gmatch(text, "{(%w+)}") do
						set[name] = true
					end
					return set
				end
				local a, b = placeholders(ko), placeholders(en)
				for name in a do
					-- cosmetic.unlocked 는 언어별 이름 필드를 쓴다 (name / nameEn)
					if key ~= "cosmetic.unlocked" and not b[name] then
						error(key .. ": {" .. name .. "} missing in en")
					end
				end
			end
		end)

		it("UI text avoids forbidden words and real-world names", function()
			for _, lang in Strings.LANGS do
				for _, text in Strings.tables[lang] do
					local lower = string.lower(text)
					for _, banned in { "offic" .. "ial", "공" .. "식", "le" .. "go", "레" .. "고" } do
						expect(string.find(lower, banned, 1, true)).to.equal(nil)
					end
				end
			end
		end)
	end)
end
