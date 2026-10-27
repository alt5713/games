--!strict
--[[
	조선소: 배 구매·교체.
	구매 조건(트리): 이미 가진 배 X, requires 의 배를 모두 보유, requiresZone 구역을 열었음, 크레딧.
	배는 팔거나 잃지 않는다(보관함에 계속 남음). 교체는 보유한 배 중 하나로만.
]]

local Types = require(script.Parent.Parent.Types)
local Wallet = require(script.Parent.Parent.Economy.Wallet)

export type Reason =
	"ok"
	| "unknown_ship"
	| "owned"
	| "not_owned"
	| "requires_ship"
	| "requires_zone"
	| "no_credits"

export type ShipHolder = {
	credits: number,
	totalEarned: number,
	ships: { owned: { [string]: boolean }, equipped: string },
	zones: { unlocked: { [string]: boolean }, current: string },
}

local Shipyard = {}

function Shipyard.check(holder: ShipHolder, ship: Types.ShipDef?): Reason
	if ship == nil then
		return "unknown_ship"
	end
	if holder.ships.owned[ship.id] then
		return "owned"
	end
	for _, requiredId in ship.requires do
		if not holder.ships.owned[requiredId] then
			return "requires_ship"
		end
	end
	if ship.requiresZone and not holder.zones.unlocked[ship.requiresZone] then
		return "requires_zone"
	end
	if not Wallet.canAfford(holder, ship.price) then
		return "no_credits"
	end
	return "ok"
end

-- 사면 바로 장착한다(아이들이 "샀는데 왜 안 바뀌지?"를 겪지 않게).
function Shipyard.buy(holder: ShipHolder, ship: Types.ShipDef?): Reason
	local reason: Reason = Shipyard.check(holder, ship)
	if reason ~= "ok" or ship == nil then
		return reason :: Reason
	end
	if not Wallet.spend(holder, ship.price) then
		return "no_credits"
	end
	holder.ships.owned[ship.id] = true
	holder.ships.equipped = ship.id
	return "ok"
end

function Shipyard.equip(holder: ShipHolder, ship: Types.ShipDef?): Reason
	if ship == nil then
		return "unknown_ship"
	end
	if not holder.ships.owned[ship.id] then
		return "not_owned"
	end
	holder.ships.equipped = ship.id
	return "ok"
end

-- 보유 배 중 가장 높은 tier (구역 해금 조건용)
function Shipyard.bestTier(holder: ShipHolder, catalog: { [string]: Types.ShipDef }): number
	local best = 0
	for shipId, owned in holder.ships.owned do
		local def = catalog[shipId]
		if owned and def and def.tier > best then
			best = def.tier
		end
	end
	return best
end

return Shipyard
