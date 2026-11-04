--!strict
--[[
	등불(체크포인트) 규칙.
	  - 쉬기: 체력·기력·물약 전부 회복, 이 등불을 슬롯의 "마지막 등불"로 저장, 잡몹 재등장(보스 제외)
	  - 다시 접속하거나 쓰러지면 마지막 등불(lastLantern)의 깨어나는 자리에서 시작한다.
	  - 전투 중(최근에 맞음)이거나 보스전 참가 중이면 쉴 수 없다.
	  - 쓰러지면 마지막으로 쉰 등불에서 깨어나고, 이때도 물약이 다시 찬다.
	  - 강해지기: 불씨로 레벨을 올린다(체력·기력만, 상한 MAX_LEVEL). 공격력은 안 오른다 = 실력이 먼저.
]]

local Fighter = require(script.Parent.Parent.Combat.Fighter)
local Layout = require(script.Parent.Layout)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local Embers = require(script.Parent.Embers)
local Curves = require(script.Parent.Config.Curves)
local Tuning = require(script.Parent.Config.Tuning)

export type RestResult = {
	ok: boolean,
	reason: string?,
	firstLight: boolean?,
	resetMobs: boolean?,
}

local Lantern = {}

function Lantern.canRest(fighter: Fighter.Fighter, inBossFight: boolean, now: number): (boolean, string?)
	if Fighter.isDead(fighter) then
		return false, "dead"
	end
	if inBossFight then
		return false, "boss"
	end
	if Fighter.inCombat(fighter, now) then
		return false, "combat"
	end
	return true, nil
end

function Lantern.rest(
	slot: ProfileTemplate.Slot,
	fighter: Fighter.Fighter,
	inBossFight: boolean,
	now: number,
	lanternId: string?
): RestResult
	local id = lanternId or Layout.DEFAULT_LANTERN
	if Layout.lanternById[id] == nil then
		return { ok = false, reason = "unknown" }
	end
	local ok, reason = Lantern.canRest(fighter, inBossFight, now)
	if not ok then
		return { ok = false, reason = reason }
	end
	local firstLight = not slot.litLanterns[id]
	slot.litLanterns[id] = true
	slot.lastLantern = id
	Fighter.restore(fighter, Fighter.statsForLevel(slot.level), now)
	return { ok = true, firstLight = firstLight, resetMobs = true }
end

-- 깨어날 자리(쓰러짐·재접속·슬롯 변경)
function Lantern.respawnPoint(slot: ProfileTemplate.Slot?): Layout.Point
	return Layout.respawnFor(if slot then slot.lastLantern else nil)
end

function Lantern.litCount(slot: ProfileTemplate.Slot): number
	local n = 0
	for _ in slot.litLanterns do
		n += 1
	end
	return n
end

-- 쓰러진 뒤 등불에서 깨어남
function Lantern.respawn(slot: ProfileTemplate.Slot, fighter: Fighter.Fighter, now: number)
	Fighter.restore(fighter, Fighter.statsForLevel(slot.level), now)
end

-- 비용 곡선은 Config/Curves 한곳에서(품질 Phase 4)
function Lantern.levelCost(level: number): number
	return Curves.levelCost(level)
end

-- 반환: 성공 여부, 실패 이유("max" | "embers")
function Lantern.levelUp(slot: ProfileTemplate.Slot): (boolean, string?)
	if slot.level >= Tuning.MAX_LEVEL then
		return false, "max"
	end
	if not Embers.spend(slot, Lantern.levelCost(slot.level)) then
		return false, "embers"
	end
	slot.level += 1
	return true, nil
end

return Lantern
