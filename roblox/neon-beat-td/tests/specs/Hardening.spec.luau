return function()
	-- Phase 8 성능·보안: 원격 등록 전수 검사, 보기 전용 이벤트는 서버가 받지 않음, 새 설정 키 검증,
	-- 중간/조각 보너스 농사 불가, fx 묶음 크기 상한, 클라이언트 인스턴스 증가 없음
	local ctx = Loader.new()
	local Remotes = ctx:shared("Net/Remotes")
	local Validate = ctx:shared("Security/Validate")
	local RateLimiter = ctx:shared("Security/RateLimiter")
	local Profile = ctx:shared("Meta/Profile")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local Waves = ctx:shared("Sim/Waves")
	local FxBatch = ctx:shared("Net/FxBatch")
	local Quests = ctx:shared("Meta/Quests")
	local SnapshotCodec = ctx:shared("Net/SnapshotCodec")
	local sources = Loader.sources()

	local SERVER_TO_CLIENT = { Snapshot = true, MatchEvent = true, ProfileUpdate = true, Notify = true }

	describe("Remote registry", function()
		it("every client→server remote has an argument schema and an explicit rate-limit rule", function()
			local missing = {}
			for _, name in Remotes.Events do
				if not SERVER_TO_CLIENT[name] then
					if Validate.SCHEMAS[name] == nil then
						table.insert(missing, "schema:" .. name)
					end
					if RateLimiter.RULES[name] == nil then
						table.insert(missing, "rule:" .. name)
					end
				end
			end
			for _, name in Remotes.Functions do
				if Validate.SCHEMAS[name] == nil then
					table.insert(missing, "schema:" .. name)
				end
				if RateLimiter.RULES[name] == nil then
					table.insert(missing, "rule:" .. name)
				end
			end
			expect(table.concat(missing, ", ")).to.equal("")
		end)
		it("no schema or rule exists for a remote that is not declared (no stale entries)", function()
			local declared = {}
			for _, n in Remotes.Events do
				declared[n] = true
			end
			for _, n in Remotes.Functions do
				declared[n] = true
			end
			for name in Validate.SCHEMAS do
				expect(declared[name]).to.equal(true)
			end
			for name in RateLimiter.RULES do
				expect(declared[name]).to.equal(true)
			end
		end)
		it(
			"the server never listens to view-only server→client remotes (fx, snapshots cannot be spoofed)",
			function()
				for path, src in sources do
					if string.find(path, "/src/server/", 1, true) then
						for name in SERVER_TO_CLIENT do
							expect(string.find(src, 'RemoteService.on("' .. name .. '"', 1, true)).to.equal(
								nil
							)
							expect(string.find(src, 'RemoteService.onInvoke("' .. name .. '"', 1, true)).to.equal(
								nil
							)
						end
					end
				end
			end
		)
	end)

	describe("New setting key", function()
		it("sfx only accepts booleans", function()
			local d = Profile.default(0)
			expect(Profile.applySetting(d, "sfx", false)).to.equal(true)
			expect(d.settings.sfx).to.equal(false)
			for _, bad in { "no", 0, 1, 0 / 0, {} } do
				expect(Profile.applySetting(d, "sfx", bad)).to.equal(false)
			end
			expect(d.settings.sfx).to.equal(false)
		end)
		it("the SetSetting remote changes sfx only with a boolean", function()
			local h = ServerHarness.new():boot()
			local p = h:join(1501)
			h:fire(p, "SetSetting", "sfx", "off")
			expect(h:invoke(p, "GetProfile").settings.sfx).to.equal(true)
			h:fire(p, "SetSetting", "sfx", false)
			expect(h:invoke(p, "GetProfile").settings.sfx).to.equal(false)
			h:assertNoErrors()
		end)
	end)

	describe("Bonus farming", function()
		it("early-starting overlapping waves never pays more than clear bonuses + early bonuses", function()
			local m = MatchFactory.create(
				"neon_avenue",
				"normal",
				{ { userId = 1, loadout = {} } },
				{ intermission = 1 }
			)
			m.sim.lives = 1e9
			m.sim.maxLives = 1e9
			local start = m.players[1].volts
			local early, half, clear = 0, 0, 0
			local clearedWaves = 0
			for _ = 1, 20 * 400 do
				if m.sim:canStartNextWave() and m.sim.wave < 8 then
					local bonus = m:earlyBonus()
					local wasRunning = m.sim.state == "running" and #m.sim.enemies > 0
					if m:startWave(1) and wasRunning then
						early += bonus
					end
				end
				for _, e in m:tick(1 / 20) do
					if e.type == "waveHalf" then
						half += e.bonus
					elseif e.type == "waveCleared" then
						clear += e.bonus
						clearedWaves += e.cleared or 1
					end
				end
				if clearedWaves >= 8 then
					break
				end
			end
			local expected = 0
			for w = 1, clearedWaves do
				expected += Waves.generate("normal", w).clearBonus
			end
			expect(clearedWaves >= 8).to.equal(true)
			expect(early > 0).to.equal(true) -- 실제로 웨이브가 겹쳤다
			expect(half + clear).to.equal(expected)
			-- 유닛이 없으니 처치 볼트는 0: 늘어난 볼트 = 보너스뿐
			expect(m.players[1].volts - start).to.equal(expected + early)
		end)
	end)

	describe("Bounded fx traffic", function()
		it("a 300-enemy, 60-unit fight never sends an fx batch above the caps", function()
			local m = Bench.setup(300, 60)
			local batch = FxBatch.new()
			local biggest = 0
			for i = 1, 200 do
				batch:absorb(m:tick(1 / 20))
				if i % 2 == 0 then
					local p = batch:flush()
					if p then
						expect(FxBatch.isValid(p)).to.equal(true)
						local size = #(p.f or {}) + #(p.k or {}) * 4
						biggest = math.max(biggest, size)
					end
				end
			end
			expect(biggest <= FxBatch.MAX_FIRED + FxBatch.MAX_KILLS * 4).to.equal(true)
		end)
		it("simulation with fx events stays inside the tick budget (200 enemies + 40 units < 5ms)", function()
			local m = Bench.setup(200, 40)
			local batch = FxBatch.new()
			local t0 = os.clock()
			for _ = 1, 60 do
				batch:absorb(m:tick(1 / 20))
				batch:flush()
			end
			local avg = (os.clock() - t0) / 60 * 1000
			expect(avg < 5).to.equal(true)
		end)
	end)

	describe("Client instance budget (fake instances)", function()
		local function publicProfile()
			local now = 1_760_000_000
			local d = Profile.default(now)
			Quests.refresh(d, now, 77)
			local p = Profile.public(d)
			p.daily.canClaim, p.daily.nextStreak = false, 1
			p.slotCount, p.premium, p.passes = 4, false, {}
			return p
		end
		local function count(inst)
			return #inst:GetDescendants()
		end
		local function unit(level, glow)
			return {
				id = 1,
				ownerId = 77,
				defId = "kick_drummer",
				evolved = level >= 5,
				level = level,
				x = 380,
				z = 0,
				targeting = if level % 2 == 0 then "first" else "last",
				range = 14,
				glow = glow,
			}
		end
		it("upgrades, retargets and evolution update the unit model in place", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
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
			h:serverFire(
				"Snapshot",
				SnapshotCodec.encode(
					MatchFactory.create("neon_avenue", "normal", { { userId = 77, loadout = {} } }),
					h.time
				),
				600
			)
			h:advance(0.2)
			h:serverFire("MatchEvent", { type = "units", units = { unit(1, Color3.new(1, 0, 0)) } })
			h:advance(0.1)
			local folder = h.ctx:client("Controllers/UnitRenderer").folder()
			local model = folder:FindFirstChild("Unit1")
			local base = count(folder)
			for level = 2, 5 do
				h:serverFire("MatchEvent", { type = "units", units = { unit(level, Color3.new(0, 1, 0)) } })
				h:advance(0.1)
				expect(folder:FindFirstChild("Unit1")).to.equal(model) -- 같은 모델
				expect(count(folder)).to.equal(base)
			end
			expect(model.Body.Shape).to.equal(h.Enum.PartType.Ball) -- 진화형은 구
			expect(string.find(model:FindFirstChild("Level", true).Text, "Lv.5", 1, true) ~= nil).to.equal(
				true
			)
			h:assertNoErrors()
		end)
		it("a burst of 50 notifications reuses at most 5 toast labels", function()
			local h = ClientHarness.new()
			h:boot(publicProfile())
			for i = 1, 50 do
				h:serverFire("Notify", "hud.gems", { n = i })
			end
			h:advance(0.1)
			expect(h.ctx:client("Controllers/Toast").count() <= 5).to.equal(true)
			h:advance(4)
			h:assertNoErrors()
		end)
	end)
end
