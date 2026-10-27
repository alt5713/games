--!strict
--[[
	배 능력치 계산: 배 기본값 + 업그레이드 레벨 × 레벨당 증가량, 그리고 배율(패스·부스트).
	업그레이드 레벨은 배의 upgradeCap 까지만 효과가 있다(레벨 자체는 잃지 않고, 더 큰 배로
	바꾸면 남은 레벨이 다시 효과를 낸다).
]]

local Types = require(script.Parent.Parent.Types)

local ShipStats = {}

ShipStats.BASE_MAX_TARGETS = 3

function ShipStats.defaultModifiers(): Types.Modifiers
	return {
		capacityMultiplier = 1,
		pullSpeedMultiplier = 1,
		sellMultiplier = 1,
		autoSell = false,
		vip = false,
	}
end

function ShipStats.effectiveLevel(ship: Types.ShipDef, level: number): number
	return math.clamp(math.floor(level), 0, ship.upgradeCap)
end

function ShipStats.compute(
	ship: Types.ShipDef,
	levels: { [string]: number },
	axes: { [string]: Types.UpgradeAxis },
	modifiers: Types.Modifiers?
): Types.ShipStats
	local mods = modifiers or ShipStats.defaultModifiers()
	local function bonus(axisId: string): number
		local axis = axes[axisId]
		if axis == nil then
			return 0
		end
		return ShipStats.effectiveLevel(ship, levels[axisId] or 0) * axis.perLevel
	end
	local function round2(x: number): number
		return math.floor(x * 100 + 0.5) / 100
	end
	local power = round2(ship.basePower + bonus("power"))
	return {
		radius = round2(ship.baseRadius + bonus("radius")),
		capacity = math.floor((ship.baseCapacity + bonus("capacity")) * mods.capacityMultiplier),
		power = power,
		speed = ship.speed,
		-- 흡입 힘이 높을수록 조금씩 빨리 빨아들인다(레벨당 +10%, 예시 데이터)
		pullSpeed = round2((1 + 0.1 * math.max(0, power - 1)) * mods.pullSpeedMultiplier),
		maxTargets = ShipStats.BASE_MAX_TARGETS + (ship.tier - 1),
	}
end

return ShipStats
