--!strict
--[[
	검토 중(제안) 상품의 효과 계산 (품질 Phase 6). Benefits(편의·외형)와 일부러 분리했다:
	Benefits 에는 생산 배수가 절대 없어야 한다(Monetization.spec).
	"팬 2배"는 Config.FeatureFlags.doubleFansPass(기본 false) + Creator Hub ID 가 모두 있어야만 1 이 아닌 값을 낸다.
]]

local Config = require(script.Parent.Config)

local Proposed = {}

-- 팬 생산 배수. 기본 설정에서는 보유 여부와 상관없이 항상 1.
function Proposed.fanMultiplier(ownedPasses: { [string]: boolean }, flags: { [string]: boolean }?): number
	if ownedPasses.double_fans == true and Config.isProposedEnabled("double_fans", flags) then
		return Config.ProposedPasses.double_fans.multiplier
	end
	return 1
end

return table.freeze(Proposed)
