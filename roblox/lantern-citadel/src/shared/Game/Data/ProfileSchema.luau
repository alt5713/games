--!strict
--[[
	저장 프로필 모양 검사(품질 Phase 7). ProfileMigrations.prepare 를 지난 프로필은 여기서 문제가 0개여야 한다.
	tests/persistence.spec 이 무작위로 망가뜨린 데이터(퍼즈)·옛 버전 데이터를 prepare 에 넣고 이 검사로 확인한다.
	검사: 버전, 모든 숫자가 유한한지(NaN·무한대 없음 — DataStore JSON 인코딩 실패 방지), 필드 타입·범위,
	      슬롯 수, 마지막 등불이 켠 등불인지, 외형 키·장착이 실제 있는지, 퀘스트 개수·진행 범위.
]]

local Cosmetics = require(script.Parent.Parent.Config.Cosmetics)
local DailyQuests = require(script.Parent.Parent.DailyQuests)
local Layout = require(script.Parent.Parent.Layout)
local Monetization = require(script.Parent.Parent.Config.Monetization)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local Tuning = require(script.Parent.Parent.Config.Tuning)

local ProfileSchema = {}

local function isInt(v: any, min: number, max: number): boolean
	return type(v) == "number" and v == v and v % 1 == 0 and v >= min and v <= max
end

-- 표 안의 모든 숫자가 유한한가(키 포함)
local function allFinite(value: any, depth: number?): boolean
	local d = depth or 0
	if d > 12 then
		return false -- 너무 깊음(순환 참조 의심)
	end
	if type(value) == "number" then
		return value == value and math.abs(value) ~= math.huge
	elseif type(value) == "table" then
		for k, v in value do
			if not allFinite(k, d + 1) or not allFinite(v, d + 1) then
				return false
			end
		end
	end
	return true
end

ProfileSchema.allFinite = allFinite

function ProfileSchema.problems(p: any): { string }
	local out: { string } = {}
	local function bad(text: string)
		table.insert(out, text)
	end
	if type(p) ~= "table" then
		return { "profile is not a table" }
	end
	if p.version ~= ProfileTemplate.VERSION then
		bad("version")
	end
	if not allFinite(p) then
		bad("non-finite number")
	end
	local big = 2 ^ 40
	if type(p.slots) ~= "table" or #p.slots < 1 or #p.slots > Monetization.EXTRA_SLOTS then
		bad("slot count")
	else
		for i, slot in p.slots do
			local tag = "slot" .. tostring(i) .. "."
			if type(slot) ~= "table" then
				bad(tag .. "type")
				continue
			end
			if not isInt(slot.level, 1, Tuning.MAX_LEVEL) then
				bad(tag .. "level")
			end
			for _, field in { "embers", "banked", "bossKills", "midbossKills", "deaths" } do
				if not isInt(slot[field], 0, Tuning.EMBER_CAP) then
					bad(tag .. field)
				end
			end
			for _, field in { "bossCleared", "midbossCleared", "shortcutOpened" } do
				if type(slot[field]) ~= "boolean" then
					bad(tag .. field)
				end
			end
			if type(slot.litLanterns) ~= "table" then
				bad(tag .. "litLanterns")
			else
				for id, value in slot.litLanterns do
					if type(id) ~= "string" or Layout.lanternById[id] == nil or value ~= true then
						bad(tag .. "litLanterns key")
					end
				end
				if
					slot.lastLantern ~= Layout.DEFAULT_LANTERN
					and (type(slot.lastLantern) ~= "string" or slot.litLanterns[slot.lastLantern] ~= true)
				then
					bad(tag .. "lastLantern")
				end
			end
			local shadow = slot.shadow
			if shadow ~= nil then
				if type(shadow) ~= "table" or not isInt(shadow.amount, 1, Tuning.EMBER_CAP) then
					bad(tag .. "shadow")
				end
			end
		end
	end
	if not isInt(p.activeSlot, 1, if type(p.slots) == "table" then math.max(1, #p.slots) else 1) then
		bad("activeSlot")
	end
	local cos = p.cosmetics
	if type(cos) ~= "table" or type(cos.owned) ~= "table" then
		bad("cosmetics")
	else
		for key, value in cos.owned do
			local category, item = tostring(key):match("^(%w+):([%w_]+)$")
			if value ~= true or category == nil or item == nil or Cosmetics.get(category, item) == nil then
				bad("cosmetics.owned key")
			end
		end
		for category in Cosmetics.CATEGORIES do
			if type(cos[category]) ~= "string" or Cosmetics.get(category, cos[category]) == nil then
				bad("cosmetics." .. category)
			end
		end
	end
	if type(p.records) ~= "table" or not isInt(p.records.bestTenths, 0, 2 ^ 31) then
		bad("records")
	end
	if type(p.receipts) ~= "table" then
		bad("receipts")
	else
		for _, id in p.receipts do
			if type(id) ~= "string" then
				bad("receipt id")
			end
		end
	end
	if not isInt(p.playSeconds, 0, big) then
		bad("playSeconds")
	end
	if
		type(p.pvp) ~= "table"
		or type(p.pvp.enabled) ~= "boolean"
		or not isInt(p.pvp.wins, 0, Tuning.EMBER_CAP)
	then
		bad("pvp")
	end
	local t = p.tutorial
	if
		type(t) ~= "table"
		or not isInt(t.step, 1, 4)
		or type(t.done) ~= "boolean"
		or (t.done ~= (t.step == 4))
	then
		bad("tutorial")
	end
	if type(p.daily) ~= "table" or not isInt(p.daily.stamps, 0, Tuning.EMBER_CAP) then
		bad("daily")
	end
	if type(p.funnel) ~= "table" or type(p.funnel.reached) ~= "table" or type(p.funnel.logged) ~= "table" then
		bad("funnel")
	end
	if type(p.friendBonus) ~= "boolean" then
		bad("friendBonus")
	end
	local q = p.quests
	if type(q) ~= "table" or type(q.list) ~= "table" or type(q.bonusClaimed) ~= "boolean" then
		bad("quests")
	else
		if #q.list ~= 0 and #q.list ~= DailyQuests.COUNT then
			bad("quests count")
		end
		for _, quest in q.list do
			local def = type(quest) == "table" and DailyQuests.byKey[quest.key]
			if not def or not isInt(quest.progress, 0, def.target) or type(quest.claimed) ~= "boolean" then
				bad("quest entry")
			end
		end
	end
	return out
end

return ProfileSchema
