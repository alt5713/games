--!strict
--[[
	게임 패스·Premium 혜택 계산 (순수 함수). ownedPasses 는 { [passKey] = true } 집합.
]]

local Config = require(script.Parent.Config)

local Benefits = {}

function Benefits.fanMultiplier(ownedPasses: { [string]: boolean }, isPremium: boolean): number
	local multiplier = 1
	if ownedPasses.double_fans then
		multiplier *= Config.DOUBLE_FANS_MULTIPLIER
	end
	if isPremium then
		multiplier *= 1 + Config.PREMIUM_FAN_BONUS
	end
	return multiplier
end

function Benefits.autoCollect(ownedPasses: { [string]: boolean }): boolean
	return ownedPasses.auto_collect == true
end

function Benefits.vipSkin(ownedPasses: { [string]: boolean }): boolean
	return ownedPasses.vip_skin == true
end

function Benefits.fanPackAmount(key: string, perSecond: number): number
	local pack = Config.FanPacks[key]
	if pack == nil then
		return 0
	end
	return math.max(pack.minimum, math.floor(perSecond * pack.seconds))
end

return Benefits
