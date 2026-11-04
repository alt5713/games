--!strict
-- 로비 무대 장식 사양 (순수). 서버 LobbyService 가 MapService.spawn 으로 만든다.
-- 맵과 같은 규칙: 기본 도형(블록·원기둥·쐐기)만, 재질 Neon·SmoothPlastic, 매끈한 표면. 패드·스폰 자리는 비워 둔다.

local MapBuilder = require(script.Parent.MapBuilder)

local LobbyBuilder = {}

-- 로비 바닥 (LobbyService 와 같은 값)
LobbyBuilder.FLOOR_CENTER = Vector3.new(0, 0, 28)
LobbyBuilder.FLOOR_SIZE = Vector3.new(80, 1, 70)
-- 패드·스폰이 있는 가운데 영역 (장식 금지)
LobbyBuilder.KEEP_OUT = { minX = -22, maxX = 22, minZ = 6, maxZ = 50 }

local ACCENT = Color3.fromRGB(255, 70, 200)
local ACCENT2 = Color3.fromRGB(70, 220, 255)
local DARK = Color3.fromRGB(24, 22, 40)

function LobbyBuilder.build(): { MapBuilder.PartSpec }
	local spec = MapBuilder.spec
	local parts = {}
	local c, size = LobbyBuilder.FLOOR_CENTER, LobbyBuilder.FLOOR_SIZE
	local hx, hz = size.X / 2, size.Z / 2
	-- 1) 바닥 가장자리 네온 띠
	for _, st in
		{
			{ id = "N", size = Vector3.new(size.X, 0.3, 0.6), pos = Vector3.new(c.X, 0.15, c.Z + hz - 0.5) },
			{ id = "S", size = Vector3.new(size.X, 0.3, 0.6), pos = Vector3.new(c.X, 0.15, c.Z - hz + 0.5) },
			{ id = "E", size = Vector3.new(0.6, 0.3, size.Z), pos = Vector3.new(c.X + hx - 0.5, 0.15, c.Z) },
			{ id = "W", size = Vector3.new(0.6, 0.3, size.Z), pos = Vector3.new(c.X - hx + 0.5, 0.15, c.Z) },
		}
	do
		table.insert(
			parts,
			spec("LobbyStrip" .. st.id, "Block", st.size, CFrame.new(st.pos), ACCENT2, "Neon", 0, false)
		)
	end
	-- 2) 북쪽 무대: 바닥판 + 쐐기 계단 + 조명 바 + 스피커 탑 2개
	local stageZ = c.Z + hz - 6
	local stage = CFrame.lookAt(Vector3.new(0, 0.75, stageZ), Vector3.new(0, 0.75, stageZ - 1))
	table.insert(parts, spec("LobbyStage", "Block", Vector3.new(30, 1.5, 8), stage, DARK, "SmoothPlastic"))
	table.insert(
		parts,
		spec(
			"LobbyStageStep",
			"Wedge",
			Vector3.new(30, 1.5, 2.5),
			stage * CFrame.new(0, 0, -5.25),
			Color3.fromRGB(44, 38, 80),
			"SmoothPlastic"
		)
	)
	table.insert(
		parts,
		spec(
			"LobbyLightBar",
			"Block",
			Vector3.new(30, 0.5, 0.5),
			CFrame.new(0, 9, stageZ + 2),
			ACCENT,
			"Neon",
			0,
			false
		)
	)
	for i = -1, 1, 2 do
		local x = i * 18
		table.insert(
			parts,
			spec(
				"LobbyTower" .. i,
				"Block",
				Vector3.new(4, 8, 4),
				CFrame.new(x, 4, stageZ),
				Color3.fromRGB(16, 16, 22),
				"SmoothPlastic"
			)
		)
		for j = 1, 2 do
			table.insert(
				parts,
				spec(
					"LobbyTowerCone" .. i .. "_" .. j,
					"Cylinder",
					Vector3.new(0.3, 2.6, 2.6),
					CFrame.new(x, 2 + j * 2.6, stageZ - 2.05) * CFrame.Angles(0, math.rad(90), 0),
					if j == 1 then ACCENT else ACCENT2,
					"Neon",
					0,
					false
				)
			)
		end
	end
	-- 3) 남쪽 이퀄라이저 막대 10개 (결정적 높이)
	for i = 1, 10 do
		local h = 2 + ((i * 37) % 7)
		table.insert(
			parts,
			spec(
				"LobbyEq" .. i,
				"Block",
				Vector3.new(2.4, h, 1),
				CFrame.new(-hx + 6 + (i - 1) * ((size.X - 12) / 9), h / 2, c.Z - hz + 3),
				if i % 2 == 0 then ACCENT else ACCENT2,
				"Neon",
				0.1,
				false
			)
		)
	end
	return parts
end

return LobbyBuilder
