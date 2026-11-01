return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local Leaderboard = require(ServerScriptService.Server.Engine.Leaderboard)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local Tuning = require(Shared.Game.Config.Tuning)
	local MockDataStore = require(script.Parent.mocks.MockDataStore)

	local function makeStore(ds, jobId, clock)
		return SessionStore.new({
			store = ds,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			retryDelay = 1,
			loadAttempts = 3,
			saveAttempts = 3,
		})
	end

	describe("DataStore saving (retry + session lock)", function()
		it("loads a fresh profile through migrations and saves it", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session =
				SessionStore.load(store, "player_1", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session).to.be.ok()
			session.data.slots[1].embers = 44
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.player_1.data.slots[1].embers).to.equal(44)
			expect(ds.data.player_1.meta.lock).to.equal(nil)
		end)

		it("retries a failing load and save", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			ds:failNext(2)
			local session = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session).to.be.ok()
			ds:failNext(2)
			expect(SessionStore.save(store, session, false)).to.equal(true)
		end)

		it("blocks a second server while the lock is fresh, then steals a stale lock", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local first = SessionStore.load(makeStore(ds, "A", clock), "p", ProfileTemplate.new)
			expect(first).to.be.ok()
			local second, reason = SessionStore.load(makeStore(ds, "B", clock), "p", ProfileTemplate.new)
			expect(second).to.equal(nil)
			expect(reason).to.equal("locked")
			clock.t += 31 * 60
			local third = SessionStore.load(makeStore(ds, "B", clock), "p", ProfileTemplate.new)
			expect(third).to.be.ok()
			expect(SessionStore.save(makeStore(ds, "A", clock), first, false)).to.equal(false)
			expect(first.lost).to.equal(true)
		end)

		it("refuses to load data written by a newer game version and releases the lock", function()
			local ds = MockDataStore.new()
			ds.data.p = { data = { version = ProfileTemplate.VERSION + 1 }, meta = { saveCount = 1 } }
			local clock = { t = 1000 }
			local session, reason = SessionStore.load(
				makeStore(ds, "A", clock),
				"p",
				ProfileTemplate.new,
				ProfileMigrations.prepare
			)
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
			expect(ds.data.p.meta.lock).to.equal(nil)
		end)
	end)

	describe("profile migrations", function()
		it("repairs broken numbers, unknown cosmetics and bad shadows", function()
			local data = ProfileMigrations.prepare({
				activeSlot = 9,
				slots = {
					{ level = 99, embers = -5, banked = 0 / 0, shadow = { amount = "x" } },
					{ level = 3, embers = 10, shadow = { amount = 40, x = 1, y = 2, z = 3, droppedAt = 5 } },
				},
				cosmetics = { owned = { ["cloak:dawn_cloak"] = true, ["cloak:fake"] = true }, cloak = "fake" },
				receipts = { "a", 5 },
			})
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.slots[1].level).to.equal(Tuning.MAX_LEVEL)
			expect(data.slots[1].embers).to.equal(0)
			expect(data.slots[1].banked).to.equal(0)
			expect(data.slots[1].shadow).to.equal(nil)
			expect(data.slots[2].shadow.amount).to.equal(40)
			expect(data.activeSlot).to.equal(2)
			expect(data.cosmetics.owned["cloak:dawn_cloak"]).to.equal(true)
			expect(data.cosmetics.owned["cloak:fake"]).to.equal(nil)
			expect(data.cosmetics.cloak).to.equal("default")
			expect(#data.receipts).to.equal(1)
		end)

		it("returns a day-old shadow to the bank while loading", function()
			local data = ProfileMigrations.prepare({
				slots = {
					{
						embers = 0,
						banked = 5,
						shadow = { amount = 40, x = 0, y = 0, z = 0, droppedAt = 100 },
					},
				},
			}, 100 + Tuning.SHADOW_RETURN_SECONDS + 1)
			expect(data.slots[1].shadow).to.equal(nil)
			expect(data.slots[1].banked).to.equal(45)
		end)

		it("an empty record becomes a valid default profile", function()
			local data = ProfileMigrations.prepare({})
			expect(#data.slots).to.equal(1)
			expect(data.cosmetics.weapon).to.equal("default")
			expect(data.records.dailyDay).to.equal(-1)
		end)
	end)

	describe("daily leaderboard (lower is better)", function()
		it("keeps the fastest time and sorts ascending", function()
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			Leaderboard.submit(board, 1, 900)
			Leaderboard.submit(board, 1, 1200)
			Leaderboard.submit(board, 2, 700)
			expect(ds.data["1"]).to.equal(900)
			local top = Leaderboard.top(board, 10)
			expect(top[1].userId).to.equal(2)
			expect(top[2].value).to.equal(900)
		end)
	end)
	describe(
		"quality phase 7: DataStore safety (backoff, sanitize before save, size cap, fuzzed and old saves)",
		function()
			local DailyQuests = require(Shared.Game.DailyQuests)
			local Hash = require(Shared.Engine.Util.Hash)
			local ProfileSchema = require(Shared.Game.Data.ProfileSchema)

			it("retry waits grow exponentially, are jittered and never exceed the cap", function()
				local previous = 0
				for attempt = 1, 4 do
					local mid = SessionStore.backoff(attempt, 1, 100, 0.5)
					expect(mid > previous).to.equal(true)
					previous = mid
				end
				expect(SessionStore.backoff(10, 2, 12, 1)).to.equal(12)
				expect(SessionStore.backoff(1, 2, 12, 0) < SessionStore.backoff(1, 2, 12, 1)).to.equal(true)
				expect(SessionStore.backoff(1, 2, 12, 0) >= 1.5 - 1e-9).to.equal(true)
				-- 실제 로드 재시도도 이 간격을 쓴다
				local ds = MockDataStore.new()
				local waits = {}
				local store = SessionStore.new({
					store = ds,
					jobId = "W",
					now = function()
						return 0
					end,
					wait = function(seconds)
						table.insert(waits, seconds)
					end,
					random = function()
						return 0.5
					end,
					retryDelay = 2,
					maxDelay = 5,
					loadAttempts = 4,
				})
				ds:failNext(3)
				expect(SessionStore.load(store, "k", ProfileTemplate.new, ProfileMigrations.prepare)).to.be.ok()
				expect(#waits).to.equal(3)
				expect(waits[1]).to.equal(2)
				expect(waits[2]).to.equal(4)
				expect(waits[3]).to.equal(5) -- 상한
			end)

			it("a NaN in memory does not break saving forever: the copy is cleaned before writing", function()
				local ds = MockDataStore.new({ strictJson = true })
				local clock = { t = 1000 }
				local raw = makeStore(ds, "A", clock)
				local session = SessionStore.load(raw, "p", ProfileTemplate.new, ProfileMigrations.prepare)
				session.data.slots[1].embers = 0 / 0
				expect(SessionStore.save(raw, session)).to.equal(false) -- 보정 없이: Roblox 처럼 인코딩 실패
				local safe = SessionStore.new({
					store = ds,
					jobId = "A",
					now = function()
						return clock.t
					end,
					beforeSave = function(data)
						return ProfileMigrations.prepare(data)
					end,
				})
				local s2 = SessionStore.load(safe, "p", ProfileTemplate.new, ProfileMigrations.prepare)
				expect(s2).to.be.ok()
				s2.data.slots[1].banked = math.huge
				s2.data.playSeconds = -math.huge
				expect(SessionStore.save(safe, s2)).to.equal(true)
				local stored = ds.data.p.data
				expect(stored.slots[1].banked).to.equal(0)
				expect(#ProfileSchema.problems(stored)).to.equal(0)
			end)

			it("refuses to write a value bigger than the DataStore limit (keeps the old save)", function()
				local ds = MockDataStore.new()
				local clock = { t = 1000 }
				local store = SessionStore.new({
					store = ds,
					jobId = "A",
					now = function()
						return clock.t
					end,
					measure = function(data)
						return #data.receipts * 1000
					end,
					maxBytes = 5000,
				})
				local session = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
				session.data.slots[1].embers = 7
				expect(SessionStore.save(store, session)).to.equal(true)
				for i = 1, 10 do
					table.insert(session.data.receipts, "R" .. i)
				end
				session.data.slots[1].embers = 99
				expect(SessionStore.save(store, session)).to.equal(false)
				expect(ds.data.p.data.slots[1].embers).to.equal(7)
				expect(SessionStore.save(store, session, true)).to.equal(false)
				expect(session.active).to.equal(false) -- 퇴장이면 세션을 닫아 재접속을 막지 않음
			end)

			it(
				"fuzz: 300 randomly broken saves always come out as a valid v"
					.. ProfileTemplate.VERSION
					.. " profile",
				function()
					local rng = Hash.rng(20261101)
					local function junk(depth)
						local pick = Hash.int(rng, 9)
						if pick == 1 then
							return 0 / 0
						elseif pick == 2 then
							return math.huge * (if Hash.next(rng) < 0.5 then 1 else -1)
						elseif pick == 3 then
							return -Hash.int(rng, 1000)
						elseif pick == 4 then
							return "x" .. Hash.int(rng, 99)
						elseif pick == 5 then
							return Hash.next(rng) < 0.5
						elseif pick == 6 then
							return Hash.int(rng, 1e9) + 0.5
						elseif pick == 7 and depth < 3 then
							local t = {}
							for i = 1, Hash.int(rng, 4) do
								t[if Hash.next(rng) < 0.5 then i else "k" .. i] = junk(depth + 1)
							end
							return t
						end
						return nil
					end
					local fields = {
						"slots",
						"activeSlot",
						"cosmetics",
						"records",
						"receipts",
						"playSeconds",
						"pvp",
						"tutorial",
						"daily",
						"funnel",
						"friendBonus",
						"quests",
					}
					for run = 1, 300 do
						local data = ProfileTemplate.new()
						data.version = Hash.int(rng, ProfileTemplate.VERSION + 1) - 1 -- 0..VERSION
						data.slots[1].embers = 5
						for _ = 1, Hash.int(rng, 5) do
							data[fields[Hash.int(rng, #fields)]] = junk(0)
						end
						if
							Hash.next(rng) < 0.5
							and type(data.slots) == "table"
							and type(data.slots[1]) == "table"
						then
							data.slots[1].level = junk(0)
							data.slots[1].lastLantern = junk(0)
							data.slots[1].shadow = junk(0)
							data.slots[1].litLanterns = junk(0)
						end
						local ok, result = pcall(ProfileMigrations.prepare, data, 1800000000)
						expect(ok).to.equal(true)
						local problems = ProfileSchema.problems(result)
						if #problems > 0 then
							error(("run %d: %s"):format(run, table.concat(problems, ", ")))
						end
					end
				end
			)

			it(
				"every old version (v0 … v4) migrates to the current one and keeps what the player earned",
				function()
					local samples = {
						[0] = {
							slots = { { level = 4, embers = 120, banked = 30, lanternLit = true } },
							receipts = { "R1" },
						},
						[1] = {
							version = 1,
							slots = { { level = 4, embers = 120, banked = 30, lanternLit = true } },
							cosmetics = {
								owned = { ["cloak:dawn_cloak"] = true },
								weapon = "default",
								lantern = "default",
								cloak = "dawn_cloak",
							},
							receipts = { "R1" },
						},
						[2] = {
							version = 2,
							slots = {
								{
									level = 4,
									embers = 120,
									banked = 30,
									litLanterns = { gate_lantern = true },
									lastLantern = "gate_lantern",
								},
							},
							receipts = { "R1" },
							playSeconds = 600,
						},
						[3] = {
							version = 3,
							slots = {
								{
									level = 4,
									embers = 120,
									banked = 30,
									litLanterns = { gate_lantern = true, cloister_lantern = true },
									lastLantern = "cloister_lantern",
									midbossCleared = true,
								},
							},
							receipts = { "R1" },
						},
						[4] = {
							version = 4,
							slots = {
								{
									level = 4,
									embers = 120,
									banked = 30,
									litLanterns = { gate_lantern = true },
									lastLantern = "gate_lantern",
								},
							},
							receipts = { "R1" },
							tutorial = { step = 4, done = true, lights = 0, rolls = 0 },
							daily = { lastDay = 20000, stamps = 5 },
						},
					}
					for version = 0, ProfileTemplate.VERSION - 1 do
						local data = ProfileMigrations.prepare(samples[version], 1800000000)
						expect(data.version).to.equal(ProfileTemplate.VERSION)
						expect(#ProfileSchema.problems(data)).to.equal(0)
						local slot = data.slots[1]
						expect(slot.level).to.equal(4)
						expect(slot.embers).to.equal(120)
						expect(slot.banked).to.equal(30)
						expect(data.receipts[1]).to.equal("R1")
						expect(data.tutorial.done).to.equal(true) -- 놀던 사람은 튜토리얼을 다시 하지 않음
						expect(type(data.quests.list)).to.equal("table")
					end
					expect(ProfileMigrations.prepare(samples[1], 0).cosmetics.cloak).to.equal("dawn_cloak")
					expect(ProfileMigrations.prepare(samples[3], 0).slots[1].lastLantern).to.equal(
						"cloister_lantern"
					)
					expect(ProfileMigrations.prepare(samples[4], 0).daily.stamps).to.equal(5)
				end
			)

			it(
				"the schema checker itself catches broken profiles (so the fuzz test means something)",
				function()
					local p = ProfileTemplate.new()
					expect(#ProfileSchema.problems(p)).to.equal(0)
					p.slots[1].embers = 0 / 0
					p.cosmetics.cloak = "nope"
					p.quests = {
						day = 1,
						list = { { key = "kill_5", progress = 99, claimed = false } },
						bonusClaimed = false,
					}
					local text = table.concat(ProfileSchema.problems(p), ",")
					for _, expected in
						{ "non-finite", "slot1.embers", "cosmetics.cloak", "quests count", "quest entry" }
					do
						expect(text:find(expected, 1, true) ~= nil).to.equal(true)
					end
					expect(ProfileSchema.problems("x")[1]).to.equal("profile is not a table")
					expect(DailyQuests.COUNT).to.equal(3)
				end
			)
		end
	)
end
