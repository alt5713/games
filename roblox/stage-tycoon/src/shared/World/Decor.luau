--!strict
--[[
	월드 장식 설계 (품질 Phase 9). 오리지널 원시 도형만 쓴다:
	  모양  : Block(Part) · Wedge(WedgePart) · Cylinder(Part.Shape)
	  재질  : Neon · SmoothPlastic  (표면은 모두 Smooth — 스터드·브릭 모양 없음)
	실존 아이돌·인물·로고·타 IP 를 본뜨지 않은 추상적인 무대 장치(조명 탑·트러스·가로등·관객 계단)다.
	서버 WorldService 가 이 목록대로 파트를 만든다. 순수 데이터라 Decor.spec 이 재질·모양·개수·겹침을 검사한다.

	좌표는 플롯 중심(바닥 윗면) 기준 스터드. rotation 은 도 단위(x, y, z)이며
	CFrame.Angles(0, y, 0) * CFrame.Angles(x, 0, z) 순서(먼저 돌려 세우고, 그다음 기울이기)로 적용한다.
	원기둥(Cylinder)은 축이 X 방향이라 세우려면 z = 90 이다.
]]

local Decor = {}

export type Light = { kind: string, brightness: number, range: number, angle: number? }
export type Piece = {
	name: string,
	shape: string, -- "Block" | "Wedge" | "Cylinder"
	size: Vector3,
	offset: Vector3,
	rotation: Vector3?,
	color: { number },
	material: string, -- "Neon" | "SmoothPlastic"
	transparency: number?,
	light: Light?,
}

Decor.ALLOWED_SHAPES = table.freeze({ Block = true, Wedge = true, Cylinder = true })
Decor.ALLOWED_MATERIALS = table.freeze({ Neon = true, SmoothPlastic = true })
Decor.PART_BUDGET_PER_PLOT = 40
Decor.PART_BUDGET_LOBBY = 24

local PINK = { 255, 120, 190 }
local GOLD = { 255, 210, 110 }
local SKY = { 120, 200, 255 }
local STEEL = { 70, 66, 92 }
local CURB = { 52, 48, 72 }

local function piece(
	name: string,
	shape: string,
	size: Vector3,
	offset: Vector3,
	color: { number },
	material: string,
	extra: { [string]: any }?
): Piece
	local result: { [string]: any } = {
		name = name,
		shape = shape,
		size = size,
		offset = offset,
		color = color,
		material = material,
	}
	if extra then
		for key, value in extra do
			result[key] = value
		end
	end
	return result :: any
end

-- 플롯 하나의 장식 (무대 양옆 조명 탑 + 트러스, 가로등, 둘레 턱, 입구 경사로)
function Decor.plotPieces(): { Piece }
	local pieces: { Piece } = {}
	-- 무대 뒤 양옆 조명 탑(원기둥) + 위쪽 트러스(막대) + 탑 위 스포트라이트(네온 원기둥 + SpotLight)
	for _, side in { -1, 1 } do
		local x = side * 42
		table.insert(
			pieces,
			piece(
				"LightTower",
				"Cylinder",
				Vector3.new(22, 2, 2),
				Vector3.new(x, 11, -52),
				STEEL,
				"SmoothPlastic",
				{ rotation = Vector3.new(0, 0, 90) }
			)
		)
		table.insert(
			pieces,
			piece(
				"Spotlight",
				"Cylinder",
				Vector3.new(2, 2.4, 2.4),
				Vector3.new(x - side * 1.5, 22.5, -50),
				GOLD,
				"Neon",
				{
					-- 무대(+Z) 쪽을 보고 아래로 35도 기울인다. SpotLight 는 앞면(Front)으로 비춘다.
					rotation = Vector3.new(-35, 180, 0),
					light = { kind = "Spot", brightness = 3, range = 50, angle = 50 },
				}
			)
		)
	end
	table.insert(
		pieces,
		piece("Truss", "Block", Vector3.new(86, 1.2, 1.2), Vector3.new(0, 22, -52), STEEL, "SmoothPlastic")
	)
	table.insert(
		pieces,
		piece("TrussGlow", "Block", Vector3.new(80, 0.4, 0.4), Vector3.new(0, 21.2, -51.4), PINK, "Neon")
	)
	-- 둘레 가로등 (원기둥 기둥 + 네온 원기둥 갓)
	for _, x in { -57, 57 } do
		for _, z in { -30, 0, 30 } do
			table.insert(
				pieces,
				piece(
					"LampPost",
					"Cylinder",
					Vector3.new(10, 0.8, 0.8),
					Vector3.new(x, 5, z),
					STEEL,
					"SmoothPlastic",
					{ rotation = Vector3.new(0, 0, 90) }
				)
			)
			table.insert(
				pieces,
				piece(
					"LampGlow",
					"Cylinder",
					Vector3.new(1, 2.2, 2.2),
					Vector3.new(x, 10.5, z),
					SKY,
					"Neon",
					{
						rotation = Vector3.new(0, 0, 90),
						light = { kind = "Point", brightness = 1.2, range = 18 },
					}
				)
			)
		end
	end
	-- 둘레 낮은 턱 (뒤·양옆) + 앞쪽 입구 양옆 턱
	table.insert(
		pieces,
		piece("CurbBack", "Block", Vector3.new(120, 1, 2), Vector3.new(0, 0.5, -59), CURB, "SmoothPlastic")
	)
	for _, x in { -59, 59 } do
		table.insert(
			pieces,
			piece("CurbSide", "Block", Vector3.new(2, 1, 116), Vector3.new(x, 0.5, 0), CURB, "SmoothPlastic")
		)
	end
	for _, x in { -36, 36 } do
		table.insert(
			pieces,
			piece("CurbFront", "Block", Vector3.new(44, 1, 2), Vector3.new(x, 0.5, 59), CURB, "SmoothPlastic")
		)
	end
	-- 입구 경사로(쐐기) — 통로 쪽에서 플롯으로 올라오는 느낌
	table.insert(
		pieces,
		piece(
			"EntryRamp",
			"Wedge",
			Vector3.new(24, 0.6, 4),
			Vector3.new(0, 0.3, 60),
			PINK,
			"SmoothPlastic",
			{ rotation = Vector3.new(0, 180, 0) }
		)
	)
	-- 입구 네온 띠
	table.insert(
		pieces,
		piece("EntryGlow", "Block", Vector3.new(24, 0.2, 0.6), Vector3.new(0, 0.7, 57.6), PINK, "Neon")
	)
	return pieces
end

-- 로비(리더보드 앞 통로) 장식: 둥근 작은 무대 + 네온 고리 + 계단(쐐기) + 아치
function Decor.lobbyPieces(): { Piece }
	local pieces: { Piece } = {}
	table.insert(
		pieces,
		piece(
			"PlazaStage",
			"Cylinder",
			Vector3.new(1, 16, 16),
			Vector3.new(0, 0.5, 14),
			{ 80, 70, 120 },
			"SmoothPlastic",
			{ rotation = Vector3.new(0, 0, 90) }
		)
	)
	table.insert(
		pieces,
		piece(
			"PlazaRing",
			"Cylinder",
			Vector3.new(0.3, 16.6, 16.6),
			Vector3.new(0, 0.9, 14),
			PINK,
			"Neon",
			{ rotation = Vector3.new(0, 0, 90), transparency = 0.3 }
		)
	)
	for index, z in { 23, 5 } do
		table.insert(
			pieces,
			piece(
				"PlazaStep",
				"Wedge",
				Vector3.new(6, 1, 2.5),
				Vector3.new(0, 0.5, z),
				{ 80, 70, 120 },
				"SmoothPlastic",
				{ rotation = Vector3.new(0, if index == 1 then 0 else 180, 0) }
			)
		)
	end
	-- 아치: 기둥 둘 + 윗보 + 네온 띠
	for _, x in { -14, 14 } do
		table.insert(
			pieces,
			piece(
				"ArchPillar",
				"Block",
				Vector3.new(1.6, 14, 1.6),
				Vector3.new(x, 7, 26),
				STEEL,
				"SmoothPlastic"
			)
		)
	end
	table.insert(
		pieces,
		piece("ArchBeam", "Block", Vector3.new(30, 2, 1.6), Vector3.new(0, 15, 26), STEEL, "SmoothPlastic")
	)
	table.insert(
		pieces,
		piece(
			"ArchGlow",
			"Block",
			Vector3.new(28, 0.4, 0.4),
			Vector3.new(0, 13.8, 26.9),
			GOLD,
			"Neon",
			{ light = { kind = "Point", brightness = 1.5, range = 24 } }
		)
	)
	return pieces
end

-- 저녁 공연 분위기 조명 (Lighting 속성). 너무 어둡지 않게.
Decor.LIGHTING = table.freeze({
	ClockTime = 18.6,
	Brightness = 2,
	Ambient = { 70, 60, 95 },
	OutdoorAmbient = { 110, 100, 140 },
})

-- 로비 아치 간판 문구 키 (Locale/Strings)
Decor.SIGN_KEY = "world.welcome"

return Decor
