--!strict
--[[
	저장 데이터 버전 마이그레이션과 기본값 보정.
	새 필드는 reconcile 이 템플릿에서 채우므로, 의미가 바뀌는 변경만 steps 에 추가한다.
]]

local ProfileTemplate = require(script.Parent.ProfileTemplate)

local Migrations = {}

local Buildings = require(script.Parent.Parent.Config.Buildings)
local CosmeticCatalog = require(script.Parent.Parent.Cosmetics.Catalog)
local TraineeCatalog = require(script.Parent.Parent.Trainees.Catalog)

-- 상한 (손상·조작 데이터 방어)
Migrations.MAX_RECEIPTS = 100
Migrations.MAX_LINEUP = 5
Migrations.TUTORIAL_STEPS = 3

-- 이 서버보다 새 버전으로 저장된 데이터(롤백 배포 등)를 만났을 때 내는 오류 접두어
Migrations.FUTURE_VERSION_ERROR = "future_version"

local function hasProgress(data: any): boolean
	if (tonumber(data.lifetimeFans) or 0) > 0 or (tonumber(data.rebirths) or 0) > 0 then
		return true
	end
	if type(data.owned) == "table" then
		for id in data.owned do
			if not table.find(Buildings.STARTER, id) then
				return true
			end
		end
	end
	return false
end

-- steps[n] 은 버전 n 데이터를 n+1 로 바꾼다.
Migrations.steps = {
	-- v1 → v2: 이미 진행한 유저에게 튜토리얼을 다시 보여 주지 않는다.
	[1] = function(data: any): any
		-- v1 프로필은 이미 한 번 이상 접속한 유저다. 분석에서 신규 유저로 세지 않도록 첫 접속 시각을 채운다.
		local lastSeen = tonumber(data.lastSeen) or 0
		data.firstJoinAt = if lastSeen > 0 then lastSeen else 1
		if hasProgress(data) then
			data.tutorial = { step = 3, done = true }
		end
		return data
	end,
	-- v2 → v3: 퀘스트·설정은 reconcile 이 채운다. 3단계 중간에 건물이 추가됐으므로, 이미 가진 건물의
	-- 선행 건물을 모두 소유로 채워 "앞 단계를 지어 주세요"로 막히지 않게 한다(sanitize 가 매번 확인).
	[2] = function(data: any): any
		if type(data.owned) == "table" then
			Migrations.fillPrerequisites(data.owned)
		end
		return data
	end,
} :: { [number]: (any) -> any }

-- 소유 건물의 선행 조건 체인을 모두 소유로 채운다. 반환: 새로 채운 개수
function Migrations.fillPrerequisites(owned: { [string]: boolean }): number
	local added = 0
	for id in table.clone(owned) do
		local building = Buildings.get(id)
		while building and building.requires do
			local requires = building.requires :: string
			if owned[requires] ~= true then
				owned[requires] = true
				added += 1
			end
			building = Buildings.get(requires)
		end
	end
	return added
end

local function finiteNonNegative(value: any, fallback: number): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge or n < 0 then
		return fallback
	end
	return n
end

--[[
	손상·조작 데이터 정리 (품질 Phase 7, 로드마다 실행). 알 수 없는 id·잘못된 타입·NaN 을 지우거나 기본값으로 돌린다.
	데이터를 "고치는" 쪽으로만 동작하고 진행을 늘리지 않는다(선행 조건 채우기는 이미 가진 건물 아래 단계뿐).
]]
function Migrations.sanitize(data: any): any
	-- 건물: 알려진 id 의 true 만, 시작 건물 보장, 선행 조건 채우기
	local owned = {}
	if type(data.owned) == "table" then
		for id, value in data.owned do
			if type(id) == "string" and value == true and Buildings.get(id) then
				owned[id] = true
			end
		end
	end
	for _, id in Buildings.STARTER do
		owned[id] = true
	end
	Migrations.fillPrerequisites(owned)
	data.owned = owned

	-- 건설: 알려진 무대 + 숫자 시각만, 이미 가진 건물이면 지움
	local construction = data.construction
	if construction ~= nil then
		local building = type(construction) == "table"
			and type(construction.id) == "string"
			and Buildings.get(construction.id)
		local finishAt = type(construction) == "table" and tonumber(construction.finishAt)
		if not building or not finishAt or finishAt ~= finishAt or owned[construction.id] then
			data.construction = nil
		else
			data.construction = { id = construction.id, finishAt = finishAt }
		end
	end

	-- 드로퍼 타이머: 숫자만
	local timers = {}
	if type(data.dropperTimers) == "table" then
		for id, value in data.dropperTimers do
			if type(id) == "string" and Buildings.get(id) then
				timers[id] = finiteNonNegative(value, 0)
			end
		end
	end
	data.dropperTimers = timers

	-- 연습생: 알려진 id, 레벨 1..MAX, 복사본 정수 ≥ 0
	local trainees = {}
	if type(data.trainees) == "table" then
		for id, entry in data.trainees do
			if type(id) == "string" and TraineeCatalog.get(id) and type(entry) == "table" then
				local level = math.floor(finiteNonNegative(entry.level, 1))
				trainees[id] = {
					level = math.clamp(level, 1, TraineeCatalog.MAX_LEVEL),
					copies = math.floor(finiteNonNegative(entry.copies, 0)),
				}
			end
		end
	end
	data.trainees = trainees

	-- 라인업: 보유 연습생만, 중복 없이, 최대 인원
	local lineup = {}
	local seen = {}
	if type(data.lineup) == "table" then
		for _, id in ipairs(data.lineup) do
			if type(id) == "string" and trainees[id] and not seen[id] and #lineup < Migrations.MAX_LINEUP then
				seen[id] = true
				table.insert(lineup, id)
			end
		end
	end
	data.lineup = lineup

	-- 영수증: 문자열만, 최근 MAX 개
	local receipts = {}
	if type(data.receipts) == "table" then
		for _, id in ipairs(data.receipts) do
			if type(id) == "string" then
				table.insert(receipts, id)
			end
		end
	end
	while #receipts > Migrations.MAX_RECEIPTS do
		table.remove(receipts, 1)
	end
	data.receipts = receipts

	-- 출석·시간
	data.daily.lastClaimDay = math.floor(tonumber(data.daily.lastClaimDay) or -1)
	if data.daily.lastClaimDay ~= data.daily.lastClaimDay then
		data.daily.lastClaimDay = -1
	end
	data.daily.streak = math.floor(finiteNonNegative(data.daily.streak, 0))
	data.lastShowAt = finiteNonNegative(data.lastShowAt, 0)
	data.lastSeen = finiteNonNegative(data.lastSeen, 0)
	for key, value in data.stats do
		data.stats[key] = finiteNonNegative(value, 0)
	end
	for key, value in data.playtime do
		if key == "lastSessionDay" then
			data.playtime[key] = math.floor(tonumber(value) or -1)
		else
			data.playtime[key] = finiteNonNegative(value, 0)
		end
	end
	data.boostTokens = math.floor(data.boostTokens)

	-- 튜토리얼
	local step = math.floor(finiteNonNegative(data.tutorial.step, 0))
	data.tutorial.step = math.clamp(step, 0, Migrations.TUTORIAL_STEPS)
	data.tutorial.done = data.tutorial.done == true or data.tutorial.step >= Migrations.TUTORIAL_STEPS

	-- 꾸미기: 저장형(초대)만 보유 목록에, 장착은 알려진 id
	local cosmetics = {}
	if type(data.cosmetics.owned) == "table" then
		for id, value in data.cosmetics.owned do
			local item = if type(id) == "string" then CosmeticCatalog.get(id) else nil
			if item ~= nil and item.source == "invite" and value == true then
				cosmetics[id] = true
			end
		end
	end
	data.cosmetics.owned = cosmetics
	if type(data.cosmetics.equipped) ~= "string" or CosmeticCatalog.get(data.cosmetics.equipped) == nil then
		data.cosmetics.equipped = "default"
	end

	-- 퀘스트: 형식이 틀리면 비운다(DailyQuests.ensure 가 오늘 것으로 다시 뽑음)
	local quests = data.quests
	local validQuests = type(quests.list) == "table"
	if validQuests then
		for _, entry in quests.list do
			if
				type(entry) ~= "table"
				or type(entry.id) ~= "string"
				or type(entry.progress) ~= "number"
				or entry.progress ~= entry.progress
			then
				validQuests = false
				break
			end
			entry.claimed = entry.claimed == true
		end
	end
	if not validQuests or type(quests.day) ~= "number" then
		data.quests = { day = -1, list = {} }
	end

	-- 설정: 불리언만
	data.settings.sfx = data.settings.sfx ~= false
	data.settings.reducedMotion = data.settings.reducedMotion == true

	data.referredBy = math.floor(finiteNonNegative(data.referredBy, 0))
	data.firstJoinAt = finiteNonNegative(data.firstJoinAt, 0)
	return data
end

local function reconcile(target: any, template: any)
	for key, value in template do
		-- 타입이 틀린 값(예: 숫자 자리에 문자열, 표 자리에 숫자)은 기본값으로 되돌린다.
		if target[key] ~= nil and type(target[key]) ~= type(value) then
			target[key] = nil
		end
		if target[key] == nil then
			if type(value) == "table" then
				local copy = {}
				reconcile(copy, value)
				target[key] = copy
			else
				target[key] = value
			end
		elseif type(value) == "table" and type(target[key]) == "table" then
			reconcile(target[key], value)
		end
	end
end

Migrations.reconcile = reconcile

function Migrations.run(data: any): any
	if type(data) ~= "table" then
		return ProfileTemplate.new()
	end
	local version = tonumber(data.version) or 1
	if version > ProfileTemplate.VERSION then
		-- 낮은 버전 서버가 새 스키마를 덮어쓰지 않도록 로드를 거부한다(SessionStore 가 락을 풀고 실패 처리).
		error(
			("%s: data v%d > server v%d"):format(
				Migrations.FUTURE_VERSION_ERROR,
				version,
				ProfileTemplate.VERSION
			)
		)
	end
	while version < ProfileTemplate.VERSION do
		local step = Migrations.steps[version]
		if step then
			data = step(data)
		end
		version += 1
	end
	data.version = ProfileTemplate.VERSION
	reconcile(data, ProfileTemplate.new())
	-- 숫자 필드 방어 (NaN·음수 방지)
	for _, field in { "fans", "pending", "lifetimeFans", "rebirths", "boostTokens" } do
		local n = tonumber(data[field]) or 0
		if n ~= n or n < 0 or n == math.huge then
			n = 0
		end
		data[field] = n
	end
	return Migrations.sanitize(data)
end

return Migrations
