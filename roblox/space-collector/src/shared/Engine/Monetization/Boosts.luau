--!strict
--[[
	시간제 부스트(예: 흡입 속도 2배 30분). 끝나는 시각(os.time)을 저장한다.
	이미 켜져 있으면 남은 시간에 더하고, 최대 maxSeconds 까지만 쌓인다.
]]

export type Boosts = { [string]: number } -- kind → 끝나는 시각

local Boosts = {}

Boosts.MAX_SECONDS = 6 * 3600

function Boosts.add(boosts: Boosts, kind: string, seconds: number, now: number): number
	local base = math.max(now, boosts[kind] or 0)
	local untilTime = math.min(base + math.max(0, seconds), now + Boosts.MAX_SECONDS)
	boosts[kind] = untilTime
	return untilTime
end

function Boosts.isActive(boosts: Boosts, kind: string, now: number): boolean
	return (boosts[kind] or 0) > now
end

function Boosts.remaining(boosts: Boosts, kind: string, now: number): number
	return math.max(0, (boosts[kind] or 0) - now)
end

return Boosts
