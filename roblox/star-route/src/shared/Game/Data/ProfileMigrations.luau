--!strict
--[[
	프로필 버전 이전 + 로드 시 무결성 보정(엔진 Data/Migrations 사용).
	steps[v] : v → v+1.
	  0 → 1: 버전 필드가 없던 데이터(빈/옛 데이터) → fillDefaults 가 나머지를 채운다
	  1 → 2: sessions(접속 기록)·raid(해적 보호·보상 상한) 추가. 이미 튜토리얼을 마친 기존 유저는
	         신규 유저 보호를 받지 않는다(보호 0). 튜토리얼 중이던 유저는 보호를 그대로 받는다.
	  2 → 3: cosmetics.unlocked·onboarding·invites 추가. 이미 튜토리얼을 마친 유저는 온보딩 퍼널을 다시 보내지
	         않도록 모든 단계를 "보냄"으로, 묶음 보상은 "받음"으로 표시한다(업데이트 직후 퍼널·크레딧이 부풀지 않게).
	         진행 중이던 유저는 이미 지난 묶음만 같은 방식으로 표시한다(단계 번호는 v2 와 같아서 옮기지 않음).
	단계를 마친 뒤 Migrations.repair 가 템플릿과 타입이 다른 값(손상)·NaN·무한대를 기본값으로 되돌린다
	(손상된 필드 하나 때문에 로드가 매번 실패해 계정을 못 쓰게 되는 일 방지).
	저장된 버전이 코드보다 새로우면 엔진이 오류를 내고, SessionStore 가 잠금을 풀고 로드를 거부한다.
]]

local Engine = script.Parent.Parent.Parent.Engine
local Cargo = require(Engine.Cargo.Cargo)
local ContractBook = require(Engine.Contracts.ContractBook)
local Migrations = require(Engine.Data.Migrations)
local StepFlow = require(Engine.Tutorial.StepFlow)

local Config = script.Parent.Parent.Config
local Contracts = require(Config.Contracts)
local Items = require(Config.Items)
local Monetization = require(Config.Monetization)
local Ships = require(Config.Ships)
local Systems = require(Config.Systems)
local Tutorial = require(Config.Tutorial)
local Upgrades = require(Config.Upgrades)

local ProfileTemplate = require(script.Parent.ProfileTemplate)

local ProfileMigrations = {}

local steps: { [number]: Migrations.Step } = {
	[0] = function(_data)
		-- 버전 0: 버전 필드가 없던 데이터. fillDefaults 가 나머지를 채운다.
	end,
	[1] = function(data)
		local tutorial = data.tutorial
		local veteran = type(tutorial) == "table" and tutorial.done == true
		if type(data.sessions) ~= "table" then
			data.sessions = ProfileTemplate.newSessions()
		end
		if type(data.raid) ~= "table" then
			data.raid = ProfileTemplate.newRaid(if veteran then 0 else ProfileTemplate.NEW_PLAYER_PROTECTION)
		end
	end,
	[2] = function(data)
		if type(data.cosmetics) ~= "table" then
			data.cosmetics = { trail = "default" }
		end
		if type(data.cosmetics.unlocked) ~= "table" then
			data.cosmetics.unlocked = { default = true }
		end
		local funnel: { [string]: boolean } = { joined = true }
		local rewarded: { [string]: boolean } = {}
		local tutorial = if type(data.tutorial) == "table" then data.tutorial else { step = 1, done = false }
		local reached = if tutorial.done == true then #Tutorial.steps + 1 else tonumber(tutorial.step) or 1
		for index, step in Tutorial.steps do
			if index < reached then
				funnel[step.id] = true
			end
		end
		for stage = 1, StepFlow.stageCount(Tutorial.steps) do
			local last = 0
			for index, step in Tutorial.steps do
				if (step.stage or 1) == stage then
					last = index
				end
			end
			if reached > last then
				rewarded["s" .. stage] = true
			end
		end
		if tutorial.done == true and (tonumber(tutorial.step) or 1) <= #Tutorial.steps then
			funnel.skipped = true -- 이미 건너뛴 사람: tutorial_skip 을 업데이트 직후 다시 보내지 않게
		end
		if type(data.onboarding) ~= "table" then
			data.onboarding = { funnel = funnel, stagesRewarded = rewarded }
		end
		if type(data.invites) ~= "table" then
			data.invites = { count = 0, rewardedFrom = {} }
		end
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
	Migrations.repair(data, template)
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
	for key, value in data.sessions do
		data.sessions[key] = if key == "lastDay" then math.floor(value) else sanitizeNumber(value, 0)
	end
	-- 꾸미기: 알 수 없는 꼬리 빛 제거, 지금 고른 빛이 없으면 기본(VIP 빛은 패스가 확인될 때 다시 고름)
	for trailId in data.cosmetics.unlocked do
		if not table.find(Monetization.UNLOCK_TRAILS, trailId) and trailId ~= "default" then
			data.cosmetics.unlocked[trailId] = nil
		end
	end
	data.cosmetics.unlocked.default = true
	if Monetization.trails[data.cosmetics.trail] == nil then
		data.cosmetics.trail = "default"
	end
	data.invites.count = sanitizeNumber(data.invites.count, 0)
	local raid = data.raid
	raid.protectionLeft =
		math.min(sanitizeNumber(raid.protectionLeft, 0), ProfileTemplate.NEW_PLAYER_PROTECTION)
	raid.rewardsToday = sanitizeNumber(raid.rewardsToday, 0)
	raid.plundered = sanitizeNumber(raid.plundered, 0)
	raid.recovered = sanitizeNumber(raid.recovered, 0)
	return data :: ProfileTemplate.Profile
end

return ProfileMigrations
