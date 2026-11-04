--!strict
--[[
	리버스(재데뷔) 계산식 (수치는 예시 데이터).
	  필요 팬   = BASE_COST × COST_GROWTH ^ 리버스횟수
	  배수      = 1 + PER_REBIRTH × 리버스횟수
	리버스하면 팬·수집기·건물·건설이 초기화되고, 연습생·누적 팬·출석·영수증은 유지된다.
]]

local Buildings = require(script.Parent.Parent.Config.Buildings)
local Economy = require(script.Parent.Parent.Config.Economy)

local Rebirth = {}

Rebirth.BASE_COST = Economy.REBIRTH.baseCost
Rebirth.COST_GROWTH = Economy.REBIRTH.growth
Rebirth.PER_REBIRTH = Economy.REBIRTH.perRebirth
Rebirth.MAX_REBIRTHS = Economy.REBIRTH.max

function Rebirth.cost(rebirths: number): number
	return Rebirth.BASE_COST * Rebirth.COST_GROWTH ^ rebirths
end

function Rebirth.multiplier(rebirths: number): number
	return 1 + Rebirth.PER_REBIRTH * rebirths
end

function Rebirth.canRebirth(profile: { fans: number, rebirths: number }): boolean
	return profile.rebirths < Rebirth.MAX_REBIRTHS and profile.fans >= Rebirth.cost(profile.rebirths)
end

function Rebirth.apply(profile: any): boolean
	if not Rebirth.canRebirth(profile) then
		return false
	end
	profile.rebirths += 1
	profile.fans = 0
	profile.pending = 0
	profile.construction = nil
	profile.dropperTimers = {}
	local owned = {}
	for _, id in Buildings.STARTER do
		owned[id] = true
	end
	profile.owned = owned
	return true
end

return Rebirth
