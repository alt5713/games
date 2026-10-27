--!strict
--[[
	프로필 버전 이전 + 로드 시 무결성 보정(빠진 필드는 기본값, 이상한 숫자는 0, 모르는 레벨·스킨은 정리).
	steps[v] : v → v+1. 지금은 버전 1 뿐이라 0 → 1(빈/옛 데이터)만 있다.
	저장된 버전이 코드보다 새로우면 error → SessionStore 가 로드를 거부하고 잠금을 푼다(롤백 서버 보호).
]]

local Levels = require(script.Parent.Parent.Parent.Levels)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local Skins = require(script.Parent.Parent.Config.Skins)
local Tuning = require(script.Parent.Parent.Config.Tuning)

local ProfileMigrations = {}

local steps: { [number]: (any) -> () } = {
	[0] = function(_data)
		-- 버전 필드가 없던 데이터. 아래 fill 이 나머지를 채운다.
	end,
}

local function count(value: any): number
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return math.floor(value)
end

local function fill(data: any, template: any)
	for key, default in template do
		if data[key] == nil or type(data[key]) ~= type(default) then
			data[key] = if type(default) == "table" then table.clone(default) else default
		elseif type(default) == "table" and next(default) ~= nil and #default == 0 then
			fill(data[key], default)
		end
	end
end

function ProfileMigrations.prepare(data: any): ProfileTemplate.Profile
	assert(type(data) == "table", "profile must be a table")
	local version = if type(data.version) == "number" then data.version else 0
	if version > ProfileTemplate.VERSION then
		error(("profile version %d is newer than code %d"):format(version, ProfileTemplate.VERSION))
	end
	while version < ProfileTemplate.VERSION do
		local step = steps[version]
		if step then
			step(data)
		end
		version += 1
	end
	data.version = ProfileTemplate.VERSION
	fill(data, ProfileTemplate.new())

	data.skipTokens = count(data.skipTokens)
	data.hints.tokens = count(data.hints.tokens)
	data.hints.freeUsed = count(data.hints.freeUsed)
	data.hints.used = count(data.hints.used)
	data.likes.received = count(data.likes.received)
	data.versus.played = count(data.versus.played)
	data.versus.wins = math.min(count(data.versus.wins), data.versus.played)

	for id, record in data.levels do
		if Levels.byId[id] == nil or type(record) ~= "table" then
			data.levels[id] = nil
		else
			record.stars = math.clamp(count(record.stars), 0, 3)
			record.bestTime = count(record.bestTime)
			record.bestMoves = count(record.bestMoves)
			record.bestPieces = count(record.bestPieces)
			record.clears = count(record.clears)
			record.skipped = record.skipped == true
		end
	end
	if Skins.byKey[data.skin] == nil then
		data.skin = Skins.DEFAULT
	end
	local slots = 0
	for slot, build in data.sandbox.builds do
		slots += 1
		if type(build) ~= "table" or type(build.items) ~= "table" or slots > Tuning.SANDBOX_SLOTS then
			data.sandbox.builds[slot] = nil
		end
	end
	if data.sandbox.builds[data.sandbox.published] == nil then
		data.sandbox.published = ""
	end
	return data :: ProfileTemplate.Profile
end

return ProfileMigrations
