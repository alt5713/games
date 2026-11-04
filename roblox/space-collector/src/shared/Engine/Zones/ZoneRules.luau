--!strict
--[[
	구역(행성) 해금과 이동 규칙.
	해금: 앞 구역(requiresZone)을 열었고, 보유 배 최고 tier ≥ requiresShipTier, 크레딧(항로 개척비).
	이동: 연 구역으로만 워프할 수 있다.
	PvP: 엔진은 현재 PvE 전용이다. pvp=true 구역은 validateCatalog 에서 거부한다
	     (C 의 동의제 구역은 Extensions/RaidHooks 를 통해 별도 승인 후에만 연다).
]]

local Types = require(script.Parent.Parent.Types)
local Wallet = require(script.Parent.Parent.Economy.Wallet)

export type Reason =
	"ok"
	| "unknown_zone"
	| "unlocked"
	| "locked"
	| "requires_zone"
	| "requires_ship"
	| "no_credits"
	| "same_zone"

export type ZoneHolder = {
	credits: number,
	totalEarned: number,
	zones: { unlocked: { [string]: boolean }, current: string },
}

local ZoneRules = {}

function ZoneRules.checkUnlock(holder: ZoneHolder, zone: Types.ZoneDef?, bestShipTier: number): Reason
	if zone == nil then
		return "unknown_zone"
	end
	if holder.zones.unlocked[zone.id] then
		return "unlocked"
	end
	if zone.requiresZone and not holder.zones.unlocked[zone.requiresZone] then
		return "requires_zone"
	end
	if bestShipTier < zone.requiresShipTier then
		return "requires_ship"
	end
	if not Wallet.canAfford(holder, zone.unlockCost) then
		return "no_credits"
	end
	return "ok"
end

function ZoneRules.unlock(holder: ZoneHolder, zone: Types.ZoneDef?, bestShipTier: number): Reason
	local reason: Reason = ZoneRules.checkUnlock(holder, zone, bestShipTier)
	if reason ~= "ok" or zone == nil then
		return reason :: Reason
	end
	if not Wallet.spend(holder, zone.unlockCost) then
		return "no_credits"
	end
	holder.zones.unlocked[zone.id] = true
	return "ok"
end

function ZoneRules.checkTravel(holder: ZoneHolder, zone: Types.ZoneDef?): Reason
	if zone == nil then
		return "unknown_zone"
	end
	if not holder.zones.unlocked[zone.id] then
		return "locked"
	end
	if holder.zones.current == zone.id then
		return "same_zone"
	end
	return "ok"
end

function ZoneRules.travel(holder: ZoneHolder, zone: Types.ZoneDef?): Reason
	local reason: Reason = ZoneRules.checkTravel(holder, zone)
	if reason == "ok" and zone then
		holder.zones.current = zone.id
	end
	return reason :: Reason
end

-- 설정 표 검사. 문제가 있으면 오류 목록을 돌려준다(빈 목록 = 통과).
function ZoneRules.validateCatalog(zones: { [string]: Types.ZoneDef }): { string }
	local problems = {}
	for id, zone in zones do
		if zone.id ~= id then
			table.insert(problems, "zone id mismatch: " .. id)
		end
		if zone.pvp then
			table.insert(problems, "pvp zones are not allowed in the PvE engine: " .. id)
		end
		if zone.requiresZone and zones[zone.requiresZone] == nil then
			table.insert(problems, "unknown requiresZone for " .. id)
		end
	end
	return problems
end

return ZoneRules
