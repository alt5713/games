--!strict
--[[
	"다음 목표" 한 줄(순수). 튜토리얼이 끝나면 HUD 위쪽 목표 줄에 항상 보이고, 진행 막대로 얼마나 남았는지 보여 준다.
	서버 Snapshot 이 계산해서 보낸다(클라이언트에 규칙을 두지 않음). 고르는 순서:
	  1. 튜토리얼 중이면 nil(튜토리얼 안내가 그 자리를 쓴다)
	  2. 받을 선물(출석·의뢰·비행 상자)이 있으면 "선물 받기"
	  3. 더 높은 성계를 열어 두고 아직 아래 성계에 있으면 "워프해요"
	  4. 큰 목표(Config/Progression.GOAL_ORDER: 두더지호 → 노을 성계 → 제비호 → 심연 성계 → 거북호 → 고래호) 중
	     아직 못 이룬 첫 목표. 살 수 있으면 바로 권하고, 아직 모자라면 값의 SAVE_FROM(60%) 전까지는
	     지금 살 수 있는 가장 싼 업그레이드를 권한다(밸런스 시뮬레이터의 아이와 같은 규칙)
	  5. 큰 목표를 다 이뤘으면 가장 싼 업그레이드, 그것도 다 차면 가장 가까운 항해 배지
]]

local Engine = script.Parent.Parent.Engine
local DailyReward = require(Engine.Rewards.DailyReward)
local Day = require(Engine.Util.Day)
local Playtime = require(Engine.Rewards.Playtime)
local Shipyard = require(Engine.Ships.Shipyard)
local UpgradeTree = require(Engine.Upgrades.UpgradeTree)
local ZoneRules = require(Engine.Zones.ZoneRules)

local Config = script.Parent.Config
local Daily = require(Config.Daily)
local Progression = require(Config.Progression)
local Ships = require(Config.Ships)
local Systems = require(Config.Systems)
local Upgrades = require(Config.Upgrades)

local Actions = require(script.Parent.Actions)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

export type Goal = {
	kind: "claim" | "warp" | "upgrade" | "ship" | "zone" | "badge" | "done",
	id: string?, -- 업그레이드 축·배·성계·배지 id
	textKey: string,
	args: { [string]: any },
	current: number,
	target: number,
	ratio: number, -- 0~1
	ready: boolean, -- 지금 바로 할 수 있는지(살 수 있음·받을 수 있음)
	menu: string?, -- 누르면 열 창
}

local NextGoal = {}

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
		current = math.floor(math.min(current, target)),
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

-- 지금 배 상한 안에서 가장 싼 업그레이드. 반환: 축, 값, 지금 살 수 있는지
function NextGoal.cheapestUpgrade(profile: ProfileTemplate.Profile): (any, number, boolean)
	local ship = Actions.ship(profile)
	local best, bestCost, bestOk = nil, math.huge, false
	for _, axis in Upgrades.list do
		local reason, cost = UpgradeTree.check(profile, axis, ship, false)
		if (reason == "ok" or reason == "no_credits") and cost < bestCost then
			best, bestCost, bestOk = axis, cost, reason == "ok"
		end
	end
	return best, bestCost, bestOk
end

local function upgradeGoal(profile: ProfileTemplate.Profile, axis: any, cost: number): Goal
	return goal(
		"upgrade",
		axis.id,
		"goal.next_upgrade",
		{ axisId = axis.id, cost = cost },
		profile.credits,
		cost,
		"upgrades"
	)
end

-- 큰 목표 하나의 상태: "done"(이미 이룸) / "blocked"(앞 조건 필요) / "ok" / "no_credits"
local function stepStatus(profile: ProfileTemplate.Profile, step: Progression.GoalStep): (string, number)
	if step.kind == "ship" then
		local def = Ships.byId[step.id]
		if def == nil or profile.ships.owned[step.id] then
			return "done", 0
		end
		local reason = Shipyard.check(profile, def :: any)
		if reason == "ok" or reason == "no_credits" then
			return reason, def.price
		end
		return "blocked", def.price
	end
	local zone = Systems.byId[step.id]
	if zone == nil or profile.zones.unlocked[step.id] then
		return "done", 0
	end
	local reason = ZoneRules.checkUnlock(profile, zone, Shipyard.bestTier(profile, Ships.byId :: any))
	if reason == "ok" or reason == "no_credits" then
		return reason, zone.unlockCost
	end
	return "blocked", zone.unlockCost
end

function NextGoal.compute(profile: ProfileTemplate.Profile, now: number): Goal?
	if not profile.tutorial.done then
		return nil
	end
	if NextGoal.hasClaim(profile, now) then
		return goal("claim", nil, "goal.claim", {}, 1, 1, "daily")
	end
	-- 3. 열어 둔 더 높은 성계로 워프
	local current = Systems.byId[profile.zones.current]
	local highest = current
	for _, zone in Systems.list do
		if profile.zones.unlocked[zone.id] and current and zone.order > (highest :: any).order then
			highest = zone
		end
	end
	if highest and current and highest.id ~= current.id then
		local _, fuel = Actions.warpCost(profile, highest.id)
		return goal("warp", highest.id, "goal.warp", { zoneId = highest.id }, profile.fuel, fuel, "starmap")
	end
	-- 4. 큰 목표
	local axis, upgradeCost, upgradeOk = NextGoal.cheapestUpgrade(profile)
	for _, step in Progression.GOAL_ORDER do
		local status, price = stepStatus(profile, step)
		if status == "ok" or status == "no_credits" then
			-- 아직 모자라고 60% 전이면: 더 가까운 업그레이드(지금 살 수 있거나 큰 목표의 60%보다 싼 것)
			local saving = profile.credits >= price * Progression.SAVE_FROM
			local nearer = upgradeOk or upgradeCost < price * Progression.SAVE_FROM
			if status == "no_credits" and axis and nearer and not saving then
				return upgradeGoal(profile, axis, upgradeCost)
			end
			local key = if step.kind == "ship" then "goal.next_ship" else "goal.next_zone"
			local args = if step.kind == "ship"
				then { shipId = step.id, cost = price }
				else { zoneId = step.id, cost = price }
			return goal(
				step.kind,
				step.id,
				key,
				args,
				profile.credits,
				price,
				if step.kind == "ship" then "shipyard" else "starmap"
			)
		end
	end
	-- 5. 업그레이드 → 배지
	if axis then
		return upgradeGoal(profile, axis, upgradeCost)
	end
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
	"goal.warp",
	"goal.next_zone",
	"goal.next_upgrade",
	"goal.next_ship",
	"goal.badge",
	"goal.done",
	"goal.ready",
})

return table.freeze(NextGoal)
