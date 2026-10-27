--!strict
--[[
	해적 습격 이벤트의 순수 규칙(어디에, 얼마나 단단하게, 보상은 어떻게). 서버 RaidService 가 쓴다.
	상태 머신은 엔진 Events/GroupTarget(여럿이 함께 깎는 목표)을 그대로 쓴다.
]]

local GroupTarget = require(script.Parent.Parent.Engine.Events.GroupTarget)
local Items = require(script.Parent.Config.Items)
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

-- 신규 유저 보호: 튜토리얼 중이거나 보호 시간이 남았으면 약탈 대상이 아니다
function RaidRules.isProtected(profile: any): boolean
	return not profile.tutorial.done or (profile.raid.protectionLeft or 0) > 0
end

-- 안전 구역: 초록 성계 전체 + 노랑 성계 정거장 반경 안
function RaidRules.inSafeZone(systemId: string, distanceFromStation: number): boolean
	return RaidRules.isSafe(systemId)
		or distanceFromStation ~= distanceFromStation
		or distanceFromStation <= Raid.SAFE_RADIUS
end

export type PlunderLedger = { units: number, value: number, items: { [string]: number } }

function RaidRules.newLedger(): PlunderLedger
	return { units = 0, value = 0, items = {} }
end

-- 화물의 광석 개수(교역품·계약 화물 제외)
function RaidRules.oreUnits(cargoItems: { [string]: number }): number
	local units = 0
	for itemId, count in cargoItems do
		local def = Items.byId[itemId]
		if def and def.kind == "ore" then
			units += count
		end
	end
	return units
end

--[[
	이번 습격에서 더 가져갈 수 있는지. oreNow = 지금 화물의 광석 수.
	상한은 습격 전 광석 수(oreNow + 이미 가져간 수) 기준으로 계산한다(가져갈수록 상한이 줄지 않게).
]]
function RaidRules.plunderAllowance(ledger: PlunderLedger, oreNow: number): number
	local before = oreNow + ledger.units
	if before < Raid.PLUNDER_MIN_ORE or ledger.value >= Raid.PLUNDER_MAX_VALUE then
		return 0
	end
	local cap = math.min(Raid.PLUNDER_MAX_UNITS, math.floor(before * Raid.PLUNDER_MAX_FRACTION))
	return math.max(0, math.min(cap - ledger.units, oreNow))
end

-- 가져갈 광석: 가장 싼 것(같으면 id 순). 값 상한을 넘기는 광석은 고르지 않는다
function RaidRules.pickPlunder(ledger: PlunderLedger, cargoItems: { [string]: number }): string?
	local best: string? = nil
	local bestValue = math.huge
	for itemId, count in cargoItems do
		local def = Items.byId[itemId]
		if def and def.kind == "ore" and count > 0 and ledger.value + def.value <= Raid.PLUNDER_MAX_VALUE then
			if
				def.value < bestValue
				or (def.value == bestValue and best ~= nil and itemId < (best :: string))
			then
				best, bestValue = itemId, def.value
			end
		end
	end
	return best
end

--[[
	보상 목록: 엔진 GroupTarget.payouts 에서 기여가 MIN_CONTRIBUTION 미만인 참가자를 뺀다.
	(성공 시 몫은 남은 참가자끼리 다시 나누지 않는다: 몫 계산은 전체 기여 기준 그대로 → 쪼개기 이득 없음)
]]
function RaidRules.payouts(state: GroupTarget.State): { GroupTarget.Payout }
	local list = {}
	for _, payout in GroupTarget.payouts(state, Raid.POOL, Raid.PARTICIPATION) do
		if (state.contributions[payout.userId] or 0) >= Raid.MIN_CONTRIBUTION then
			table.insert(list, payout)
		end
	end
	return list
end

return RaidRules
