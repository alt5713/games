--!strict
--[[
	오프라인 진행 보상 (수치는 예시 데이터).
	자리를 비운 시간(최대 MAX_SECONDS) × 초당 팬 × RATE. 1분 미만은 지급하지 않는다.
]]

local Economy = require(script.Parent.Parent.Config.Economy)

local Offline = {}

Offline.MIN_SECONDS = Economy.OFFLINE.minSeconds
Offline.MAX_SECONDS = Economy.OFFLINE.maxSeconds
Offline.RATE = Economy.OFFLINE.rate

function Offline.reward(perSecond: number, lastSeen: number, now: number): (number, number)
	if lastSeen <= 0 or perSecond <= 0 then
		return 0, 0
	end
	local away = now - lastSeen
	if away < Offline.MIN_SECONDS then
		return 0, 0
	end
	local counted = math.min(away, Offline.MAX_SECONDS)
	return math.floor(counted * perSecond * Offline.RATE), counted
end

return Offline
