--!strict
--[[
	합동 공연 보너스 (수치는 예시 데이터).
	같은 서버의 친구가 WINDOW 초 안에 공연했다면, 지금 공연하는 사람이 친구 1명당 +BONUS_PER_PARTNER
	(최대 MAX_PARTNERS 명)를 받는다. 친구 판정은 서버가 캐시한 결과(isFriend)로 한다.
]]

local JointShow = {}

JointShow.WINDOW = 30
JointShow.BONUS_PER_PARTNER = 0.10
JointShow.MAX_PARTNERS = 3

-- recentShows: { [userId] = 마지막 공연 시각 }
function JointShow.partners(
	recentShows: { [number]: number },
	userId: number,
	now: number,
	isFriend: (number, number) -> boolean
): { number }
	local result = {}
	for otherId, shownAt in recentShows do
		if
			otherId ~= userId
			and now - shownAt <= JointShow.WINDOW
			and now >= shownAt
			and isFriend(userId, otherId)
		then
			table.insert(result, otherId)
		end
	end
	table.sort(result)
	while #result > JointShow.MAX_PARTNERS do
		table.remove(result)
	end
	return result
end

function JointShow.multiplier(partnerCount: number): number
	return 1 + JointShow.BONUS_PER_PARTNER * math.clamp(partnerCount, 0, JointShow.MAX_PARTNERS)
end

-- 오래된 기록 정리
function JointShow.prune(recentShows: { [number]: number }, now: number)
	for userId, shownAt in recentShows do
		if now - shownAt > JointShow.WINDOW then
			recentShows[userId] = nil
		end
	end
end

return JointShow
