--!strict
-- 플레이어 저장 데이터 스키마 + 기본값 + 버전 마이그레이션.
-- 버전 규칙: 스키마를 바꾸면 VERSION 을 올리고 MIGRATIONS[이전 버전] 에 변환 함수를 추가한다.
-- 로드 순서: isNewer 검사(새 버전 데이터는 거부) → MIGRATIONS 순차 적용 → reconcile(누락 필드 보정).

local Balance = require(script.Parent.Parent.Config.Balance)
local Cosmetics = require(script.Parent.Cosmetics)
local Referral = require(script.Parent.Referral)

local Profile = {}

Profile.VERSION = 4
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
	-- 빈 인벤토리 보호: 유닛이 하나도 없으면 기본 유닛 지급
	if next(data.units) == nil then
		local d = Profile.default(now)
		data.units = d.units
		data.loadout = d.loadout
		data.nextUid = math.max(data.nextUid, d.nextUid)
	end
	data.version = Profile.VERSION
	return data :: Data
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
