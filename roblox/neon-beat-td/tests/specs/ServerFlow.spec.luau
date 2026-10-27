return function()
	-- Main.server 를 모킹된 엔진 위에서 통째로 부팅해 원격 → 서비스 → 저장 흐름을 검증한다.
	local function firstPad(h)
		local GameConfig = h:shared("Config/GameConfig")
		return GameConfig.MAPS[1] .. ":normal"
	end

	describe("Server boot + profile", function()
		it("loads the profile on join and pushes a public copy", function()
			local h = ServerHarness.new():boot()
			local p = h:join(101)
			local update = h:lastMessage(p, "ProfileUpdate")
			expect(update).to.be.ok()
			expect(update[1].gems).to.be.a("number")
			expect(update[1].purchaseHistory).to.equal(nil) -- 영수증 기록은 비공개
			expect(h:invoke(p, "GetProfile").gems).to.equal(update[1].gems)
		end)

		it("saves and releases the session lock when the player leaves", function()
			local h = ServerHarness.new():boot()
			local p = h:join(102)
			h:leave(p)
			local record = h.dataStores:GetDataStore("NBT_Profiles_v1").data["u_102"]
			expect(record).to.be.ok()
			expect(record.lock).to.equal(nil)
		end)

		it("ignores malformed remote arguments without erroring", function()
			local h = ServerHarness.new():boot()
			local p = h:join(103)
			local before = h:invoke(p, "GetProfile").gems
			h:fire(p, "Summon", 0 / 0, "x")
			h:fire(p, "Summon", "standard", 1e9)
			h:fire(p, "SetSetting", "gems", 999999)
			h:fire(p, "PlaceUnit", "a", {}, nil)
			expect(h:invoke(p, "GetProfile").gems).to.equal(before)
		end)
	end)

	describe("Meta remotes", function()
		it("summon spends gems on the server and grants a unit", function()
			local h = ServerHarness.new():boot()
			local p = h:join(151)
			local before = h:invoke(p, "GetProfile")
			local unitsBefore = 0
			for _ in before.units do
				unitsBefore += 1
			end
			h:fire(p, "Summon", "standard", 1)
			local after = h:invoke(p, "GetProfile")
			local unitsAfter = 0
			for _ in after.units do
				unitsAfter += 1
			end
			expect(after.gems).to.equal(before.gems - 50)
			expect(unitsAfter).to.equal(unitsBefore + 1)
			expect(#h:matchEvents(p, "summonResult")).to.equal(1)
		end)

		it("daily reward can be claimed once per UTC day", function()
			local h = ServerHarness.new():boot()
			local p = h:join(152)
			local g0 = h:invoke(p, "GetProfile").gems
			h:fire(p, "ClaimDaily")
			local g1 = h:invoke(p, "GetProfile").gems
			expect(g1 > g0).to.equal(true)
			h:advance(2) -- 레이트 리밋 토큰 회복
			h:fire(p, "ClaimDaily")
			expect(h:invoke(p, "GetProfile").gems).to.equal(g1)
		end)
	end)

	describe("Lobby → match", function()
		it("queues a party, starts a match and accepts placements in world space", function()
			local h = ServerHarness.new():boot()
			local a = h:join(201)
			local b = h:join(202)
			h:fire(a, "JoinQueue", firstPad(h))
			h:fire(b, "JoinQueue", firstPad(h))
			h:advance(12)
			local startA = h:matchEvents(a, "start")[1]
			local startB = h:matchEvents(b, "start")[1]
			expect(startA).to.be.ok()
			expect(startB).to.be.ok()
			local MatchService = h:service("MatchService")
			local match = MatchService.getMatch(a)
			expect(match).to.equal(MatchService.getMatch(b))

			-- 맵의 유효한 자리 하나를 찾아 월드 좌표로 배치
			local MatchFactory = h:shared("Match/MatchFactory")
			local Placement = h:shared("Units/Placement")
			local area = MatchFactory.area(match.mapId)
			local spot
			for x = area.bounds.minX + 3, area.bounds.maxX - 3, 2 do
				for z = area.bounds.minZ + 3, area.bounds.maxZ - 3, 2 do
					if not spot and Placement.validate(area, {}, x, z, 1.5) then
						spot = { x, z }
					end
				end
			end
			h:fire(a, "PlaceUnit", 1, spot[1] + startA.origin[1], spot[2] + startA.origin[2])
			expect(#match.state.units).to.equal(1)
			expect(match.state.units[1].ownerId).to.equal(201)
			h:advance(0.5)
			expect(#h:messages(a, "Snapshot") > 0).to.equal(true)
		end)

		it("ends the match when everyone leaves", function()
			local h = ServerHarness.new():boot()
			local a = h:join(301)
			h:fire(a, "JoinQueue", firstPad(h))
			h:advance(12)
			local MatchService = h:service("MatchService")
			local match = MatchService.getMatch(a)
			expect(match).to.be.ok()
			h:leave(a)
			-- 전원 이탈: 재접속 유예 동안 멈춰 두었다가 종료
			expect(match.ended).to.equal(false)
			h:advance(MatchService.REJOIN_GRACE + 1)
			expect(match.ended).to.equal(true)
		end)
	end)

	-- 공통: 1인 매치 시작 후 (harness, player, match, startEvent)
	local function soloMatch(userId)
		local h = ServerHarness.new():boot()
		local p = h:join(userId)
		h:fire(p, "JoinQueue", firstPad(h))
		h:advance(12)
		local match = h:service("MatchService").getMatch(p)
		assert(match, "match did not start")
		return h, p, match, h:matchEvents(p, "start")[1]
	end

	local function validSpots(h, match, count)
		local MatchFactory = h:shared("Match/MatchFactory")
		local Placement = h:shared("Units/Placement")
		local area = MatchFactory.area(match.mapId)
		local spots = {}
		for x = area.bounds.minX + 3, area.bounds.maxX - 3, 4 do
			for z = area.bounds.minZ + 3, area.bounds.maxZ - 3, 4 do
				if #spots < count and Placement.validate(area, {}, x, z, 3) then
					table.insert(spots, { x, z })
				end
			end
		end
		return spots
	end

	describe("Leaving mid-wave / reconnect", function()
		it("grants the gems earned so far before the profile is released", function()
			local h, p, match = soloMatch(501)
			local ModeDefs = h:shared("Sim/ModeDefs")
			local before = h:invoke(p, "GetProfile").gems
			match.state.wavesCleared = 3
			h:leave(p)
			local saved = h.dataStores:GetDataStore("NBT_Profiles_v1").data["u_501"].data
			expect(saved.gems).to.equal(before + 3 * ModeDefs[match.modeId].gemsPerWave)
		end)

		it("rejoining the same server within the grace period resumes the match", function()
			local h, p, match = soloMatch(502)
			local spot = validSpots(h, match, 1)[1]
			local origin = match.origin
			h:fire(p, "PlaceUnit", 1, spot[1] + origin.X, spot[2] + origin.Z, 7)
			local volts = match.state.players[502].volts
			match.state.wavesCleared = 2
			h:leave(p)
			h:advance(20)
			local p2 = h:join(502)
			expect(h:service("MatchService").getMatch(p2)).to.equal(match)
			local start = h:matchEvents(p2, "start")[1]
			expect(start.rejoined).to.equal(true)
			expect(match.state.players[502].connected).to.equal(true)
			expect(match.state.players[502].volts).to.equal(volts) -- 볼트·유닛 유지
			expect(#match.state.units).to.equal(1)
			-- 끝날 때는 이미 받은 2웨이브분을 빼고 정산
			local ModeDefs = h:shared("Sim/ModeDefs")
			match.state.wavesCleared = 5
			expect(match.state:claimGems(502)).to.equal(3 * ModeDefs[match.modeId].gemsPerWave)
		end)

		it("does not rejoin after the grace period", function()
			local h, p, match = soloMatch(503)
			h:leave(p)
			h:advance(h:service("MatchService").REJOIN_GRACE + 2)
			expect(match.ended).to.equal(true)
			local p2 = h:join(503)
			expect(h:service("MatchService").getMatch(p2)).to.equal(nil)
		end)

		it("the match keeps running for the others while one player is away", function()
			local h = ServerHarness.new():boot()
			local a = h:join(511)
			local b = h:join(512)
			h:fire(a, "JoinQueue", firstPad(h))
			h:fire(b, "JoinQueue", firstPad(h))
			h:advance(12)
			local match = h:service("MatchService").getMatch(a)
			h:leave(a)
			local t0 = match.state.elapsed
			h:advance(2)
			expect(match.state.elapsed > t0).to.equal(true)
			expect(match.ended).to.equal(false)
		end)
	end)

	describe("Concurrent placement", function()
		it(
			"two players placing on the same spot in the same frame: exactly one wins, no volts lost",
			function()
				local h = ServerHarness.new():boot()
				local a = h:join(601)
				local b = h:join(602)
				h:fire(a, "JoinQueue", firstPad(h))
				h:fire(b, "JoinQueue", firstPad(h))
				h:advance(12)
				local match = h:service("MatchService").getMatch(a)
				local spot = validSpots(h, match, 1)[1]
				local o = match.origin
				local voltsB = match.state.players[602].volts
				-- 같은 프레임(시간 진행 없이) 두 요청
				h:fire(a, "PlaceUnit", 1, spot[1] + o.X, spot[2] + o.Z, 1)
				h:fire(b, "PlaceUnit", 1, spot[1] + o.X + 0.5, spot[2] + o.Z, 1)
				expect(#match.state.units).to.equal(1)
				local ra = h:matchEvents(a, "placeResult")[1]
				local rb = h:matchEvents(b, "placeResult")[1]
				expect(ra.ok).to.equal(true)
				expect(ra.req).to.equal(1)
				expect(rb.ok).to.equal(false)
				expect(rb.reason).to.equal("overlap")
				expect(match.state.players[602].volts).to.equal(voltsB)
			end
		)

		it("a burst of placements from one player never exceeds volts or caps", function()
			local h, p, match = soloMatch(603)
			local spots = validSpots(h, match, 30)
			local o = match.origin
			match.state.players[603].volts = 1000
			for i, spot in spots do
				h:fire(p, "PlaceUnit", 1, spot[1] + o.X, spot[2] + o.Z, i)
				h:advance(0.25) -- 레이트 리밋 회복
			end
			expect(match.state.players[603].volts >= 0).to.equal(true)
			local results = h:matchEvents(p, "placeResult")
			local okCount = 0
			for _, r in results do
				if r.ok then
					okCount += 1
				end
			end
			expect(okCount).to.equal(#match.state.units)
			expect(okCount <= 5).to.equal(true) -- 1000 볼트 / 200
		end)
	end)

	describe("Beat taps", function()
		it("judges taps with latency compensation and builds hype", function()
			local h, p, match = soloMatch(701)
			local BeatClock = h:shared("Beat/BeatClock")
			h:advance(3)
			-- 정확히 박에 맞춰 누른 입력이 50ms(단방향) 늦게 도착
			p.ping = 0.1
			local perfects = 0
			for _ = 1, 12 do
				local st = match.state
				local beat = st:beatIndex() + 1
				-- 다음 박 시작까지 진행 + 지연만큼 더
				while st:beatPosition() < beat do
					h:advance(1 / 60, 1 / 60)
				end
				h:advance(0.05, 0.05)
				h:fire(p, "BeatTap", beat)
				local tap = h:matchEvents(p, "tap")
				if tap[#tap] and tap[#tap].beat == beat and tap[#tap].judgement ~= "miss" then
					perfects += 1
				end
			end
			expect(perfects >= 10).to.equal(true)
			expect(#h:matchEvents(p, "hype") >= 1).to.equal(true)
			expect(BeatClock.HYPE_MAX > 0).to.equal(true)
		end)

		it("rejects duplicate, past and future beats", function()
			local _, _, match = soloMatch(702)
			local st = match.state
			local b = st:beatIndex()
			expect(st:beatTap(702, b, 0)).to.equal(true)
			expect(st:beatTap(702, b, 0)).to.equal(false) -- 같은 박 두 번
			expect(st:beatTap(702, b + 5, 0)).to.equal(false) -- 미래
			expect(st:beatTap(702, b - 10, 0)).to.equal(false) -- 과거
			expect(st:beatTap(702, 1.5, 0)).to.equal(false)
		end)
	end)

	describe("Shutdown", function()
		it("BindToClose releases every loaded profile", function()
			local h = ServerHarness.new():boot()
			h:join(401)
			h:join(402)
			h:shutdown()
			local store = h.dataStores:GetDataStore("NBT_Profiles_v1").data
			expect(store["u_401"].lock).to.equal(nil)
			expect(store["u_402"].lock).to.equal(nil)
		end)
	end)
end
