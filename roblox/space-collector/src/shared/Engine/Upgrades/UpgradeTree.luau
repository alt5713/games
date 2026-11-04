--!strict
--[[
	업그레이드 트리: 축(반경·용량·힘)마다 레벨이 있고, 비용은 baseCost × growth^level.
	레벨은 축의 maxLevel 과 현재 배의 upgradeCap 을 넘을 수 없다 → "더 큰 배를 사야 더 올릴 수 있다"
	는 트리 구조(배 → 업그레이드 상한)를 만든다.
]]

local Types = require(script.Parent.Parent.Types)
local Wallet = require(script.Parent.Parent.Economy.Wallet)

export type Reason = "ok" | "unknown_axis" | "max_level" | "ship_cap" | "no_credits"

export type UpgradeHolder = {
	credits: number,
	totalEarned: number,
	upgrades: { [string]: number },
}

local UpgradeTree = {}

function UpgradeTree.cost(axis: Types.UpgradeAxis, currentLevel: number): number
	return math.floor(axis.baseCost * axis.growth ^ currentLevel + 0.5)
end

function UpgradeTree.check(
	holder: UpgradeHolder,
	axis: Types.UpgradeAxis?,
	ship: Types.ShipDef,
	free: boolean?
): (Reason, number)
	if axis == nil then
		return "unknown_axis", 0
	end
	local level = holder.upgrades[axis.id] or 0
	if level >= axis.maxLevel then
		return "max_level", 0
	end
	if level >= ship.upgradeCap then
		return "ship_cap", 0
	end
	local price = if free then 0 else UpgradeTree.cost(axis, level)
	if not Wallet.canAfford(holder, price) then
		return "no_credits", price
	end
	return "ok", price
end

-- 반환: 사유, 지불한 비용, 새 레벨
function UpgradeTree.buy(
	holder: UpgradeHolder,
	axis: Types.UpgradeAxis?,
	ship: Types.ShipDef,
	free: boolean?
): (Reason, number, number)
	local reason: Reason, price = UpgradeTree.check(holder, axis, ship, free)
	if reason ~= "ok" or axis == nil then
		return reason :: Reason, 0, if axis then holder.upgrades[axis.id] or 0 else 0
	end
	if not Wallet.spend(holder, price) then
		return "no_credits", 0, holder.upgrades[axis.id] or 0
	end
	local newLevel = (holder.upgrades[axis.id] or 0) + 1
	holder.upgrades[axis.id] = newLevel
	return "ok", price, newLevel
end

return UpgradeTree
