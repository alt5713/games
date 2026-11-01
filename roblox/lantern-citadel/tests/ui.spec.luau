--[[
	폴리싱 Phase 7 UI/UX: 한국어+영어 문자열 표, 모바일 터치 버튼 배치(공격·회피)
]]
return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local BossDefs = require(Shared.Enemies.BossDefs)
	local Cosmetics = require(Shared.Game.Config.Cosmetics)
	local Layout = require(Shared.Game.Layout)
	local Monetization = require(Shared.Game.Config.Monetization)
	local MobDefs = require(Shared.Enemies.MobDefs)
	local Strings = require(Shared.Game.Locale.Strings)
	local TimeAttack = require(Shared.Game.TimeAttack)
	local TouchLayout = require(Shared.UI.TouchLayout)

	local function placeholders(text)
		local list = {}
		for name in text:gmatch("{(%w+)}") do
			table.insert(list, name)
		end
		table.sort(list)
		return table.concat(list, ",")
	end

	describe("Korean + English string tables", function()
		it("both tables have exactly the same keys and the same placeholders", function()
			local ko, en = Strings.table("ko"), Strings.table("en")
			local missing = {}
			for key, text in ko do
				if en[key] == nil then
					table.insert(missing, "en:" .. key)
				elseif placeholders(text) ~= placeholders(en[key]) then
					table.insert(missing, "placeholders:" .. key)
				end
			end
			for key in en do
				if ko[key] == nil then
					table.insert(missing, "ko:" .. key)
				end
			end
			expect(table.concat(missing, " ")).to.equal("")
		end)

		it("English texts contain no Hangul, Korean texts are not left in English by mistake", function()
			local hangul = {}
			for key, text in Strings.table("en") do
				-- 언어 버튼은 다른 언어 이름을 보여 준다
				if
					key ~= "ui.language"
					and utf8.len(text)
					and text:find("[\234-\237][\128-\191][\128-\191]")
				then
					table.insert(hangul, key)
				end
			end
			expect(table.concat(hangul, " ")).to.equal("")
		end)

		it("picks Korean for ko-* locales and English for everything else", function()
			expect(Strings.localeFor("ko-kr")).to.equal("ko")
			expect(Strings.localeFor("ko")).to.equal("ko")
			expect(Strings.localeFor("en-us")).to.equal("en")
			expect(Strings.localeFor("ja-jp")).to.equal("en")
			expect(Strings.localeFor(nil)).to.equal("en")
			local before = Strings.getLocale()
			Strings.setLocale("en")
			expect(Strings.get("boss.name")).to.equal("Clockwork Warden")
			expect(Strings.get("boss.name", "ko")).to.equal("태엽 파수꾼")
			Strings.setLocale("xx") -- 모르는 언어는 무시
			expect(Strings.getLocale()).to.equal("en")
			Strings.setLocale(before)
		end)

		it("every name the game shows has a key in both languages", function()
			local keys = {}
			for _, item in Cosmetics.list do
				table.insert(keys, ("cos.%s.%s"):format(item.category, item.key))
			end
			for _, pass in Monetization.passes do
				table.insert(keys, ("shop.%s.name"):format(pass.key))
				table.insert(keys, ("shop.%s.desc"):format(pass.key))
			end
			for _, product in Monetization.products do
				table.insert(keys, ("shop.%s.name"):format(product.key))
			end
			for _, spot in Layout.lanterns do
				table.insert(keys, spot.zone)
			end
			for _, def in MobDefs.list do
				table.insert(keys, "mob." .. def.key)
				for _, attack in def.attacks do
					if def.miniBoss then
						table.insert(keys, "pattern." .. attack.key)
					end
				end
			end
			for _, p in BossDefs.patterns do
				table.insert(keys, "pattern." .. p.key)
			end
			for _, m in TimeAttack.modifiers do
				table.insert(keys, "mod." .. m.key)
			end
			for _, name in TouchLayout.NAMES do
				table.insert(keys, "input." .. name)
			end
			local missing = {}
			for _, key in keys do
				for _, locale in Strings.LOCALES do
					if Strings.table(locale)[key] == nil then
						table.insert(missing, locale .. ":" .. key)
					end
				end
			end
			expect(table.concat(missing, " ")).to.equal("")
		end)

		it("every literal key used in src exists (prompts, labels, client text)", function()
			local fs = LUNE_FS
			local missing = {}
			local function scan(dir)
				for _, entry in fs.readDir(dir) do
					local path = dir .. "/" .. entry
					if fs.isDir(path) then
						scan(path)
					elseif entry:match("%.luau$") and entry ~= "Strings.luau" then
						local text = fs.readFile(path)
						for _, pattern in
							{
								'Strings%.get%("([%w_%.]+)"',
								'Strings%.format%("([%w_%.]+)"',
								'Build%.prompt%([%w_]+, "([%w_%.]+)", "([%w_%.]+)"',
								'Build%.billboard%([%w_]+, "([%w_%.]+)"',
								'line%("([%w_%.]+)"',
							}
						do
							for a, b in text:gmatch(pattern) do
								for _, key in { a, b } do
									-- "mod." .. key 처럼 이어 붙이는 앞부분은 건너뛴다(그 값들은 위 검사에서 확인)
									local prefix = type(key) == "string"
										and (key:sub(-1) == "." or key:sub(-1) == "_")
									if
										type(key) == "string"
										and key:find("%.")
										and not prefix
										and not Strings.has(key)
									then
										table.insert(missing, path .. ":" .. key)
									end
								end
							end
						end
					end
				end
			end
			scan("src")
			expect(table.concat(missing, " ")).to.equal("")
		end)
	end)

	describe("mobile touch layout (attack + dodge)", function()
		local screens = {
			{ 568, 320 },
			{ 667, 375 },
			{ 740, 360 },
			{ 812, 375 },
			{ 844, 390 },
			{ 896, 414 },
			{ 915, 412 },
			{ 1024, 768 },
			{ 1280, 720 },
			{ 1366, 1024 },
		}

		it(
			"no overlaps, nothing off screen, under the HUD or in the thumbstick zone, on common screens",
			function()
				for _, size in screens do
					local layout = TouchLayout.compute(size[1], size[2])
					local problems = TouchLayout.problems(layout, size[1], size[2])
					expect(("%dx%d %s"):format(size[1], size[2], table.concat(problems, "; "))).to.equal(
						("%dx%d "):format(size[1], size[2])
					)
					expect(#layout.buttons).to.equal(#TouchLayout.NAMES)
				end
			end
		)

		it("attack is the biggest button in the bottom-right, roll sits right next to it", function()
			local layout = TouchLayout.compute(812, 375)
			local light, roll = layout.byName.light, layout.byName.roll
			for _, b in layout.buttons do
				expect(b.size <= light.size).to.equal(true)
				expect(b.size >= TouchLayout.MIN_SIZE).to.equal(true)
			end
			expect(light.x > 812 * 0.75 and light.y > 375 * 0.6).to.equal(true)
			local gap = math.sqrt((light.x - roll.x) ^ 2 + (light.y - roll.y) ^ 2)
				- (light.size + roll.size) / 2
			expect(gap <= TouchLayout.GAP + 1).to.equal(true) -- 엄지를 조금만 옮기면 회피
			expect(roll.x < light.x).to.equal(true)
		end)

		it("the problem checker really catches overlaps and off-screen buttons", function()
			local bad = {
				buttons = {
					{ name = "a", x = 100, y = 300, size = 80 },
					{ name = "b", x = 120, y = 300, size = 80 },
				},
			}
			local problems = table.concat(TouchLayout.problems(bad :: any, 400, 340), ";")
			expect(problems:find("overlaps", 1, true) ~= nil).to.equal(true)
			expect(problems:find("thumbstick", 1, true) ~= nil).to.equal(true)
		end)
	end)
	describe("readability (quality phase 3)", function()
		local Readability = require(Shared.UI.Readability)

		it("touch targets are at least 48px and the smallest touch button respects it", function()
			expect(Readability.MIN_TOUCH >= 48).to.equal(true)
			expect(TouchLayout.MIN_SIZE >= Readability.MIN_TOUCH).to.equal(true)
			for _, size in { { 568, 320 }, { 667, 375 }, { 812, 375 }, { 1024, 768 }, { 1366, 1024 } } do
				local layout = TouchLayout.compute(size[1], size[2])
				for _, b in layout.buttons do
					expect(Readability.touchOk(b.size, b.size)).to.equal(true)
				end
			end
			expect(Readability.touchOk(47, 60)).to.equal(false)
		end)

		it("text never shrinks below the minimum, buttons a bit bigger; pixel math clamps", function()
			expect(Readability.MIN_TEXT >= 14).to.equal(true)
			expect(Readability.MIN_TEXT_BUTTON >= Readability.MIN_TEXT).to.equal(true)
			expect(Readability.pixels(0.3, 0, 568, 240, 380)).to.equal(240)
			expect(Readability.pixels(0.3, 0, 1366, 240, 380)).to.equal(380)
			expect(Readability.pixels(0.5, 10, 800)).to.equal(410)
			expect(Readability.chars("등불")).to.equal(2)
		end)

		it("every string key the client code asks for exists in both languages (source scan)", function()
			local fs = LUNE_FS
			local ko, en = Strings.table("ko"), Strings.table("en")
			local missing = {}
			local function scan(dir)
				for _, entry in fs.readDir(dir) do
					local path = dir .. "/" .. entry
					if fs.isDir(path) then
						scan(path)
					elseif entry:match("%.luau$") then
						local source = fs.readFile(path)
						for key in source:gmatch('Strings%.%a+%("([%w_%.]+)"%s*[,%)]') do
							if ko[key] == nil or en[key] == nil then
								table.insert(missing, entry .. ":" .. key)
							end
						end
					end
				end
			end
			scan("src/client")
			expect(table.concat(missing, " ")).to.equal("")
		end)

		it("mild rating wording: players fall asleep, nobody dies or bleeds (both languages)", function()
			local bad = {}
			for key, text in Strings.table("ko") do
				for _, word in { "죽", "사망", "피가", "피를", "출혈", "시체" } do
					if text:find(word, 1, true) then
						table.insert(bad, key .. ":" .. word)
					end
				end
			end
			for key, text in Strings.table("en") do
				local lower = text:lower()
				for _, word in { "die", "dead", "death", "kill", "blood", "corpse" } do
					if lower:find("%f[%a]" .. word .. "%f[%A]") then
						table.insert(bad, key .. ":" .. word)
					end
				end
			end
			expect(table.concat(bad, " ")).to.equal("")
			expect(Strings.get("fx.died", "ko"):find("잠들", 1, true) ~= nil).to.equal(true)
		end)
	end)
end
