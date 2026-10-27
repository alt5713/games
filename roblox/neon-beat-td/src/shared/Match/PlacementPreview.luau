--!strict
-- 클라이언트 배치 프리뷰: 월드 좌표 → 매치 로컬 좌표 변환 후 서버와 같은 Placement.validate 로 판정.
-- 서버가 최종 검증하므로 여기 결과는 UX 용이다.

local MatchFactory = require(script.Parent.MatchFactory)
local Placement = require(script.Parent.Parent.Units.Placement)
local UnitDefs = require(script.Parent.Parent.Units.UnitDefs)

local PlacementPreview = {}

export type Result = {
	ok: boolean,
	reason: string?,
	localX: number,
	localZ: number,
	range: number,
	radius: number,
	cost: number,
}

-- units: 서버가 보낸 유닛 목록(월드 좌표 x,z)
function PlacementPreview.evaluate(
	mapId: string,
	origin: Vector3,
	units: { { x: number, z: number, defId: string } },
	worldX: number,
	worldZ: number,
	defId: string,
	evolved: boolean,
	volts: number
): Result
	local def = UnitDefs.byId[defId]
	local area = MatchFactory.area(mapId)
	local lx, lz = worldX - origin.X, worldZ - origin.Z
	local occupants = {}
	for _, u in units do
		local d = UnitDefs.byId[u.defId]
		if d then
			table.insert(
				occupants,
				{ pos = Vector3.new(u.x - origin.X, 0, u.z - origin.Z), radius = d.radius }
			)
		end
	end
	local stats = UnitDefs.stats(def, 1, evolved)
	local ok, reason = Placement.validate(area, occupants, lx, lz, def.radius)
	if ok and volts < def.levels[1].cost then
		ok, reason = false, "not_enough"
	end
	return {
		ok = ok,
		reason = reason,
		localX = lx,
		localZ = lz,
		range = stats.range,
		radius = def.radius,
		cost = def.levels[1].cost,
	}
end

return PlacementPreview
