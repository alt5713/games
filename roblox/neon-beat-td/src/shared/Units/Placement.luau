--!strict
-- 배치 가능 판정 (클라이언트 프리뷰와 서버 검증이 같은 함수를 사용).

local Targeting = require(script.Parent.Targeting)

local Placement = {}

export type Bounds = { minX: number, maxX: number, minZ: number, maxZ: number }
export type Area = {
	bounds: Bounds,
	path: any, -- Path.Path (distanceToPoint)
	pathWidth: number,
	blocked: { { center: Vector3, radius: number } }?,
}
export type Occupant = { pos: Vector3, radius: number }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end
Placement.finite = finite

function Placement.validate(
	area: Area,
	occupants: { Occupant },
	x: any,
	z: any,
	radius: number
): (boolean, string?)
	if not finite(x) or not finite(z) then
		return false, "bad_position"
	end
	local b = area.bounds
	if x - radius < b.minX or x + radius > b.maxX or z - radius < b.minZ or z + radius > b.maxZ then
		return false, "out_of_bounds"
	end
	local pos = Vector3.new(x, 0, z)
	if area.path:distanceToPoint(pos) < area.pathWidth / 2 + radius then
		return false, "on_path"
	end
	for _, zone in (area.blocked or {}) :: { { center: Vector3, radius: number } } do
		local r = zone.radius + radius
		if Targeting.distSq(zone.center, pos) < r * r then
			return false, "blocked"
		end
	end
	for _, o in occupants do
		local r = o.radius + radius
		if Targeting.distSq(o.pos, pos) < r * r then
			return false, "overlap"
		end
	end
	return true, nil
end

return Placement
