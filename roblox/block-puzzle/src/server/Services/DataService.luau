--!strict
--[[
	플레이어 프로필 로드·저장(세션 잠금 + 재시도, Engine/SessionStore).
	  - 접속: 잠금을 잡고 로드 → ProfileMigrations.prepare 로 이전·보정 → Bus.profileLoaded
	  - 자동 저장: AUTOSAVE_SECONDS 마다
	  - 퇴장·서버 종료(BindToClose): 저장 후 잠금 해제
	  - 다른 서버가 잠금을 가져가면(lost) 이 서버는 더 이상 저장하지 않는다
	Studio 에서 DataStore 를 못 쓰면 메모리 저장소로 대체하고 경고를 출력한다.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bus = require(script.Parent.Parent.Bus)
local MemoryDataStore = require(script.Parent.Parent.Engine.MemoryDataStore)
local SessionStore = require(script.Parent.Parent.Engine.SessionStore)

local Game = ReplicatedStorage.Shared.Game
local ProfileMigrations = require(Game.Data.ProfileMigrations)
local ProfileTemplate = require(Game.Data.ProfileTemplate)
local Strings = require(Game.Locale.Strings)
local Tuning = require(Game.Config.Tuning)

local DataService = {}

DataService.STORE_NAME = "StackWorkshopProfiles_v1"
DataService.usingMemoryStore = false

local store: SessionStore.SessionStore
local sessions: { [Player]: SessionStore.Session } = {}

local function keyFor(player: Player): string
	return "player_" .. player.UserId
end

local function pickBackingStore(): any
	local ok, real = pcall(function()
		return DataStoreService:GetDataStore(DataService.STORE_NAME)
	end)
	if ok and real then
		if not RunService:IsStudio() then
			return real
		end
		local probeOk = pcall(function()
			real:GetAsync("__probe")
		end)
		if probeOk then
			return real
		end
	end
	DataService.usingMemoryStore = true
	warn(
		"[DataService] DataStore 를 쓸 수 없어 메모리 저장소를 씁니다(Studio 테스트 전용, 저장되지 않음)."
	)
	return MemoryDataStore.new()
end

function DataService.init()
	store = SessionStore.new({
		store = pickBackingStore(),
		-- Studio 는 JobId 가 비어 있다. 여러 Studio 세션(팀 테스트)이 서로를 "같은 서버"로 착각해
		-- 잠금을 바로 가져가지 않도록 세션마다 다른 이름을 붙인다.
		jobId = if game.JobId ~= "" then game.JobId else "studio-" .. HttpService:GenerateGUID(false),
		now = os.time,
		wait = task.wait,
		newSessionId = function()
			return HttpService:GenerateGUID(false)
		end,
		-- 자동 저장(90초)이 락을 갱신하므로 10분이면 6번 넘게 저장이 실패한 서버의 락만 가져온다.
		lockTimeout = 10 * 60,
		loadAttempts = 6,
		retryDelay = 1,
		maxDelay = 8,
		saveAttempts = 3,
		budget = function()
			return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
		end,
		budgetWait = 5,
	})
end

function DataService.get(player: Player): ProfileTemplate.Profile?
	local session = sessions[player]
	if session and session.active then
		return session.data
	end
	return nil
end

function DataService.save(player: Player): boolean
	local session = sessions[player]
	if session == nil then
		return false
	end
	return SessionStore.save(store, session, false)
end

local function onPlayerAdded(player: Player)
	local session, reason =
		SessionStore.load(store, keyFor(player), ProfileTemplate.new, ProfileMigrations.prepare)
	if player.Parent == nil then
		-- 로드 중에 나갔다: 잡은 잠금을 바로 푼다.
		if session then
			SessionStore.save(store, session, true)
		end
		return
	end
	if session == nil then
		warn(("[DataService] load failed for %d: %s"):format(player.UserId, tostring(reason)))
		player:Kick(Strings.formatIn(Strings.languageFor(player.LocaleId), "kick.load_failed", {
			reason = tostring(reason),
		}))
		return
	end
	if session.data.createdAt == 0 then
		session.data.createdAt = os.time()
	end
	sessions[player] = session
	Bus.profileLoaded:fire(player)
end

local function release(player: Player)
	local session = sessions[player]
	if session == nil then
		return
	end
	Bus.playerLeaving:fire(player)
	SessionStore.save(store, session, true)
	sessions[player] = nil
end

function DataService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	-- 이미 들어와 있는 플레이어는 다른 서비스의 start 가 끝난 뒤 로드한다(Bus 구독 순서 보장).
	for _, player in Players:GetPlayers() do
		task.defer(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(release)

	task.spawn(function()
		while true do
			task.wait(Tuning.AUTOSAVE_SECONDS)
			for player, session in sessions do
				if session.active then
					task.spawn(function()
						SessionStore.save(store, session, false)
						if session.lost then
							player:Kick(
								Strings.getIn(Strings.languageFor(player.LocaleId), "kick.other_server")
							)
						end
					end)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				release(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
