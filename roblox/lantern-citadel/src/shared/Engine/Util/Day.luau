--!strict
--[[
	UTC 기준 "날" 계산. 일일 보상·의뢰·플레이 시간 목표가 모두 이 기준을 쓴다.
	서버 시계(os.time)만 쓰고, 클라이언트가 보낸 시간은 믿지 않는다.
]]

local Day = {}

Day.SECONDS = 86400

function Day.index(unixTime: number): number
	return math.floor(unixTime / Day.SECONDS)
end

function Day.secondsUntilNext(unixTime: number): number
	return Day.SECONDS - (unixTime % Day.SECONDS)
end

return Day
