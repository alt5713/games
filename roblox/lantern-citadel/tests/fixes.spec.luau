--[[
	폴리싱 Phase 2 버그 수정 테스트:
	  저장(세션 잠금·재시도·v1→v2 마이그레이션), 마지막 등불 복귀, 협동 보상 중복 방지, 동의형 PvP·신규 유저 보호
]]
return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local MockDataStore = require(script.Parent.mocks.MockDataStore)
	local Duel = require(Shared.Game.Duel)
	local Fighter = require(Shared.Combat.Fighter)
	local Lantern = require(Shared.Game.Lantern)
	local Layout = require(Shared.Game.Layout)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Rewards = require(Shared.Game.Rewards)
	local Tuning = require(Shared.Game.Config.Tuning)

	local function makeStore(ds, jobId, clock, extra)
		local options = {
			store = ds,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			retryDelay = 1,
			loadAttempts = 3,
			saveAttempts = 3,
			releaseAttempts = 3,
			lockTimeout = 600,
		}
		for k, v in extra or {} do
			options[k] = v
		end
		return SessionStore.new(options)
	end

	describe("session lock fixes", function()
		it("a quick rejoin on the same server takes over a lock whose release save failed", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "job-A", clock)
			local first = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(first).to.be.ok()
			first.data.slots[1].embers = 12
			expect(SessionStore.save(store, first, false)).to.equal(true)
			ds:failNext(3) -- 퇴장 저장이 끝내 실패 → 락이 DataStore 에 남음
			expect(SessionStore.save(store, first, true)).to.equal(false)
			expect(ds.data.p.meta.lock).to.be.ok()
			expect(SessionStore.isLive(store, "p")).to.equal(false)
			-- 같은 서버 재접속: 30분 기다리지 않고 바로 가져온다(마지막으로 저장된 값)
			local second = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(second).to.be.ok()
			expect(second.data.slots[1].embers).to.equal(12)
		end)

		it("a lock held by a live session on this server, or by another server, still blocks", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local storeA = makeStore(ds, "job-A", clock)
			local first = SessionStore.load(storeA, "p", ProfileTemplate.new)
			expect(first).to.be.ok()
			local again, reason = SessionStore.load(storeA, "p", ProfileTemplate.new)
			expect(again).to.equal(nil)
			expect(reason).to.equal("locked")
			local other, reason2 = SessionStore.load(makeStore(ds, "job-B", clock), "p", ProfileTemplate.new)
			expect(other).to.equal(nil)
			expect(reason2).to.equal("locked")
		end)

		it("autosaves refresh the lock (heartbeat), a crashed server's lock expires", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local storeA = makeStore(ds, "job-A", clock)
			local session = SessionStore.load(storeA, "p", ProfileTemplate.new)
			for _ = 1, 4 do
				clock.t += 300
				expect(SessionStore.save(storeA, session, false)).to.equal(true)
			end
			-- 20분이 지났지만 계속 저장했으니 락은 살아 있다
			expect((SessionStore.load(makeStore(ds, "job-B", clock), "p", ProfileTemplate.new))).to.equal(nil)
			-- A 가 멈춘(크래시) 뒤 lockTimeout 이 지나면 B 가 가져가고, A 는 덮어쓰지 못한다
			clock.t += 601
			local taken = SessionStore.load(makeStore(ds, "job-B", clock), "p", ProfileTemplate.new)
			expect(taken).to.be.ok()
			expect(SessionStore.save(storeA, session, false)).to.equal(false)
			expect(session.lost).to.equal(true)
		end)

		it("release retries more than a normal save", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "job-A", clock, { saveAttempts = 2, releaseAttempts = 4 })
			local session = SessionStore.load(store, "p", ProfileTemplate.new)
			ds:failNext(3)
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.p.meta.lock).to.equal(nil)
		end)
	end)

	describe("profile version migration (v1 → v2)", function()
		local v1 = {
			version = 1,
			activeSlot = 1,
			slots = {
				{ level = 3, embers = 10, banked = 5, lanternLit = true, bossCleared = true },
				{ level = 1, embers = 0, banked = 0, lanternLit = false },
			},
			cosmetics = { owned = {}, weapon = "default", lantern = "default", cloak = "default" },
			records = { bestTenths = 0, dailyDay = -1, dailyBestTenths = 0 },
			receipts = { "R-1" },
		}

		it("turns the single lit lantern into litLanterns + lastLantern and adds new fields", function()
			local data = ProfileMigrations.prepare(table.clone(v1))
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.slots[1].lanternLit).to.equal(nil)
			expect(data.slots[1].litLanterns.gate_lantern).to.equal(true)
			expect(data.slots[1].lastLantern).to.equal("gate_lantern")
			expect(next(data.slots[2].litLanterns)).to.equal(nil)
			expect(data.slots[1].level).to.equal(3)
			expect(data.slots[1].bossCleared).to.equal(true)
			expect(data.playSeconds).to.equal(0)
			expect(data.pvp.enabled).to.equal(false)
			expect(data.receipts[1]).to.equal("R-1")
		end)

		it("a version-less record goes 0 → 1 → current", function()
			local data = ProfileMigrations.prepare({ slots = { { lanternLit = true, level = 2 } } })
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.slots[1].litLanterns.gate_lantern).to.equal(true)
		end)

		it("forgets unknown lanterns and never points lastLantern at an unlit lantern", function()
			local data = ProfileMigrations.prepare({
				version = ProfileTemplate.VERSION,
				slots = {
					{
						litLanterns = { gate_lantern = true, fake_lantern = true },
						lastLantern = "fake_lantern",
					},
				},
				pvp = { enabled = "yes", wins = -3 },
			})
			expect(data.slots[1].litLanterns.fake_lantern).to.equal(nil)
			expect(data.slots[1].lastLantern).to.equal(Layout.DEFAULT_LANTERN)
			expect(data.pvp.enabled).to.equal(false)
			expect(data.pvp.wins).to.equal(0)
		end)

		it("a saved v1 record loads through the session store into the current version", function()
			local ds = MockDataStore.new()
			ds.data.p = { data = table.clone(v1), meta = { saveCount = 3 } }
			local clock = { t = 1000 }
			local session = SessionStore.load(
				makeStore(ds, "A", clock),
				"p",
				ProfileTemplate.new,
				ProfileMigrations.prepare
			)
			expect(session).to.be.ok()
			expect(session.data.version).to.equal(ProfileTemplate.VERSION)
			expect(session.data.slots[1].lastLantern).to.equal("gate_lantern")
		end)
	end)

	describe("last lantern return", function()
		it("resting saves the lantern as the respawn point; unknown ids are refused", function()
			local slot = ProfileTemplate.newSlot()
			local f = Fighter.new(Fighter.statsForLevel(1), 0)
			local id = Layout.lanterns[#Layout.lanterns].id
			expect(Lantern.rest(slot, f, false, 10, id).ok).to.equal(true)
			expect(slot.lastLantern).to.equal(id)
			local point = Lantern.respawnPoint(slot)
			local spot = Layout.lanternById[id]
			expect(point.x).to.equal(spot.respawn.x)
			expect(point.z).to.equal(spot.respawn.z)
			expect(Lantern.rest(slot, f, false, 20, "nope").reason).to.equal("unknown")
			expect(slot.lastLantern).to.equal(id)
		end)

		it("respawn points sit next to their lantern, inside the safe zone", function()
			for _, spot in Layout.lanterns do
				expect(Layout.inSafeZone(spot.respawn.x, spot.respawn.z)).to.equal(true)
				local near = Layout.nearestLantern(spot.x, spot.y, spot.z + 2)
				expect(near and near.id).to.equal(spot.id)
			end
			expect(Layout.respawnFor("missing").x).to.equal(Layout.lantern.respawn.x)
			expect(Layout.nearestLantern(0, 0, 90)).to.equal(nil)
		end)

		it("the duel ring is outside every safe zone and inside the courtyard", function()
			local ring = Layout.duelRing
			for _, spot in Layout.lanterns do
				local dx, dz = ring.x - spot.x, ring.z - spot.z
				expect(math.sqrt(dx * dx + dz * dz) > Layout.SAFE_RADIUS + ring.radius).to.equal(true)
			end
			local c = Layout.courtyard
			expect(ring.x - ring.radius > c.minX and ring.x + ring.radius < c.maxX).to.equal(true)
			expect(ring.z - ring.radius > c.minZ and ring.z + ring.radius < c.maxZ).to.equal(true)
		end)
	end)

	describe("co-op reward ledger (no double rewards)", function()
		local maxHp = 1000

		it("pays each player once per fight, even if listed twice or paid twice", function()
			local ledger = Rewards.newLedger()
			local members = {
				{ userId = 1, isHost = true, damage = 0 },
				{ userId = 2, isHost = false, damage = 300 },
				{ userId = 2, isHost = false, damage = 300 },
			}
			local payouts, skipped = Rewards.bossPayouts(ledger, "f1", members, 600, maxHp)
			expect(#payouts).to.equal(2)
			expect(payouts[1].amount).to.equal(600)
			expect(payouts[2].amount).to.equal(math.floor(600 * Tuning.HELPER_REWARD_SCALE))
			expect(skipped[1].reason).to.equal("duplicate")
			local again = Rewards.bossPayouts(ledger, "f1", members, 600, maxHp)
			expect(#again).to.equal(0)
			-- 다음 보스전은 새로 받는다
			expect(#Rewards.bossPayouts(ledger, "f2", members, 600, maxHp)).to.equal(2)
		end)

		it("helpers who barely fought get nothing, solo hosts get the full amount", function()
			local ledger = Rewards.newLedger()
			local payouts, skipped = Rewards.bossPayouts(ledger, "f1", {
				{ userId = 1, isHost = true, damage = 900 },
				{ userId = 2, isHost = false, damage = maxHp * Tuning.HELPER_MIN_DAMAGE_RATIO - 1 },
			}, 600, maxHp)
			expect(#payouts).to.equal(1)
			expect(skipped[1].reason).to.equal("idle")
			local solo =
				Rewards.bossPayouts(ledger, "f2", { { userId = 1, isHost = true, damage = 0 } }, 600, maxHp)
			expect(solo[1].amount).to.equal(600)
		end)

		it("the ledger remembers a bounded number of fights", function()
			local ledger = Rewards.newLedger()
			for i = 1, Rewards.MAX_FIGHTS + 10 do
				Rewards.bossPayouts(ledger, "f" .. i, { { userId = 1, isHost = true, damage = 0 } }, 1, 1)
			end
			expect(#ledger.order).to.equal(Rewards.MAX_FIGHTS)
			expect(Rewards.hasClaimed(ledger, "f1", 1)).to.equal(false)
			expect(Rewards.hasClaimed(ledger, "f" .. (Rewards.MAX_FIGHTS + 10), 1)).to.equal(true)
		end)
	end)

	describe("consent duels (PvP only in the ring, new players protected)", function()
		local function info(overrides)
			local base = {
				enabled = true,
				playSeconds = Tuning.PVP_MIN_PLAY_SECONDS + 1,
				bossCleared = true,
				level = 3,
				inRing = true,
				available = true,
			}
			for k, v in overrides or {} do
				base[k] = v
			end
			return base
		end

		local function startFight(reg, now)
			assert(Duel.request(reg, 1, 2, info(), info(), now))
			assert(Duel.respond(reg, 2, 1, true, info(), info(), now))
			local events = Duel.step(reg, now + Tuning.PVP_COUNTDOWN, function()
				return true
			end)
			return events
		end

		it("no hits before both agree and the countdown ends", function()
			local reg = Duel.new()
			expect(Duel.canHit(reg, 1, 2)).to.equal(false)
			expect(Duel.request(reg, 1, 2, info(), info(), 0)).to.equal(true)
			expect(Duel.canHit(reg, 1, 2)).to.equal(false)
			expect(Duel.respond(reg, 2, 1, true, info(), info(), 1)).to.equal(true)
			expect(Duel.canHit(reg, 1, 2)).to.equal(false)
			local events = Duel.step(reg, 1 + Tuning.PVP_COUNTDOWN, function()
				return true
			end)
			expect(events[1].kind).to.equal("fight")
			expect(Duel.canHit(reg, 1, 2)).to.equal(true)
			expect(Duel.canHit(reg, 2, 1)).to.equal(true)
			expect(Duel.canHit(reg, 1, 3)).to.equal(false)
		end)

		it("protects new players: off by default, needs play time and one boss clear", function()
			expect(ProfileTemplate.new().pvp.enabled).to.equal(false)
			expect(select(2, Duel.canEnable(60, true))).to.equal("new_player")
			expect(select(2, Duel.canEnable(Tuning.PVP_MIN_PLAY_SECONDS, false))).to.equal("need_boss")
			expect((Duel.canEnable(Tuning.PVP_MIN_PLAY_SECONDS, true))).to.equal(true)
			local reg = Duel.new()
			local ok, reason = Duel.request(reg, 1, 2, info({ playSeconds = 30 }), info(), 0)
			expect(ok).to.equal(false)
			expect(reason).to.equal("new_player")
			-- 상대가 신규 유저면 이유를 숨긴다
			local _, hidden = Duel.request(reg, 1, 2, info(), info({ playSeconds = 30 }), 0)
			expect(hidden).to.equal("target_unavailable")
			local _, off = Duel.request(reg, 1, 2, info(), info({ enabled = false }), 0)
			expect(off).to.equal("target_unavailable")
		end)

		it("only inside the ring; level gap, busy players and self are refused", function()
			local reg = Duel.new()
			expect(select(2, Duel.request(reg, 1, 2, info({ inRing = false }), info(), 0))).to.equal("ring")
			expect(select(2, Duel.request(reg, 1, 2, info(), info({ inRing = false }), 0))).to.equal(
				"target_unavailable"
			)
			expect(
				select(
					2,
					Duel.request(reg, 1, 2, info(), info({ level = 3 + Tuning.PVP_MAX_LEVEL_GAP + 1 }), 0)
				)
			).to.equal("level_gap")
			expect(select(2, Duel.request(reg, 1, 2, info({ available = false }), info(), 0))).to.equal(
				"busy"
			)
			expect(select(2, Duel.request(reg, 1, 1, info(), info(), 0))).to.equal("self")
			assert(Duel.request(reg, 1, 2, info(), info(), 0))
			expect(select(2, Duel.request(reg, 3, 2, info(), info(), 0))).to.equal("busy")
		end)

		it("requests expire, declines block the challenger, repeat requests have a cooldown", function()
			local reg = Duel.new()
			assert(Duel.request(reg, 1, 2, info(), info(), 0))
			local events = Duel.step(reg, Tuning.PVP_REQUEST_SECONDS, function()
				return true
			end)
			expect(events[1].kind).to.equal("expired")
			expect(select(2, Duel.request(reg, 1, 2, info(), info(), 20))).to.equal("cooldown")
			local t = Tuning.PVP_REQUEST_COOLDOWN + 1
			assert(Duel.request(reg, 1, 2, info(), info(), t))
			expect(select(2, Duel.respond(reg, 2, 1, false, info(), info(), t))).to.equal("declined")
			local later = t + Tuning.PVP_REQUEST_COOLDOWN + 1
			expect(select(2, Duel.request(reg, 1, 2, info(), info(), later))).to.equal("blocked")
			-- 엉뚱한 사람이 수락할 수 없다
			assert(Duel.request(reg, 3, 2, info(), info(), later))
			expect(select(2, Duel.respond(reg, 2, 1, true, info(), info(), later))).to.equal("no_request")
		end)

		it("leaving the ring forfeits, defeat and leaving end the duel, long duels are a draw", function()
			local reg = Duel.new()
			startFight(reg, 0)
			local outside = { [2] = true }
			local inRing = function(p)
				return not outside[p]
			end
			expect(#Duel.step(reg, 4, inRing)).to.equal(0)
			local events = Duel.step(reg, 4 + Tuning.PVP_OUTSIDE_FORFEIT, inRing)
			expect(events[1].kind).to.equal("finish")
			expect(events[1].winner).to.equal(1)
			expect(events[1].reason).to.equal("forfeit_outside")
			expect(Duel.matchOf(reg, 1)).to.equal(nil)

			startFight(reg, 1000)
			local defeat = Duel.defeat(reg, 2)
			expect(defeat.winner).to.equal(1)
			expect(Duel.defeat(reg, 2)).to.equal(nil)

			startFight(reg, 2000)
			expect(Duel.leave(reg, 1).winner).to.equal(2)

			startFight(reg, 3000)
			local draw = Duel.step(reg, 3000 + Tuning.PVP_COUNTDOWN + Tuning.PVP_MAX_SECONDS, function()
				return true
			end)
			expect(draw[1].reason).to.equal("time")
			expect(draw[1].winner).to.equal(nil)
		end)
	end)
end
