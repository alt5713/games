return function()
	local ctx = Loader.new()
	local MapDefs = ctx:shared("Maps/MapDefs")
	local MapBuilder = ctx:shared("Maps/MapBuilder")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local Placement = ctx:shared("Units/Placement")
	local GameConfig = ctx:shared("Config/GameConfig")

	describe("MapDefs", function()
		it("defines exactly the three configured maps", function()
			local n = 0
			for id in MapDefs do
				n += 1
				expect(GameConfig.isMap(id)).to.equal(true)
			end
			expect(n).to.equal(3)
		end)
		it("keeps waypoints inside bounds and blocked zones off the path", function()
			for _, def in MapDefs do
				local area = MatchFactory.area(def.id)
				for _, p in def.waypoints do
					expect(p.X >= def.bounds.minX and p.X <= def.bounds.maxX).to.equal(true)
					expect(p.Z >= def.bounds.minZ and p.Z <= def.bounds.maxZ).to.equal(true)
				end
				for _, zone in def.blocked do
					expect(area.path:distanceToPoint(zone.center) > def.pathWidth / 2 + zone.radius).to.equal(
						true
					)
				end
				expect(area.path.length > 200).to.equal(true)
			end
		end)
		it("has enough buildable spots near the path", function()
			for _, def in MapDefs do
				local area = MatchFactory.area(def.id)
				local spots = 0
				for x = def.bounds.minX, def.bounds.maxX, 4 do
					for z = def.bounds.minZ, def.bounds.maxZ, 4 do
						local ok = Placement.validate(area, {}, x, z, 1.5)
						if ok and area.path:distanceToPoint(Vector3.new(x, 0, z)) < 14 then
							spots += 1
						end
					end
				end
				expect(spots >= 40).to.equal(true)
			end
		end)
	end)

	describe("MapBuilder", function()
		it("is deterministic per map", function()
			for _, def in MapDefs do
				local a, b = MapBuilder.build(def), MapBuilder.build(def)
				expect(#a).to.equal(#b)
				for i = 1, #a do
					expect(a[i].name).to.equal(b[i].name)
					expect(a[i].size).to.equal(b[i].size)
				end
			end
		end)
		it("creates one path part per segment, spawn gate, core and blocked decor", function()
			for _, def in MapDefs do
				local names = {}
				for _, s in MapBuilder.build(def) do
					names[s.name] = s
				end
				for i = 1, #def.waypoints - 1 do
					expect(names["Path" .. i]).to.be.ok()
				end
				expect(names.SpawnGate).to.be.ok()
				expect(names.Core).to.be.ok()
				expect(names.Ground).to.be.ok()
				for i = 1, #def.blocked do
					expect(names["Speaker" .. i]).to.be.ok()
				end
			end
		end)
		it("path parts cover their segment length", function()
			local def = MapDefs.neon_avenue
			local parts = MapBuilder.build(def)
			for _, s in parts do
				local i = tonumber(string.match(s.name, "^Path(%d+)$"))
				if i then
					local len = (def.waypoints[i + 1] - def.waypoints[i]).Magnitude
					expect(s.size.Z).to.near(len, 1e-6)
					local mid = (def.waypoints[i] + def.waypoints[i + 1]) / 2
					expect((s.cframe.Position - mid).Magnitude < 0.2).to.equal(true)
				end
			end
		end)
		it("decorative pillars stay outside the buildable area", function()
			for _, def in MapDefs do
				for _, s in MapBuilder.build(def) do
					if string.match(s.name, "^Pillar") then
						local p = s.cframe.Position
						local inside = p.X > def.bounds.minX
							and p.X < def.bounds.maxX
							and p.Z > def.bounds.minZ
							and p.Z < def.bounds.maxZ
						expect(inside).to.equal(false)
					end
				end
			end
		end)
		it("uses only valid materials and shapes", function()
			for _, def in MapDefs do
				for _, s in MapBuilder.build(def) do
					expect((Enum.Material :: any)[s.material] ~= nil).to.equal(true)
					expect((Enum.PartType :: any)[s.shape] ~= nil).to.equal(true)
				end
			end
		end)
	end)

	describe("Playability smoke test", function()
		-- 각 맵에서 간단한 봇이 길 옆에 유닛을 배치해 초반 웨이브를 막을 수 있는지
		local function bot(mapId, mode, waves)
			local m = MatchFactory.create(mapId, mode, {
				{
					userId = 1,
					loadout = {
						{ defId = "kick_drummer", evolved = false },
						{ defId = "synth_caster", evolved = false },
					},
				},
			}, { intermission = 2 })
			local def = MapDefs[mapId]
			local area = MatchFactory.area(mapId)
			local candidates = {}
			for x = def.bounds.minX, def.bounds.maxX, 3 do
				for z = def.bounds.minZ, def.bounds.maxZ, 3 do
					local d = area.path:distanceToPoint(Vector3.new(x, 0, z))
					if d < 9 then
						table.insert(candidates, { x = x, z = z, s = (x * 31 + z * 17) % 97 })
					end
				end
			end
			table.sort(candidates, function(a, b)
				return a.s < b.s
			end)
			local ci = 1
			local function spend()
				for _ = 1, 50 do
					local c = candidates[ci]
					if not c then
						return
					end
					local slot = if m.players[1].volts >= 450 and ci % 2 == 0 then 2 else 1
					local ok, reason = m:place(1, slot, c.x, c.z)
					if ok or reason ~= "not_enough" then
						ci += 1
					end
					if not ok and reason == "not_enough" then
						-- 업그레이드로 남은 볼트 사용
						for _, u in m.units do
							m:upgrade(1, u.id)
						end
						return
					end
				end
			end
			m:startWave(1)
			local t = 0
			while m.wavesCleared < waves and not m:isOver() and t < 2000 do
				m:tick(0.25)
				t += 0.25
				spend()
			end
			return m
		end

		for _, mapId in { "neon_avenue", "subway_echo", "rooftop_fest" } do
			it(mapId .. ": first 5 normal waves are survivable", function()
				local m = bot(mapId, "normal", 5)
				expect(m.wavesCleared >= 5).to.equal(true)
				expect(m.sim.lives > 50).to.equal(true)
			end)
		end
	end)
end
