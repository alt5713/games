--!strict
--[[
	게임 패스·Premium 혜택 계산 (순수 함수). ownedPasses 는 { [passKey] = true } 집합.
	생산 배수·재화는 다루지 않는다(편의·외형만).
]]

local Config = require(script.Parent.Config)

local Benefits = {}

-- 자동 수집: 수집기에 들르지 않아도 바로 입금(생산량은 같다)
function Benefits.autoCollect(ownedPasses: { [string]: boolean }): boolean
	return ownedPasses.auto_collect == true
end

-- 수집기 보관 한도 배수 (Premium 편의 혜택)
function Benefits.collectorCapMultiplier(isPremium: boolean): number
	return if isPremium then Config.PREMIUM_COLLECTOR_CAP_MULTIPLIER else 1
end

return Benefits
