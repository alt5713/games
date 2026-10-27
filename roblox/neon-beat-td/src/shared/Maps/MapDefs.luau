--!strict
-- 맵 정의. 좌표는 매치 원점 기준 로컬 좌표(XZ). 모든 맵은 기본 파트로 프로시저럴하게 생성된다.

export type Theme = { ground: Color3, path: Color3, accent: Color3, accent2: Color3 }
export type MapDef = {
	id: string,
	waypoints: { Vector3 },
	bounds: { minX: number, maxX: number, minZ: number, maxZ: number },
	pathWidth: number,
	theme: Theme,
	blocked: { { center: Vector3, radius: number } },
	seed: number, -- 장식 배치용 시드
}

local function v(x: number, z: number): Vector3
	return Vector3.new(x, 0, z)
end

local MapDefs: { [string]: MapDef } = {
	neon_avenue = {
		id = "neon_avenue",
		waypoints = { v(-60, -40), v(-60, 20), v(-20, 20), v(-20, -20), v(20, -20), v(20, 30), v(60, 30), v(60, -45) },
		bounds = { minX = -75, maxX = 75, minZ = -55, maxZ = 45 },
		pathWidth = 7,
		theme = {
			ground = Color3.fromRGB(18, 16, 36),
			path = Color3.fromRGB(40, 36, 70),
			accent = Color3.fromRGB(255, 60, 200),
			accent2 = Color3.fromRGB(60, 220, 255),
		},
		blocked = { { center = v(0, 5), radius = 5 } },
		seed = 101,
	},
}

return MapDefs
