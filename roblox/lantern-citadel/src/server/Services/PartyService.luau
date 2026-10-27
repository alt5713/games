--!strict
--[[
	협동 소환 기본 구조(같은 서버 안, 최대 도우미 2명). 규칙은 Game/Party.luau.
	  PlaceSign  : 등불 근처에서 "도움 표식"을 놓는다(도우미 지원)
	  Summon     : 등불 근처의 주인이 표식을 놓은 사람을 부른다 → 도우미가 주인 옆으로 이동
	  LeaveParty : 도우미는 빠지고, 주인은 파티를 푼다
	  도우미가 쓰러지면 자기 세계(등불)로 돌아가며 파티에서 빠진다. 협동 중에도 PvP 는 없다.
	다른 서버의 플레이어 소환(MessagingService·TeleportService)은 다음 단계(README 질문 목록).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local CombatService = require(script.Parent.CombatService)
local NetService = require(script.Parent.NetService)

local Shared = ReplicatedStorage.Shared
local Layout = require(Shared.Game.Layout)
local Party = require(Shared.Game.Party)

local PartyService = {}

local registry = Party.new()
local inDuel: (Player) -> boolean = function(_player: Player)
	return false
end

function PartyService.setDuelCheck(fn: (Player) -> boolean)
	inDuel = fn
end
local inFight: (Player) -> boolean = function(_player: Player)
	return false
end

function PartyService.registry(): Party.Registry
	return registry
end

function PartyService.setFightCheck(fn: (Player) -> boolean)
	inFight = fn
end

-- 어느 등불이든 가까이 있으면 그 등불 id(없으면 nil)
function PartyService.nearLantern(player: Player): string?
	local pos = CombatService.position(player)
	if pos == nil then
		return nil
	end
	local spot = Layout.nearestLantern(pos.X, pos.Y, pos.Z)
	return if spot then spot.id else nil
end

-- 이 플레이어가 속한 파티(주인 먼저). 파티가 없으면 혼자.
function PartyService.members(player: Player): { Player }
	local hostId = Party.hostOf(registry, player)
	local list = {}
	for _, member in Party.members(registry, hostId) do
		if typeof(member) == "Instance" and (member :: Player).Parent ~= nil then
			table.insert(list, member :: Player)
		end
	end
	return list
end

function PartyService.isHelper(player: Player): boolean
	return registry.helperOf[player] ~= nil
end

local function broadcastSigns()
	local list = {}
	for _, id in Party.availableSigns(registry, nil) do
		if typeof(id) == "Instance" then
			local player = id :: Player
			table.insert(list, { userId = player.UserId, name = player.DisplayName })
		end
	end
	NetService.fireAll("Signs", list)
	Bus.partyChanged:fire()
end

local function dirtyParty(player: Player)
	for _, member in PartyService.members(player) do
		Bus.dirty:fire(member)
	end
end

local function onPlaceSign(player: Player)
	if not PartyService.nearLantern(player) or not CombatService.isAlive(player) then
		NetService.notify(player, "err.need_lantern")
		return
	end
	local ok, reason = Party.placeSign(registry, player)
	if not ok then
		NetService.notify(player, "err.party_" .. tostring(reason))
		return
	end
	NetService.notify(player, "msg.sign_placed")
	broadcastSigns()
end

local function onRemoveSign(player: Player)
	Party.removeSign(registry, player)
	NetService.notify(player, "msg.sign_removed")
	broadcastSigns()
end

local function onSummon(host: Player, userId: number)
	if not PartyService.nearLantern(host) or not CombatService.isAlive(host) then
		NetService.notify(host, "err.need_lantern")
		return
	end
	if inFight(host) then
		NetService.notify(host, "err.in_fight")
		return
	end
	if inDuel(host) then
		NetService.notify(host, "err.in_duel")
		return
	end
	local helper = Players:GetPlayerByUserId(userId)
	if helper == nil or not CombatService.isAlive(helper) or inFight(helper) or inDuel(helper) then
		NetService.notify(host, "err.party_no_sign")
		return
	end
	local ok, reason = Party.summon(registry, host, helper)
	if not ok then
		NetService.notify(host, "err.party_" .. tostring(reason))
		return
	end
	local hostPos = CombatService.position(host)
	if hostPos then
		CombatService.teleport(helper, CFrame.new(hostPos + Vector3.new(3, 0, 3)))
	end
	NetService.notify(host, "msg.summoned_helper", { name = helper.DisplayName })
	NetService.notify(helper, "msg.summoned_by", { name = host.DisplayName })
	broadcastSigns()
	dirtyParty(host)
end

local function onLeave(player: Player)
	if inFight(player) then
		NetService.notify(player, "err.in_fight")
		return
	end
	local hostId = Party.dismiss(registry, player)
	if hostId ~= nil and typeof(hostId) == "Instance" then
		NetService.notify(hostId :: Player, "msg.helper_left", { name = player.DisplayName })
		Bus.dirty:fire(hostId :: Player)
	end
	for _, freed in Party.disband(registry, player) do
		if typeof(freed) == "Instance" then
			NetService.notify(freed :: Player, "msg.party_ended")
			Bus.dirty:fire(freed :: Player)
		end
	end
	Bus.dirty:fire(player)
	broadcastSigns()
end

function PartyService.start()
	NetService.on("PlaceSign", onPlaceSign)
	NetService.on("RemoveSign", onRemoveSign)
	NetService.on("Summon", onSummon)
	NetService.on("LeaveParty", function(player: Player)
		onLeave(player)
	end)
	Bus.playerDied:connect(function(player: Player)
		Party.removeSign(registry, player)
		local hostId = Party.dismiss(registry, player)
		if hostId ~= nil and typeof(hostId) == "Instance" then
			NetService.notify(player, "msg.helper_sent_home")
			NetService.notify(hostId :: Player, "msg.helper_left", { name = player.DisplayName })
			Bus.dirty:fire(hostId :: Player)
			broadcastSigns()
		end
	end)
	Bus.profileLoaded:connect(function(player: Player)
		local list = {}
		for _, id in Party.availableSigns(registry, nil) do
			if typeof(id) == "Instance" then
				table.insert(list, { userId = (id :: Player).UserId, name = (id :: Player).DisplayName })
			end
		end
		NetService.fire(player, "Signs", list)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local hostId = registry.helperOf[player]
		local freed = Party.leave(registry, player)
		for _, other in freed do
			if typeof(other) == "Instance" then
				NetService.notify(other :: Player, "msg.party_ended")
			end
		end
		if hostId ~= nil and typeof(hostId) == "Instance" then
			Bus.dirty:fire(hostId :: Player)
		end
		broadcastSigns()
	end)
end

return PartyService
