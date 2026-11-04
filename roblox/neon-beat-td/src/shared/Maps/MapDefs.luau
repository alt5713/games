--!strict
-- 맵 정의 (예시 데이터). 좌표는 매치 원점 기준 로컬 좌표(XZ). 모든 맵은 기본 파트로 프로시저럴하게 생성된다.

export type Theme = { ground: Color3, path: Color3, accent: Color3, accent2: Color3 }
export type MapDef = {
	id: string,
	waypoints: { Vector3 },
	bounds: { minX: number, maxX: number, minZ: number, maxZ: number },
	pathWidth: number,
	theme: Theme,
	blocked: { { center: Vector3, radius: number } },
	seed: number, -- 장식 배치용 시드
	bpm: number, -- 맵 배경 비트 템포 (프로시저럴 비트, 예시 데이터)
}

local function v(x: number, z: number): Vector3
	return Vector3.new(x, 0, z)
end

local MapDefs: { [string]: MapDef } = {
	neon_avenue = {
		id = "neon_avenue",
		waypoints = {
			v(-60, -40),
			v(-60, 20),
			v(-20, 20),
			v(-20, -20),
			v(20, -20),
			v(20, 30),
			v(60, 30),
			v(60, -45),
		},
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
		bpm = 120,
	},
	subway_echo = {
		id = "subway_echo",
		waypoints = { v(-75, -40), v(70, -40), v(70, 0), v(-50, 0), v(-50, 35), v(75, 35) },
		bounds = { minX = -82, maxX = 82, minZ = -50, maxZ = 46 },
		pathWidth = 8,
		theme = {
			ground = Color3.fromRGB(22, 26, 34),
			path = Color3.fromRGB(60, 64, 78),
			accent = Color3.fromRGB(255, 180, 40),
			accent2 = Color3.fromRGB(80, 255, 160),
		},
		blocked = {
			{ center = v(0, -20), radius = 3 },
			{ center = v(30, 18), radius = 3 },
			{ center = v(-20, 18), radius = 3 },
		},
		seed = 202,
		bpm = 100,
	},
	rooftop_fest = {
		id = "rooftop_fest",
		waypoints = {
			v(-70, 40),
			v(-70, -40),
			v(-35, -40),
			v(-35, 30),
			v(0, 30),
			v(0, -40),
			v(35, -40),
			v(35, 30),
			v(70, 30),
			v(70, -45),
		},
		bounds = { minX = -82, maxX = 82, minZ = -52, maxZ = 48 },
		pathWidth = 6,
		theme = {
			ground = Color3.fromRGB(30, 18, 40),
			path = Color3.fromRGB(70, 40, 90),
			accent = Color3.fromRGB(255, 110, 80),
			accent2 = Color3.fromRGB(180, 120, 255),
		},
		blocked = { { center = v(-52, 0), radius = 4 }, { center = v(52, 0), radius = 4 } },
		seed = 303,
		bpm = 128,
	},
}

return MapDefs
