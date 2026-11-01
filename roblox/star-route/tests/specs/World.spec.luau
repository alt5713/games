-- Quality Phase 9: 월드 장식 배치(WorldLayout) 규칙 — 원시 도형·Neon/SmoothPlastic 만, 날 길 비우기, 개수 상한, 고정 배치.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local WorldLayout = require(Game.WorldLayout)
	local Systems = require(Game.Config.Systems)
	local Raid = require(Game.Config.Raid)
	local Tuning = require(Game.Config.Tuning)

	describe("World decoration layout", function()
		it("uses only primitive shapes with Neon or SmoothPlastic", function()
			for _, zone in Systems.list do
				for _, p in WorldLayout.forSystem(zone.id) do
					expect(WorldLayout.SHAPES[p.shape]).to.equal(true)
					expect(WorldLayout.MATERIALS[p.material]).to.equal(true)
					expect(#p.size).to.equal(3)
					for _, v in p.size do
						expect(v > 0 and v < 600).to.equal(true)
					end
					for _, c in p.color do
						expect(c >= 0 and c <= 255).to.equal(true)
					end
					expect(p.transparency >= 0 and p.transparency < 1).to.equal(true)
				end
			end
		end)

		it("keeps every system under the decoration budget and inside the play area or sky", function()
			for _, zone in Systems.list do
				local pieces = WorldLayout.forSystem(zone.id)
				expect(#pieces > 30).to.equal(true)
				expect(#pieces <= WorldLayout.MAX_PER_SYSTEM).to.equal(true)
				for _, p in pieces do
					local flat = math.sqrt(p.offset[1] ^ 2 + p.offset[3] ^ 2)
					if p.name ~= "Nebula" then
						expect(flat <= Tuning.SYSTEM_RADIUS).to.equal(true)
					end
				end
			end
		end)

		it("never blocks the docking lane at flight height", function()
			for _, zone in Systems.list do
				for _, p in WorldLayout.forSystem(zone.id) do
					expect(WorldLayout.blocksDockLane(p)).to.equal(false)
				end
			end
		end)

		it("marks the pirate-safe circle only in yellow systems, at the real safe radius", function()
			for _, zone in Systems.list do
				local buoys = 0
				for _, p in WorldLayout.forSystem(zone.id) do
					if p.name == "SafeBuoy" then
						buoys += 1
						local flat = math.sqrt(p.offset[1] ^ 2 + p.offset[3] ^ 2)
						expect(math.abs(flat - Raid.SAFE_RADIUS) < 0.01).to.equal(true)
					end
				end
				if Systems.info[zone.id].safety == "yellow" then
					expect(buoys > 0).to.equal(true)
				else
					expect(buoys).to.equal(0)
				end
			end
		end)

		it("is the same every time (fixed seeds), and systems look different", function()
			local a = WorldLayout.forSystem("sunset")
			local b = WorldLayout.forSystem("sunset")
			expect(#a).to.equal(#b)
			for i, p in a do
				expect(p.name).to.equal(b[i].name)
				expect(p.offset[1]).to.equal(b[i].offset[1])
				expect(p.offset[3]).to.equal(b[i].offset[3])
			end
			local anchorNebula, sunsetNebula
			for _, p in WorldLayout.forSystem("anchor") do
				if p.name == "Nebula" then
					anchorNebula = p.color
				end
			end
			for _, p in a do
				if p.name == "Nebula" then
					sunsetNebula = p.color
				end
			end
			expect(anchorNebula[1] ~= sunsetNebula[1] or anchorNebula[2] ~= sunsetNebula[2]).to.equal(true)
			expect(#WorldLayout.forSystem("nowhere")).to.equal(0)
		end)

		it("uses only plain descriptive part names (no brand words)", function()
			local allowed = {
				DeckLight = true,
				Antenna = true,
				AntennaTip = true,
				SolarPanel = true,
				GuideLight = true,
				SafeBuoy = true,
				PlanetBand = true,
				Moonlet = true,
				Pebble = true,
				Nebula = true,
			}
			for _, zone in Systems.list do
				for _, p in WorldLayout.forSystem(zone.id) do
					expect(allowed[p.name]).to.equal(true)
				end
			end
		end)
	end)
end
