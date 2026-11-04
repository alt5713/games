--!strict
--[[
	프로필 버전 이전 + 로드 시 무결성 보정.
	steps[v] : v → v+1.
	  0 → 1: 버전 필드가 없던 데이터(기본값 채우기)
	  1 → 2: 첫 세션 리텐션·분석 필드. 이미 튜토리얼을 마친 기존 플레이어는
	         - "탐험가" 꼬리 빛을 바로 열어 주고(크레딧 소급 지급은 하지 않음)
	         - 온보딩 퍼널을 보낸 것으로 표시해 신규 유저 퍼널이 부풀지 않게 하고
	         - 세션 수를 1로 시작해 "신규 유저"로 세지 않는다.
	         v1 과 v2 의 튜토리얼 단계 순서는 같다(V1_TUTORIAL_IDS). 순서를 바꾸면 여기서 번호를 옮겨야 한다.
	  2 → 3: 청소 배지(milestones)·판매 횟수(stats.sales). 기존 플레이어가 이미 넘은 배지는
	         "받은 것"으로 표시만 하고 크레딧을 한꺼번에 소급 지급하지 않는다(경제가 튀지 않게, v2 와 같은 원칙).
	         판매 횟수는 예전에 세지 않았으므로 0 에서 시작한다.
	         복귀 안내용 previousAt 은 v2 의 마지막 접속 시각(lastAt)으로, 언어 설정은 ""(기기 로캘)로 시작한다.
]]

local Cargo = require(script.Parent.Parent.Parent.Engine.Cargo.Cargo)
local Items = require(script.Parent.Parent.Config.Items)
local Migrations = require(script.Parent.Parent.Parent.Engine.Data.Migrations)
local Progression = require(script.Parent.Parent.Config.Progression)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local Ships = require(script.Parent.Parent.Config.Ships)
local Zones = require(script.Parent.Parent.Config.Zones)

local ProfileMigrations = {}

-- 마지막 prepare 에서 고친 필드 목록(테스트·로그용)
ProfileMigrations.lastRepaired = {} :: { string }

-- 저장해도 되는 언어 설정 값("" = 기기 로캘)
ProfileMigrations.LANGUAGES = table.freeze({ [""] = true, ko = true, en = true })

-- v1 튜토리얼 단계 id(저장된 tutorial.step 번호의 뜻). v2 도 같은 순서다.
local V1_TUTORIAL_IDS = { "launch", "first_suck", "fill_tank", "sell", "upgrade", "big_item", "starmap" }
-- v2 묶음: 1 = 1~2단계, 2 = 3~5단계, 3 = 6~7단계
local V2_STAGE_LAST_STEP = { 2, 5, 7 }

local function asTable(value: any): { [any]: any }
	return if type(value) == "table" then value else {}
end

local steps: { [number]: Migrations.Step } = {
	[0] = function(_data)
		-- 버전 0: 버전 필드가 없던 데이터. fillDefaults 가 나머지를 채운다.
	end,
	[1] = function(data)
		local cosmetics = asTable(data.cosmetics)
		data.cosmetics = cosmetics
		cosmetics.unlocked = asTable(cosmetics.unlocked)
		cosmetics.unlocked.default = true

		local tutorial = asTable(data.tutorial)
		local done = tutorial.done == true
		local step = if type(tutorial.step) == "number" then tutorial.step else 1
		-- 건너뛴 아이(done 인데 step 이 끝까지 안 감)는 실제로 마친 단계까지만 친다(v2 규칙과 같게)
		local reached = if done and step > #V1_TUTORIAL_IDS then #V1_TUTORIAL_IDS + 1 else step

		local funnel = { joined = true }
		for i = 1, math.min(reached - 1, #V1_TUTORIAL_IDS) do
			funnel[V1_TUTORIAL_IDS[i]] = true
		end
		local stagesRewarded = {}
		for stage, last in V2_STAGE_LAST_STEP do
			if reached > last then
				stagesRewarded["s" .. stage] = true
			end
		end
		data.onboarding = { funnel = funnel, stagesRewarded = stagesRewarded }
		if reached > #V1_TUTORIAL_IDS then
			cosmetics.unlocked.explorer = true
		end

		local played = (tonumber(data.totalEarned) or 0) > 0 or step > 1 or done
		data.sessions = {
			count = if played then 1 else 0,
			firstAt = 0,
			lastAt = 0,
			lastDay = -1,
			daysPlayed = if played then 1 else 0,
			totalSeconds = 0,
			longestSeconds = 0,
		}
	end,
	[2] = function(data)
		local stats = asTable(data.stats)
		data.stats = stats
		stats.sales = 0
		local done = {}
		local upgrades = 0
		for _, level in asTable(data.upgrades) do
			upgrades += if type(level) == "number" then level else 0
		end
		local kinds = 0
		for _ in asTable(data.discovery) do
			kinds += 1
		end
		local progress = {
			collect = tonumber(stats.collected) or 0,
			sales = 0,
			earn = tonumber(data.totalEarned) or 0,
			discover = kinds,
			upgrades = upgrades,
		}
		for _, m in Progression.MILESTONES do
			if (progress :: any)[m.kind] >= m.target then
				done[m.id] = true
			end
		end
		data.milestones = { done = done }
		local sessions = asTable(data.sessions)
		data.sessions = sessions
		sessions.previousAt = if type(sessions.lastAt) == "number" then sessions.lastAt else 0
		data.welcome = { lastDay = -1 }
		data.settings = { language = "" }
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
	-- 기록 숫자: 음수·소수는 0 이상 정수로(배지·순위가 이상한 값으로 튀지 않게)
	for key, value in data.stats do
		data.stats[key] = sanitizeNumber(value, 0)
	end
	for _, key in
		{ "count", "firstAt", "lastAt", "daysPlayed", "totalSeconds", "longestSeconds", "previousAt" }
	do
		data.sessions[key] = sanitizeNumber(data.sessions[key], 0)
	end
	if type(data.welcome.lastDay) ~= "number" or data.welcome.lastDay < -1 then
		data.welcome.lastDay = -1
	end
	data.welcome.lastDay = math.floor(data.welcome.lastDay)
	-- 받은 배지 표는 true 값만 남긴다(손상된 값이 "받음"으로 보이지 않게)
	for id, value in data.milestones.done do
		if value ~= true then
			data.milestones.done[id] = nil
		end
	end
	Cargo.normalize(data.cargo, Items.byId)
	-- 알 수 없는 언어 값은 기기 로캘로 되돌린다
	if not ProfileMigrations.LANGUAGES[data.settings.language] then
		data.settings.language = ""
	end
	return data :: ProfileTemplate.Profile
end

return ProfileMigrations
