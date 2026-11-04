--[[
	품질 Phase 7: 프로필 v3 마이그레이션 · 손상 데이터 · DataStore 요청 예산.
]]
return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local DailyQuests = require(Shared.Game.DailyQuests)
	local Snapshot = require(Shared.Game.Snapshot)
	local Hash = require(Shared.Engine.Util.Hash)
	local MockDataStore = require(script.Parent.mocks.MockDataStore)

	local NOW = 20000 * 86400 + 3600

	-- v2 시절 저장 모양(새 필드 없음)
	local function v2Profile()
		local p = ProfileTemplate.new() :: any
		p.version = 2
		p.skips = nil
		p.quests = nil
		p.login = nil
		p.unlocks = nil
		p.hints.tokens = 5
		p.skipTokens = 2
		p.invite.rewarded = true
		p.levels.t01_first_piece =
			{ stars = 3, bestTime = 4, bestMoves = 1, bestPieces = 1, clears = 2, skipped = false }
		return p
	end

	describe("profile v3 migration", function()
		it("current version is 3", function()
			expect(ProfileTemplate.VERSION).to.equal(3)
		end)

		it("v2 -> v3 adds skips, quests, login, unlocks and keeps everything else", function()
			local data = ProfileMigrations.prepare(v2Profile())
			expect(data.version).to.equal(3)
			expect(data.skips.freeUsed).to.equal(0)
			expect(data.login.days).to.equal(0)
			expect(#data.quests.keys).to.equal(0)
			expect(next(data.unlocks)).to.equal(nil)
			expect(data.hints.tokens).to.equal(5)
			expect(data.skipTokens).to.equal(2)
			expect(data.invite.rewarded).to.equal(true)
			expect(data.levels.t01_first_piece.stars).to.equal(3)
		end)

		it("is idempotent across save/load round trips", function()
			local once = ProfileMigrations.prepare(v2Profile())
			once.login.days = 4
			once.unlocks.sunset = true
			DailyQuests.record(once, NOW, "place", 3)
			local twice = ProfileMigrations.prepare(SessionStore.deepCopy(once))
			expect(twice.login.days).to.equal(4)
			expect(twice.unlocks.sunset).to.equal(true)
			expect(twice.quests.progress[1]).to.equal(once.quests.progress[1])
		end)

		it("the migration quest table matches the real quest pool", function()
			local count = 0
			for _, def in DailyQuests.POOL do
				expect(ProfileMigrations.QUEST_TARGETS[def.key]).to.equal(def.target)
				count += 1
			end
			for _ in ProfileMigrations.QUEST_TARGETS do
				count -= 1
			end
			expect(count).to.equal(0)
		end)

		it("v2 data migrates through SessionStore.load and is saved as v3", function()
			local ds = MockDataStore.new()
			ds.data.p = { data = v2Profile(), meta = { saveCount = 1 } }
			local store = SessionStore.new({
				store = ds,
				jobId = "A",
				now = function()
					return 10
				end,
			})
			local session = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session).to.be.ok()
			SessionStore.save(store, session, true)
			expect(ds.data.p.data.version).to.equal(3)
			expect(ds.data.p.data.login.days).to.equal(0)
		end)
	end)

	describe("corrupted v3 data is repaired, never trusted", function()
		it("bad numbers become safe values", function()
			local raw = ProfileTemplate.new() :: any
			raw.skips = { day = 0 / 0, freeUsed = -3 }
			raw.login = { lastDay = "yesterday", days = math.huge }
			local data = ProfileMigrations.prepare(raw)
			expect(data.skips.day).to.equal(-1)
			expect(data.skips.freeUsed).to.equal(0)
			expect(data.login.lastDay).to.equal(-1)
			expect(data.login.days).to.equal(0)
		end)

		it("inconsistent or unknown quests are reset; progress is clamped to the target", function()
			local raw = ProfileTemplate.new() :: any
			raw.quests =
				{ day = 1, keys = { "place10", "clear2" }, progress = { 1 }, claimed = { false, false } }
			expect(#ProfileMigrations.prepare(raw).quests.keys).to.equal(0)
			local raw2 = ProfileTemplate.new() :: any
			raw2.quests = { day = 1, keys = { "free_robux" }, progress = { 1 }, claimed = { false } }
			expect(#ProfileMigrations.prepare(raw2).quests.keys).to.equal(0)
			local raw3 = ProfileTemplate.new() :: any
			raw3.quests = { day = 1, keys = { "place10" }, progress = { 99999 }, claimed = { "yes" } }
			local data = ProfileMigrations.prepare(raw3)
			expect(data.quests.progress[1]).to.equal(10)
			expect(data.quests.claimed[1]).to.equal(false)
		end)

		it("a resume entry with a broken time or mode is dropped (no crash when reconnecting)", function()
			local Progress = require(Shared.Game.Progress)
			for _, bad in { { savedAt = "x" }, { savedAt = 0 / 0 }, { mode = 5 }, { day = math.huge } } do
				local raw = ProfileTemplate.new() :: any
				raw.resume = {
					levelId = "t01_first_piece",
					mode = "campaign",
					day = 1,
					items = {},
					moves = 1,
					elapsed = 1,
					hintsUsed = 0,
					savedAt = NOW,
				}
				for k, v in bad do
					raw.resume[k] = v
				end
				local data = ProfileMigrations.prepare(raw)
				-- 타입이 틀린 값은 기본값으로 바뀌고(fill), NaN·무한대는 판 전체를 버린다
				local r = data.resume
				local sane = type(r.savedAt) == "number" and r.savedAt == r.savedAt and r.day ~= math.huge
				expect(r.levelId == "" or sane).to.equal(true)
				expect(pcall(Progress.resumeFor, data, NOW)).to.equal(true)
			end
		end)

		it("unlocks keep only free login skins (paid / premium skins can't be injected)", function()
			local raw = ProfileTemplate.new() :: any
			raw.unlocks = { sunset = true, gold = true, aurora = true, glass = true, nope = true, [5] = true }
			local data = ProfileMigrations.prepare(raw)
			expect(data.unlocks.sunset).to.equal(true)
			expect(data.unlocks.gold).to.equal(nil)
			expect(data.unlocks.aurora).to.equal(nil)
			expect(data.unlocks.glass).to.equal(nil)
			expect(data.unlocks[5]).to.equal(nil)
		end)

		it("random garbage in every field never crashes load or the snapshot", function()
			local junk = { 0 / 0, -1, math.huge, "x", true, {}, { 1, "a" }, { a = 1 } }
			local template = ProfileTemplate.new()
			local rng = Hash.rng(1234)
			for _ = 1, 150 do
				local raw = ProfileTemplate.new() :: any
				for key in template do
					-- version 은 아래에서 따로: 코드보다 "새" 버전은 일부러 로드를 거부한다(롤백 서버 보호)
					if key ~= "version" and Hash.int(rng, 3) == 1 then
						raw[key] = SessionStore.deepCopy(junk[Hash.int(rng, #junk)]) -- DataStore(JSON) 값은 서로 공유되지 않는다
					end
				end
				local ok, data = pcall(ProfileMigrations.prepare, raw)
				expect(ok).to.equal(true)
				local built = pcall(Snapshot.build, data, { now = NOW, passes = {} })
				expect(built).to.equal(true)
			end
			local weird = ProfileTemplate.new() :: any
			weird.version = math.huge
			expect(pcall(ProfileMigrations.prepare, weird)).to.equal(false)
			weird.version = "3"
			expect(ProfileMigrations.prepare(weird).version).to.equal(3)
		end)
	end)

	describe("DataStore request budget", function()
		local function store(budget, waits)
			return SessionStore.new({
				store = MockDataStore.new(),
				jobId = "A",
				now = function()
					return 1
				end,
				wait = function(seconds)
					table.insert(waits, seconds)
				end,
				budget = budget,
				budgetWait = 2,
			})
		end

		it("autosave waits while the budget is empty, then saves", function()
			local waits = {}
			local left = { 0, 0, 5 }
			local s = store(function()
				return table.remove(left, 1) or 5
			end, waits)
			local session = SessionStore.load(s, "k", ProfileTemplate.new)
			expect(SessionStore.save(s, session, false)).to.equal(true)
			expect(#waits).to.equal(2)
		end)

		it("gives up waiting after budgetWait but still tries; release never waits", function()
			local waits = {}
			local s = store(function()
				return 0
			end, waits)
			local session = SessionStore.load(s, "k", ProfileTemplate.new)
			expect(SessionStore.save(s, session, false)).to.equal(true)
			expect(#waits).to.equal(4)
			local before = #waits
			expect(SessionStore.save(s, session, true)).to.equal(true)
			expect(#waits).to.equal(before)
		end)

		it("a broken budget function doesn't block saving", function()
			local waits = {}
			local s = store(function()
				error("no budget api")
			end, waits)
			local session = SessionStore.load(s, "k", ProfileTemplate.new)
			expect(SessionStore.save(s, session, false)).to.equal(true)
			expect(#waits).to.equal(0)
		end)
	end)
end
