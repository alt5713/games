return function()
	-- Phase 7 DataStore 안전: v5 마이그레이션, 손상 데이터 정리(sanitize), 손상 레코드 복구, 저장 직전 정리, 재시도
	local ctx = Loader.new()
	local Profile = ctx:shared("Meta/Profile")
	local UnitDefs = ctx:shared("Units/UnitDefs")
	local Cosmetics = ctx:shared("Meta/Cosmetics")
	local Rng = ctx:shared("Util/Rng")
	local NOW = 1_760_000_000

	-- 이전 품질 작업 전(v4) 저장본 예시
	local function v4Fixture()
		return {
			version = 4,
			gems = 1234,
			summonTickets = 2,
			reviveTokens = 1,
			units = {
				u1 = { defId = "kick_drummer", evolved = true, obtainedAt = 10 },
				u2 = { defId = "hihat_sprite", evolved = false, obtainedAt = 10 },
				u7 = { defId = "prism_diva", evolved = false, obtainedAt = 99 },
			},
			nextUid = 8,
			loadout = { "u1", "u7" },
			pity = 12,
			stats = { kills = 900, waves = 80, wins = 3, matches = 5, playSeconds = 3600, bestEndless = 22 },
			quests = { day = 0, list = {} },
			daily = { lastDay = 20300, streak = 4 },
			purchaseHistory = { "a", "b" },
			settings = { lang = "en", reducedMotion = true, textScale = 1.2 },
			createdAt = 5,
			tutorial = { step = 3, done = true },
			sessions = { count = 9, lastDay = 20300, totalSeconds = 4000 },
			cosmetics = {
				owned = { glow_cyan = true, glow_magenta = true },
				equipped = { unitGlow = "glow_magenta" },
			},
			invites = { referredBy = 0, count = 1, credited = { 55 } },
			charges = { confetti = 3 },
			presets = { { "u1", "u2" } },
		}
	end

	local function assertValid(d)
		expect(d.version).to.equal(Profile.VERSION)
		for _, k in { "gems", "summonTickets", "reviveTokens", "pity", "nextUid" } do
			local v = d[k]
			expect(type(v) == "number" and v == v and v >= 0 and v == math.floor(v)).to.equal(true)
		end
		local n = 0
		for uid, u in d.units do
			n += 1
			expect(type(uid)).to.equal("string")
			expect(UnitDefs.byId[u.defId] ~= nil).to.equal(true)
			expect(type(u.evolved)).to.equal("boolean")
		end
		expect(n >= 1).to.equal(true)
		expect(#d.loadout <= 4).to.equal(true)
		local seen = {}
		for _, uid in d.loadout do
			expect(d.units[uid] ~= nil).to.equal(true)
			expect(seen[uid]).to.equal(nil)
			seen[uid] = true
		end
		for id in d.cosmetics.owned do
			expect(Cosmetics.byId[id] ~= nil).to.equal(true)
		end
		for kind, id in d.cosmetics.equipped do
			expect(d.cosmetics.owned[id]).to.equal(true)
			expect(Cosmetics.byId[id].kind).to.equal(kind)
		end
		expect(table.find(Profile.TEXT_SCALES, d.settings.textScale) ~= nil).to.equal(true)
		expect(type(d.settings.sfx)).to.equal("boolean")
		expect(type(d.sessions.lastSeenAt)).to.equal("number")
	end

	describe("Schema v5", function()
		it("migrates a v4 profile to v5 without touching existing progress", function()
			local d = Profile.migrate(v4Fixture(), NOW)
			expect(Profile.VERSION).to.equal(5)
			expect(d.version).to.equal(5)
			expect(d.settings.sfx).to.equal(true)
			expect(d.sessions.lastSeenAt).to.equal(NOW) -- 마이그레이션 직후 복귀 창이 뜨지 않도록
			expect(d.gems).to.equal(1234)
			expect(d.units.u7.defId).to.equal("prism_diva")
			expect(d.loadout[2]).to.equal("u7")
			expect(d.settings.lang).to.equal("en")
			expect(d.cosmetics.equipped.unitGlow).to.equal("glow_magenta")
			expect(d.presets[1][2]).to.equal("u2")
			assertValid(d)
		end)
		it("migrates the oldest (v1, no version field) profile all the way to v5", function()
			local d = Profile.migrate(
				{ gems = 50, units = { u1 = { defId = "kick_drummer", evolved = false } } },
				NOW
			)
			expect(d.version).to.equal(5)
			expect(d.gems).to.equal(50)
			assertValid(d)
		end)
		it("still refuses data from a newer server version", function()
			expect(Profile.isNewer({ version = 6 })).to.equal(true)
			expect(Profile.isNewer({ version = 5 })).to.equal(false)
		end)
		it("every version step has a migration", function()
			for v = 1, Profile.VERSION - 1 do
				expect(type(Profile.MIGRATIONS[v])).to.equal("function")
			end
		end)
	end)

	describe("Corrupt profile data", function()
		it("repairs wrong types, NaN, negatives and broken references", function()
			local d = v4Fixture()
			d.gems = 0 / 0
			d.summonTickets = -4
			d.reviveTokens = 2.7
			d.pity = "lots"
			d.units.u2 = "oops"
			d.units.u9 = { defId = "not_a_unit", evolved = false }
			d.units[5] = { defId = "kick_drummer" }
			d.loadout = { "u1", "u1", "u404", "u7", "u1", 3 }
			d.presets = { { "u1", "nope" }, "bad" }
			d.presets[9] = { "u1" }
			d.purchaseHistory = { "ok", 5, {}, string.rep("x", 200) }
			d.cosmetics.owned.fake_glow = true
			d.cosmetics.owned.glow_ice = "yes"
			d.cosmetics.equipped.trail = "glow_magenta" -- 종류가 다름
			d.settings.textScale = 50
			d.settings.lang = "fr"
			d.tutorial.step = 99
			d.stats.kills = -5
			d.quests = { day = 3, list = { { id = 1 } } }
			d.nextUid = 2 -- u7 이 있는데 다음 uid 가 2 → 충돌 위험
			local m = Profile.migrate(d, NOW)
			assertValid(m)
			expect(m.gems).to.equal(0) -- 손상으로 무료 재화를 만들지 않는다
			expect(m.summonTickets).to.equal(0)
			expect(m.reviveTokens).to.equal(2)
			expect(m.units.u2).to.equal(nil)
			expect(m.units.u9).to.equal(nil)
			expect(table.concat(m.loadout, ",")).to.equal("u1,u7")
			expect(#m.presets[1]).to.equal(1)
			expect(m.presets[9]).to.equal(nil)
			expect(table.concat(m.purchaseHistory, ",")).to.equal("ok")
			expect(m.cosmetics.owned.fake_glow).to.equal(nil)
			expect(m.cosmetics.owned.glow_ice).to.equal(nil)
			expect(m.cosmetics.equipped.trail).to.equal(nil)
			expect(m.settings.textScale).to.equal(1)
			expect(m.settings.lang).to.equal(nil)
			expect(m.tutorial.step).to.equal(3)
			expect(m.stats.kills).to.equal(0)
			expect(#m.quests.list).to.equal(0)
			expect(m.nextUid).to.equal(8)
			-- 다시 정리해도 바뀌는 것이 없다 (멱등)
			expect(Profile.sanitize(m)).to.equal(0)
		end)
		it("replaces whole sections that are not tables", function()
			local d = v4Fixture()
			d.units = 5
			d.settings = "x"
			d.cosmetics = false
			d.stats = nil
			local m = Profile.migrate(d, NOW)
			assertValid(m)
			expect(m.units.u1.defId).to.equal("kick_drummer") -- 기본 유닛
		end)
		it("survives 300 random garbage profiles (never errors, always valid, idempotent)", function()
			local rng = Rng.new(4242)
			local garbage = { 0 / 0, math.huge, -1, 1.5, "s", true, {}, { 1, 2 }, { defId = 3 }, false }
			local keys = {
				"gems",
				"units",
				"loadout",
				"settings",
				"cosmetics",
				"stats",
				"presets",
				"quests",
				"tutorial",
				"daily",
				"purchaseHistory",
				"nextUid",
				"sessions",
				"charges",
			}
			for _ = 1, 300 do
				local d = v4Fixture()
				for _ = 1, rng:int(1, 6) do
					d[keys[rng:int(1, #keys)]] = garbage[rng:int(1, #garbage)]
				end
				if rng:next() < 0.3 and type(d.units) == "table" then
					d.units.u1 = garbage[rng:int(1, #garbage)]
				end
				local ok, m = pcall(Profile.migrate, d, NOW)
				if not ok then
					error(tostring(m))
				end
				assertValid(m)
				expect(Profile.sanitize(m)).to.equal(0)
			end
		end)
	end)

	describe("DataService with corrupt records", function()
		local function service(ds)
			local c = Loader.new()
			local DataService = c:server("Services/DataService")
			local clock = Mocks.Clock.new(NOW)
			return DataService.new({
				dataStoreService = ds,
				jobId = "job-a",
				now = clock.now,
				wait = function() end,
			}),
				DataService
		end

		it("starts fresh when the stored record is not a table, keeping a trace of the original", function()
			local ds = Mocks.DataStoreService.new()
			ds:GetDataStore("NBT_Profiles_v1").data["u_77"] = "garbled-bytes"
			local data = service(ds)
			local d, err = data:load(77)
			expect(err).to.equal(nil)
			assertValid(d)
			expect(data.stats.corrupt).to.equal(1)
			local rec = ds:GetDataStore("NBT_Profiles_v1").data["u_77"]
			expect(rec.corrupt.kind).to.equal("string")
			expect(rec.corrupt.raw).to.equal("garbled-bytes")
		end)

		it("starts fresh when record.data is not a table but still respects another server's lock", function()
			local ds = Mocks.DataStoreService.new()
			local store = ds:GetDataStore("NBT_Profiles_v1")
			store.data["u_78"] = { data = 42, lock = nil }
			local data = service(ds)
			local d = data:load(78)
			assertValid(d)
			-- 다른 서버가 방금 잡은 락 + 손상 데이터 → 락은 지켜서 로드 거부
			store.data["u_79"] = { data = "x", lock = { jobId = "job-b", session = "job-b#1", time = NOW } }
			local d2, err2 = data:load(79)
			expect(d2).to.equal(nil)
			expect(err2).to.equal("session_locked")
		end)

		it(
			"sanitizes in-memory data right before saving (NaN from a bug never reaches the DataStore)",
			function()
				local ds = Mocks.DataStoreService.new()
				local data = service(ds)
				local d = data:load(80)
				d.gems = 0 / 0
				d.loadout = { "u1", "u1", "missing" }
				expect(data:save(80)).to.equal(true)
				local stored = ds:GetDataStore("NBT_Profiles_v1").data["u_80"].data
				expect(stored.gems).to.equal(0)
				expect(#stored.loadout).to.equal(1)
				expect(data.stats.repaired >= 2).to.equal(true)
			end
		)

		it("retries transient DataStore failures on load and save", function()
			local ds = Mocks.DataStoreService.new()
			local data = service(ds)
			ds.failNext = 2
			local d, err = data:load(81)
			expect(err).to.equal(nil)
			expect(d).to.be.ok()
			ds.failNext = 2
			d.gems = 999
			expect(data:save(81)).to.equal(true)
			expect(ds:GetDataStore("NBT_Profiles_v1").data["u_81"].data.gems).to.equal(999)
			expect(data.stats.retries >= 4).to.equal(true)
		end)

		it("a v4 record in the store is upgraded to v5 on load and saved back as v5", function()
			local ds = Mocks.DataStoreService.new()
			ds:GetDataStore("NBT_Profiles_v1").data["u_82"] = { data = v4Fixture(), lock = nil }
			local data = service(ds)
			local d = data:load(82)
			expect(d.version).to.equal(5)
			data:release(82)
			local rec = ds:GetDataStore("NBT_Profiles_v1").data["u_82"]
			expect(rec.data.version).to.equal(5)
			expect(rec.lock).to.equal(nil)
			expect(rec.data.gems).to.equal(1234)
		end)
	end)
end
