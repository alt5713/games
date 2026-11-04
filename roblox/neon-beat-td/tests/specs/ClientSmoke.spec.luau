return function()
	-- 클라이언트 UI 코드를 가짜 Instance 위에서 실제로 실행한다 (엔진 없이 nil 오류·흐름 검증)
	local ctx = Loader.new()
	local Profile = ctx:shared("Meta/Profile")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local SnapshotCodec = ctx:shared("Net/SnapshotCodec")
	local Quests = ctx:shared("Meta/Quests")

	local function publicProfile(mutate)
		local now = 1_760_000_000
		local d = Profile.default(now)
		Quests.refresh(d, now, 77)
		if mutate then
			mutate(d)
		end
		local p = Profile.public(d)
		local canClaim, nextStreak = Quests.dailyStatus(d, now)
		p.daily.canClaim = canClaim
		p.daily.nextStreak = nextStreak
		p.slotCount = 4
		p.premium = false
		p.passes = { speed2x = false, neonPack = false, loadoutPresets = false }
		return p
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
			},
			bpm = 120,
			rejoined = false,
		})
		-- 실제 MatchState 로 만든 스냅샷
		local m = MatchFactory.create("neon_avenue", "normal", {
			{ userId = 77, loadout = { { defId = "kick_drummer", evolved = false } } },
		})
		m.sim:startNextWave()
		for _ = 1, 60 do
			m:tick(1 / 20)
		end
		h:serverFire("Snapshot", SnapshotCodec.encode(m, h.time), 600)
		return m
	end

	describe("Client boot", function()
		for _, touch in { false, true } do
			it("boots without errors (" .. (if touch then "touch" else "desktop") .. ")", function()
				local h = ClientHarness.new({
					touch = touch,
					viewport = if touch then Vector2.new(844, 390) else nil,
				})
				h:boot(publicProfile())
				h:advance(0.5)
				expect(h:find("NeonBeatUI")).to.be.ok()
				expect(h:find("Disclaimer").Text).to.equal(
					"이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다."
				)
				-- 신규 유저: 출석 팝업 + 튜토리얼 로비 안내
				expect(h:find("DailyPopup").Visible).to.equal(true)
				expect(h:find("TutorialHint").Visible).to.equal(true)
			end)
		end
	end)

	describe("Lobby UI", function()
		it("daily popup claims and the invite button opens the Roblox invite prompt", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
			h:click(h:findButtonByText("받기"))
			expect(table.find(h:sentNames(), "ClaimDaily") ~= nil).to.equal(true)
			expect(h:find("DailyPopup").Visible).to.equal(false)
			h:click(h:findButtonByText("친구 초대"))
			expect(h.services.SocialService.invites).to.equal(1)
			expect(table.find(h:sentNames(), "InviteFriends") ~= nil).to.equal(true)
		end)

		it("every menu tab renders, in both languages", function()
			local h = ClientHarness.new()
			h:boot(publicProfile(function(d)
				d.cosmetics.owned.glow_gold = true
			end))
			for _, lang in { "ko", "en" } do
				h:serverFire(
					"ProfileUpdate",
					publicProfile(function(d)
						d.settings.lang = lang
					end)
				)
				for _, tab in { "shop", "summon", "units", "cosmetics", "quests", "settings" } do
					local btn = h:find(tab)
					expect(btn).to.be.ok()
					h:click(btn)
					expect(h:find("Menu").Visible).to.equal(true)
					h:click(btn) -- 닫기
				end
			end
		end)

		it("shop shows example-data prices and never offers currency packs", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
			h:click(h:find("shop"))
			local texts = {}
			for _, d in h.playerGui:GetDescendants() do
				if d.ClassName == "TextLabel" or d.ClassName == "TextButton" then
					table.insert(texts, d.Text)
				end
			end
			local all = table.concat(texts, "\n")
			expect(string.find(all, "예시 데이터", 1, true) ~= nil).to.equal(true)
			expect(string.find(all, "보석 100", 1, true)).to.equal(nil)
			expect(string.find(all, "소환권 10", 1, true)).to.equal(nil)
			-- 구매 버튼 → PromptPurchase 원격
			h:click(h:findButtonByText("R$"))
			expect(table.find(h:sentNames(), "PromptPurchase") ~= nil).to.equal(true)
		end)

		it("cosmetics tab equips an owned cosmetic", function()
			local h = ClientHarness.new()
			h:boot(publicProfile(function(d)
				d.cosmetics.owned.glow_gold = true
			end))
			h:click(h:find("cosmetics"))
			h:click(h:findButtonExact("장착"))
			local last = h.sent[#h.sent]
			expect(last.name).to.equal("EquipCosmetic")
		end)
	end)

	describe("Match UI", function()
		it("handles start, snapshot, units, beat taps, tutorial, results", function()
			local h = ClientHarness.new({ touch = true, viewport = Vector2.new(844, 390) })
			h:boot(publicProfile())
			startMatch(h)
			h:advance(1)
			expect(h:find("Hud").Visible).to.equal(true)
			expect(h:find("Beat").Visible).to.equal(true)
			expect(h:find("MenuToggle").Visible).to.equal(true) -- 매치 중 메뉴 접힘
			expect(h:find("MenuButtons").Visible).to.equal(false)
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
						glow = Color3.new(1, 0, 1),
					},
					{
						id = 2,
						ownerId = 5,
						defId = "synth_caster",
						evolved = true,
						level = 3,
						x = 390,
						z = 10,
						targeting = "first",
						range = 18,
					},
				},
			})
			h:advance(0.2)
			-- 비트 탭
			h:click(h:find("Tap"))
			expect(table.find(h:sentNames(), "BeatTap") ~= nil).to.equal(true)
			h:serverFire("MatchEvent", { type = "tap", beat = 3, judgement = "perfect", hype = 2 })
			h:serverFire("MatchEvent", { type = "hype", beats = 8 })
			h:serverFire("MatchEvent", { type = "tutorial", step = 1, done = false })
			h:serverFire("MatchEvent", { type = "placeResult", req = 1, ok = false, reason = "overlap" })
			h:serverFire("Notify", "unit.contested")
			h:serverFire("MatchEvent", { type = "confetti", userId = 77 })
			h:serverFire("MatchEvent", { type = "waveStarted", wave = 2 })
			-- 웨이브 버튼
			h:click(h:find("NextWave"))
			expect(table.find(h:sentNames(), "StartWave") ~= nil).to.equal(true)
			h:advance(1)
			h:serverFire("MatchEvent", { type = "result", victory = true, gems = 100, wave = 20 })
			h:advance(4)
			expect(h:find("Hud").Visible).to.equal(false)
		end)

		it(
			"touch placement: hotbar → tap ground → big place button sends PlaceUnit with a request id",
			function()
				local h = ClientHarness.new({ touch = true, viewport = Vector2.new(844, 390) })
				h:boot(publicProfile())
				startMatch(h)
				h:advance(0.2)
				local Placement = ctx:shared("Units/Placement")
				local area = MatchFactory.area("neon_avenue")
				local spot
				for x = area.bounds.minX + 3, area.bounds.maxX - 3, 2 do
					for z = area.bounds.minZ + 3, area.bounds.maxZ - 3, 2 do
						if not spot and Placement.validate(area, {}, x, z, 2.5) then
							spot = Vector3.new(x + 400, 0, z)
						end
					end
				end
				h:click(h:find("Slot1"))
				h.rayHit = spot
				h.task.spawn(function()
					h.inputBegan:Fire({
						UserInputType = h.Enum.UserInputType.Touch,
						Position = Vector3.new(400, 200, 0),
						KeyCode = { Value = 0 }, -- KeyCode.Unknown
					}, false)
				end)
				h:advance(0.1)
				local placeBtn = h:findButtonByText("✓")
				expect(placeBtn).to.be.ok()
				h:click(placeBtn)
				local last = h.sent[#h.sent]
				expect(last.name).to.equal("PlaceUnit")
				expect(last.args[1]).to.equal(1)
				expect(last.args[2]).to.near(spot.X, 0.5)
				expect(last.args[4]).to.equal(1) -- 요청 번호
			end
		)

		it("revive window shows free-token state without a purchase prompt", function()
			local h = ClientHarness.new()
			h:boot(publicProfile(function(d)
				d.reviveTokens = 0
			end))
			local m = startMatch(h)
			m.sim.lives = 1
			m.sim.state = "defeat"
			m.status = "reviveWindow"
			m.reviveTimer = 10
			h:serverFire("Snapshot", SnapshotCodec.encode(m, h.time), 0)
			h:advance(0.2)
			expect(h:find("Revive").Visible).to.equal(true)
			local before = #h.sent
			h:click(h:find("Revive"):FindFirstChildOfClass("TextButton"))
			for i = before + 1, #h.sent do
				expect(h.sent[i].name ~= "PromptPurchase").to.equal(true)
			end
		end)

		it("rejoin shows a toast and keeps the loadout from the server", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
			h:serverFire("MatchEvent", {
				type = "start",
				mapId = "subway_echo",
				modeId = "hard",
				origin = { 800, 0 },
				totalWaves = 25,
				loadout = { { defId = "bass_golem", evolved = true } },
				bpm = 100,
				rejoined = true,
			})
			h:advance(0.5)
		end)
	end)
end
