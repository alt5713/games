--!strict
-- 웨이포인트 폴리라인 경로. 적은 "경로상 이동 거리(distance)" 하나로 위치를 표현한다.
-- 위치 계산은 XZ 평면 기준이며 Y 는 웨이포인트 값을 선형 보간한다.

local Path = {}
Path.__index = Path

export type Path = typeof(setmetatable(
	{} :: { points: { Vector3 }, cumulative: { number }, length: number, xs: { number }, zs: { number } },
	Path
))

function Path.new(points: { Vector3 }): Path
	assert(#points >= 2, "path needs at least 2 waypoints")
	local cumulative = { 0 }
	local total = 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		cumulative[i] = total
	end
	-- XZ 좌표를 숫자 배열로도 보관 (서버 틱마다 Vector3 를 만들지 않도록)
	local xs, zs = {}, {}
	for i, p in points do
		xs[i], zs[i] = p.X, p.Z
	end
	return setmetatable({ points = points, cumulative = cumulative, length = total, xs = xs, zs = zs }, Path)
end

-- 거리 d 를 포함하는 구간 인덱스 i (points[i] → points[i+1]) — 이진 탐색
local function segmentIndex(self: Path, d: number): number
	local lo, hi = 1, #self.points - 1
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if self.cumulative[mid] <= d then
			lo = mid
		else
			hi = mid - 1
		end
	end
	return lo
end

function Path.positionAt(self: Path, d: number): Vector3
	if d <= 0 then
		return self.points[1]
	elseif d >= self.length then
		return self.points[#self.points]
	end
	local i = segmentIndex(self, d)
	local a, b = self.points[i], self.points[i + 1]
	local segLen = self.cumulative[i + 1] - self.cumulative[i]
	local t = if segLen > 0 then (d - self.cumulative[i]) / segLen else 0
	return a:Lerp(b, t)
end

-- positionAt 의 XZ 만 숫자로 (할당 없음, 서버 핫패스용)
function Path.xzAt(self: Path, d: number): (number, number)
	local xs, zs = self.xs, self.zs
	if d <= 0 then
		return xs[1], zs[1]
	elseif d >= self.length then
		return xs[#xs], zs[#zs]
	end
	local i = segmentIndex(self, d)
	local c0 = self.cumulative[i]
	local segLen = self.cumulative[i + 1] - c0
	local t = if segLen > 0 then (d - c0) / segLen else 0
	return xs[i] + (xs[i + 1] - xs[i]) * t, zs[i] + (zs[i + 1] - zs[i]) * t
end

-- 점과 경로(폴리라인) 사이 최소 XZ 거리 — 배치 가능 판정용
function Path.distanceToPoint(self: Path, p: Vector3): number
	local best = math.huge
	local px, pz = p.X, p.Z
	for i = 1, #self.points - 1 do
		local a, b = self.points[i], self.points[i + 1]
		local abx, abz = b.X - a.X, b.Z - a.Z
		local lenSq = abx * abx + abz * abz
		local t = 0
		if lenSq > 0 then
			t = math.clamp(((px - a.X) * abx + (pz - a.Z) * abz) / lenSq, 0, 1)
		end
		local cx, cz = a.X + abx * t, a.Z + abz * t
		local dx, dz = px - cx, pz - cz
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist < best then
			best = dist
		end
	end
	return best
end

return Path
