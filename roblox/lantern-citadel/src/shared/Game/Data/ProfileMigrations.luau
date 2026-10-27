--!strict
--[[
	프로필 버전 이전 + 로드 시 무결성 보정(빠진 필드는 기본값, 이상한 숫자는 0, 모르는 꾸미기는 기본값).
	steps[v] : v → v+1. 지금은 버전 1 뿐이라 0 → 1(빈/옛 데이터)만 있다.
	저장된 버전이 코드보다 새로우면 error → SessionStore 가 로드를 거부하고 잠금을 푼다(롤백 서버 보호).
	오래된 불씨 그림자는 여기서 맡긴 불씨로 돌린다(Embers.expire).
]]

local Cosmetics = require(script.Parent.Parent.Config.Cosmetics)
local Embers = require(script.Parent.Parent.Embers)
local Monetization = require(script.Parent.Parent.Config.Monetization)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local Tuning = require(script.Parent.Parent.Config.Tuning)

local ProfileMigrations = {}

local steps: { [number]: (any) -> () } = {
	[0] = function(_data)
		-- 버전 필드가 없던 데이터. 아래 fill 이 나머지를 채운다.
	end,
}

local function count(value: any, cap: number?): number
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return math.min(math.floor(value), cap or Tuning.EMBER_CAP)
end

local function finite(value: any): number
	if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return 0
	end
	return value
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

local function cleanSlot(raw: any, now: number?): ProfileTemplate.Slot
	local slot = if type(raw) == "table" then raw else {}
	fill(slot, ProfileTemplate.newSlot())
	slot.level = math.clamp(count(slot.level), 1, Tuning.MAX_LEVEL)
	slot.embers = count(slot.embers)
	slot.banked = count(slot.banked)
	slot.bossKills = count(slot.bossKills)
	slot.deaths = count(slot.deaths)
	slot.createdAt = count(slot.createdAt, 2 ^ 40)
	slot.bossCleared = slot.bossCleared == true
	slot.shortcutOpened = slot.shortcutOpened == true
	slot.lanternLit = slot.lanternLit == true
	local shadow = slot.shadow
	if shadow ~= nil then
		if type(shadow) ~= "table" or count(shadow.amount) <= 0 then
			slot.shadow = nil
		else
			slot.shadow = {
				amount = count(shadow.amount),
				x = finite(shadow.x),
				y = finite(shadow.y),
				z = finite(shadow.z),
				droppedAt = count(shadow.droppedAt, 2 ^ 40),
			}
		end
	end
	if now then
		Embers.expire(slot, now)
	end
	return slot
end

function ProfileMigrations.prepare(data: any, now: number?): ProfileTemplate.Profile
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

	local rawSlots = data.slots
	fill(data, ProfileTemplate.new())
	local slots = {}
	if type(rawSlots) == "table" then
		for i = 1, Monetization.EXTRA_SLOTS do
			if rawSlots[i] == nil then
				break
			end
			slots[i] = cleanSlot(rawSlots[i], now)
		end
	end
	if #slots == 0 then
		slots[1] = ProfileTemplate.newSlot()
	end
	data.slots = slots
	data.activeSlot = math.clamp(count(data.activeSlot), 1, #slots)

	local owned = {}
	for key, value in data.cosmetics.owned do
		if type(key) == "string" and value == true then
			local category, item = key:match("^(%w+):([%w_]+)$")
			if category and item and Cosmetics.get(category, item) then
				owned[key] = true
			end
		end
	end
	data.cosmetics.owned = owned
	for category in Cosmetics.CATEGORIES do
		if
			type(data.cosmetics[category]) ~= "string"
			or Cosmetics.get(category, data.cosmetics[category]) == nil
		then
			data.cosmetics[category] = "default"
		end
	end

	data.records.bestTenths = count(data.records.bestTenths, 2 ^ 31)
	data.records.dailyBestTenths = count(data.records.dailyBestTenths, 2 ^ 31)
	data.records.dailyDay = math.floor(finite(data.records.dailyDay))

	local receipts = {}
	for _, id in data.receipts do
		if type(id) == "string" then
			table.insert(receipts, id)
		end
	end
	data.receipts = receipts
	return data :: ProfileTemplate.Profile
end

return ProfileMigrations
