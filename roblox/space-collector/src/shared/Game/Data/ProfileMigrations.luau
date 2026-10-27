--!strict
--[[
	프로필 버전 이전 + 로드 시 무결성 보정.
	steps[v] : v → v+1. 지금은 버전 1 뿐이라 0 → 1(빈/옛 데이터에 기본값 채우기)만 있다.
]]

local Cargo = require(script.Parent.Parent.Parent.Engine.Cargo.Cargo)
local Items = require(script.Parent.Parent.Config.Items)
local Migrations = require(script.Parent.Parent.Parent.Engine.Data.Migrations)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local Ships = require(script.Parent.Parent.Config.Ships)
local Zones = require(script.Parent.Parent.Config.Zones)

local ProfileMigrations = {}

-- 마지막 prepare 에서 고친 필드 목록(테스트·로그용)
ProfileMigrations.lastRepaired = {} :: { string }

local steps: { [number]: Migrations.Step } = {
	[0] = function(_data)
		-- 버전 0: 버전 필드가 없던 데이터. fillDefaults 가 나머지를 채운다.
	end,
}

local function sanitizeNumber(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return fallback
	end
	return math.floor(value)
end

function ProfileMigrations.prepare(data: any): ProfileTemplate.Profile
	assert(type(data) == "table", "profile must be a table")
	local template = ProfileTemplate.new() :: any
	Migrations.run(data, steps, ProfileTemplate.VERSION, template)
	-- 손상된 필드(타입이 다르거나 NaN)는 기본값으로 되돌려 로드가 계속 실패하지 않게 한다
	ProfileMigrations.lastRepaired = Migrations.repair(data, template)
	data.credits = sanitizeNumber(data.credits, 0)
	data.totalEarned = sanitizeNumber(data.totalEarned, 0)
	-- 배·구역 무결성: 알 수 없는 장착 배·현재 구역은 시작값으로
	data.ships.owned[Ships.STARTER] = true
	if not (Ships.byId[data.ships.equipped] and data.ships.owned[data.ships.equipped]) then
		data.ships.equipped = Ships.STARTER
	end
	data.zones.unlocked[Zones.START] = true
	if not (Zones.byId[data.zones.current] and data.zones.unlocked[data.zones.current]) then
		data.zones.current = Zones.START
	end
	for axisId, level in data.upgrades do
		data.upgrades[axisId] = sanitizeNumber(level, 0)
	end
	Cargo.normalize(data.cargo, Items.byId)
	return data :: ProfileTemplate.Profile
end

return ProfileMigrations
