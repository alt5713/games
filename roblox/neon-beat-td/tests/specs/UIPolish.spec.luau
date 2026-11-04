return function()
	-- Phase 3 UI 다듬기: 첫 3분 가이드(Guide), Scale 기반 배치(화면 안·겹침 없음), 최소 글자 크기, 문구 일관성
	local ctx = Loader.new()
	local Guide = ctx:shared("Meta/Guide")
	local Layout = ctx:shared("UI/Layout")
	local Strings = ctx:shared("Localization/Strings")
	local Profile = ctx:shared("Meta/Profile")
	local Quests = ctx:shared("Meta/Quests")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local SnapshotCodec = ctx:shared("Net/SnapshotCodec")
	local sources = Loader.sources()

	local function base(step, extra)
		local c = {
			tutorial = { step = step, done = false },
			inMatch = true,
			placing = false,
			pointerChosen = false,
			isTouch = false,
			hasOwnUnit = false,
			unitSelected = false,
			canAffordUpgrade = false,
			simState = "running",
			wavesCleared = 0,
			dailyPopupOpen = false,
		}
		for k, v in extra or {} do
			c[k] = v
		end
		return c
	end

	describe("First-3-minute guide", function()
		it(
			"walks a new player through pad → unit → ground → place → unit → upgrade → wave",
			function()
				local seq = {
					{ base(0, { inMatch = false, dailyPopupOpen = true }), "daily", "DailyClaim" },
					{ base(0, { inMatch = false }), "pad", "pad" },
					{ base(0), "pickUnit", "Slot1" },
					{ base(0, { placing = true, isTouch = true }), "tapGround", nil },
					{
						base(0, { placing = true, isTouch = true, pointerChosen = true }),
						"confirm",
						"PlaceButton",
					},
					{ base(0, { placing = true }), "clickGround", nil },
					{ base(1, { hasOwnUnit = true }), "tapUnit", "unit" },
					{ base(1, { hasOwnUnit = true, unitSelected = true }), "waitVolts", "Upgrade" },
					{
						base(1, { hasOwnUnit = true, unitSelected = true, canAffordUpgrade = true }),
						"upgrade",
						"Upgrade",
					},
					{ base(2, { simState = "intermission" }), "startWave", "NextWave" },
					{ base(2, { wavesCleared = 2 }), "defend", nil },
				}
				for i, row in seq do
					local h = Guide.evaluate(row[1])
					if not h or h.id ~= row[2] or h.target ~= row[3] then
						error(
							string.format(
								"step %d: expected %s/%s got %s/%s",
								i,
								row[2],
								tostring(row[3]),
								h and h.id or "nil",
								tostring(h and h.target)
							)
						)
					end
				end
				local defend = Guide.evaluate(base(2, { wavesCleared = 9 }))
				expect(defend.args.n).to.equal(3) -- 목표 이상은 3/3 으로 표시
				expect(Guide.evaluate(base(0, { inMatch = false })).world).to.equal(true)
			end
		)
		it("is silent once the tutorial is done or outside step 0 in the lobby", function()
			expect(Guide.evaluate(base(0, { tutorial = { step = 3, done = true } }))).to.equal(nil)
			expect(Guide.evaluate(base(1, { inMatch = false }))).to.equal(nil)
			local noProfile = base(0)
			noProfile.tutorial = nil
			expect(Guide.evaluate(noProfile)).to.equal(nil)
		end)
		it("uses short kid-friendly sentences in both languages", function()
			for _, key in Guide.KEYS do
				local ko, en = Strings.tables.ko[key], Strings.tables.en[key]
				expect(ko ~= nil and en ~= nil).to.equal(true)
				if Guide.length(ko) > Guide.MAX_KO_CHARS then
					error(key .. " too long: " .. ko)
				end
				expect(#en <= 32).to.equal(true)
			end
			-- 튜토리얼 단계 제목도 짧게
			for _, key in { "tutorial.step1", "tutorial.step2", "tutorial.step3", "tutorial.lobby" } do
				expect(Guide.length(Strings.tables.ko[key]) <= 20).to.equal(true)
			end
		end)
	end)

	describe("Layout math", function()
		it("resolves UDim2 rects with scale + uiScale × offset", function()
			local r = Layout.rect(
				UDim2.new(0.5, 0, 0, 8),
				UDim2.new(0.5, 0, 0, 56),
				Vector2.new(0.5, 0),
				Vector2.new(1000, 500),
				2
			)
			expect(r.x).to.near(250)
			expect(r.w).to.near(500)
			expect(r.y).to.near(16)
			expect(r.h).to.near(112)
			expect(Layout.inside(r, Vector2.new(1000, 500))).to.equal(true)
			expect(Layout.inside({ x = -5, y = 0, w = 10, h = 10 }, Vector2.new(100, 100))).to.equal(false)
		end)
		it("detects overlaps", function()
			local a = { x = 0, y = 0, w = 10, h = 10 }
			expect(Layout.overlaps(a, { x = 5, y = 5, w = 10, h = 10 })).to.equal(true)
			expect(Layout.overlaps(a, { x = 10, y = 0, w = 10, h = 10 })).to.equal(false)
		end)
		it("folds the side menu into columns on short screens", function()
			expect(Layout.menuColumns(6, 60, 8, 720, 1)).to.equal(1)
			expect(Layout.menuColumns(6, 60, 8, 320, 0.85)).to.equal(2)
		end)
	end)

	describe("Readable text", function()
		it("every text size constraint in client code respects the minimum text size", function()
			local checked = 0
			for path, src in sources do
				if string.find(path, "/src/client/", 1, true) then
					for value in string.gmatch(src, "MinTextSize%s*=%s*([%w%._]+)") do
						checked += 1
						local n = tonumber(value)
						if n then
							expect(n >= Layout.MIN_TEXT).to.equal(true)
						else
							expect(value).to.equal("Layout.MIN_TEXT")
						end
					end
					for value in string.gmatch(src, "TextSize%s*=%s*(%d+)") do
						expect(tonumber(value) >= Layout.MIN_TEXT).to.equal(true)
					end
				end
			end
			expect(checked >= 2).to.equal(true)
			expect(Layout.MIN_TEXT >= 14).to.equal(true)
		end)
		it("Korean first: the default language is Korean and new UI keys exist in both tables", function()
			expect(Strings.DEFAULT).to.equal("ko")
			for _, key in
				{
					"state.short",
					"state.cooldown",
					"state.maxed",
					"fx.waveClear",
					"settings.sfx",
					"lobby.join",
				}
			do
				expect(Strings.tables.ko[key] ~= nil and Strings.tables.en[key] ~= nil).to.equal(true)
			end
		end)
	end)

	describe("Screen layout on phones, tablets and desktops", function()
		local function publicProfile(tutorialStep)
			local now = 1_760_000_000
			local d = Profile.default(now)
			Quests.refresh(d, now, 77)
			d.tutorial.step = tutorialStep or 0
			local p = Profile.public(d)
			p.daily.canClaim, p.daily.nextStreak = Quests.dailyStatus(d, now)
			p.slotCount = 4
			p.premium = false
			p.passes = { speed2x = false, neonPack = false, loadoutPresets = false }
			return p
		end
		local SCREENS = {
			{ name = "small phone", vp = Vector2.new(568, 320), touch = true },
			{ name = "phone", vp = Vector2.new(667, 375), touch = true },
			{ name = "wide phone", vp = Vector2.new(844, 390), touch = true },
			{ name = "tablet", vp = Vector2.new(1024, 768), touch = true },
			{ name = "desktop", vp = Vector2.new(1280, 720), touch = false },
			{ name = "big desktop", vp = Vector2.new(1920, 1080), touch = false },
		}
		local function rectOf(h, name)
			local inst = h:find(name)
			assert(inst, "missing " .. name)
			local Root = h.ctx:client("UI/Root")
			return Layout.rect(
				inst.Position,
				inst.Size,
				inst.AnchorPoint,
				h.services.Workspace.CurrentCamera.ViewportSize,
				Root.uiScale()
			),
				inst
		end
		local function check(h, screen, names)
			local rects = {}
			for _, name in names do
				local r, inst = rectOf(h, name)
				if inst.Visible then
					if not Layout.inside(r, screen.vp) then
						error(
							string.format(
								"%s: %s outside the screen (%.0f,%.0f %.0fx%.0f)",
								screen.name,
								name,
								r.x,
								r.y,
								r.w,
								r.h
							)
						)
					end
					rects[name] = r
				end
			end
			for a, ra in rects do
				for b, rb in rects do
					if a < b and Layout.overlaps(ra, rb) then
						error(string.format("%s: %s overlaps %s", screen.name, a, b))
					end
				end
			end
			return rects
		end
		local function startMatch(h)
			h:serverFire("MatchEvent", {
				type = "start",
				mapId = "neon_avenue",
				modeId = "normal",
				origin = { 400, 0 },
				totalWaves = 20,
				loadout = {
					{ defId = "kick_drummer", evolved = false },
					{ defId = "hihat_sprite", evolved = false },
					{ defId = "synth_caster", evolved = false },
					{ defId = "bass_golem", evolved = false },
				},
				bpm = 120,
				rejoined = false,
			})
			local m = MatchFactory.create("neon_avenue", "normal", { { userId = 77, loadout = {} } })
			h:serverFire("Snapshot", SnapshotCodec.encode(m, h.time), 600)
			h:advance(0.3)
		end

		for _, screen in SCREENS do
			it(
				screen.name .. ": lobby, match HUD, unit panel and touch placement fit without overlapping",
				function()
					local h = ClientHarness.new({ touch = screen.touch, viewport = screen.vp })
					h:boot(publicProfile(0))
					h:advance(0.2)
					-- 로비 (출석 팝업은 모달이라 제외)
					h:click(h:findButtonByText("나중에"))
					h:advance(0.1)
					check(h, screen, { "MenuButtons", "TutorialHint", "TodayPanel" })
					-- 매치 HUD
					startMatch(h)
					local match = check(
						h,
						screen,
						{ "MenuToggle", "Hud", "Controls", "Hotbar", "Beat", "TutorialHint" }
					)
					expect(match.Controls ~= nil).to.equal(true)
					-- 유닛 패널: 오른쪽 위 자리를 쓰고, 그동안 웨이브 버튼 묶음은 숨는다
					h:serverFire("MatchEvent", {
						type = "units",
						units = {
							{
								id = 1,
								ownerId = 77,
								defId = "kick_drummer",
								evolved = false,
								level = 1,
								x = 380,
								z = 0,
								targeting = "first",
								range = 14,
							},
						},
					})
					h:advance(0.1)
					h.ctx:client("Store").set("selectedUnitId", 1)
					h:advance(0.1)
					expect(h:find("Controls").Visible).to.equal(false)
					check(h, screen, { "MenuToggle", "Hud", "UnitPanel", "Hotbar", "Beat", "TutorialHint" })
					h.ctx:client("Store").set("selectedUnitId", nil)
					h:advance(0.1)
					-- 배치 모드 (터치는 큰 배치/취소 버튼)
					h:click(h:find("Slot1"))
					h:advance(0.1)
					local names = { "MenuToggle", "Hud", "Hotbar", "Beat", "PlacementHint", "TutorialHint" }
					if screen.touch then
						table.insert(names, "TouchPlacement")
					end
					check(h, screen, names)
					h:assertNoErrors()
				end
			)
		end
	end)

	describe("Guide on screen (fake instances)", function()
		it("highlights the first unit button with an arrow and a short sentence", function()
			local now = 1_760_000_000
			local d = Profile.default(now)
			Quests.refresh(d, now, 77)
			local p = Profile.public(d)
			p.daily.canClaim, p.daily.nextStreak = false, 1
			p.slotCount = 4
			p.premium = false
			p.passes = {}
			local h = ClientHarness.new({ touch = true, viewport = Vector2.new(844, 390) })
			h:boot(p)
			h:advance(0.2)
			expect(h:find("GuideText").Text).to.equal("빛나는 패드로 가요!")
			h:serverFire("MatchEvent", {
				type = "start",
				mapId = "neon_avenue",
				modeId = "normal",
				origin = { 400, 0 },
				totalWaves = 20,
				loadout = { { defId = "kick_drummer", evolved = false } },
				bpm = 120,
				rejoined = false,
			})
			local m = MatchFactory.create("neon_avenue", "normal", { { userId = 77, loadout = {} } })
			h:serverFire("Snapshot", SnapshotCodec.encode(m, h.time), 600)
			h:advance(0.3)
			expect(string.find(h:find("GuideText").Text, "이 버튼을 눌러요!", 1, true) ~= nil).to.equal(
				true
			)
			expect(h:find("GuideHighlight").Visible).to.equal(true)
			expect(h:find("GuideArrow").Visible).to.equal(true)
			h:click(h:find("Slot1"))
			h:advance(0.1)
			expect(string.find(h:find("GuideText").Text, "길 옆 땅을 눌러요", 1, true) ~= nil).to.equal(
				true
			)
			h:assertNoErrors()
		end)
	end)
end
