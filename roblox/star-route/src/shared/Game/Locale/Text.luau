--!strict
--[[
	알림 문구 만들기: 서버가 보낸 id(itemId, zoneId, shipId, axisId, stationId, siteId, from, to)를
	이름으로 바꾼 뒤 포맷한다. 숫자는 천 단위 쉼표를 넣는다.
]]

local Config = script.Parent.Parent.Config
local Items = require(Config.Items)
local Ships = require(Config.Ships)
local Sites = require(Config.Sites)
local Stations = require(Config.Stations)
local Systems = require(Config.Systems)
local Upgrades = require(Config.Upgrades)
local Strings = require(script.Parent.Strings)

local Text = {}

local RAW_NUMBERS = { level = true, streak = true, tier = true, n = true, max = true, seconds = true }

function Text.number(value: number): string
	local whole = math.floor(value)
	local s = tostring(math.abs(whole))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return (if whole < 0 then "-" else "") .. formatted
end

local function nameOf(catalog: { [string]: any }, id: string): string
	local def = catalog[id]
	return if def then Strings.get(def.nameKey) else id
end

function Text.itemName(itemId: string): string
	return nameOf(Items.byId, itemId)
end

function Text.zoneName(zoneId: string): string
	return nameOf(Systems.byId, zoneId)
end

function Text.shipName(shipId: string): string
	return nameOf(Ships.byId, shipId)
end

function Text.axisName(axisId: string): string
	return nameOf(Upgrades.byId, axisId)
end

function Text.stationName(stationId: string): string
	return nameOf(Stations.byId, stationId)
end

function Text.siteName(siteId: string): string
	return nameOf(Sites.byId, siteId)
end

function Text.format(key: string, args: { [string]: any }?): string
	local resolved: { [string]: any } = {}
	local given: { [string]: any } = args or {}
	for k, v in given do
		resolved[k] = if type(v) == "number" and not RAW_NUMBERS[k] then Text.number(v) else v
	end
	local function swap(idKey: string, nameKey: string, fn: (string) -> string)
		if type(resolved[idKey]) == "string" then
			resolved[nameKey] = fn(resolved[idKey])
		end
	end
	swap("itemId", "item", Text.itemName)
	swap("zoneId", "zone", Text.zoneName)
	swap("shipId", "ship", Text.shipName)
	swap("axisId", "axis", Text.axisName)
	swap("stationId", "station", Text.stationName)
	swap("siteId", "site", Text.siteName)
	swap("from", "from", Text.stationName)
	swap("to", "to", Text.stationName)
	if type(resolved.trailId) == "string" then
		resolved.trail = Strings.get("trail." .. resolved.trailId)
	end
	-- 항해 배지·다음 목표: goal = goal.<종류> 키 → 목표 글(예: 5번 팔기)
	if type(resolved.goal) == "string" and Strings.has(resolved.goal) then
		resolved.goalText = Strings.format(resolved.goal, resolved)
	end
	return Strings.format(key, resolved)
end

-- 의뢰 한 줄 설명
function Text.quest(quest: { kind: string, target: number, itemId: string? }): string
	return Text.format("quest." .. quest.kind, { target = quest.target, itemId = quest.itemId })
end

-- 계약 사유 코드 → 오류 문구 키("full" 은 연료가 아니라 동시 계약 수)
function Text.contractReasonKey(reason: string): string
	return if reason == "full" then "err.contracts_full" else "err." .. reason
end

-- 계약 한 줄 설명
function Text.contract(
	entry: { kind: string, itemId: string, amount: number, from: string?, to: string }
): string
	return Text.format(
		"contract." .. entry.kind,
		{ itemId = entry.itemId, amount = entry.amount, from = entry.from, to = entry.to }
	)
end

return Text
