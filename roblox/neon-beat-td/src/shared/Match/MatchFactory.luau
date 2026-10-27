--!strict
-- 맵 정의 → 배치 영역(Area) / MatchState 생성. 서버와 클라이언트 프리뷰가 공유.

local MapDefs = require(script.Parent.Parent.Maps.MapDefs)
local MatchState = require(script.Parent.MatchState)
local Path = require(script.Parent.Parent.Sim.Path)

local MatchFactory = {}

local areaCache: { [string]: any } = {}

function MatchFactory.area(mapId: string)
	local cached = areaCache[mapId]
	if cached then
		return cached
	end
	local def = assert(MapDefs[mapId], "unknown map " .. tostring(mapId))
	local area = {
		bounds = def.bounds,
		path = Path.new(def.waypoints),
		pathWidth = def.pathWidth,
		blocked = def.blocked,
	}
	areaCache[mapId] = area
	return area
end

function MatchFactory.create(
	mapId: string,
	modeId: string,
	players: { MatchState.PlayerInit },
	opts: { [string]: any }?
)
	local o: { [string]: any } = opts or {}
	return MatchState.new({
		area = MatchFactory.area(mapId),
		modeId = modeId,
		players = players,
		intermission = o.intermission,
		maxEnemies = o.maxEnemies,
		bpm = MapDefs[mapId].bpm,
	})
end

return MatchFactory
