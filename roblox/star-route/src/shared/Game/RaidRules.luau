--!strict
--[[
	해적 습격 이벤트의 순수 규칙(어디에, 얼마나 단단하게, 보상은 어떻게). 서버 RaidService 가 쓴다.
	상태 머신은 엔진 Events/GroupTarget(여럿이 함께 깎는 목표)을 그대로 쓴다.
]]

local Raid = require(script.Parent.Config.Raid)
local Systems = require(script.Parent.Config.Systems)

local RaidRules = {}

-- 노랑 성계 중 플레이어가 가장 많은 곳(동점이면 설정 순서). 아무도 없으면 nil(초록 성계는 제외)
function RaidRules.pickSystem(playersBySystem: { [string]: number }): string?
	local best: string? = nil
	local bestCount = 0
	for _, systemId in Raid.SYSTEMS do
		local info = Systems.info[systemId]
		local count = playersBySystem[systemId] or 0
		if info and info.safety == "yellow" and count > bestCount then
			best, bestCount = systemId, count
		end
	end
	return best
end

-- 드론 한 대의 체력
function RaidRules.pirateHp(playersInSystem: number): number
	return Raid.HP_PER_PIRATE + Raid.HP_PER_PLAYER * math.max(1, playersInSystem)
end

-- 레이저로 깎는 양(초당 힘 × 계수)
function RaidRules.damage(laserPower: number, dt: number): number
	return math.max(0, laserPower) * Raid.DAMAGE_PER_POWER * math.clamp(dt, 0, 1)
end

function RaidRules.isSafe(systemId: string): boolean
	local info = Systems.info[systemId]
	return info == nil or info.safety == "green"
end

return RaidRules
