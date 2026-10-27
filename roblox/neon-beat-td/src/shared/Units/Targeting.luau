--!strict
-- 사거리 내 적 중 타겟팅 모드에 맞는 대상 선택. enemy.pos 는 MatchState 가 틱마다 갱신.

local Targeting = {}

Targeting.MODES = { "first", "last", "strongest", "weakest", "closest" }

function Targeting.isMode(v: any): boolean
	return type(v) == "string" and table.find(Targeting.MODES, v) ~= nil
end

export type Target = { pos: Vector3, distance: number, hp: number, alive: boolean }

-- XZ 거리 제곱
local function distSq(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return dx * dx + dz * dz
end
Targeting.distSq = distSq

function Targeting.select<T>(enemies: { T }, origin: Vector3, range: number, mode: string): T?
	local rangeSq = range * range
	local best: any = nil
	local bestScore = -math.huge
	for _, e in enemies do
		local en = e :: any
		if not en.alive then
			continue
		end
		local d2 = distSq(en.pos, origin)
		if d2 > rangeSq then
			continue
		end
		local score
		if mode == "first" then
			score = en.distance
		elseif mode == "last" then
			score = -en.distance
		elseif mode == "strongest" then
			score = en.hp + en.distance * 1e-6 -- 동률이면 선두 우선
		elseif mode == "weakest" then
			score = -en.hp + en.distance * 1e-6
		else -- closest
			score = -d2
		end
		if score > bestScore then
			bestScore = score
			best = e
		end
	end
	return best
end

-- 중심에서 반경 내 적 목록 (스플래시)
function Targeting.within<T>(enemies: { T }, center: Vector3, radius: number): { T }
	local out = {}
	local r2 = radius * radius
	for _, e in enemies do
		local en = e :: any
		if en.alive and distSq(en.pos, center) <= r2 then
			table.insert(out, e)
		end
	end
	return out
end

return Targeting
