--!strict
-- 메타 진행(인벤토리·소환·진화·장착) 원격 처리 + 플레이어 데이터 수명주기.
-- 모든 재화 변경은 서버에서만 일어나고, 클라이언트에는 공개 사본만 보낸다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Evolution = require(ReplicatedStorage.Shared.Meta.Evolution)
local Config = require(ReplicatedStorage.Shared.Monetization.Config)
local Inventory = require(ReplicatedStorage.Shared.Meta.Inventory)
local Profile = require(ReplicatedStorage.Shared.Meta.Profile)
local Quests = require(ReplicatedStorage.Shared.Meta.Quests)
local Strings = require(ReplicatedStorage.Shared.Localization.Strings)
local Summon = require(ReplicatedStorage.Shared.Meta.Summon)
local RemoteService = require(script.Parent.RemoteService)

local MetaService = {}

export type Deps = {
	data: any, -- DataService 인스턴스
	isPremium: ((Player) -> boolean)?,
	ownsPass: ((Player, string) -> boolean)?,
	canUsePreset: ((Player, number) -> boolean)?, -- 패스 또는 Premium 1번 칸
	inMatch: ((Player) -> boolean)?,
	onLoaded: ((Player, Profile.Data) -> ())?,
	-- 퇴장 시 프로필을 해제하기 "전에" 호출 (매치 중간 보상 지급 등). 순서 보장을 위해 여기서 부른다.
	beforeRelease: ((Player) -> ())?,
	-- 공개 프로필에 덧붙일 세션 정보 (복귀 안내 등)
	decorate: ((Player, { [string]: any }) -> ())?,
}

local deps: Deps
-- 서버 전용 난수 (Roblox Random). 클라이언트는 결과만 받는다.
local random = Random.new()
local rng = {
	next = function(_self)
		return random:NextNumber()
	end,
}

local function publicFor(player: Player, data: Profile.Data)
	local now = os.time()
	Quests.refresh(data, now, player.UserId)
	local public = Profile.public(data)
	local canClaim, nextStreak = Quests.dailyStatus(data, now)
	public.daily.canClaim = canClaim
	public.daily.nextStreak = nextStreak
	public.slotCount = Inventory.slotCount()
	public.premium = if deps.isPremium then deps.isPremium(player) else false
	local passes = {}
	if deps.ownsPass then
		for _, pass in Config.passes do
			passes[pass.key] = deps.ownsPass(player, pass.key)
		end
	end
	public.passes = passes
	public.premiumPreset = Config.PREMIUM.presetSlot == true and public.premium == true
	if deps.decorate then
		deps.decorate(player, public)
	end
	return public
end

function MetaService.push(player: Player)
	local data = deps.data:get(player.UserId)
	if data then
		RemoteService.fire("ProfileUpdate", player, publicFor(player, data))
	end
end

function MetaService.getLoadout(player: Player)
	local data = deps.data:get(player.UserId)
	if not data then
		return Inventory.loadoutEntries(Profile.default(), Inventory.BASE_SLOTS)
	end
	return Inventory.loadoutEntries(data, Inventory.slotCount())
end

local function onPlayerAdded(player: Player)
	local data, err = deps.data:load(player.UserId)
	if not data then
		warn("[MetaService] load failed", player.UserId, err)
		if player.Parent == nil then
			return
		end
		if err == "newer_version" then
			player:Kick(
				"게임이 업데이트되었어요. 새 서버로 다시 접속해 주세요. / The game was updated, please rejoin."
			)
		else
			player:Kick(
				"데이터를 불러오지 못했어요. 잠시 후 다시 접속해 주세요. / Couldn't load your data, please rejoin."
			)
		end
		return
	end
	if player.Parent == nil then
		deps.data:release(player.UserId)
		return
	end
	if data.settings.lang == nil then
		local ok, locale = pcall(function()
			return player.LocaleId
		end)
		data.settings.lang = Strings.fromLocale(if ok then locale else nil)
	end
	if deps.onLoaded then
		deps.onLoaded(player, data)
	end
	MetaService.push(player)
end

function MetaService.init(d: Deps)
	deps = d

	RemoteService.on("Summon", function(player: Player, bannerId: any, count: any)
		local data = deps.data:get(player.UserId)
		if not data then
			return
		end
		local ok, result = Summon.perform(data, rng, bannerId, count, os.time())
		if ok then
			deps.data:markDirty(player.UserId)
			RemoteService.fire("MatchEvent", player, { type = "summonResult", results = result })
			MetaService.push(player)
		elseif result == "not_enough" then
			RemoteService.fire("Notify", player, "notify.notEnough")
		end
	end)

	RemoteService.on("EquipUnit", function(player: Player, uid: any, slot: any)
		if deps.inMatch and deps.inMatch(player) then
			return -- 매치 중에는 로드아웃 고정
		end
		deps.data:update(player.UserId, function(data)
			return (Inventory.equip(data, uid, slot, Inventory.slotCount()))
		end)
		MetaService.push(player)
	end)

	-- 로드아웃 프리셋 (편의 게임 패스). 저장·불러오기만 하며 슬롯 수는 모두 같다.
	RemoteService.on("LoadoutPreset", function(player: Player, action: any, index: any)
		local allowed = if deps.canUsePreset
			then deps.canUsePreset(player, index)
			else (deps.ownsPass ~= nil and deps.ownsPass(player, "loadoutPresets"))
		if not allowed then
			RemoteService.fire("Notify", player, "notify.passRequired")
			return
		end
		if deps.inMatch and deps.inMatch(player) and action == "load" then
			return -- 매치 중에는 로드아웃 고정
		end
		local ok = false
		deps.data:update(player.UserId, function(data)
			if action == "save" then
				ok = Inventory.savePreset(data, index)
			elseif action == "load" then
				ok = Inventory.loadPreset(data, index)
			end
			return ok
		end)
		if ok then
			MetaService.push(player)
		end
	end)

	RemoteService.on("EvolveUnit", function(player: Player, uid: any)
		local data = deps.data:get(player.UserId)
		if not data then
			return
		end
		local ok, reason = Evolution.evolve(data, uid)
		if ok then
			deps.data:markDirty(player.UserId)
			RemoteService.fire(
				"MatchEvent",
				player,
				{ type = "evolved", uid = uid, defId = data.units[uid].defId }
			)
		elseif reason == "not_enough" then
			RemoteService.fire("Notify", player, "notify.notEnough")
		end
		MetaService.push(player)
	end)

	RemoteService.on("SetSetting", function(player: Player, key: any, value: any)
		local changed = false
		deps.data:update(player.UserId, function(data)
			changed = Profile.applySetting(data, key, value)
			return changed
		end)
		if changed then
			MetaService.push(player)
		end
	end)

	RemoteService.onInvoke("GetProfile", function(player: Player)
		local data = deps.data:get(player.UserId)
		if not data then
			return nil
		end
		return publicFor(player, data)
	end)

	RemoteService.onInvoke("GetRates", function(_player: Player, bannerId: any)
		if type(bannerId) ~= "string" then
			return nil
		end
		return Summon.ratesTable(bannerId)
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	local finalized: { [Player]: boolean } = {}
	-- 프로필 해제 전 정산(매치 중간 보상·세션 길이). 퇴장과 종료(BindToClose)가 겹쳐도 한 번만
	local function finalize(player: Player)
		if finalized[player] then
			return
		end
		finalized[player] = true
		if deps.beforeRelease then
			local ok, e = pcall(deps.beforeRelease :: (...any) -> ...any, player)
			if not ok then
				warn("[MetaService] beforeRelease", e)
			end
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		finalize(player)
		deps.data:release(player.UserId)
		finalized[player] = nil
	end)
	game:BindToClose(function()
		-- 종료 순서는 보장되지 않으므로, 모두 해제하기 전에 남은 플레이어 정산부터
		for _, player in Players:GetPlayers() do
			finalize(player)
		end
		deps.data:releaseAll(function(fn)
			task.spawn(fn)
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(deps.data.AUTOSAVE_INTERVAL or 120)
			deps.data:autosave()
		end
	end)
end

return MetaService
