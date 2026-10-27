--!strict
--[[
	알림 문구 만들기: 서버가 보낸 id(itemId, zoneId, shipId, axisId)를 이름으로 바꾼 뒤 포맷한다.
	숫자는 천 단위 쉼표를 넣는다.
]]

local Config = script.Parent.Parent.Config
local Items = require(Config.Items)
local Ships = require(Config.Ships)
local Upgrades = require(Config.Upgrades)
local Zones = require(Config.Zones)
local Strings = require(script.Parent.Strings)

local Text = {}

function Text.number(value: number): string
	local whole = math.floor(value)
	local s = tostring(math.abs(whole))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return (if whole < 0 then "-" else "") .. formatted
end

function Text.itemName(itemId: string): string
	local def = Items.byId[itemId]
	return if def then Strings.get(def.nameKey) else itemId
end

function Text.zoneName(zoneId: string): string
	local def = Zones.byId[zoneId]
	return if def then Strings.get(def.nameKey) else zoneId
end

function Text.shipName(shipId: string): string
	local def = Ships.byId[shipId]
	return if def then Strings.get(def.nameKey) else shipId
end

function Text.axisName(axisId: string): string
	local def = Upgrades.byId[axisId]
	return if def then Strings.get(def.nameKey) else axisId
end

function Text.format(key: string, args: { [string]: any }?): string
	local resolved: { [string]: any } = {}
	local given: { [string]: any } = args or {}
	for k, v in given do
		resolved[k] = if type(v) == "number" and k ~= "level" and k ~= "streak" then Text.number(v) else v
	end
	if type(resolved.itemId) == "string" then
		resolved.item = Text.itemName(resolved.itemId)
	end
	if type(resolved.zoneId) == "string" then
		resolved.zone = Text.zoneName(resolved.zoneId)
	end
	if type(resolved.trailId) == "string" then
		resolved.trail = Strings.get("trail." .. resolved.trailId)
	end
	if type(resolved.shipId) == "string" then
		resolved.ship = Text.shipName(resolved.shipId)
	end
	if type(resolved.axisId) == "string" then
		resolved.axis = Text.axisName(resolved.axisId)
	end
	return Strings.format(key, resolved)
end

-- 의뢰 한 줄 설명
function Text.quest(quest: { kind: string, target: number, itemId: string? }): string
	return Text.format("quest." .. quest.kind, { target = quest.target, itemId = quest.itemId })
end

return Text
