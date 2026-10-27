--!strict
--[[
	프로필 버전 이전 + 로드 시 무결성 보정(엔진 Data/Migrations 사용).
	steps[v] : v → v+1. 지금은 버전 1 뿐이라 0 → 1(빈/옛 데이터에 기본값 채우기)만 있다.
	저장된 버전이 코드보다 새로우면 엔진이 오류를 내고, SessionStore 가 잠금을 풀고 로드를 거부한다.
]]

local Engine = script.Parent.Parent.Parent.Engine
local Cargo = require(Engine.Cargo.Cargo)
local ContractBook = require(Engine.Contracts.ContractBook)
local Migrations = require(Engine.Data.Migrations)

local Config = script.Parent.Parent.Config
local Contracts = require(Config.Contracts)
local Items = require(Config.Items)
local Ships = require(Config.Ships)
local Systems = require(Config.Systems)
local Upgrades = require(Config.Upgrades)

local ProfileTemplate = require(script.Parent.ProfileTemplate)

local ProfileMigrations = {}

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
	Migrations.run(data, steps, ProfileTemplate.VERSION, ProfileTemplate.new() :: any)
	data.credits = sanitizeNumber(data.credits, 0)
	data.totalEarned = sanitizeNumber(data.totalEarned, 0)
	-- 배·성계 무결성
	for shipId in data.ships.owned do
		if Ships.byId[shipId] == nil then
			data.ships.owned[shipId] = nil
		end
	end
	data.ships.owned[Ships.STARTER] = true
	if not (Ships.byId[data.ships.equipped] and data.ships.owned[data.ships.equipped]) then
		data.ships.equipped = Ships.STARTER
	end
	for zoneId in data.zones.unlocked do
		if Systems.byId[zoneId] == nil then
			data.zones.unlocked[zoneId] = nil
		end
	end
	data.zones.unlocked[Systems.START] = true
	if not (Systems.byId[data.zones.current] and data.zones.unlocked[data.zones.current]) then
		data.zones.current = Systems.START
	end
	for axisId, level in data.upgrades do
		if Upgrades.byId[axisId] == nil then
			data.upgrades[axisId] = nil
		else
			data.upgrades[axisId] = sanitizeNumber(level, 0)
		end
	end
	-- 연료: 0 이상, 지금 배 탱크 이하
	local ship = Ships.byId[data.ships.equipped]
	data.fuel = math.min(sanitizeNumber(data.fuel, ProfileTemplate.START_FUEL), ship.fuelCapacity)
	-- 화물: 알 수 없는 아이템 제거, used 재계산. 원가 기록은 남은 교역품만
	Cargo.normalize(data.cargo, Items.byId :: any)
	for itemId, cost in data.cargoCost do
		if (data.cargo.items[itemId] or 0) <= 0 then
			data.cargoCost[itemId] = nil
		else
			data.cargoCost[itemId] = sanitizeNumber(cost, 0)
		end
	end
	ContractBook.normalize(data.contracts, Contracts.byId)
	for key, value in data.stats do
		data.stats[key] = sanitizeNumber(value, 0)
	end
	return data :: ProfileTemplate.Profile
end

return ProfileMigrations
