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
local Clock = require(script.Parent.Parent.Clock)
local MemoryDataStore = require(script.Parent.Parent.Engine.MemoryDataStore)
local SessionStore = require(script.Parent.Parent.Engine.SessionStore)

local Game = ReplicatedStorage.Shared.Game
local ProfileMigrations = require(Game.Data.ProfileMigrations)
local ProfileTemplate = require(Game.Data.ProfileTemplate)
local Strings = require(Game.Locale.Strings)
local Tuning = require(Game.Config.Tuning)

local DataService = {}

DataService.STORE_NAME = "LanternCitadelProfiles_v1"
DataService.usingMemoryStore = false

local store: SessionStore.SessionStore
local sessions: { [Player]: SessionStore.Session } = {}
local playClock: { [Player]: number } = {} -- 플레이 시간을 마지막으로 더한 시각

-- 누적 플레이 시간(신규 유저 보호 판단). 저장 직전에 더한다.
local function stampPlayTime(player: Player, session: SessionStore.Session)
	local now = Clock.wall()
	local since = playClock[player] or now
	playClock[player] = now
	local data = session.data
	data.playSeconds = math.min(2 ^ 40, (data.playSeconds or 0) + math.max(0, now - since))
end

local function saveSession(player: Player, session: SessionStore.Session, release: boolean): boolean
	stampPlayTime(player, session)
	return SessionStore.save(store, session, release)
end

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
		jobId = if game.JobId ~= "" then game.JobId else "studio",
		now = Clock.wall,
		wait = task.wait,
		newSessionId = function()
			return HttpService:GenerateGUID(false)
		end,
		-- 락 시각은 자동 저장(AUTOSAVE_SECONDS)마다 새로 쓴다. 5번 넘게 못 쓴 락은 크래시한 서버의 것으로 본다.
		lockTimeout = Tuning.AUTOSAVE_SECONDS * 5,
		loadAttempts = 6,
		retryDelay = 2,
		saveAttempts = 3,
		releaseAttempts = 5,
		-- 품질 Phase 7: 백오프 상한, 저장 직전 보정(NaN·무한대·모르는 값 → 안전한 값), 크기 상한(4MB)
		maxDelay = 12,
		beforeSave = function(data: any): any
			return ProfileMigrations.prepare(data)
		end,
		measure = function(data: any): number
			return #HttpService:JSONEncode(data)
		end,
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
	return saveSession(player, session, false)
end

-- 지금까지의 플레이 시간(저장 전이라도 이번 접속 시간을 더해서 본다)
function DataService.playSeconds(player: Player): number
	local session = sessions[player]
	if session == nil then
		return 0
	end
	local since = playClock[player] or Clock.wall()
	return (session.data.playSeconds or 0) + math.max(0, Clock.wall() - since)
end

local function onPlayerAdded(player: Player)
	local session, reason = SessionStore.load(store, keyFor(player), ProfileTemplate.new, function(data)
		-- 오래된 불씨 그림자는 로드할 때 맡긴 불씨로 돌린다(날짜는 서버 시계).
		return ProfileMigrations.prepare(data, Clock.wall())
	end)
	if player.Parent == nil then
		-- 로드 중에 나갔다: 잡은 잠금을 바로 푼다.
		if session then
			SessionStore.save(store, session, true)
		end
		return
	end
	if session == nil then
		warn(("[DataService] load failed for %d: %s"):format(player.UserId, tostring(reason)))
		player:Kick(
			Strings.format(
				"kick.load_failed",
				{ reason = tostring(reason) },
				Strings.localeFor(player.LocaleId)
			)
		)
		return
	end
	if session.data.createdAt == 0 then
		session.data.createdAt = Clock.wall()
	end
	sessions[player] = session
	playClock[player] = Clock.wall()
	Bus.profileLoaded:fire(player)
end

local function release(player: Player)
	local session = sessions[player]
	if session == nil then
		return
	end
	Bus.playerLeaving:fire(player)
	saveSession(player, session, true)
	sessions[player] = nil
	playClock[player] = nil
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
						saveSession(player, session, false)
						if session.lost then
							player:Kick(Strings.get("kick.other_server", Strings.localeFor(player.LocaleId)))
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
