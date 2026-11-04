-- Phase 2 폴리싱: 저장 재시도·세션 잠금·버전 마이그레이션·재접속·동시 구매 경합
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local SessionStore = require(ServerScriptService.Server.Lib.SessionStore)
	local ReceiptProcessor = require(ServerScriptService.Server.Lib.ReceiptProcessor)
	local Migrations = require(ReplicatedStorage.Shared.Data.Migrations)
	local ProfileTemplate = require(ReplicatedStorage.Shared.Data.ProfileTemplate)
	local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)

	local function makeStore(ds, jobId, clock, waits)
		return SessionStore.new({
			store = ds,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			wait = function(seconds)
				if waits then
					table.insert(waits, seconds)
				end
			end,
			retryDelay = 1,
			loadAttempts = 3,
		})
	end

	local function default()
		return { fans = 0 }
	end

	describe("SessionStore retries and ordering", function()
		it("backs off exponentially between save retries and saves the latest data", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local waits = {}
			local store = makeStore(ds, "A", clock, waits)
			local session = SessionStore.load(store, "p1", default)
			session.data.fans = 3
			ds:failNext(3)
			expect(SessionStore.save(store, session)).to.equal(true)
			expect(#waits).to.equal(3)
			expect(waits[1]).to.equal(1)
			expect(waits[2]).to.equal(2)
			expect(waits[3]).to.equal(4)
			expect(ds.data.p1.data.fans).to.equal(3)
		end)

		it("never lets an older snapshot overwrite a newer one (concurrent saves)", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session = SessionStore.load(store, "p1", default)
			session.data.fans = 1
			-- 첫 저장의 UpdateAsync 가 처리되기 직전에 두 번째(더 새) 저장이 먼저 끝난다.
			ds.beforeTransform = function()
				session.data.fans = 2
				expect(SessionStore.save(store, session)).to.equal(true)
			end
			expect(SessionStore.save(store, session)).to.equal(true)
			expect(ds.data.p1.data.fans).to.equal(2)
		end)

		it("still releases the lock when a newer snapshot already landed", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session = SessionStore.load(store, "p1", default)
			session.data.fans = 5
			ds.beforeTransform = function()
				session.data.fans = 6
				SessionStore.save(store, session)
			end
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.p1.meta.lock).to.equal(nil)
			expect(ds.data.p1.data.fans).to.equal(6)
		end)

		it("treats a lock older than the heartbeat timeout as dead, but not a fresh one", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local a = makeStore(ds, "A", clock)
			local session = SessionStore.load(a, "p1", default)
			clock.t += SessionStore.DEFAULT_LOCK_TIMEOUT - 60
			SessionStore.save(a, session) -- 자동 저장이 락 시각을 갱신
			clock.t += SessionStore.DEFAULT_LOCK_TIMEOUT - 60
			local _, reason = SessionStore.load(makeStore(ds, "B", clock), "p1", default)
			expect(reason).to.equal("locked")
			clock.t += 120
			expect(SessionStore.load(makeStore(ds, "B", clock), "p1", default)).to.be.ok()
		end)
	end)

	describe("Reconnect", function()
		it("lets a player rejoin the same server at once when the old release save failed", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local old = SessionStore.load(store, "p1", default)
			old.data.fans = 9
			SessionStore.save(store, old)
			ds:failNext(4) -- saveAttempts 만큼 모두 실패
			expect(SessionStore.save(store, old, true)).to.equal(false)
			expect(old.active).to.equal(false)
			local fresh = SessionStore.load(store, "p1", default)
			expect(fresh).to.be.ok()
			expect(fresh.data.fans).to.equal(9)
		end)

		it("does not let another server skip the wait for that orphaned lock", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local old = SessionStore.load(store, "p1", default)
			ds:failNext(4)
			SessionStore.save(store, old, true)
			local _, reason = SessionStore.load(makeStore(ds, "B", clock), "p1", default)
			expect(reason).to.equal("locked")
		end)

		it("marks a session lost after another server takes over and stops writing", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local a = makeStore(ds, "A", clock)
			local session = SessionStore.load(a, "p1", default)
			clock.t += SessionStore.DEFAULT_LOCK_TIMEOUT + 1
			local b = makeStore(ds, "B", clock)
			local other = SessionStore.load(b, "p1", default)
			other.data.fans = 1
			SessionStore.save(b, other)
			session.data.fans = 100
			expect(SessionStore.save(a, session)).to.equal(false)
			expect(session.lost).to.equal(true)
			-- 같은 서버 A 에서 다시 들어와도 B 의 살아 있는 락은 존중한다.
			local _, reason = SessionStore.load(a, "p1", default)
			expect(reason).to.equal("locked")
			expect(ds.data.p1.data.fans).to.equal(1)
		end)
	end)

	describe("Phase 7 review fixes", function()
		it("marks the session held as soon as the lock transform runs", function()
			local ds = MockDataStore.new()
			local store = makeStore(ds, "A", { t = 1000 })
			local heldDuringLoad = nil
			local session = SessionStore.load(store, "p1", function()
				heldDuringLoad = store.held.p1
				return { fans = 0 }
			end)
			expect(heldDuringLoad).to.equal(session.sessionId)
		end)

		it("does not report a lost lock when its own release landed first", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session = SessionStore.load(store, "p1", default)
			session.data.fans = 4
			ds.beforeTransform = function()
				SessionStore.save(store, session, true) -- 퇴장 저장이 먼저 끝남
			end
			session.active = true
			expect(SessionStore.save(store, session)).to.equal(true)
			expect(session.lost).to.equal(false)
			expect(ds.data.p1.meta.lock).to.equal(nil)
			expect(ds.data.p1.data.fans).to.equal(4)
		end)

		it("never counts migrated v1 players as new users", function()
			local SessionMetrics = require(ReplicatedStorage.Shared.Analytics.SessionMetrics)
			local migrated =
				Migrations.run({ version = 1, lastSeen = 5000, owned = { stage_practice = true } })
			expect(migrated.firstJoinAt).to.equal(5000)
			expect(SessionMetrics.begin(migrated, 100000).isNewUser).to.equal(false)
			local noSeen = Migrations.run({ version = 1 })
			expect(noSeen.firstJoinAt > 0).to.equal(true)
			expect(ProfileTemplate.new().firstJoinAt).to.equal(0)
		end)

		it("stores a build boost instead of spending it on a build that already finished", function()
			local Grants = require(ReplicatedStorage.Shared.Monetization.Grants)
			local profile = ProfileTemplate.new()
			profile.construction = { id = "stage_small_theater", finishAt = 100 }
			expect(Grants.buildBoost(profile, 150)).to.equal("stored")
			expect(profile.owned.stage_small_theater).to.equal(true)
			expect(profile.boostTokens).to.equal(1)
		end)
	end)

	describe("Data version migration", function()
		it("migrates v1 players with progress past the tutorial", function()
			local data = { version = 1, fans = 10, lifetimeFans = 500, owned = { stage_practice = true } }
			local migrated = Migrations.run(data)
			expect(migrated.version).to.equal(ProfileTemplate.VERSION)
			expect(migrated.tutorial.done).to.equal(true)
			expect(migrated.playtime.sessions).to.equal(0)
		end)

		it("keeps brand-new v1 profiles in the tutorial", function()
			local migrated =
				Migrations.run({ version = 1, owned = { stage_practice = true, dropper_mic = true } })
			expect(migrated.tutorial.done).to.equal(false)
			expect(migrated.tutorial.step).to.equal(0)
		end)

		it("treats a missing version as v1", function()
			local migrated = Migrations.run({ rebirths = 2 })
			expect(migrated.version).to.equal(ProfileTemplate.VERSION)
			expect(migrated.tutorial.done).to.equal(true)
		end)

		it("refuses data saved by a newer server and leaves the record untouched", function()
			local ds = MockDataStore.new()
			ds.data.p1 =
				{ data = { version = ProfileTemplate.VERSION + 1, fans = 77 }, meta = { saveCount = 3 } }
			local store = makeStore(ds, "A", { t = 1000 })
			local session, reason = SessionStore.load(store, "p1", ProfileTemplate.new, Migrations.run)
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
			expect(ds.data.p1.data.fans).to.equal(77)
			expect(ds.data.p1.data.version).to.equal(ProfileTemplate.VERSION + 1)
			expect(ds.data.p1.meta.lock).to.equal(nil)
		end)

		it("is idempotent", function()
			local once = Migrations.run({ version = 1, fans = 5, lifetimeFans = 5 })
			local twice = Migrations.run(once)
			expect(twice.fans).to.equal(5)
			expect(twice.tutorial.done).to.equal(true)
		end)
	end)

	describe("Concurrent purchases", function()
		it("never overspends when two purchases arrive back to back", function()
			local state = ProfileTemplate.new()
			state.owned.conveyor_basic = true
			state.owned.dropper_speaker = true
			state.owned.upgrade_mirror = true
			local cost = require(ReplicatedStorage.Shared.Config.Buildings).byId.dropper_dance.cost
			state.fans = cost + 50
			-- 같은 틱에 두 요청: 두 번째는 이미 보유(또는 잔액 부족)로 거절돼야 한다.
			expect((BuildRules.purchase(state, "dropper_dance", 0))).to.equal(true)
			expect((BuildRules.purchase(state, "dropper_dance", 0))).to.equal(false)
			expect(state.fans).to.equal(50)
		end)

		it("rejects a receipt handler that yields instead of overwriting concurrent changes", function()
			local profiles = { [1] = { fans = 0, receipts = {} } }
			local processor = ReceiptProcessor.new({
				getProfile = function(userId)
					return profiles[userId]
				end,
				save = function()
					return true
				end,
				productKeyForId = function()
					return "build_boost"
				end,
				handlers = {
					build_boost = function(profile)
						profile.fans += 1000
						coroutine.yield()
						return true
					end,
				},
			})
			local decision =
				ReceiptProcessor.process(processor, { PurchaseId = "y1", PlayerId = 1, ProductId = 1 })
			expect(decision).to.equal("NotProcessedYet")
			expect(profiles[1].fans).to.equal(0)
			expect(#profiles[1].receipts).to.equal(0)
		end)

		it("keeps changes made right before a receipt is processed", function()
			local profile = { fans = 10, owned = {}, receipts = {} }
			local processor = ReceiptProcessor.new({
				getProfile = function()
					return profile
				end,
				save = function()
					return true
				end,
				productKeyForId = function()
					return "build_boost"
				end,
				handlers = {
					build_boost = function(working)
						working.fans += 5
						return true
					end,
				},
			})
			profile.owned.conveyor_basic = true
			profile.fans -= 10
			expect(ReceiptProcessor.process(processor, { PurchaseId = "c1", PlayerId = 1, ProductId = 1 })).to.equal(
				"PurchaseGranted"
			)
			expect(profile.fans).to.equal(5)
			expect(profile.owned.conveyor_basic).to.equal(true)
		end)
	end)

	describe("Schema v3 and corrupted data (Phase 7 quality)", function()
		local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)

		it("is at schema v3 with quest and settings fields", function()
			expect(ProfileTemplate.VERSION).to.equal(3)
			local fresh = ProfileTemplate.new()
			expect(fresh.settings.sfx).to.equal(true)
			expect(fresh.settings.reducedMotion).to.equal(false)
			expect(fresh.quests.day).to.equal(-1)
		end)

		it("migrates v2 data to v3 and fills prerequisites for the new tier 3 items", function()
			local v2 = {
				version = 2,
				fans = 123,
				lifetimeFans = 9999,
				owned = { stage_practice = true, dropper_mic = true, upgrade_hologram = true },
				tutorial = { step = 3, done = true },
			}
			local migrated = Migrations.run(v2)
			expect(migrated.version).to.equal(3)
			expect(migrated.fans).to.equal(123)
			expect(migrated.quests.day).to.equal(-1)
			expect(migrated.settings.sfx).to.equal(true)
			-- upgrade_hologram 아래 체인(새로 끼운 포토존·레이저 등 포함)이 모두 소유로 채워진다
			local building = Buildings.get("upgrade_hologram")
			while building and building.requires do
				expect(migrated.owned[building.requires] or building.requires).to.equal(true)
				building = Buildings.get(building.requires)
			end
			expect(migrated.owned.dropper_photo).to.equal(true)
			expect(migrated.owned.dropper_stream).to.equal(nil)
		end)

		it("migrates v1 straight to v3", function()
			local migrated =
				Migrations.run({ version = 1, lifetimeFans = 10, owned = { conveyor_basic = true } })
			expect(migrated.version).to.equal(3)
			expect(migrated.tutorial.done).to.equal(true)
			expect(migrated.settings.reducedMotion).to.equal(false)
			expect(migrated.owned.stage_practice).to.equal(true)
		end)

		it("cleans corrupted fields without adding progress", function()
			local broken = {
				version = 3,
				fans = 50,
				owned = { stage_practice = true, dropper_mic = "yes", fake_building = true, [5] = true },
				construction = { id = "nope", finishAt = 10 },
				dropperTimers = { dropper_mic = 0 / 0, fake = 3 },
				trainees = {
					t_dotori = { level = 999, copies = -3 },
					ghost = { level = 1, copies = 0 },
					t_bori = "x",
				},
				lineup = { "t_dotori", "t_dotori", "ghost", 7 },
				receipts = { "a", 5, "b" },
				daily = { lastClaimDay = 0 / 0, streak = -2 },
				stats = { shows = math.huge, draws = "x" },
				tutorial = { step = 99, done = "maybe" },
				cosmetics = {
					owned = { vip_gold = true, friend_lightstick = true, bogus = true },
					equipped = "bogus",
				},
				quests = { day = 5, list = { { id = 3, progress = "a" } } },
				settings = { sfx = "loud", reducedMotion = 1 },
				boostTokens = 2.7,
				referredBy = -9,
			}
			local data = Migrations.run(broken)
			expect(data.fans).to.equal(50)
			expect(data.owned.dropper_mic).to.equal(true) -- 시작 건물은 항상 보장
			expect(data.owned.fake_building).to.equal(nil)
			expect(data.owned[5]).to.equal(nil)
			expect(data.construction).to.equal(nil)
			expect(data.dropperTimers.dropper_mic).to.equal(0)
			expect(data.dropperTimers.fake).to.equal(nil)
			expect(data.trainees.t_dotori.level).to.equal(5)
			expect(data.trainees.t_dotori.copies).to.equal(0)
			expect(data.trainees.ghost).to.equal(nil)
			expect(data.trainees.t_bori).to.equal(nil)
			expect(#data.lineup).to.equal(1)
			expect(data.lineup[1]).to.equal("t_dotori")
			expect(#data.receipts).to.equal(2)
			expect(data.daily.lastClaimDay).to.equal(-1)
			expect(data.daily.streak).to.equal(0)
			expect(data.stats.shows).to.equal(0)
			expect(data.stats.draws).to.equal(0)
			expect(data.tutorial.step).to.equal(3)
			expect(data.tutorial.done).to.equal(true)
			expect(data.cosmetics.owned.vip_gold).to.equal(nil) -- 패스형은 저장하지 않음
			expect(data.cosmetics.owned.friend_lightstick).to.equal(true)
			expect(data.cosmetics.equipped).to.equal("default")
			expect(#data.quests.list).to.equal(0)
			expect(data.settings.sfx).to.equal(true)
			expect(data.settings.reducedMotion).to.equal(false)
			expect(data.boostTokens).to.equal(2)
			expect(data.referredBy).to.equal(0)
		end)

		it("resets fields with the wrong type to defaults", function()
			local data =
				Migrations.run({ version = 3, daily = "oops", stats = 5, settings = false, quests = "x" })
			expect(data.daily.streak).to.equal(0)
			expect(data.stats.shows).to.equal(0)
			expect(data.settings.sfx).to.equal(true)
			expect(data.quests.day).to.equal(-1)
		end)

		it("keeps a valid construction and drops one that is already owned", function()
			local ok =
				Migrations.run({ version = 3, construction = { id = "stage_small_theater", finishAt = 500 } })
			expect(ok.construction.id).to.equal("stage_small_theater")
			local dup = Migrations.run({
				version = 3,
				owned = { stage_small_theater = true },
				construction = { id = "stage_small_theater", finishAt = 500 },
			})
			expect(dup.construction).to.equal(nil)
		end)

		it("is stable when run repeatedly (sanitize is idempotent)", function()
			local once = Migrations.run({ version = 2, fans = 7, owned = { dropper_photo = true } })
			local snapshot = SessionStore.deepCopy(once)
			local twice = Migrations.run(once)
			expect(twice.fans).to.equal(snapshot.fans)
			local countA, countB = 0, 0
			for _ in snapshot.owned do
				countA += 1
			end
			for _ in twice.owned do
				countB += 1
			end
			expect(countB).to.equal(countA)
		end)

		it("loads a corrupted record through SessionStore and saves the cleaned data", function()
			local ds = MockDataStore.new()
			ds.data.p9 = {
				data = { version = 2, fans = "lots", owned = 7, trainees = { x = 1 } },
				meta = { saveCount = 1 },
			}
			local store = makeStore(ds, "A", { t = 1000 })
			local session = SessionStore.load(store, "p9", ProfileTemplate.new, Migrations.run)
			expect(session).to.be.ok()
			expect(session.data.version).to.equal(3)
			expect(session.data.fans).to.equal(0)
			expect(session.data.owned.dropper_mic).to.equal(true)
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.p9.data.version).to.equal(3)
			expect(ds.data.p9.meta.lock).to.equal(nil)
		end)
	end)
end
