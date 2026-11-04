--!strict
--[[
	플레이어 프로필 로드·저장(세션 잠금 + 재시도, Engine/SessionStore).
	  - 접속: 잠금을 잡고 로드 → ProfileMigrations.prepare 로 이전·보정 → Bus.profileLoaded
	  - 자동 저장: AUTOSAVE_SECONDS 마다
	  - 퇴장·서버 종료(BindToClose): 저장 후 잠금 해제
	  - 다른 서버가 잠금을 가져가면(lost) 이 서버는 더 이상 저장하지 않는다
	  - 이전 서버의 잠금이 안 풀리면 약 30초 기다린 뒤 넘겨받는다(서버 크래시로 30분 못 들어오는 일 방지)
	  - 퇴장 처리는 Engine/SessionRegistry 가 한 번만 한다. Bus.playerLeaving 은 프로필을 아직 읽을 수 있을 때 온다
	Studio 에서 DataStore 를 못 쓰면 메모리 저장소로 대체하고 경고를 출력한다.
	게임 공용: ReplicatedStorage.Shared.Game 의 Data.ProfileTemplate / Data.ProfileMigrations /
	Config.Tuning 만 맞추면 다른 게임(C 별광맥 항로)도 이 파일을 그대로 쓴다.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bus = require(script.Parent.Parent.Bus)
local MemoryDataStore = require(script.Parent.Parent.Engine.MemoryDataStore)
local SessionRegistry = require(script.Parent.Parent.Engine.SessionRegistry)
local SessionStore = require(script.Parent.Parent.Engine.SessionStore)

local Game = ReplicatedStorage.Shared.Game
local ProfileMigrations = require(Game.Data.ProfileMigrations)
local ProfileTemplate = require(Game.Data.ProfileTemplate)
local Tuning = require(Game.Config.Tuning)

local DataService = {}

-- 게임마다 다른 DataStore 이름을 쓴다(Tuning.PROFILE_STORE, 없으면 A 의 이름). 출시 후에는 바꾸지 않는다.
DataService.STORE_NAME = (Tuning :: any).PROFILE_STORE or "StardustProfiles_v1"
DataService.usingMemoryStore = false

local store: SessionStore.SessionStore
local jitterRng = Random.new()
local registry: SessionRegistry.Registry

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

local function requestBudget(): number
	return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
end

function DataService.init()
	local backing = pickBackingStore()
	store = SessionStore.new({
		store = backing,
		jobId = if game.JobId ~= "" then game.JobId else "studio",
		now = os.time,
		wait = task.wait,
		newSessionId = function()
			return HttpService:GenerateGUID(false)
		end,
		lockTimeout = 30 * 60,
		loadAttempts = 6,
		retryDelay = 2,
		saveAttempts = 3,
		releaseAttempts = 5,
		-- 5번(약 30초) 기다려도 이전 서버가 잠금을 안 풀면 6번째에 넘겨받는다
		forceLoadAfter = 5,
		budget = if DataService.usingMemoryStore then nil else requestBudget,
		-- 재시도가 여러 서버에서 같은 순간에 몰리지 않게(Quality Phase 7)
		jitter = function()
			return jitterRng:NextNumber()
		end,
	})
	registry = SessionRegistry.new({
		store = store,
		onLeaving = function(player: Player)
			Bus.playerLeaving:fire(player)
		end,
		spawn = function(fn)
			task.spawn(fn)
		end,
		log = function(message)
			warn("[DataService] " .. message)
		end,
	})
end

function DataService.get(player: Player): ProfileTemplate.Profile?
	if registry == nil then
		return nil -- init 전(헤드리스 스모크 등)
	end
	return SessionRegistry.get(registry, player)
end

function DataService.save(player: Player): boolean
	if registry == nil then
		return false
	end
	return SessionRegistry.save(registry, player)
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
		-- 킥 문구는 한국어 + 영어(공유 서비스라 두 게임 모두, 별광맥 항로 Quality Phase 7)
		player:Kick(
			"데이터를 불러오지 못했어요. 잠시 후 다시 들어와 주세요. (Couldn't load your data. Please rejoin in a moment.) ("
				.. tostring(reason)
				.. ")"
		)
		return
	end
	if session.tookOverLock then
		warn(("[DataService] took over a stale lock for %d"):format(player.UserId))
	end
	SessionRegistry.add(registry, player, session)
	Bus.profileLoaded:fire(player)
end

local function release(player: Player)
	-- 퇴장과 서버 종료가 겹쳐도 한 번만 저장·해제한다(SessionRegistry)
	SessionRegistry.release(registry, player)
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
			SessionRegistry.autosave(registry, function(player: Player)
				if player.Parent then
					player:Kick(
						"다른 서버에서 접속해서 이 서버의 연결을 끝냈어요. (You joined from another server, so this one was closed.)"
					)
				end
			end)
		end
	end)

	game:BindToClose(function()
		-- 먼저 센다: 메모리 저장소처럼 곧바로 끝나는 해제도 놓치지 않게
		local pending = SessionRegistry.count(registry)
		SessionRegistry.releaseAll(registry, function()
			pending -= 1
		end)
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
