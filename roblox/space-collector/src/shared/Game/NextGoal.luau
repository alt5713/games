--!strict
--[[
	"다음 목표" 한 줄(순수). HUD 위쪽에 항상 보이고, 진행 막대로 얼마나 남았는지 보여 준다.
	서버 Snapshot 이 계산해서 보낸다(클라이언트에 규칙을 두지 않음). 고르는 순서:
	  1. 튜토리얼 중이면 nil(튜토리얼 안내가 그 자리를 쓴다)
	  2. 받을 선물(출석·의뢰·비행 상자)이 있으면 "선물 받기"
	  3. 지금 살 수 있는 것이 있으면 그것(행성 항로 → 배 → 가장 싼 업그레이드 순)
	  4. 아직 못 사는 것 중 다음 목표(배 등급이 되면 다음 행성 항로, 업그레이드가 다 차면 다음 배, 아니면 가장 싼 업그레이드)
	  5. 그것도 없으면(모두 최고) 가장 가까운 청소 배지
	시뮬레이터(BalanceSim)의 구매 순서와 같은 규칙이라 "다음 목표"를 따라가면 밸런스 목표대로 진행된다.
]]

local Engine = script.Parent.Parent.Engine
local DailyReward = require(Engine.Rewards.DailyReward)
local Day = require(Engine.Util.Day)
local Playtime = require(Engine.Rewards.Playtime)
local Shipyard = require(Engine.Ships.Shipyard)
local UpgradeTree = require(Engine.Upgrades.UpgradeTree)

local Config = script.Parent.Config
local Daily = require(Config.Daily)
local Ships = require(Config.Ships)
local Upgrades = require(Config.Upgrades)
local Zones = require(Config.Zones)

local Actions = require(script.Parent.Actions)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

export type Goal = {
	kind: "claim" | "upgrade" | "ship" | "zone" | "badge" | "done",
	id: string?, -- 업그레이드 축·배·행성·배지 id
	textKey: string,
	args: { [string]: any },
	current: number,
	target: number,
	ratio: number, -- 0~1
	ready: boolean, -- 지금 바로 할 수 있는지(살 수 있음·받을 수 있음)
	menu: string?, -- 누르면 열 창
}

local NextGoal = {}

-- 다음 행성 항로를 업그레이드보다 먼저 권하는 기준(BalanceSim.ZONE_PREFERENCE 와 같은 값)
NextGoal.ZONE_PREFERENCE = 7

local function goal(
	kind: any,
	id: string?,
	textKey: string,
	args: { [string]: any },
	current: number,
	target: number,
	menu: string?
): Goal
	local ratio = if target > 0 then math.clamp(current / target, 0, 1) else 1
	return {
		kind = kind,
		id = id,
		textKey = textKey,
		args = args,
		current = math.floor(current),
		target = math.floor(target),
		ratio = ratio,
		ready = ratio >= 1,
		menu = menu,
	}
end

function NextGoal.hasClaim(profile: ProfileTemplate.Profile, now: number): boolean
	local today = Day.index(now)
	if DailyReward.canClaim(profile.daily, today) then
		return true
	end
	if Playtime.canClaim(profile.playtime, today, Daily.PLAYTIME_GOAL_SECONDS) then
		return true
	end
	if profile.quests.day == today then
		for index, questId in profile.quests.ids do
			local def = Daily.questById[questId]
			if
				def
				and not profile.quests.claimed[index]
				and (profile.quests.progress[index] or 0) >= def.target
			then
				return true
			end
		end
	end
	return false
end

-- 다음에 살 것(살 수 있든 없든). 반환 nil = 살 것이 하나도 없음(모두 최고)
function NextGoal.nextPurchase(profile: ProfileTemplate.Profile): Goal?
	local ship = Actions.ship(profile)
	local credits = profile.credits
	-- 가장 싼 업그레이드(배 상한 안)
	local cheapest, cheapestCost = nil, math.huge
	for _, axis in Upgrades.list do
		local reason, cost = UpgradeTree.check(profile, axis, ship, false)
		if reason == "ok" or reason == "no_credits" then
			if cost < cheapestCost then
				cheapest, cheapestCost = axis, cost
			end
		end
	end
	-- 다음 행성(배 등급이 되는 것)
	local bestTier = Shipyard.bestTier(profile, Ships.byId)
	for _, zone in Zones.list do
		if not profile.zones.unlocked[zone.id] then
			if bestTier >= zone.requiresShipTier then
				if cheapest == nil or zone.unlockCost <= cheapestCost * NextGoal.ZONE_PREFERENCE then
					return goal(
						"zone",
						zone.id,
						"goal.next_zone",
						{ zoneId = zone.id, cost = zone.unlockCost },
						credits,
						zone.unlockCost,
						"starmap"
					)
				end
			end
			break -- 행성은 순서대로만 열린다
		end
	end
	if cheapest then
		return goal(
			"upgrade",
			cheapest.id,
			"goal.next_upgrade",
			{ axisId = cheapest.id, cost = cheapestCost },
			credits,
			cheapestCost,
			"upgrades"
		)
	end
	-- 업그레이드가 다 찼으면 다음 배
	for _, def in Ships.list do
		if not profile.ships.owned[def.id] then
			local reason = Shipyard.check(profile, def)
			if reason == "ok" or reason == "no_credits" then
				return goal(
					"ship",
					def.id,
					"goal.next_ship",
					{ shipId = def.id, cost = def.price },
					credits,
					def.price,
					"shipyard"
				)
			end
		end
	end
	return nil
end

function NextGoal.compute(profile: ProfileTemplate.Profile, now: number): Goal?
	if not profile.tutorial.done then
		return nil
	end
	if NextGoal.hasClaim(profile, now) then
		return goal("claim", nil, "goal.claim", {}, 1, 1, "daily")
	end
	local purchase = NextGoal.nextPurchase(profile)
	if purchase then
		return purchase
	end
	-- 모두 최고: 가장 가까운(비율이 높은) 청소 배지
	local best: Goal? = nil
	for _, m in Actions.nextMilestones(profile) do
		local g = goal(
			"badge",
			m.id,
			"goal.badge",
			{ goal = "goal." .. m.kind, target = m.target },
			m.progress,
			m.target,
			nil
		)
		if best == nil or g.ratio > (best :: Goal).ratio then
			best = g
		end
	end
	return best or goal("done", nil, "goal.done", {}, 1, 1, nil)
end

NextGoal.TEXT_KEYS = table.freeze({
	"goal.claim",
	"goal.next_zone",
	"goal.next_upgrade",
	"goal.next_ship",
	"goal.badge",
	"goal.done",
	"goal.ready",
})

return table.freeze(NextGoal)
