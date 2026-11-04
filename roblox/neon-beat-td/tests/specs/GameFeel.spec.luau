return function()
	-- Phase 2 손맛: 연출 파라미터(Juice), 버튼 상태(ButtonState), 숫자 팝업(Popups),
	-- 서버 연출 묶음(FxBatch) + MatchState 처치/보너스 이벤트, 클라이언트 실제 실행(가짜 Instance)
	local ctx = Loader.new()
	local Juice = ctx:shared("UI/Juice")
	local ButtonState = ctx:shared("UI/ButtonState")
	local Popups = ctx:shared("UI/Popups")
	local FxBatch = ctx:shared("Net/FxBatch")
	local Theme = ctx:shared("UI/Theme")
	local Strings = ctx:shared("Localization/Strings")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local Placement = ctx:shared("Units/Placement")
	local Profile = ctx:shared("Meta/Profile")
	local Quests = ctx:shared("Meta/Quests")
	local SnapshotCodec = ctx:shared("Net/SnapshotCodec")

	describe("Juice parameters", function()
		it("uses only engine built-in sounds and every sound kind is sane", function()
			for kind, spec in Juice.SOUNDS do
				expect(string.sub(spec.id, 1, 18)).to.equal("rbxasset://sounds/")
				expect(spec.volume > 0 and spec.volume <= 1).to.equal(true)
				expect(#spec.notes >= 1).to.equal(true)
				expect(spec.minInterval > 0).to.equal(true)
				-- 아르페지오 전체 길이가 최소 간격 안에 끝나야 다음 재생과 겹치지 않는다
				expect(spec.gap * (#spec.notes - 1) <= spec.minInterval + 0.1).to.equal(true)
				expect(type(kind)).to.equal("string")
			end
		end)
		it("synthesizes notes by pitch (2^(n/12))", function()
			expect(Juice.pitch(0)).to.near(1)
			expect(Juice.pitch(12)).to.near(2)
			expect(Juice.pitch(-12)).to.near(0.5)
			expect(Juice.pitch(7)).to.near(1.4983, 1e-3)
		end)
		it("combo kills climb the pentatonic scale and reset after a pause", function()
			local combo, last = 0, nil
			local notes = {}
			for i = 1, 4 do
				combo = Juice.nextCombo(combo, last, i * 0.2)
				last = i * 0.2
				table.insert(notes, Juice.comboNote(combo))
			end
			expect(table.concat(notes, ",")).to.equal("0,2,4,7")
			expect(Juice.nextCombo(combo, last, last + Juice.COMBO_WINDOW + 0.01)).to.equal(1)
			expect(Juice.comboNote(999)).to.equal(Juice.PENTATONIC[#Juice.PENTATONIC])
		end)
		it("throttles rapid sounds per kind", function()
			local state = {}
			expect(Juice.allowSound(state, "fire", 0)).to.equal(true)
			expect(Juice.allowSound(state, "fire", 0.01)).to.equal(false)
			expect(Juice.allowSound(state, "kill", 0.01)).to.equal(true) -- 다른 종류는 따로
			expect(Juice.allowSound(state, "fire", 0.2)).to.equal(true)
			expect(Juice.allowSound(state, "nope", 0)).to.equal(false)
		end)
		it("particles respect reduced motion and a per-second budget", function()
			local budget = { windowStart = 0, used = 0 }
			expect(Juice.particleCount("place", true, budget, 0)).to.equal(0)
			local total = 0
			for _ = 1, 50 do
				total += Juice.particleCount("upgrade", false, budget, 0.5)
			end
			expect(total).to.equal(Juice.PARTICLES.budgetPerSecond)
			expect(Juice.particleCount("kill", false, budget, 1.6)).to.equal(Juice.PARTICLES.kill)
		end)
		it("punch frames grow then settle back to 1, and vanish with reduced motion", function()
			local frames = Juice.punchFrames("button", false)
			expect(#frames).to.equal(2)
			expect(frames[1][1] > 1).to.equal(true)
			expect(frames[2][1]).to.equal(1)
			expect(#Juice.punchFrames("button", true)).to.equal(0)
			expect(Juice.punchFrames("deny", false)[1][1] < 1).to.equal(true)
		end)
	end)

	describe("ButtonState", function()
		it("judges ready / short / cooldown / maxed / locked / done with priority", function()
			expect(ButtonState.evaluate({ cost = 100, have = 150 }).kind).to.equal("ready")
			local short = ButtonState.evaluate({ cost = 300, have = 120 })
			expect(short.kind).to.equal("short")
			expect(short.missing).to.equal(180)
			expect(short.enabled).to.equal(false)
			expect(ButtonState.evaluate({ cost = 300, have = 120, cooldownLeft = 1.2 }).kind).to.equal(
				"cooldown"
			)
			expect(ButtonState.evaluate({ maxed = true, cost = 1, have = 0 }).kind).to.equal("maxed")
			expect(ButtonState.evaluate({ locked = true, cooldownLeft = 3 }).kind).to.equal("locked")
			expect(ButtonState.evaluate({ done = true, maxed = true }).kind).to.equal("done")
			expect(ButtonState.evaluate({}).enabled).to.equal(true)
		end)
		it("labels combine a glyph, the base text and a translated note", function()
			local st = ButtonState.evaluate({ cost = 300, have = 120 })
			local text = ButtonState.label("업그레이드 (300)", st, function(k, a)
				return Strings.get("ko", k, a)
			end)
			expect(text).to.equal("✕ 업그레이드 (300)\n180 부족")
			local cd = ButtonState.evaluate({ cooldownLeft = 0.4 })
			expect(ButtonState.label("다음", cd, function(k, a)
				return Strings.get("en", k, a)
			end)).to.equal("⏳ 다음\nWait 1s")
		end)
		it("every state differs by glyph, not just by color", function()
			local seen = {}
			for kind, glyph in ButtonState.GLYPH do
				expect(seen[glyph]).to.equal(nil)
				seen[glyph] = kind
			end
		end)
		it("state colors keep text readable (contrast ≥ 4.5:1)", function()
			for kind, c in ButtonState.COLORS do
				local ratio = Theme.contrast(c.text, c.bg)
				if ratio < 4.5 then
					error(kind .. " contrast " .. ratio)
				end
			end
		end)
		it("cooldownLeft counts down from the last press", function()
			expect(ButtonState.cooldownLeft(nil, 1.5, 10)).to.equal(0)
			expect(ButtonState.cooldownLeft(10, 1.5, 10.5)).to.near(1)
			expect(ButtonState.cooldownLeft(10, 1.5, 20)).to.equal(0)
		end)
	end)

	describe("Popups", function()
		it("formats amounts per kind", function()
			expect(Popups.text("volts", 12)).to.equal("+12 ⚡")
			expect(Popups.text("gems", 25)).to.equal("+25 💎")
			expect(Popups.text("lives", 3)).to.equal("-3 ♥")
			expect(Popups.text("level", 4)).to.equal("⬆ Lv.4")
		end)
		it("merges nearby same-kind popups inside the merge window", function()
			local q = Popups.newQueue({ max = 4, life = 1, mergeWindow = 0.25, mergeRadius = 4 })
			local a, freshA = Popups.push(q, "volts", 4, 0, 0, 0, 0)
			local b, freshB = Popups.push(q, "volts", 6, 1, 0, 1, 0.1)
			expect(freshA).to.equal(true)
			expect(freshB).to.equal(false)
			expect(b).to.equal(a)
			expect(a.amount).to.equal(10)
			-- 멀리 떨어졌거나 시간이 지났으면 새 팝업
			local _, far = Popups.push(q, "volts", 1, 50, 0, 0, 0.1)
			local _, late = Popups.push(q, "volts", 1, 0, 0, 0, 0.5)
			expect(far).to.equal(true)
			expect(late).to.equal(true)
			-- 레벨 업은 합치지 않는다
			local _, l1 = Popups.push(q, "level", 2, 0, 0, 0, 0.5)
			expect(l1).to.equal(true)
		end)
		it("never exceeds the pool size even under a kill storm", function()
			local q = Popups.newQueue({ max = 24, life = 0.9, mergeWindow = 0, mergeRadius = 0 })
			for i = 1, 500 do
				Popups.push(q, "volts", 4, i * 10, 0, 0, i * 0.001)
				expect(#q.entries <= 24).to.equal(true)
			end
			expect(q.dropped > 0).to.equal(true)
		end)
		it("expires after its life and rises less with reduced motion", function()
			local q = Popups.newQueue({ life = 0.9 })
			Popups.push(q, "gems", 5, 0, 0, 0, 0)
			expect(#Popups.prune(q, 0.5)).to.equal(0)
			expect(#Popups.prune(q, 1.0)).to.equal(1)
			local riseFull = Popups.motion(0.9, 0.9, false)
			local riseReduced = Popups.motion(0.9, 0.9, true)
			expect(riseFull).to.near(Juice.POPUP.rise)
			expect(riseReduced).to.equal(0)
			local _, fade = Popups.motion(0.1, 0.9, false)
			expect(fade).to.equal(0)
		end)
	end)

	describe("FxBatch", function()
		it("dedups fired units, caps kills and keeps volt totals exact", function()
			local b = FxBatch.new()
			for _ = 1, 3 do
				b:fired(7)
			end
			for i = 1, FxBatch.MAX_FIRED + 10 do
				b:fired(100 + i)
			end
			for i = 1, FxBatch.MAX_KILLS + 6 do
				b:kill(if i % 2 == 0 then 1 else 2, 4, i * 1.234, 1)
			end
			b:leak()
			local p = b:flush()
			expect(p).to.be.ok()
			expect(#p.f).to.equal(FxBatch.MAX_FIRED)
			expect(p.f[1]).to.equal(7)
			expect(#p.k).to.equal(FxBatch.MAX_KILLS)
			expect(FxBatch.voltsFor(p, 1) + FxBatch.voltsFor(p, 2)).to.equal((FxBatch.MAX_KILLS + 6) * 4)
			expect(p.l).to.equal(1)
			expect(FxBatch.isValid(p)).to.equal(true)
			expect(b:flush()).to.equal(nil) -- 비운 뒤에는 보낼 것 없음
		end)
		it("absorbs MatchState events and rejects malformed payloads", function()
			local b = FxBatch.new()
			b:absorb({
				{ type = "attack", unitId = 3, targetId = 9 },
				{ type = "kill", ownerId = 5, reward = 10, distance = 12.34, defIndex = 2 },
				{ type = "waveStarted", wave = 1 },
			})
			local p = b:flush()
			expect(p.f[1]).to.equal(3)
			expect(p.k[1][3]).to.equal(12.3)
			expect(FxBatch.isValid(nil)).to.equal(false)
			expect(FxBatch.isValid({ type = "fx", k = { { "x" } } })).to.equal(false)
			expect(FxBatch.isValid({ type = "fx", f = table.create(99, 1) })).to.equal(false)
		end)
	end)

	describe("MatchState fx events", function()
		it("emits kill events with owner/reward and puts the clear bonus on waveCleared", function()
			local m = MatchFactory.create("neon_avenue", "normal", {
				{ userId = 1, loadout = { { defId = "kick_drummer", evolved = false } } },
			}, { intermission = 1 })
			local area = MatchFactory.area("neon_avenue")
			-- 경로 가까운 자리에 배치
			local placed = false
			for x = area.bounds.minX + 3, area.bounds.maxX - 3, 1 do
				for z = area.bounds.minZ + 3, area.bounds.maxZ - 3, 1 do
					if not placed and Placement.validate(area, {}, x, z, 1.5) then
						local d = area.path:distanceToPoint(Vector3.new(x, 0, z))
						if d and d < 6 then
							placed = m:place(1, 1, x, z)
						end
					end
				end
			end
			expect(placed ~= false).to.equal(true)
			m.sim:startNextWave()
			local kills, volts, bonus, half = 0, 0, nil, nil
			for _ = 1, 20 * 120 do
				for _, e in m:tick(1 / 20) do
					if e.type == "kill" then
						kills += 1
						expect(e.ownerId).to.equal(1)
						volts += e.reward
					elseif e.type == "waveCleared" then
						bonus = bonus or e.bonus
					elseif e.type == "waveHalf" then
						half = half or e.bonus
					end
				end
				if bonus then
					break
				end
			end
			expect(kills > 0).to.equal(true)
			expect(m.players[1].kills).to.equal(kills)
			-- 1웨이브 클리어 보너스 115 (100 + 15×1) = 중간 보너스(절반 처리 시) + 클리어 때 나머지
			local Balance = ctx:shared("Config/Balance")
			expect(half).to.equal(Balance.midBonus("normal", 1))
			expect(half + bonus).to.equal(115)
			expect(volts > 0).to.equal(true)
		end)
	end)

	describe("Server sends fx with snapshots", function()
		it("broadcasts fx batches and wave-clear bonuses during a match", function()
			local h = ServerHarness.new():boot()
			local a = h:join(901)
			h:fire(a, "JoinQueue", "neon_avenue:normal")
			h:advance(12)
			local start = h:matchEvents(a, "start")[1]
			expect(start).to.be.ok()
			local MatchService = h:service("MatchService")
			local match = MatchService.getMatch(a)
			local area = MatchFactory.area(match.mapId)
			for x = area.bounds.minX + 3, area.bounds.maxX - 3, 1 do
				for z = area.bounds.minZ + 3, area.bounds.maxZ - 3, 1 do
					if #match.state.units < 3 and Placement.validate(area, {}, x, z, 1.5) then
						local d = area.path:distanceToPoint(Vector3.new(x, 0, z))
						if d and d < 6 then
							h:fire(a, "PlaceUnit", 1, x + start.origin[1], z + start.origin[2])
						end
					end
				end
			end
			h:fire(a, "StartWave")
			h:advance(60)
			local fx = h:matchEvents(a, "fx")
			expect(#fx > 0).to.equal(true)
			local sawKill = false
			for _, p in fx do
				expect(FxBatch.isValid(p)).to.equal(true)
				if p.k then
					sawKill = true
				end
			end
			expect(sawKill).to.equal(true)
			local cleared = h:matchEvents(a, "waveCleared")
			expect(#cleared >= 1).to.equal(true)
			expect(cleared[1].bonus > 0).to.equal(true)
			h:assertNoErrors()
		end)

		it("quest and daily claims send a reward event for the reward popup", function()
			local h = ServerHarness.new():boot()
			local p = h:join(902)
			h:fire(p, "ClaimDaily")
			local rewards = h:matchEvents(p, "reward")
			expect(#rewards).to.equal(1)
			expect(rewards[1].source).to.equal("daily")
			expect(rewards[1].gems > 0).to.equal(true)
		end)
	end)

	describe("Client feel (fake instances)", function()
		local function publicProfile()
			local now = 1_760_000_000
			local d = Profile.default(now)
			Quests.refresh(d, now, 77)
			local p = Profile.public(d)
			p.daily.canClaim, p.daily.nextStreak = Quests.dailyStatus(d, now)
			p.slotCount = 4
			p.premium = false
			p.passes = { speed2x = false, neonPack = false, loadoutPresets = false }
			return p
		end
		local function startMatch(h, volts)
			h:serverFire("MatchEvent", {
				type = "start",
				mapId = "neon_avenue",
				modeId = "normal",
				origin = { 400, 0 },
				totalWaves = 20,
				loadout = {
					{ defId = "kick_drummer", evolved = false },
					{ defId = "prism_diva", evolved = false },
				},
				bpm = 120,
				rejoined = false,
			})
			local m = MatchFactory.create("neon_avenue", "normal", {
				{ userId = 77, loadout = { { defId = "kick_drummer", evolved = false } } },
			})
			h:serverFire("Snapshot", SnapshotCodec.encode(m, h.time), volts)
			h:advance(0.2)
			return m
		end
		local function unit(id, level)
			return {
				id = id,
				ownerId = 77,
				defId = "kick_drummer",
				evolved = false,
				level = level,
				x = 380,
				z = 0,
				targeting = "first",
				range = 14,
			}
		end

		it("hotbar shows short/ready states with glyphs and refuses unaffordable slots", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
			startMatch(h, 300)
			local kick, diva = h:find("Slot1"), h:find("Slot2")
			expect(kick:GetAttribute("State")).to.equal("ready")
			expect(diva:GetAttribute("State")).to.equal("short")
			expect(string.find(diva.Text, "✕", 1, true) ~= nil).to.equal(true)
			expect(string.find(diva.Text, "(-1200)", 1, true) ~= nil).to.equal(true)
			h:click(diva)
			expect(h:find("PlacementHint").Visible).to.equal(false) -- 부족하면 배치 모드로 안 들어감
			h:click(kick)
			expect(h:find("PlacementHint").Visible).to.equal(true)
			h:assertNoErrors()
		end)

		it("upgrade button shows short then maxed, and level-ups pop a Lv label", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
			startMatch(h, 50)
			h:serverFire("MatchEvent", { type = "units", units = {} })
			h:advance(0.1)
			h:serverFire("MatchEvent", { type = "units", units = { unit(1, 1) } })
			h:advance(0.1)
			local Store = h.ctx:client("Store")
			Store.set("selectedUnitId", 1)
			h:advance(0.1)
			local panel = h:find("UnitPanel")
			local upgrade = h:find("Upgrade")
			expect(upgrade).to.be.ok()
			expect(upgrade:GetAttribute("State")).to.equal("short")
			local before = #h.sent
			h:click(upgrade)
			expect(#h.sent).to.equal(before) -- 부족하면 서버에 보내지 않음
			h:serverFire("MatchEvent", { type = "units", units = { unit(1, 5) } })
			h:advance(0.1)
			local maxed = false
			for _, c in panel:GetDescendants() do
				if c.ClassName == "TextButton" and c:GetAttribute("State") == "maxed" then
					maxed = true
				end
			end
			expect(maxed).to.equal(true)
			local Fx = h.ctx:client("Controllers/Fx")
			expect(Fx.stats().popups >= 1).to.equal(true) -- Lv 팝업
			h:assertNoErrors()
		end)

		it(
			"fx batches flash units, pop own volts, play pooled sounds and keep instance counts bounded",
			function()
				local h = ClientHarness.new()
				h:boot(publicProfile())
				startMatch(h, 600)
				h:serverFire("MatchEvent", { type = "units", units = {} })
				h:advance(0.1)
				h:serverFire("MatchEvent", { type = "units", units = { unit(1, 1) } })
				h:advance(0.1)
				for i = 1, 40 do
					local kills = {}
					for j = 1, 24 do
						table.insert(kills, { if j % 2 == 0 then 77 else 5, 4, (i * 7 + j * 3) % 200, 1 })
					end
					h:serverFire("MatchEvent", { type = "fx", f = { 1 }, k = kills, l = 1 })
					h:advance(0.1)
				end
				local Fx = h.ctx:client("Controllers/Fx")
				local stats = Fx.stats()
				expect(stats.popups <= 24).to.equal(true)
				expect(stats.emitters <= 8).to.equal(true)
				expect(stats.sounds <= 9).to.equal(true)
				local sfx = h.services.SoundService:FindFirstChild("Fx_kill")
				expect(sfx).to.be.ok()
				expect(sfx.PlayCount > 0).to.equal(true)
				-- 잘못된 묶음은 조용히 무시
				h:serverFire("MatchEvent", { type = "fx", k = "bad" })
				h:serverFire("MatchEvent", { type = "waveCleared", wave = 3, bonus = 145 })
				h:serverFire("MatchEvent", { type = "reward", gems = 25, source = "quest" })
				h:advance(0.1)
				expect(h:find("RewardPopup").Visible).to.equal(true)
				h:assertNoErrors()
			end
		)

		it("sound effects setting mutes fx sounds", function()
			local h = ClientHarness.new()
			local p = publicProfile()
			p.settings.sfx = false
			h:boot(p)
			startMatch(h, 600)
			h:serverFire("MatchEvent", { type = "reward", gems = 25, source = "quest" })
			h:advance(0.2)
			expect(h.services.SoundService:FindFirstChild("Fx_reward")).to.equal(nil)
		end)

		it("the next-wave button shows a cooldown right after pressing", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
			startMatch(h, 600)
			local btn = h:find("NextWave")
			h:click(btn)
			h:advance(0.1)
			h:serverFire(
				"Snapshot",
				SnapshotCodec.encode(
					MatchFactory.create("neon_avenue", "normal", { { userId = 77, loadout = {} } }),
					h.time
				),
				600
			)
			h:advance(0.1)
			expect(btn:GetAttribute("State")).to.equal("cooldown")
			local sent = 0
			h:click(btn)
			for _, s in h.sent do
				if s.name == "StartWave" then
					sent += 1
				end
			end
			expect(sent).to.equal(1)
			h:advance(2)
			expect(btn:GetAttribute("State")).to.equal("ready")
		end)
	end)
end
