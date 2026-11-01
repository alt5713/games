-- Quality Phase 7: DataStore 안전 — 버전 v4(항해 배지·복귀 안내·언어·이전 접속 시각) 이전, 손상 데이터 복구,
-- SessionStore(UpdateAsync 세션 잠금·재시도·지터)와의 왕복. 저장 레코드·잡 id·시각은 모두 예시 데이터.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Milestones = require(Game.Milestones)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Progression = require(Game.Config.Progression)
	local Tuning = require(Game.Config.Tuning)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local function makeStore(ds, jobId, options)
		local opts = {
			store = ds,
			jobId = jobId,
			now = function()
				return 0
			end,
			wait = function() end,
			loadAttempts = 3,
		}
		for k, v in options or {} do
			opts[k] = v
		end
		return SessionStore.new(opts)
	end

	local function load(store, key)
		return SessionStore.load(store, key or "p1", ProfileTemplate.new, ProfileMigrations.prepare)
	end

	local function expectV4(p)
		expect(p.version).to.equal(ProfileTemplate.VERSION)
		expect(ProfileTemplate.VERSION).to.equal(4)
		expect(type(p.milestones.done)).to.equal("table")
		expect(type(p.welcome.lastShownDay)).to.equal("number")
		expect(p.settings.language == "" or p.settings.language == "ko" or p.settings.language == "en").to.equal(
			true
		)
		expect(type(p.sessions.previousAt)).to.equal("number")
		expect(p.sessions.previousAt >= 0).to.equal(true)
	end

	-- 옛 버전 모양으로 되돌린 레코드(v3 이전 필드가 없는 상태)
	local function oldRecord(version)
		local p = ProfileTemplate.new() :: any
		p.version = version
		p.milestones, p.welcome, p.settings = nil, nil, nil
		p.sessions.previousAt = nil
		if version < 3 then
			p.onboarding, p.invites = nil, nil
			p.cosmetics.unlocked = nil
		end
		if version < 2 then
			p.sessions, p.raid = nil, nil
		end
		if version < 1 then
			p.version = nil
		end
		return p
	end

	describe("Version chain to v4", function()
		it("every older version (v0, v1, v2, v3) walks to v4 with valid new fields", function()
			for _, version in { 0, 1, 2, 3 } do
				local p = ProfileMigrations.prepare(oldRecord(version))
				expectV4(p)
			end
		end)

		it("has a migration step for every version below the current one", function()
			-- v0 레코드가 끝까지 가면 모든 단계가 있다는 뜻(빠진 단계가 있으면 엔진이 오류)
			local ok = pcall(function()
				ProfileMigrations.prepare(oldRecord(0))
			end)
			expect(ok).to.equal(true)
		end)

		it("a v3 veteran keeps everything and does not get a burst of badge credits", function()
			local old = oldRecord(3)
			old.tutorial = { step = 8, done = true, progress = 0 }
			old.stats.mined = 2000
			old.stats.collected = 6000
			old.stats.sold = 6000
			old.totalEarned = 90000
			old.credits = 777
			old.sessions.lastAt = H.NOW - 2 * 86400
			local p = ProfileMigrations.prepare(old)
			expect(p.credits).to.equal(777)
			expect(p.sessions.previousAt).to.equal(H.NOW - 2 * 86400)
			-- 이미 달성한 배지는 받음 표시 → 다음 claim 은 아직 못 이룬 것만(없으면 0개)
			local before = p.credits
			for _, grant in Actions.claimMilestones(p) do
				expect(Milestones.progress(p, grant.kind) >= grant.target).to.equal(true)
			end
			expect(p.credits - before <= 200).to.equal(true)
		end)

		it("refuses data saved by a newer server (no overwrite after a rollback)", function()
			local p = ProfileTemplate.new() :: any
			p.version = ProfileTemplate.VERSION + 1
			expect(function()
				ProfileMigrations.prepare(p)
			end).to.throw()
		end)

		it("prepare is idempotent (loading twice changes nothing)", function()
			local once = ProfileMigrations.prepare(oldRecord(2))
			local copy = ProfileTemplate.copy(once)
			local twice = ProfileMigrations.prepare(copy)
			expect(twice.version).to.equal(once.version)
			expect(twice.settings.language).to.equal(once.settings.language)
			expect(twice.welcome.lastShownDay).to.equal(once.welcome.lastShownDay)
			local n1, n2 = 0, 0
			for _ in once.milestones.done do
				n1 += 1
			end
			for _ in twice.milestones.done do
				n2 += 1
			end
			expect(n2).to.equal(n1)
		end)
	end)

	describe("Corrupted v4 fields are repaired instead of bricking the account", function()
		it("wrong types and NaN in the new fields go back to defaults", function()
			local p = ProfileTemplate.new() :: any
			p.milestones = "oops"
			p.welcome = { lastShownDay = 0 / 0 }
			p.settings = 5
			p.sessions.previousAt = 0 / 0
			local fixed = ProfileMigrations.prepare(p)
			expectV4(fixed)
			expect(fixed.welcome.lastShownDay).to.equal(-1)
			expect(fixed.settings.language).to.equal("")
			expect(fixed.sessions.previousAt).to.equal(0)
		end)

		it("unknown badge ids, non-true values and unknown languages are dropped", function()
			local p = ProfileTemplate.new() :: any
			local real = Progression.MILESTONES[1].id
			p.milestones.done = { [real] = true, ghost_99 = true, [Progression.MILESTONES[2].id] = "yes" }
			p.settings.language = "fr"
			local fixed = ProfileMigrations.prepare(p)
			expect(fixed.milestones.done[real]).to.equal(true)
			expect(fixed.milestones.done.ghost_99).to.equal(nil)
			expect(fixed.milestones.done[Progression.MILESTONES[2].id]).to.equal(nil)
			expect(fixed.settings.language).to.equal("")
		end)

		it("a negative previous visit time is clamped", function()
			local p = ProfileTemplate.new() :: any
			p.sessions.previousAt = -50
			expect(ProfileMigrations.prepare(p).sessions.previousAt).to.equal(0)
		end)

		it("the badge table can never grow past the badge list (save size stays small)", function()
			local p = ProfileTemplate.new() :: any
			for i = 1, 500 do
				p.milestones.done["junk_" .. i] = true
			end
			for _, m in Progression.MILESTONES do
				p.milestones.done[m.id] = true
			end
			local fixed = ProfileMigrations.prepare(p)
			local n = 0
			for _ in fixed.milestones.done do
				n += 1
			end
			expect(n).to.equal(#Progression.MILESTONES)
		end)
	end)

	describe("Session store round trip with v4 fields", function()
		it("saves badges, language and the welcome day and loads them back", function()
			local ds = MockDataStore.new()
			local store = makeStore(ds, "A")
			local session = load(store)
			local p = session.data
			Actions.skipTutorial(p)
			p.stats.mined = 60
			Actions.claimMilestones(p)
			Actions.setLanguage(p, "en")
			p.welcome.lastShownDay = 20000
			Actions.beginSession(p, H.NOW - 86400)
			Actions.beginSession(p, H.NOW)
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.p1.data.version).to.equal(ProfileTemplate.VERSION)

			local again = load(makeStore(ds, "B")).data
			expect(again.settings.language).to.equal("en")
			expect(again.welcome.lastShownDay).to.equal(20000)
			expect(again.sessions.previousAt).to.equal(H.NOW - 86400)
			expect(again.milestones.done[Progression.MILESTONES[1].id]).to.equal(true)
		end)

		it("a stored v3 record is upgraded on load and saved back as v4", function()
			local ds = MockDataStore.new()
			ds.data.p2 = { data = oldRecord(3), meta = { createdAt = 0, saveCount = 1 } }
			local store = makeStore(ds, "A")
			local session = SessionStore.load(store, "p2", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session.data.version).to.equal(4)
			SessionStore.save(store, session, true)
			expect(ds.data.p2.data.version).to.equal(4)
			expect(ds.data.p2.data.settings.language).to.equal("")
		end)

		it("load and save retry transient failures, with jitter added to the waits", function()
			local ds = MockDataStore.new()
			local waits = {}
			local store = makeStore(ds, "A", {
				retryDelay = 2,
				wait = function(seconds)
					table.insert(waits, seconds)
				end,
				jitter = function()
					return 0.5
				end,
			})
			ds:failNext(2)
			local session = load(store, "p3")
			expect(session).to.be.ok()
			expect(waits[1]).to.equal(2 * 1 + 1) -- retryDelay × 시도 + retryDelay × 0.5
			ds:failNext(1)
			expect(SessionStore.save(store, session, true)).to.equal(true)
		end)

		it("a second server waits for the lock and takes it over only after the force window", function()
			local ds = MockDataStore.new()
			local a = makeStore(ds, "A")
			local first = load(a, "p4")
			first.data.credits = 50
			SessionStore.save(a, first, false) -- 잠금 유지(서버 A 가 아직 살아 있음)
			local b = makeStore(ds, "B", { loadAttempts = 2, forceLoadAfter = 5 })
			local blocked, reason = load(b, "p4")
			expect(blocked).to.equal(nil)
			expect(reason).to.equal("locked")
			local c = makeStore(ds, "C", { loadAttempts = 7, forceLoadAfter = 5 })
			local taken = load(c, "p4")
			expect(taken).to.be.ok()
			expect(taken.data.credits).to.equal(50)
			-- 옛 서버 A 의 늦은 저장은 무시된다(새 주인 C 의 데이터를 덮지 않음)
			first.data.credits = 1
			SessionStore.save(a, first, true)
			expect(ds.data.p4.data.credits).to.equal(50)
		end)

		it("keeps the store name fixed for launch (StarRouteProfiles_v1)", function()
			expect(Tuning.PROFILE_STORE).to.equal("StarRouteProfiles_v1")
		end)
	end)
end
