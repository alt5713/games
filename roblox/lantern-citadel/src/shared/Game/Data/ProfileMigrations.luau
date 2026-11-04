--!strict
--[[
	프로필 버전 이전 + 로드 시 무결성 보정(빠진 필드는 기본값, 이상한 숫자는 0, 모르는 꾸미기는 기본값).
	steps[v] : v → v+1. 0 → 1(버전 필드가 없던 데이터), 1 → 2(등불 여러 개·마지막 등불·플레이 시간·PvP), 2 → 3(중간 보스 기록), 3 → 4(튜토리얼·출석·분석 퍼널·친구 보너스),
	           4 → 5(일일 퀘스트, 품질 Phase 5).
	저장된 버전이 코드보다 새로우면 error → SessionStore 가 로드를 거부하고 잠금을 푼다(롤백 서버 보호).
	오래된 불씨 그림자는 여기서 맡긴 불씨로 돌린다(Embers.expire).
]]

local Cosmetics = require(script.Parent.Parent.Config.Cosmetics)
local DailyQuests = require(script.Parent.Parent.DailyQuests)
local Embers = require(script.Parent.Parent.Embers)
local Funnel = require(script.Parent.Parent.Funnel)
local Layout = require(script.Parent.Parent.Layout)
local Monetization = require(script.Parent.Parent.Config.Monetization)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local Tuning = require(script.Parent.Parent.Config.Tuning)

local ProfileMigrations = {}

local steps: { [number]: (any) -> () } = {
	[0] = function(_data)
		-- 버전 필드가 없던 데이터. 아래 fill 이 나머지를 채운다.
	end,
	[1] = function(data)
		-- v1 의 등불은 하나(성문 안뜰)였다: lanternLit → litLanterns + lastLantern
		if type(data.slots) == "table" then
			for _, slot in data.slots do
				if type(slot) == "table" then
					slot.litLanterns =
						{ [Layout.DEFAULT_LANTERN] = if slot.lanternLit == true then true else nil }
					slot.lastLantern = Layout.DEFAULT_LANTERN
					slot.lanternLit = nil
				end
			end
		end
		data.playSeconds = 0
		data.pvp = { enabled = false, wins = 0, losses = 0 }
	end,
	[3] = function(data)
		-- 이미 놀던 사람은 튜토리얼·온보딩 퍼널을 다시 하지 않는다(퍼널은 새로 온 사람만 센다).
		local played = false
		if type(data.slots) == "table" then
			for _, slot in data.slots do
				if type(slot) == "table" then
					local lit = type(slot.litLanterns) == "table" and next(slot.litLanterns) ~= nil
					local function positive(v: any): boolean
						return type(v) == "number" and v > 0
					end
					local progressed = (type(slot.level) == "number" and slot.level > 1)
						or positive(slot.deaths)
						or positive(slot.embers)
						or positive(slot.banked)
						or positive(slot.bossKills)
					if lit or progressed then
						played = true
					end
				end
			end
		end
		data.tutorial = if played
			then { step = 4, done = true, lights = 0, rolls = 0 }
			else { step = 1, done = false, lights = 0, rolls = 0 }
		data.daily = { lastDay = -1, stamps = 0 }
		local funnel = { reached = {}, logged = {} }
		if played then
			for _, step in Funnel.ONBOARDING do
				funnel.reached[tostring(step.index)] = true
				funnel.logged[tostring(step.index)] = true
			end
		end
		data.funnel = funnel
		data.friendBonus = false
	end,
	[4] = function(data)
		-- 일일 퀘스트는 v5 에서 생겼다. 다음 접속 날짜에 처음 뽑힌다(ensureDay).
		data.quests = DailyQuests.new()
	end,
	[2] = function(data)
		-- 중간 보스(풍향계 기사)는 v3 에서 생겼다. 예전 슬롯은 아직 안 깬 것으로 시작한다.
		if type(data.slots) == "table" then
			for _, slot in data.slots do
				if type(slot) == "table" then
					slot.midbossCleared = false
					slot.midbossKills = 0
				end
			end
		end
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

--[[
	품질 Phase 7: 템플릿에 없는 키를 지운다(레코드 모양의 표만 — 키가 정해진 표). 손상 데이터의 낯선 키 안에
	NaN·무한대가 숨어 있으면 DataStore JSON 인코딩이 실패해 저장이 영영 안 되므로, 모르는 키는 남기지 않는다.
	빈 표(지도·목록: owned·litLanterns·receipts·reached …)는 따로 보정하므로 여기서는 건너뛴다.
]]
local function prune(data: any, template: any, allow: { [string]: boolean }?)
	if type(data) ~= "table" then
		return
	end
	for key in table.clone(data) do
		if template[key] == nil and not (allow and allow[key]) then
			data[key] = nil
		end
	end
	for key, default in template do
		if type(default) == "table" and next(default) ~= nil and #default == 0 then
			prune(data[key], default)
		end
	end
end

local SLOT_OPTIONAL = { shadow = true }

local function cleanSlot(raw: any, now: number?): ProfileTemplate.Slot
	local slot = if type(raw) == "table" then raw else {}
	fill(slot, ProfileTemplate.newSlot())
	prune(slot, ProfileTemplate.newSlot(), SLOT_OPTIONAL)
	slot.level = math.clamp(count(slot.level), 1, Tuning.MAX_LEVEL)
	slot.embers = count(slot.embers)
	slot.banked = count(slot.banked)
	slot.bossKills = count(slot.bossKills)
	slot.midbossKills = count(slot.midbossKills)
	slot.midbossCleared = slot.midbossCleared == true
	slot.deaths = count(slot.deaths)
	slot.createdAt = count(slot.createdAt, 2 ^ 40)
	slot.bossCleared = slot.bossCleared == true
	slot.shortcutOpened = slot.shortcutOpened == true
	local lit = {}
	for id, value in slot.litLanterns do
		if type(id) == "string" and value == true and Layout.lanternById[id] then
			lit[id] = true
		end
	end
	slot.litLanterns = lit
	-- 마지막 등불은 켠 적 있는 등불이어야 한다(아니면 첫 등불)
	if type(slot.lastLantern) ~= "string" or not lit[slot.lastLantern] then
		slot.lastLantern = Layout.DEFAULT_LANTERN
	end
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
	prune(data, ProfileTemplate.new())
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

	data.playSeconds = count(data.playSeconds, 2 ^ 40)
	local tutorial = data.tutorial
	tutorial.step = math.clamp(count(tutorial.step), 1, 4)
	tutorial.done = tutorial.done == true or tutorial.step >= 4
	if tutorial.done then
		tutorial.step = 4
	end
	tutorial.lights = count(tutorial.lights, Tuning.TUTORIAL_LIGHTS)
	tutorial.rolls = count(tutorial.rolls, Tuning.TUTORIAL_ROLLS)
	data.daily.lastDay = math.floor(finite(data.daily.lastDay))
	data.daily.stamps = count(data.daily.stamps)
	for _, field in { "reached", "logged" } do
		local clean = {}
		for key, value in data.funnel[field] do
			local index = tonumber(key)
			if index and Funnel.ONBOARDING[index] and value == true then
				clean[tostring(index)] = true
			end
		end
		data.funnel[field] = clean
	end
	data.friendBonus = data.friendBonus == true
	data.quests = DailyQuests.clean(data.quests)
	data.pvp.enabled = data.pvp.enabled == true
	data.pvp.wins = count(data.pvp.wins)
	data.pvp.losses = count(data.pvp.losses)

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
