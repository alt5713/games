--!strict
-- 플레이어 저장 데이터 스키마 + 기본값 + 마이그레이션(누락 필드 보정).

local Profile = {}

Profile.VERSION = 1
Profile.STARTING_GEMS = 300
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
	settings: { lang: string?, reducedMotion: boolean, textScale: number },
	createdAt: number,
}

function Profile.default(now: number?): Data
	return {
		version = Profile.VERSION,
		gems = Profile.STARTING_GEMS,
		summonTickets = 0,
		reviveTokens = 0,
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
		settings = { lang = nil, reducedMotion = false, textScale = 1 },
		createdAt = now or 0,
	}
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
	}
end

return Profile
