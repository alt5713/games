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
			expect(match.ended).to.equal(true)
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
