-- Quality Phase 9: 행성 장식 배치(Game/WorldLayout) — 원시 도형만, 패드·게이트 비움, 간격·개수·빛 상한, 시드 고정.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local WorldLayout = require(Game.WorldLayout)
	local Zones = require(Game.Config.Zones)
	local Tuning = require(Game.Config.Tuning)

	local KINDS = { crystal = true, lamp = true, ring = true, rock = true, path = true }

	describe("WorldLayout", function()
		it("builds the same layout every time (seeded)", function()
			for _, zone in Zones.list do
				local a, b = WorldLayout.build(zone.id), WorldLayout.build(zone.id)
				expect(#a).to.equal(#b)
				for i = 1, #a do
					expect(a[i].x).to.equal(b[i].x)
					expect(a[i].kind).to.equal(b[i].kind)
				end
			end
			expect(WorldLayout.build("meadow")[10].x ~= WorldLayout.build("frost")[10].x).to.equal(true)
		end)

		it("keeps the station pad, the sell range and the gate clear", function()
			expect(WorldLayout.PAD_CLEAR > Tuning.SELL_RANGE).to.equal(true)
			for _, zone in Zones.list do
				local radius = Zones.visuals[zone.id].radius
				for _, piece in WorldLayout.build(zone.id) do
					expect(KINDS[piece.kind]).to.equal(true)
					if piece.kind ~= "path" then
						expect(WorldLayout.isClear(piece.x, piece.z, radius)).to.equal(true)
					else
						-- 통로 불빛은 패드와 게이트 사이 바닥에만(납작해서 비행·판매를 막지 않음)
						expect(piece.z > 0 and piece.z < WorldLayout.GATE_OFFSET.z).to.equal(true)
					end
				end
			end
		end)

		it("spaces decorations apart and stays within the piece and light budgets", function()
			for _, zone in Zones.list do
				local pieces = WorldLayout.build(zone.id)
				expect(#pieces <= WorldLayout.MAX_PIECES).to.equal(true)
				expect(#pieces >= 30).to.equal(true)
				local lights = 0
				local solid = {}
				for _, piece in pieces do
					if piece.light then
						lights += 1
					end
					if piece.kind ~= "path" then
						table.insert(solid, piece)
					end
					for _, c in piece.color do
						expect(c >= 0 and c <= 255 and c % 1 == 0).to.equal(true)
					end
				end
				expect(lights <= WorldLayout.MAX_LIGHTS).to.equal(true)
				for i = 1, #solid do
					for j = i + 1, #solid do
						local d = math.sqrt((solid[i].x - solid[j].x) ^ 2 + (solid[i].z - solid[j].z) ^ 2)
						expect(d >= WorldLayout.MIN_SPACING).to.equal(true)
					end
				end
			end
		end)

		it("only allows primitive shapes and the two materials", function()
			expect(table.concat(WorldLayout.ALLOWED_MATERIALS, ",")).to.equal("Neon,SmoothPlastic")
			expect(table.concat(WorldLayout.ALLOWED_CLASSES, ",")).to.equal("Part,WedgePart")
		end)
	end)
end
