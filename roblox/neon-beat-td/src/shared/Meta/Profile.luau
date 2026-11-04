--!strict
-- 플레이어 저장 데이터 스키마 + 기본값 + 버전 마이그레이션.
-- 버전 규칙: 스키마를 바꾸면 VERSION 을 올리고 MIGRATIONS[이전 버전] 에 변환 함수를 추가한다.
-- 로드 순서: isNewer 검사(새 버전 데이터는 거부) → MIGRATIONS 순차 적용 → reconcile(누락 필드 보정)
--           → sanitize(타입이 틀린 값·NaN·깨진 참조 정리). 저장 직전에도 sanitize 한다.

local Balance = require(script.Parent.Parent.Config.Balance)
local Cosmetics = require(script.Parent.Cosmetics)
local Inventory = require(script.Parent.Inventory)
local Referral = require(script.Parent.Referral)
local UnitDefs = require(script.Parent.Parent.Units.UnitDefs)

local Profile = {}

Profile.VERSION = 5
Profile.STARTING_GEMS = Balance.ECONOMY.STARTING_GEMS
Profile.PURCHASE_HISTORY_LIMIT = 100

export type OwnedUnit = { defId: string, evolved: boolean, obtainedAt: number }
export type Data = {
	version: number,
	gems: number,
	summonTickets: number,
	reviveTokens: number,
	units: { [string]: OwnedUnit }, -- uid → 유닛
	nextUid: number,
	loadout: { string }, -- 장착된 uid 목록 (슬롯 순서)
	pity: number, -- 마지막 전설 이후 소환 횟수
	stats: {
		kills: number,
		waves: number,
		wins: number,
		matches: number,
		playSeconds: number,
		bestEndless: number,
	},
	quests: { day: number, list: { any } },
	daily: { lastDay: number, streak: number },
	purchaseHistory: { string }, -- 지급 완료한 PurchaseId (중복 지급 방지)
	settings: { lang: string?, reducedMotion: boolean, textScale: number, sfx: boolean },
	createdAt: number,
	-- v2: 첫 세션 리텐션 / 세션 지표
	tutorial: { step: number, done: boolean },
	sessions: { count: number, lastDay: number, totalSeconds: number, lastSeenAt: number },
	-- v3: 외형 / 친구 초대
	cosmetics: { owned: { [string]: boolean }, equipped: { [string]: string } },
	invites: { referredBy: number, count: number, credited: { number } },
	-- v4: 외형 이펙트 횟수(개발자 상품) / 로드아웃 프리셋(편의 패스)
	charges: { confetti: number },
	presets: { { string } },
	-- v5: settings.sfx (효과음), sessions.lastSeenAt (복귀 안내)
}

function Profile.default(now: number?): Data
	return {
		version = Profile.VERSION,
		gems = Profile.STARTING_GEMS,
		summonTickets = 0,
		reviveTokens = 1, -- 신규 유저 1개 (무료). 이후 출석 4일째마다 1개
		units = {
			u1 = { defId = "kick_drummer", evolved = false, obtainedAt = now or 0 },
			u2 = { defId = "hihat_sprite", evolved = false, obtainedAt = now or 0 },
		},
		nextUid = 3,
		loadout = { "u1", "u2" },
		pity = 0,
		stats = { kills = 0, waves = 0, wins = 0, matches = 0, playSeconds = 0, bestEndless = 0 },
		quests = { day = 0, list = {} },
		daily = { lastDay = 0, streak = 0 },
		purchaseHistory = {},
		settings = { lang = nil, reducedMotion = false, textScale = 1, sfx = true },
		createdAt = now or 0,
		tutorial = { step = 0, done = false },
		sessions = { count = 0, lastDay = 0, totalSeconds = 0, lastSeenAt = 0 },
		cosmetics = Cosmetics.defaultState(),
		invites = Referral.defaultState(),
		charges = { confetti = 0 },
		presets = {},
	}
end

-- 버전별 변환: MIGRATIONS[n] 은 버전 n 데이터를 n+1 로 바꾼다 (제자리 수정).
Profile.MIGRATIONS = {
	-- v1 → v2: 튜토리얼·세션 필드 추가. 이미 매치를 해 본 유저는 튜토리얼 완료로 본다.
	[1] = function(data: any, _now: number)
		local played = type(data.stats) == "table" and (tonumber(data.stats.matches) or 0) > 0
		data.tutorial = { step = if played then 3 else 0, done = played }
		local playSeconds = if type(data.stats) == "table" then tonumber(data.stats.playSeconds) or 0 else 0
		data.sessions = { count = if played then 1 else 0, lastDay = 0, totalSeconds = playSeconds }
	end,
	-- v2 → v3: 외형·초대 필드. 7일 연속 출석을 이미 달성한 유저에게는 해당 외형을 소급 지급.
	[2] = function(data: any, _now: number)
		data.cosmetics = Cosmetics.defaultState()
		data.invites = Referral.defaultState()
		if type(data.daily) == "table" and (tonumber(data.daily.streak) or 0) >= 7 then
			data.cosmetics.owned.glow_violet = true
		end
		if type(data.tutorial) == "table" and data.tutorial.done then
			data.cosmetics.owned.glow_magenta = true
		end
	end,
	-- v3 → v4: 수익화 정리. 유닛 슬롯 +2 패스 폐지 → 로드아웃을 기본 슬롯 수로 자른다.
	-- (이미 받은 보석·소환권·부활 토큰은 무료 재화로 그대로 둔다.)
	[3] = function(data: any, _now: number)
		data.charges = { confetti = 0 }
		data.presets = {}
		if type(data.loadout) == "table" then
			while #data.loadout > 4 do
				table.remove(data.loadout)
			end
		end
	end,
	-- v4 → v5: 품질 작업. 효과음 설정(기본 켬), 마지막 접속 시각(복귀 안내). 기존 유저는 복귀 안내 없이 시작.
	[4] = function(data: any, now: number)
		if type(data.settings) == "table" and type(data.settings.sfx) ~= "boolean" then
			data.settings.sfx = true
		end
		if type(data.sessions) == "table" then
			-- 0 이면 다음 접속 때 복귀 창이 뜨지 않는다 (마이그레이션 직후 엉뚱한 "N일 만이에요" 방지)
			data.sessions.lastSeenAt = now
		end
	end,
} :: { [number]: (any, number) -> () }

-- 이 서버가 모르는 더 새 버전인지 (구버전 서버가 새 데이터를 덮어쓰지 않도록)
function Profile.isNewer(data: any): boolean
	return type(data) == "table" and type(data.version) == "number" and data.version > Profile.VERSION
end

-- 저장 데이터 → 현재 버전. 버전 필드가 없으면 v1 로 본다.
function Profile.migrate(data: any, now: number?): Data
	if type(data) ~= "table" then
		return Profile.default(now)
	end
	local v = if type(data.version) == "number" then math.floor(data.version) else 1
	while v < Profile.VERSION do
		local step = Profile.MIGRATIONS[v]
		assert(step, "missing migration from v" .. v)
		step(data, now or 0)
		v += 1
		data.version = v
	end
	return Profile.reconcile(data, now)
end

-- 저장된 데이터에 누락된 필드를 기본값으로 채운다 (재귀, 기존 값 보존).
local function fill(target: { [any]: any }, template: { [any]: any })
	for k, v in template do
		if target[k] == nil then
			target[k] = if type(v) == "table" then table.clone(v) else v
		elseif type(v) == "table" and type(target[k]) == "table" and k ~= "units" and k ~= "loadout" then
			fill(target[k], v)
		end
	end
end

function Profile.reconcile(data: any, now: number?): Data
	if type(data) ~= "table" then
		return Profile.default(now)
	end
	fill(data, Profile.default(now))
	-- 빈 인벤토리 보호(유닛이 하나도 없으면 기본 유닛)와 타입 정리는 sanitize 가 한다.
	-- (예전에는 여기서 next(data.units) 를 바로 불러 units 가 숫자면 로드 자체가 오류로 끝났다)
	data.version = Profile.VERSION
	Profile.sanitize(data)
	return data :: Data
end

-- 손상 데이터 정리 (제자리 수정). 반환: 고친 항목 수 (0 = 정상)
-- 원칙: 알 수 있는 값은 고치고(음수·NaN·소수 → 0 이상 정수), 모르는 값은 기본값, 깨진 참조는 뺀다.
-- 유닛 정의가 없는 유닛은 게임 코드가 다룰 수 없으므로 제외한다(같은 버전에서는 손상으로만 생긴다).
local function count(n: number, max: number?): number
	if type(n) ~= "number" or n ~= n then
		return 0
	end
	return math.clamp(math.floor(n), 0, max or 2 ^ 31 - 1)
end

function Profile.sanitize(data: any): number
	local fixes = 0
	local defaults = Profile.default(if type(data.createdAt) == "number" then data.createdAt else 0)
	-- 1) 최상위 필드 타입
	for k, v in defaults do
		local cur = data[k]
		if k == "settings" and type(cur) == "table" then
			-- lang 은 nil 이 정상(아직 미정)이라 아래에서 따로 본다
			continue
		end
		if type(v) == "table" and type(cur) ~= "table" then
			data[k] = v
			fixes += 1
		elseif type(v) == "number" and (type(cur) ~= "number" or cur ~= cur) then
			-- 재화가 깨졌으면 0 (손상으로 무료 재화를 만들지 않는다). nextUid 만 기본값
			data[k] = if k == "nextUid" then v else 0
			fixes += 1
		end
	end
	-- 2) 재화·카운터: 0 이상 정수
	for _, k in { "gems", "summonTickets", "reviveTokens", "pity", "nextUid" } do
		local fixed = count(data[k])
		if fixed ~= data[k] then
			data[k] = fixed
			fixes += 1
		end
	end
	-- 3) 유닛: { defId = 알려진 유닛, evolved = bool }
	local units = 0
	for uid, u in data.units do
		if
			type(uid) ~= "string"
			or type(u) ~= "table"
			or type(u.defId) ~= "string"
			or UnitDefs.byId[u.defId] == nil
		then
			data.units[uid] = nil
			fixes += 1
		else
			if type(u.evolved) ~= "boolean" then
				u.evolved = false
				fixes += 1
			end
			if type(u.obtainedAt) ~= "number" or u.obtainedAt ~= u.obtainedAt then
				u.obtainedAt = 0
				fixes += 1
			end
			units += 1
		end
	end
	if units == 0 then
		data.units = defaults.units
		data.loadout = defaults.loadout
		data.nextUid = math.max(data.nextUid, defaults.nextUid)
		fixes += 1
	end
	-- 다음 uid 는 지금 있는 어떤 uid 보다 커야 한다 (같은 uid 로 덮어쓰기 방지)
	local maxUid = 0
	for uid in data.units do
		local n = tonumber(string.match(uid, "^u(%d+)$"))
		if n and n > maxUid then
			maxUid = n
		end
	end
	if data.nextUid <= maxUid then
		data.nextUid = maxUid + 1
		fixes += 1
	end
	-- 4) 로드아웃·프리셋: 있는 유닛만, 중복 없이, 슬롯 수 이하
	local function cleanList(list: any, max: number): ({ string }, boolean)
		local out, seen, changed = {}, {}, false
		if type(list) ~= "table" then
			return out, true
		end
		for _, uid in list do
			if type(uid) == "string" and data.units[uid] and not seen[uid] and #out < max then
				seen[uid] = true
				table.insert(out, uid)
			else
				changed = true
			end
		end
		return out, changed
	end
	local loadout, changedLoadout = cleanList(data.loadout, Inventory.BASE_SLOTS)
	data.loadout = loadout
	if changedLoadout then
		fixes += 1
	end
	local presets = {}
	for i, preset in data.presets do
		if type(i) == "number" and i >= 1 and i <= Inventory.PRESET_COUNT then
			local cleaned, changed = cleanList(preset, Inventory.BASE_SLOTS)
			presets[i] = cleaned
			if changed then
				fixes += 1
			end
		else
			fixes += 1
		end
	end
	data.presets = presets
	-- 5) 영수증 기록: 문자열만, 상한
	local history = {}
	for _, id in data.purchaseHistory do
		if type(id) == "string" and #id <= 64 then
			table.insert(history, id)
		else
			fixes += 1
		end
	end
	while #history > Profile.PURCHASE_HISTORY_LIMIT do
		table.remove(history, 1)
	end
	data.purchaseHistory = history
	-- 6) 외형: 아는 id 만, 장착은 가진 것만 (없으면 기본)
	local cos = data.cosmetics
	if type(cos.owned) ~= "table" or type(cos.equipped) ~= "table" then
		data.cosmetics = Cosmetics.defaultState()
		cos = data.cosmetics
		fixes += 1
	end
	for id, v in cos.owned do
		if Cosmetics.byId[id] == nil or v ~= true then
			cos.owned[id] = nil
			fixes += 1
		end
	end
	cos.owned.glow_cyan = true
	for kind, id in cos.equipped do
		if type(id) ~= "string" or not cos.owned[id] or Cosmetics.byId[id].kind ~= kind then
			cos.equipped[kind] = Cosmetics.DEFAULT[kind]
			fixes += 1
		end
	end
	-- 7) 설정
	local st = data.settings
	if st.lang ~= nil and st.lang ~= "ko" and st.lang ~= "en" then
		st.lang = nil
		fixes += 1
	end
	if type(st.reducedMotion) ~= "boolean" then
		st.reducedMotion = false
		fixes += 1
	end
	if type(st.sfx) ~= "boolean" then
		st.sfx = true
		fixes += 1
	end
	if not table.find(Profile.TEXT_SCALES, st.textScale) then
		st.textScale = 1
		fixes += 1
	end
	-- 8) 기타 카운터 (통계·세션·튜토리얼·출석·이펙트)
	for _, group in { "stats", "sessions", "daily", "charges" } do
		local tbl = data[group]
		for k, v in (defaults :: any)[group] do
			if type(v) == "number" then
				local fixed = count(tbl[k])
				if fixed ~= tbl[k] then
					tbl[k] = fixed
					fixes += 1
				end
			end
		end
	end
	local tut = data.tutorial
	if type(tut.done) ~= "boolean" then
		tut.done = false
		fixes += 1
	end
	local step = count(tut.step, 3)
	if step ~= tut.step then
		tut.step = step
		fixes += 1
	end
	local questsOk = type(data.quests.list) == "table" and type(data.quests.day) == "number"
	if questsOk then
		for _, q in data.quests.list do
			if
				type(q) ~= "table"
				or type(q.id) ~= "string"
				or type(q.kind) ~= "string"
				or type(q.target) ~= "number"
				or type(q.progress) ~= "number"
				or q.progress ~= q.progress
				or type(q.reward) ~= "number"
				or type(q.claimed) ~= "boolean"
			then
				questsOk = false
				break
			end
		end
	end
	if not questsOk then
		data.quests = { day = 0, list = {} } -- 다음 refresh 때 오늘 퀘스트로 다시 만든다
		fixes += 1
	end
	return fixes
end

-- 영수증 기록 (최근 N개 유지)
function Profile.hasPurchase(data: Data, purchaseId: string): boolean
	return table.find(data.purchaseHistory, purchaseId) ~= nil
end

function Profile.recordPurchase(data: Data, purchaseId: string)
	table.insert(data.purchaseHistory, purchaseId)
	while #data.purchaseHistory > Profile.PURCHASE_HISTORY_LIMIT do
		table.remove(data.purchaseHistory, 1)
	end
end

-- 클라이언트가 바꿀 수 있는 설정 (검증 포함). 반환: 변경 여부
Profile.TEXT_SCALES = { 0.9, 1, 1.2, 1.4 }
function Profile.applySetting(data: Data, key: any, value: any): boolean
	if key == "lang" then
		if value == "ko" or value == "en" then
			data.settings.lang = value
			return true
		end
	elseif key == "reducedMotion" then
		if type(value) == "boolean" then
			data.settings.reducedMotion = value
			return true
		end
	elseif key == "sfx" then
		if type(value) == "boolean" then
			data.settings.sfx = value
			return true
		end
	elseif key == "textScale" then
		if type(value) == "number" and table.find(Profile.TEXT_SCALES, value) then
			data.settings.textScale = value
			return true
		end
	end
	return false
end

-- 클라이언트에 보낼 공개 사본 (영수증 기록 제외)
function Profile.public(data: Data): { [string]: any }
	return {
		gems = data.gems,
		summonTickets = data.summonTickets,
		reviveTokens = data.reviveTokens,
		units = table.clone(data.units),
		loadout = table.clone(data.loadout),
		pity = data.pity,
		stats = table.clone(data.stats),
		quests = data.quests,
		daily = table.clone(data.daily),
		settings = table.clone(data.settings),
		tutorial = table.clone(data.tutorial),
		cosmetics = {
			owned = table.clone(data.cosmetics.owned),
			equipped = table.clone(data.cosmetics.equipped),
		},
		invites = { count = data.invites.count, referred = data.invites.referredBy ~= 0 },
		charges = table.clone(data.charges),
		presets = table.clone(data.presets),
	}
end

return Profile
