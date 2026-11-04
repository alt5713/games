--[[
	폴리싱 Phase 2 테스트: 저장 재시도·세션 잠금 보강, 데이터 버전 이전(v1 → v2), 재접속 시 진행 복원 규칙,
	동시 구매 경합(영수증이 겹쳐 들어올 때), 게임 패스 구매 신호 재확인.
	값은 모두 테스트용 예시 데이터다.
]]

return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local GamePassCache = require(ServerScriptService.Server.Engine.GamePassCache)
	local Levels = require(Shared.Levels)
	local Progress = require(Shared.Game.Progress)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local Snapshot = require(Shared.Game.Snapshot)
	local MockDataStore = require(script.Parent.mocks.MockDataStore)
	local MockMarketplace = require(script.Parent.mocks.MockMarketplace)

	local DAY = 86400
	local NOW = 20000 * DAY + 3600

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
			maxDelay = 8,
			loadAttempts = 5,
			saveAttempts = 3,
			lockTimeout = 600,
		})
	end

	describe("SessionStore retry and lock hardening", function()
		it("backs off exponentially up to maxDelay", function()
			local ds = MockDataStore.new()
			local waits = {}
			local store = makeStore(ds, "A", { t = 0 }, waits)
			ds:failNext(4)
			local session = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session).to.be.ok()
			expect(table.concat(waits, ",")).to.equal("1,2,4,8")
		end)

		it("gives the release save two extra attempts", function()
			local ds = MockDataStore.new()
			local store = makeStore(ds, "A", { t = 0 })
			local session = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			session.data.skipTokens = 2
			ds:failNext(4) -- 일반 저장(3번)이면 실패, 해제 저장(5번)이면 성공
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.p.data.skipTokens).to.equal(2)
			expect(ds.data.p.meta.lock).to.equal(nil)
		end)

		it("same server takes over its own stale lock after a failed release", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local first = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			first.data.hints.tokens = 5
			expect(SessionStore.save(store, first, false)).to.equal(true)
			ds:failNext(5)
			expect(SessionStore.save(store, first, true)).to.equal(false)
			expect(ds.data.p.meta.lock ~= nil).to.equal(true) -- 락이 남았다
			expect(first.active).to.equal(false)
			-- 같은 서버 재접속: lockTimeout 을 기다리지 않고 바로 로드
			local again = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(again).to.be.ok()
			expect(again.data.hints.tokens).to.equal(5)
			-- 다른 서버는 여전히 막힌다
			local other, reason = SessionStore.load(makeStore(ds, "B", clock), "p", ProfileTemplate.new)
			expect(other).to.equal(nil)
			expect(reason).to.equal("locked")
		end)

		it("same server still waits while the previous session is alive", function()
			local ds = MockDataStore.new()
			local store = makeStore(ds, "A", { t = 1000 })
			local first = SessionStore.load(store, "p", ProfileTemplate.new)
			expect(first).to.be.ok()
			local second, reason = SessionStore.load(store, "p", ProfileTemplate.new)
			expect(second).to.equal(nil)
			expect(reason).to.equal("locked")
		end)

		it("autosave refreshes the lock time (heartbeat)", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session = SessionStore.load(store, "p", ProfileTemplate.new)
			clock.t += 500
			SessionStore.save(store, session, false)
			clock.t += 500 -- 처음 잠근 지 1000초지만 마지막 갱신은 500초 전
			local other = SessionStore.load(makeStore(ds, "B", clock), "p", ProfileTemplate.new)
			expect(other).to.equal(nil)
		end)
	end)

	describe("profile migration v1 -> v2", function()
		local function v1Profile()
			return {
				version = 1,
				createdAt = 5,
				levels = {
					t01_first_piece = {
						stars = 3,
						bestTime = 4,
						bestMoves = 1,
						bestPieces = 1,
						clears = 2,
						skipped = true,
					},
				},
				hints = { day = 1, freeUsed = 1, tokens = 2, used = 3 },
				skipTokens = 1,
				daily = { lastDay = -1, streak = 0, best = 0, clears = 0 },
				weekly = { week = -1, bestTime = 0 },
				versus = { played = 0, wins = 0 },
				sandbox = { builds = {}, published = "" },
				likes = { received = 0, day = -1, given = {} },
				skin = "basic",
				tutorialDone = true,
				receipts = { "A", "B", "A", 7 },
			}
		end

		it("moves tutorialDone into tutorial{step, done} and adds new fields", function()
			local data = ProfileMigrations.prepare(v1Profile())
			expect(data.version).to.equal(ProfileTemplate.VERSION) -- 현재 버전(v3)까지 이전
			expect(data.tutorialDone).to.equal(nil)
			expect(data.tutorial.done).to.equal(true)
			expect(data.tutorial.step).to.equal(ProfileMigrations.TUTORIAL_STEPS)
			expect(data.resume.levelId).to.equal("")
			expect(data.stats.sessions).to.equal(1) -- v1 플레이어는 이미 플레이한 사람
			-- 기존 값은 그대로
			expect(data.hints.tokens).to.equal(2)
			expect(data.levels.t01_first_piece.stars).to.equal(3)
		end)

		it("dedupes receipts and clears skipped on starred levels", function()
			local data = ProfileMigrations.prepare(v1Profile())
			expect(table.concat(data.receipts, ",")).to.equal("A,B")
			expect(data.levels.t01_first_piece.skipped).to.equal(false)
		end)

		it("an unfinished tutorial starts from step 0", function()
			local raw = v1Profile()
			raw.tutorialDone = false
			local data = ProfileMigrations.prepare(raw)
			expect(data.tutorial.done).to.equal(false)
			expect(data.tutorial.step).to.equal(0)
		end)

		it("is idempotent and survives a save/load round trip", function()
			local data = ProfileMigrations.prepare(v1Profile())
			local again = ProfileMigrations.prepare(SessionStore.deepCopy(data))
			expect(again.version).to.equal(ProfileTemplate.VERSION) -- 현재 버전(v3)까지 이전
			expect(table.concat(again.receipts, ",")).to.equal("A,B")
			expect(again.tutorial.step).to.equal(ProfileMigrations.TUTORIAL_STEPS)
		end)

		it("drops a broken resume entry", function()
			local raw = v1Profile()
			raw.resume = { levelId = "nope", mode = "campaign", items = {} }
			expect(ProfileMigrations.prepare(raw).resume.levelId).to.equal("")
			local raw2 = v1Profile()
			raw2.resume =
				{ levelId = "t01_first_piece", mode = "campaign", items = {}, moves = -4, elapsed = 0 / 0 }
			local data = ProfileMigrations.prepare(raw2)
			expect(data.resume.moves).to.equal(0)
			expect(data.resume.elapsed).to.equal(0)
		end)

		it("migrates through SessionStore.load as well", function()
			local ds = MockDataStore.new()
			ds.data.p = { data = v1Profile(), meta = { saveCount = 3 } }
			local store = makeStore(ds, "A", { t = 10 })
			local session = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session.data.version).to.equal(ProfileTemplate.VERSION) -- 현재 버전(v3)까지 이전
			SessionStore.save(store, session, true)
			expect(ds.data.p.data.version).to.equal(ProfileTemplate.VERSION) -- 현재 버전(v3)까지 이전
			expect(ds.data.p.data.tutorialDone).to.equal(nil)
		end)
	end)

	describe("resume after reconnect (rules)", function()
		local level4 = Levels.list[4]

		local function unlockedTo(n)
			local profile = ProfileTemplate.new()
			for i = 1, n - 1 do
				profile.levels[Levels.list[i].id] =
					{ stars = 1, bestTime = 1, bestMoves = 1, bestPieces = 1, clears = 1, skipped = false }
			end
			return profile
		end

		local function input(mode, levelId)
			return {
				levelId = levelId,
				mode = mode,
				items = { { piece = "cube", rot = 1, x = 0, y = 0, z = 0 } },
				moves = 3,
				elapsed = 12.5,
				hintsUsed = 1,
			}
		end

		it("keeps a campaign board with moves, time and hints", function()
			local profile = unlockedTo(4)
			Progress.saveResume(profile, NOW, input("campaign", level4.id))
			local resume, level = Progress.resumeFor(profile, NOW + 60)
			expect(level).to.equal(level4)
			expect(resume.moves).to.equal(3)
			expect(resume.elapsed).to.equal(12.5)
			expect(resume.hintsUsed).to.equal(1)
			expect(#resume.items).to.equal(1)
		end)

		it("does not keep weekly or versus boards", function()
			local profile = unlockedTo(4)
			Progress.saveResume(profile, NOW, input("weekly", level4.id))
			expect(Progress.resumeFor(profile, NOW)).to.equal(nil)
			Progress.saveResume(profile, NOW, input("versus", level4.id))
			expect(profile.resume.levelId).to.equal("")
		end)

		it("expires old boards and locked levels", function()
			local profile = unlockedTo(4)
			Progress.saveResume(profile, NOW, input("campaign", level4.id))
			expect(Progress.resumeFor(profile, NOW + Progress.RESUME_MAX_AGE + 1)).to.equal(nil)
			local locked = unlockedTo(2)
			Progress.saveResume(locked, NOW, input("campaign", level4.id))
			expect(Progress.resumeFor(locked, NOW)).to.equal(nil)
		end)

		it("keeps a daily board only on the same day", function()
			local profile = ProfileTemplate.new()
			local today = Progress.dailyLevel(math.floor(NOW / DAY))
			Progress.saveResume(profile, NOW, input("daily", today.id))
			expect(Progress.resumeFor(profile, NOW + 10)).to.be.ok()
			expect(Progress.resumeFor(profile, NOW + DAY)).to.equal(nil)
		end)

		it("clamps a huge elapsed time and is not sent to the client", function()
			local profile = unlockedTo(4)
			local big = input("campaign", level4.id)
			big.elapsed = 10 ^ 9
			Progress.saveResume(profile, NOW, big)
			expect(profile.resume.elapsed).to.equal(Progress.RESUME_MAX_ELAPSED)
			local snap = Snapshot.build(profile, { now = NOW, passes = {} })
			expect(snap.resume).to.equal(nil)
		end)
	end)

	describe("concurrent purchases", function()
		local HINT_ID = 1001

		local function setup(yielding)
			local env = { profile = ProfileTemplate.new(), saves = 0, pending = {} }
			env.processor = ReceiptProcessor.new({
				getProfile = function()
					return env.profile
				end,
				save = function()
					env.saves += 1
					if yielding then
						-- DataStore 저장처럼 여기서 멈춘다(다른 영수증이 그 사이에 들어올 수 있음)
						table.insert(env.pending, coroutine.running())
						coroutine.yield()
					end
					return true
				end,
				productKeyForId = function(id)
					return if id == HINT_ID then "hint_pack_3" else nil
				end,
				handlers = {
					hint_pack_3 = function(copy)
						return Progress.grantProduct(copy, "hint_pack_3"), nil
					end,
				},
			})
			return env
		end

		local function start(env, purchaseId)
			local result = {}
			local co = coroutine.create(function()
				result.decision = ReceiptProcessor.process(
					env.processor,
					{ PurchaseId = purchaseId, PlayerId = 1, ProductId = HINT_ID }
				)
			end)
			coroutine.resume(co)
			return result
		end

		local function resumeAll(env)
			while #env.pending > 0 do
				local co = table.remove(env.pending, 1)
				coroutine.resume(co)
			end
		end

		it("the same PurchaseId arriving twice at once is granted once", function()
			local env = setup(true)
			local first = start(env, "P1")
			local second = start(env, "P1")
			expect(first.decision).to.equal(nil) -- 아직 저장 중
			expect(second.decision).to.equal("NotProcessedYet")
			resumeAll(env)
			expect(first.decision).to.equal("PurchaseGranted")
			expect(env.profile.hints.tokens).to.equal(3)
			-- Roblox 가 다시 부르면 이미 기록된 영수증으로 처리
			local retry = start(env, "P1")
			resumeAll(env)
			expect(retry.decision).to.equal("PurchaseGranted")
			expect(env.profile.hints.tokens).to.equal(3)
		end)

		it("different PurchaseIds interleaving both grant", function()
			local env = setup(true)
			local a = start(env, "A1")
			local b = start(env, "B1")
			resumeAll(env)
			expect(a.decision).to.equal("PurchaseGranted")
			expect(b.decision).to.equal("PurchaseGranted")
			expect(env.profile.hints.tokens).to.equal(6)
			expect(#env.profile.receipts).to.equal(2)
		end)

		it("commit keeps sub-table identity for services holding references", function()
			local env = setup(false)
			local hintsRef = env.profile.hints
			ReceiptProcessor.process(env.processor, { PurchaseId = "R", PlayerId = 1, ProductId = HINT_ID })
			expect(env.profile.hints).to.equal(hintsRef)
			expect(hintsRef.tokens).to.equal(3)
		end)

		it("commit removes keys that the grant removed", function()
			local target = { a = { x = 1, y = 2 }, list = { 1, 2, 3 } }
			ReceiptProcessor.commit(target, { a = { x = 5 }, list = { 9 } })
			expect(target.a.x).to.equal(5)
			expect(target.a.y).to.equal(nil)
			expect(#target.list).to.equal(1)
			expect(target.list[1]).to.equal(9)
		end)
	end)

	describe("game pass purchase signal", function()
		it("verify ignores a cached 'not owned' and asks the API again", function()
			local market = MockMarketplace.new({ [1] = {} })
			local cache = GamePassCache.new({ marketplace = market, attempts = 1 })
			expect((GamePassCache.owns(cache, 1, 55))).to.equal(false)
			market.ownership[1][55] = true
			expect((GamePassCache.owns(cache, 1, 55))).to.equal(false) -- 캐시
			local owns, known = GamePassCache.verify(cache, 1, 55)
			expect(owns).to.equal(true)
			expect(known).to.equal(true)
		end)

		it("verify reports unknown when the API keeps failing", function()
			local market = MockMarketplace.new({ [1] = { [55] = true } })
			local cache = GamePassCache.new({ marketplace = market, attempts = 2 })
			market:failNext(2)
			local owns, known = GamePassCache.verify(cache, 1, 55)
			expect(owns).to.equal(false)
			expect(known).to.equal(false)
		end)
	end)
end
