return function()
	-- Phase 9 월드·비주얼: 원시 도형(블록·원기둥·구·쐐기) + Neon/SmoothPlastic 만, 장식은 배치 영역 밖,
	-- 파트 예산, 로비 무대, 조명 설정, 실제 Instance 생성(WedgePart·매끈한 표면)
	local ctx = Loader.new()
	local MapBuilder = ctx:shared("Maps/MapBuilder")
	local MapDefs = ctx:shared("Maps/MapDefs")
	local LobbyBuilder = ctx:shared("Maps/LobbyBuilder")
	local LightingConfig = ctx:shared("World/LightingConfig")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local Placement = ctx:shared("Units/Placement")

	local SHAPES = { Block = "Part", Cylinder = "Part", Ball = "Part", Wedge = "WedgePart" }

	local function checkSpec(s)
		expect(SHAPES[s.shape]).to.be.ok()
		expect(s.className).to.equal(SHAPES[s.shape])
		expect(table.find(MapBuilder.MATERIALS, s.material) ~= nil).to.equal(true)
		expect(s.transparency >= 0 and s.transparency < 1).to.equal(true)
		local lower = string.lower(s.name)
		for _, banned in { "bri" .. "ck", "le" .. "go", "stud", "offic" .. "ial" } do
			expect(string.find(lower, banned, 1, true)).to.equal(nil)
		end
	end

	-- 회전을 반영한 XZ 경계 상자 (8개 꼭짓점)
	local function aabb(s)
		local h = s.size / 2
		local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local p = s.cframe * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)
					minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
					minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
				end
			end
		end
		return minX, maxX, minZ, maxZ
	end

	describe("Map art rules", function()
		it("uses only primitive shapes with Neon or SmoothPlastic, inside the part budget", function()
			for _, def in MapDefs do
				local parts = MapBuilder.build(def)
				expect(#parts <= MapBuilder.PART_BUDGET).to.equal(true)
				local wedges = 0
				for _, s in parts do
					checkSpec(s)
					if s.shape == "Wedge" then
						wedges += 1
					end
				end
				expect(wedges >= 3).to.equal(true) -- 쐐기 장식이 실제로 쓰였다
			end
		end)
		it("every decoration stays outside the buildable area and away from the path", function()
			for _, def in MapDefs do
				local area = MatchFactory.area(def.id)
				local b = def.bounds
				local decos = 0
				for _, s in MapBuilder.build(def) do
					if string.match(s.name, "^Deco") then
						decos += 1
						local p = s.cframe.Position
						local x0, x1, z0, z1 = aabb(s)
						local overlapsArea = x1 > b.minX and x0 < b.maxX and z1 > b.minZ and z0 < b.maxZ
						if overlapsArea then
							error(def.id .. ": " .. s.name .. " overlaps the buildable area")
						end
						expect(area.path:distanceToPoint(p) > def.pathWidth / 2).to.equal(true)
						-- 배치 판정도 그 자리를 거부한다 (영역 밖)
						expect((Placement.validate(area, {}, p.X, p.Z, 1))).to.equal(false)
					end
				end
				expect(decos >= 25).to.equal(true)
			end
		end)
		it("the path uses SmoothPlastic now (no other materials)", function()
			for _, s in MapBuilder.build(MapDefs.neon_avenue) do
				if string.match(s.name, "^Path%d") or string.match(s.name, "^Corner") then
					expect(s.material).to.equal("SmoothPlastic")
				end
			end
		end)
		it("is still deterministic", function()
			local a = MapBuilder.build(MapDefs.rooftop_fest)
			local b2 = MapBuilder.build(MapDefs.rooftop_fest)
			expect(#a).to.equal(#b2)
			for i = 1, #a do
				expect(a[i].name).to.equal(b2[i].name)
				expect((a[i].cframe.Position - b2[i].cframe.Position).Magnitude < 1e-6).to.equal(true)
			end
		end)
	end)

	describe("Lobby stage", function()
		it("decorates the lobby with primitives outside the pad area and on the floor", function()
			local parts = LobbyBuilder.build()
			expect(#parts >= 15 and #parts <= 60).to.equal(true)
			local k = LobbyBuilder.KEEP_OUT
			local c, size = LobbyBuilder.FLOOR_CENTER, LobbyBuilder.FLOOR_SIZE
			for _, s in parts do
				checkSpec(s)
				local p = s.cframe.Position
				local inPads = p.X > k.minX and p.X < k.maxX and p.Z > k.minZ and p.Z < k.maxZ
				expect(inPads).to.equal(false)
				expect(math.abs(p.X - c.X) <= size.X / 2 and math.abs(p.Z - c.Z) <= size.Z / 2).to.equal(true)
			end
		end)
	end)

	describe("Lighting", function()
		it("has a night stage setup with sane values", function()
			local P = LightingConfig.PROPERTIES
			expect(P.ClockTime >= 0 and P.ClockTime < 24).to.equal(true)
			expect(P.Brightness > 0 and P.Brightness <= 3).to.equal(true)
			expect(P.FogEnd > P.FogStart).to.equal(true)
			for _, e in LightingConfig.EFFECTS do
				expect(
					e.className == "BloomEffect"
						or e.className == "ColorCorrectionEffect"
						or e.className == "Atmosphere"
				).to.equal(true)
			end
		end)
		it("applies to a real Lighting instance once (no duplicate effects)", function()
			local LightingService = ctx:server("Services/LightingService")
			local lighting = Instance.new("Lighting")
			local applied = LightingService.apply(lighting)
			LightingService.apply(lighting)
			local n = 0
			for _ in LightingConfig.PROPERTIES do
				n += 1
			end
			expect(applied).to.equal(n)
			expect(lighting.ClockTime).to.near(LightingConfig.PROPERTIES.ClockTime)
			expect(#lighting:GetChildren()).to.equal(#LightingConfig.EFFECTS)
			expect(lighting:FindFirstChild("NeonBloom").Intensity).to.near(0.7)
		end)
		it("the server applies lighting at boot", function()
			local h = ServerHarness.new():boot()
			local lighting = h.ctx.game:GetService("Lighting")
			expect(lighting:FindFirstChild("NeonBloom")).to.be.ok()
			h:assertNoErrors()
		end)
	end)

	describe("MapService builds real instances", function()
		it("wedges become WedgePart, every surface is smooth", function()
			local MapService = ctx:server("Services/MapService")
			local model = Instance.new("Model")
			local n = MapService.spawn(MapBuilder.build(MapDefs.subway_echo), model, CFrame.new(400, 0, 0))
			expect(n).to.equal(#model:GetChildren())
			local wedges = 0
			for _, part in model:GetChildren() do
				if part.ClassName == "WedgePart" then
					wedges += 1
				end
				expect(part.TopSurface).to.equal(Enum.SurfaceType.Smooth)
				expect(part.BottomSurface).to.equal(Enum.SurfaceType.Smooth)
				expect(part.Material == Enum.Material.Neon or part.Material == Enum.Material.SmoothPlastic).to.equal(
					true
				)
			end
			expect(wedges >= 3).to.equal(true)
		end)
	end)
end
