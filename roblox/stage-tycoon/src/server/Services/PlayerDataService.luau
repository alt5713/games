--!strict
--[[
	플레이어 데이터(프로필) 로드·저장. SessionStore(세션 락) 위에서 동작한다.

	- 입장: 락을 잡고 로드 → Migrations.run 으로 보정. 실패하면 친절한 문구로 킥(데이터 보호).
	- 60초마다 자동 저장(락 갱신), 퇴장·서버 종료 시 저장 후 락 해제.
	- Studio 에서 API 접근이 꺼져 있으면 메모리 전용으로 동작한다(경고 출력).
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Migrations = require(ReplicatedStorage.Shared.Data.Migrations)
local ProfileTemplate = require(ReplicatedStorage.Shared.Data.ProfileTemplate)
local SessionStore = require(script.Parent.Parent.Lib.SessionStore)

type Profile = ProfileTemplate.Profile

local PlayerDataService = {}

local STORE_NAME = "PlayerData_v1"
local AUTOSAVE_SECONDS = 60
local AUTOSAVE_STAGGER_SECONDS = 0.5

local store: SessionStore.SessionStore? = nil
local sessions: { [Player]: SessionStore.Session } = {}
local profiles: { [Player]: Profile } = {}
local loadedListeners: { (Player, Profile) -> () } = {}
local beforeSaveListeners: { (Player, Profile) -> () } = {}

local function keyFor(player: Player): string
	return "player_" .. player.UserId
end

function PlayerDataService.get(player: Player): Profile?
	return profiles[player]
end

function PlayerDataService.players(): { [Player]: Profile }
	return profiles
end

function PlayerDataService.onLoaded(callback: (Player, Profile) -> ())
	table.insert(loadedListeners, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile)
	end
end

-- 저장 직전에 호출된다(예: lastSeen 기록).
function PlayerDataService.onBeforeSave(callback: (Player, Profile) -> ())
	table.insert(beforeSaveListeners, callback)
end

local function publish(player: Player, profile: Profile)
	profiles[player] = profile
	for _, callback in loadedListeners do
		task.spawn(callback, player, profile)
	end
end

local function onPlayerAdded(player: Player)
	if store == nil then
		publish(player, ProfileTemplate.new())
		return
	end
	local loaded, session, reason =
		pcall(SessionStore.load, store, keyFor(player), ProfileTemplate.new, Migrations.run)
	if not loaded then
		reason = tostring(session)
		session = nil
	end
	if player.Parent == nil then
		-- 로드 중에 나갔다면 락만 바로 풀어 준다.
		if session then
			SessionStore.save(store, session, true)
		end
		return
	end
	if session == nil then
		warn("[PlayerDataService] load failed", player.UserId, reason)
		player:Kick(
			"데이터를 불러오지 못했어요. 잠시 후 다시 들어와 주세요. (Data load failed, please rejoin.)"
		)
		return
	end
	sessions[player] = session
	publish(player, session.data)
end

local function saveSession(player: Player, release: boolean): boolean
	local session = sessions[player]
	local profile = profiles[player]
	if store == nil or session == nil or profile == nil then
		return false
	end
	for _, callback in beforeSaveListeners do
		local ok, err = pcall(callback :: any, player, profile)
		if not ok then
			warn("[PlayerDataService] beforeSave failed", err)
		end
	end
	session.data = profile
	local ok = SessionStore.save(store, session, release)
	if session.lost then
		warn("[PlayerDataService] session lock lost", player.UserId)
		player:Kick("다른 서버에서 접속되어 이 서버의 연결을 종료했어요.")
	end
	return ok
end

-- 즉시 저장 (개발자 상품 지급 직후 등). 반환: 성공 여부
function PlayerDataService.saveNow(player: Player): boolean
	if store == nil then
		return profiles[player] ~= nil
	end
	return saveSession(player, false)
end

local function onPlayerRemoving(player: Player)
	saveSession(player, true)
	sessions[player] = nil
	profiles[player] = nil
end

function PlayerDataService.init()
	local ok, result = pcall(function()
		local dataStore = DataStoreService:GetDataStore(STORE_NAME)
		if RunService:IsStudio() then
			-- Studio 에서 API 접근이 꺼져 있으면 GetDataStore 는 되지만 읽기가 실패한다.
			dataStore:GetAsync("__probe")
		end
		return dataStore
	end)
	if ok then
		store = SessionStore.new({
			store = result :: any,
			jobId = if game.JobId ~= "" then game.JobId else "studio-" .. tostring(os.time()),
			now = os.time,
			newSessionId = function()
				return HttpService:GenerateGUID(false)
			end,
			wait = function(seconds)
				task.wait(seconds)
			end,
		})
	elseif RunService:IsStudio() then
		warn(
			"[PlayerDataService] DataStore 사용 불가 — 메모리 전용 모드 (Game Settings > Security 에서 API 접근 허용 필요)"
		)
	else
		error(result)
	end
end

function PlayerDataService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			-- 품질 Phase 7: 한꺼번에 저장하지 않고 플레이어마다 조금씩 띄워 DataStore 요청 예산 급증을 막는다.
			local index = 0
			for player in sessions do
				task.delay(index * AUTOSAVE_STAGGER_SECONDS, saveSession, player, false)
				index += 1
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				saveSession(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerDataService
