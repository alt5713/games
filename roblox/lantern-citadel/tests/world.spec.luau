--[[
	품질 Phase 9: 월드·비주얼 — 원시 도형(상자·쐐기·원기둥·공) + SmoothPlastic/Neon 만, 장식은 길·전투를 막지 않음,
	네온 장식 색은 예고 색(노랑·빨강)과 멀리, 조명·안개는 예고가 보일 만큼, 외부 에셋·스터드 표면 없음
]]
return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Decor = require(Shared.Game.Decor)
	local Layout = require(Shared.Game.Layout)
	local Strings = require(Shared.Game.Locale.Strings)
	local WorldStyle = require(Shared.Game.Config.WorldStyle)
	local fs = LUNE_FS

	local function readAll(dir, out)
		out = out or {}
		for _, entry in fs.readDir(dir) do
			local path = dir .. "/" .. entry
			if fs.isDir(path) then
				readAll(path, out)
			elseif entry:match("%.luau$") then
				out[path] = fs.readFile(path)
			end
		end
		return out
	end

	local function oneOf(list, value)
		return table.find(list, value) ~= nil
	end

	describe("decor (primitive shapes only)", function()
		local pieces = Decor.list()

		it(
			"uses only blocks/wedges/cylinders/balls in SmoothPlastic or Neon, within the part budget",
			function()
				expect(#pieces > 40).to.equal(true)
				expect(#pieces <= WorldStyle.DECOR_BUDGET).to.equal(true)
				for _, p in pieces do
					expect(oneOf(WorldStyle.KINDS, p.kind)).to.equal(true)
					expect(oneOf(WorldStyle.MATERIALS, p.material)).to.equal(true)
					expect(WorldStyle.COLORS[p.color]).to.be.ok()
					expect(p.sx > 0 and p.sy > 0 and p.sz > 0).to.equal(true)
					expect(Strings.has(p.zone)).to.equal(true)
				end
			end
		)

		it(
			"decorates every area: corridor, stairs, cloister, courtyard guide lights, arena, lanterns",
			function()
				local zones = {}
				for _, p in pieces do
					zones[p.zone] = (zones[p.zone] or 0) + 1
				end
				for _, zone in
					{ "zone.corridor", "zone.stairs", "zone.cloister", "zone.courtyard", "zone.arena" }
				do
					expect((zones[zone] or 0) > 0).to.equal(true)
				end
				local halos = 0
				for _, p in pieces do
					if p.name == "LanternHalo" then
						halos += 1
					end
				end
				expect(halos).to.equal(#Layout.lanterns)
			end
		)

		it(
			"never blocks the walkway: corridor and stair pieces hug the walls, guide lights lie flat on the floor",
			function()
				for _, p in pieces do
					if p.zone == "zone.corridor" then
						expect(math.abs(p.x) - p.sx / 2 >= Layout.corridor.maxX - 1.5 - 1e-6).to.equal(true)
					elseif p.zone == "zone.stairs" then
						expect(math.abs(p.x) >= Layout.stairs.maxX - 1).to.equal(true)
					elseif p.name == "GuideLight" then
						expect(p.y < 0.2 and p.sx <= 0.2).to.equal(true)
					end
				end
			end
		)

		it("neon decor colours stay far from the telegraph colours (yellow = block, red = roll)", function()
			for _, p in pieces do
				if p.material == "Neon" then
					for _, warn in WorldStyle.TELEGRAPH do
						expect(
							WorldStyle.distance(WorldStyle.COLORS[p.color], warn)
								>= WorldStyle.MIN_TELEGRAPH_DISTANCE
						).to.equal(true)
					end
				end
			end
		end)

		it("lighting and fog keep the arena readable", function()
			local L = WorldStyle.LIGHTING
			expect(L.density <= 0.45).to.equal(true)
			expect(L.fogEnd >= Layout.arena.radius * 6).to.equal(true)
			expect(L.brightness >= 1).to.equal(true)
			expect(L.bloomThreshold >= 0.8).to.equal(true) -- 네온만 번짐(화면 전체가 뿌옇지 않게)
			expect(WorldStyle.LANTERN.range >= 24).to.equal(true)
		end)
	end)

	describe("whole codebase (source scan)", function()
		it(
			"only SmoothPlastic and Neon materials, smooth surfaces, no meshes/images/external assets",
			function()
				for path, source in readAll("src") do
					for material in source:gmatch("Enum%.Material%.(%w+)") do
						if material ~= "SmoothPlastic" and material ~= "Neon" then
							error(path .. ": material " .. material)
						end
					end
					for surface in source:gmatch("Enum%.SurfaceType%.(%w+)") do
						if surface ~= "Smooth" then
							error(path .. ": surface " .. surface)
						end
					end
					for _, banned in
						{
							"MeshPart",
							"SpecialMesh",
							'"Decal"',
							'"Texture"',
							"rbxassetid://",
							"http://",
							"https://",
						}
					do
						if source:find(banned, 1, true) then
							error(path .. ": " .. banned)
						end
					end
				end
			end
		)

		it("no toy-brick look or words anywhere players can see (names, strings, decor)", function()
			local words = { "lego", "brick", "stud", "레고", "브릭", "스터드 블록" }
			local texts = {}
			for _, locale in Strings.LOCALES do
				for _, text in Strings.table(locale) do
					table.insert(texts, text)
				end
			end
			for _, p in Decor.list() do
				table.insert(texts, p.name)
			end
			for _, text in texts do
				local lower = text:lower()
				for _, word in words do
					expect(lower:find(word, 1, true)).to.equal(nil)
				end
			end
			expect(Strings.STUDIO).to.equal("StarRoad 게임개발센터")
		end)

		it("the build helper always makes smooth (stud-free) parts", function()
			local build = fs.readFile("src/server/Render/Build.luau")
			expect(build:find("TopSurface = Enum.SurfaceType.Smooth", 1, true) ~= nil).to.equal(true)
			expect(build:find("BottomSurface = Enum.SurfaceType.Smooth", 1, true) ~= nil).to.equal(true)
			expect(build:find("Material = Enum.Material.SmoothPlastic", 1, true) ~= nil).to.equal(true)
		end)
	end)
end
