-- Quality Phase 7: DataStore 안전 — v3 마이그레이션(v0/v1/v2 → v3), 손상된 새 필드 복구, 새 버전 거부,
-- 재시도 지터, 실제 저장 계층(SessionStore + MockDataStore)으로 새 필드 왕복. 수치는 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local Game = ReplicatedStorage.Shared.Game
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local Progression = require(Game.Config.Progression)
	local Actions = require(Game.Actions)

	local NOW = 1800000000

	-- v2 저장 모양(이번 변경 직전)
	local function v2Profile()
		local p = ProfileTemplate.new() :: any
		p.version = 2
		p.milestones = nil
		p.welcome = nil
		p.settings = nil
		p.stats.sales = nil
		p.sessions.previousAt = nil
		p.sessions.lastAt = NOW - 86400
		p.sessions.count = 4
		return p
	end

	describe("Profile v3 migration", function()
		it("is version 3 now", function()
			expect(ProfileTemplate.VERSION).to.equal(3)
		end)

		it("v2 → v3 adds the new fields and keeps everything else", function()
			local p = v2Profile()
			p.credits = 777
			p.totalEarned = 4321
			p.ships.owned.bunny = true
			local migrated = ProfileMigrations.prepare(p) :: any
			expect(migrated.version).to.equal(3)
			expect(migrated.credits).to.equal(777)
			expect(migrated.totalEarned).to.equal(4321)
			expect(migrated.ships.owned.bunny).to.equal(true)
			expect(migrated.stats.sales).to.equal(0)
			expect(migrated.sessions.previousAt).to.equal(NOW - 86400)
			expect(migrated.welcome.lastDay).to.equal(-1)
			expect(migrated.settings.language).to.equal("")
			expect(type(migrated.milestones.done)).to.equal("table")
		end)

		it("marks badges an old player already passed as done without paying them all at once", function()
			local p = v2Profile()
			p.stats.collected = 1000
			p.totalEarned = 5000
			p.credits = 10
			p.discovery = { stardust = 1, shiny_dust = 1, scrap_can = 1 }
			p.upgrades = { radius = 5, capacity = 5, power = 5 }
			local migrated = ProfileMigrations.prepare(p) :: any
			expect(migrated.credits).to.equal(10) -- 소급 지급 없음
			expect(migrated.milestones.done.collect_25).to.equal(true)
			expect(migrated.milestones.done.earn_300).to.equal(true)
			expect(migrated.milestones.done.discover_3).to.equal(true)
			expect(migrated.milestones.done.upgrades_15).to.equal(true)
			expect(migrated.milestones.done.upgrades_16).to.equal(nil)
			-- 판매 횟수는 예전에 안 셌으니 판매 배지는 하나도 받은 것으로 치지 않는다
			for _, m in Progression.MILESTONES do
				if m.kind == "sales" then
					expect(migrated.milestones.done[m.id]).to.equal(nil)
				end
			end
			-- 이전 직후 배지를 받아도 한꺼번에 쏟아지지 않는다(이미 넘은 것은 done)
			expect(#Actions.claimMilestones(migrated)).to.equal(0)
		end)

		it("v1 and version-less data migrate all the way to v3", function()
			for _, version in { 1, 0 } do
				local p = v2Profile()
				p.version = if version == 0 then nil else version
				p.onboarding = nil
				p.sessions = nil
				local migrated = ProfileMigrations.prepare(p) :: any
				expect(migrated.version).to.equal(3)
				expect(migrated.sessions.previousAt).to.equal(0)
				expect(migrated.settings.language).to.equal("")
				expect(migrated.onboarding).to.be.ok()
			end
		end)

		it("refuses v4 data from a newer server (no overwrite after a rollback)", function()
			local p = ProfileTemplate.new() :: any
			p.version = 4
			expect(function()
				ProfileMigrations.prepare(p)
			end).to.throw()
		end)
	end)

	describe("Corrupted v3 fields are repaired instead of bricking the account", function()
		it("wrong types and NaN in the new fields go back to defaults", function()
			local p = ProfileTemplate.new() :: any
			p.milestones = "oops"
			p.welcome = { lastDay = 0 / 0 }
			p.settings = 5
			p.stats.sales = 0 / 0
			p.sessions.previousAt = "yesterday"
			local migrated = ProfileMigrations.prepare(p) :: any
			expect(type(migrated.milestones.done)).to.equal("table")
			expect(migrated.welcome.lastDay).to.equal(-1)
			expect(migrated.settings.language).to.equal("")
			expect(migrated.stats.sales).to.equal(0)
			expect(migrated.sessions.previousAt).to.equal(0)
			local repaired = table.concat(ProfileMigrations.lastRepaired, ",")
			expect(repaired:find("milestones") ~= nil).to.equal(true)
			expect(repaired:find("settings") ~= nil).to.equal(true)
		end)

		it("negative or fractional counters become whole numbers ≥ 0", function()
			local p = ProfileTemplate.new() :: any
			p.stats.collected = -50
			p.stats.sales = 3.7
			p.sessions.count = -1
			p.welcome.lastDay = -99
			local migrated = ProfileMigrations.prepare(p) :: any
			expect(migrated.stats.collected).to.equal(0)
			expect(migrated.stats.sales).to.equal(3)
			expect(migrated.sessions.count).to.equal(0)
			expect(migrated.welcome.lastDay).to.equal(-1)
		end)

		it("only true values count as received badges", function()
			local p = ProfileTemplate.new() :: any
			p.milestones.done = { collect_25 = "yes", collect_33 = true, sales_2 = 1 }
			local migrated = ProfileMigrations.prepare(p) :: any
			expect(migrated.milestones.done.collect_25).to.equal(nil)
			expect(migrated.milestones.done.collect_33).to.equal(true)
			expect(migrated.milestones.done.sales_2).to.equal(nil)
		end)
	end)

	describe("Save layer with the new fields", function()
		local function makeStore(ds, jobId, extra)
			local options = {
				store = ds,
				jobId = jobId,
				now = function()
					return NOW
				end,
				loadAttempts = 3,
			}
			for k, v in extra or {} do
				options[k] = v
			end
			return SessionStore.new(options)
		end

		it("round-trips badges, language, welcome day and previous visit", function()
			local ds = MockDataStore.new()
			local store = makeStore(ds, "A")
			local session =
				SessionStore.load(store, "p1", ProfileTemplate.new, ProfileMigrations.prepare) :: any
			local p = session.data
			p.stats.collected = 30
			Actions.claimMilestones(p)
			Actions.setLanguage(p, "en")
			p.welcome.lastDay = 123
			Actions.beginSession(p, NOW - 10)
			Actions.beginSession(p, NOW)
			expect(SessionStore.save(store, session, true)).to.equal(true)
			local again = SessionStore.load(
				makeStore(ds, "B"),
				"p1",
				ProfileTemplate.new,
				ProfileMigrations.prepare
			) :: any
			expect(again.data.milestones.done.collect_25).to.equal(true)
			expect(again.data.settings.language).to.equal("en")
			expect(again.data.welcome.lastDay).to.equal(123)
			expect(again.data.sessions.previousAt).to.equal(NOW - 10)
			expect(again.data.version).to.equal(3)
		end)

		it("an old v2 record in the store loads as v3 and is saved back as v3", function()
			local ds = MockDataStore.new()
			ds.data.p2 = { data = v2Profile(), meta = { createdAt = 0, saveCount = 1 } }
			local store = makeStore(ds, "A")
			local session =
				SessionStore.load(store, "p2", ProfileTemplate.new, ProfileMigrations.prepare) :: any
			expect(session.data.version).to.equal(3)
			SessionStore.save(store, session, true)
			expect(ds.data.p2.data.version).to.equal(3)
			expect(ds.data.p2.data.settings.language).to.equal("")
		end)

		it("adds optional jitter to retry waits (servers do not retry in lockstep)", function()
			local waits = {}
			local failing = {
				UpdateAsync = function()
					error("DataStore down")
				end,
			}
			local store = makeStore(failing, "A", {
				retryDelay = 2,
				saveAttempts = 3,
				wait = function(seconds)
					table.insert(waits, seconds)
				end,
				jitter = function()
					return 0.5
				end,
			})
			local session =
				{ key = "k", sessionId = "s", data = {}, active = true, lost = false, loadedAt = 0 }
			expect(SessionStore.save(store, session :: any)).to.equal(false)
			-- 저장 재시도: attempt + retryDelay × 0.5
			expect(waits[1]).to.equal(1 + 1)
			expect(waits[2]).to.equal(2 + 1)
		end)

		it("without jitter the waits are exactly as before (engine compatibility)", function()
			local waits = {}
			local failing = {
				UpdateAsync = function()
					error("DataStore down")
				end,
			}
			local store = makeStore(failing, "A", {
				retryDelay = 2,
				loadAttempts = 3,
				wait = function(seconds)
					table.insert(waits, seconds)
				end,
			})
			local session, reason = SessionStore.load(store, "k", ProfileTemplate.new)
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
			expect(waits[1]).to.equal(2)
			expect(waits[2]).to.equal(4)
		end)

		it("a broken jitter function never breaks saving", function()
			local store = makeStore(MockDataStore.new(), "A", {
				jitter = function()
					error("bad rng")
				end,
			})
			local session = SessionStore.load(store, "k", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session).to.be.ok()
		end)

		it("a fully played profile stays far below the DataStore size limit", function()
			local p = ProfileTemplate.new() :: any
			for _, m in Progression.MILESTONES do
				p.milestones.done[m.id] = true
			end
			for i = 1, 100 do
				table.insert(p.receipts, ("purchase-%08d-%s"):format(i, string.rep("x", 24)))
			end
			local function size(value: any): number
				if type(value) == "table" then
					local total = 2
					for k, v in value do
						total += size(k) + size(v) + 2
					end
					return total
				end
				return #tostring(value) + 2
			end
			-- Roblox 키당 한도 4MB. 넉넉히 50KB 아래
			expect(size(p) < 50 * 1024).to.equal(true)
		end)
	end)
end
