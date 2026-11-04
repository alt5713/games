--!strict
-- 로비/매치 플레이스 구성.
-- 같은 Rojo 빌드를 한 유니버스의 두 Place(로비, 매치)에 올리고 PlaceId 로 역할을 판정한다.
-- PlaceId 를 모르는 경우(Studio 로컬 테스트, PlaceId 0)는 "combined": 로비와 매치를 한 서버에서 돌린다.

local PlaceConfig = {}

export type Role = "lobby" | "match" | "combined"

PlaceConfig.LOBBY_PLACE_ID = 0 -- TODO(제환): ID 입력 (Creator Hub > 로비 Place ID)
PlaceConfig.MATCH_PLACE_ID = 0 -- TODO(제환): ID 입력 (Creator Hub > 매치 Place ID)

function PlaceConfig.getRole(placeId: number, ids: { lobby: number, match: number }?): Role
	local lobby = if ids then ids.lobby else PlaceConfig.LOBBY_PLACE_ID
	local match = if ids then ids.match else PlaceConfig.MATCH_PLACE_ID
	if placeId ~= 0 then
		if lobby ~= 0 and placeId == lobby then
			return "lobby"
		elseif match ~= 0 and placeId == match then
			return "match"
		end
	end
	return "combined"
end

-- 텔레포트가 실제로 가능한 구성인지 (두 ID 가 모두 설정되어야 함)
function PlaceConfig.canTeleport(ids: { lobby: number, match: number }?): boolean
	local lobby = if ids then ids.lobby else PlaceConfig.LOBBY_PLACE_ID
	local match = if ids then ids.match else PlaceConfig.MATCH_PLACE_ID
	return lobby ~= 0 and match ~= 0
end

return PlaceConfig
