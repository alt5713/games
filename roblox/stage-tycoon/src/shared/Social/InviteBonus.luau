--!strict
--[[
	친구 초대 보너스 — 외형 전용(friend_lightstick 꾸미기). 재화·능력치는 주지 않는다.
	초대로 들어온 플레이어의 Player:GetJoinData().ReferredByPlayerId 로 초대한 사람을 안다.
	  - 초대받은 사람: 입장 시 꾸미기 지급(한 번)
	  - 초대한 사람: 같은 서버에 있으면 그 자리에서 지급(다른 서버 전달은 하지 않음 — README Open questions)
]]

local InviteBonus = {}

InviteBonus.COSMETIC_ID = "friend_lightstick"

-- joinData 에서 초대한 사람 UserId 를 꺼낸다(자기 자신·잘못된 값은 nil)
function InviteBonus.referrer(joinData: any, selfUserId: number): number?
	if type(joinData) ~= "table" then
		return nil
	end
	local id = tonumber(joinData.ReferredByPlayerId)
	if id == nil or id <= 0 or id % 1 ~= 0 or id == selfUserId then
		return nil
	end
	return id
end

return InviteBonus
