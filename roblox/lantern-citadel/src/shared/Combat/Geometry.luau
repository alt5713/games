--!strict
--[[
	판정용 평면(XZ) 도형 검사. Roblox API 를 쓰지 않아 헤드리스로 테스트한다.
	yaw 는 라디안, 0 이면 -Z 쪽(Roblox CFrame 기본 정면)을 본다.
	  forward(yaw) = (-sin yaw, -cos yaw)
]]

export type Shape = {
	kind: "arc" | "circle" | "ring" | "line",
	range: number?, -- arc 반지름
	arc: number?, -- arc 전체 각도(도)
	radius: number?, -- circle 반지름, ring 바깥 반지름
	inner: number?, -- ring 안쪽 반지름
	length: number?, -- line 길이(앞으로)
	width: number?, -- line 폭
}

local Geometry = {}

function Geometry.forward(yaw: number): (number, number)
	return -math.sin(yaw), -math.cos(yaw)
end

-- (dx, dz) 방향을 보는 yaw
function Geometry.yawTo(dx: number, dz: number): number
	return math.atan2(-dx, -dz)
end

function Geometry.distance(ax: number, az: number, bx: number, bz: number): number
	local dx, dz = bx - ax, bz - az
	return math.sqrt(dx * dx + dz * dz)
end

-- 정면과 (dx,dz) 사이 각도(도, 0~180)
function Geometry.angleFrom(yaw: number, dx: number, dz: number): number
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		return 0
	end
	local fx, fz = Geometry.forward(yaw)
	local dot = math.clamp((fx * dx + fz * dz) / len, -1, 1)
	return math.deg(math.acos(dot))
end

--[[
	origin(ox,oz,yaw) 기준 도형 안에 점(tx,tz)이 있는가. pad 는 대상의 몸 반지름(관대한 판정).
]]
function Geometry.contains(
	shape: Shape,
	ox: number,
	oz: number,
	yaw: number,
	tx: number,
	tz: number,
	pad: number?
): boolean
	local margin = pad or 0
	local dx, dz = tx - ox, tz - oz
	local dist = math.sqrt(dx * dx + dz * dz)
	if shape.kind == "circle" then
		return dist <= (shape.radius or 0) + margin
	elseif shape.kind == "ring" then
		return dist <= (shape.radius or 0) + margin and dist >= math.max(0, (shape.inner or 0) - margin)
	elseif shape.kind == "arc" then
		if dist > (shape.range or 0) + margin then
			return false
		end
		if dist <= margin then
			return true
		end
		return Geometry.angleFrom(yaw, dx, dz) <= (shape.arc or 0) / 2
	elseif shape.kind == "line" then
		local fx, fz = Geometry.forward(yaw)
		local along = dx * fx + dz * fz
		local side = math.abs(dx * fz - dz * fx)
		return along >= -margin
			and along <= (shape.length or 0) + margin
			and side <= (shape.width or 0) / 2 + margin
	end
	return false
end

-- 피격자가 공격자 쪽을 보고 있는가(가드·패리는 정면에서만). 기본 허용 각도 ±75도
function Geometry.facing(defenderYaw: number, dx: number, dz: number, maxAngle: number?): boolean
	return Geometry.angleFrom(defenderYaw, dx, dz) <= (maxAngle or 75)
end

return Geometry
