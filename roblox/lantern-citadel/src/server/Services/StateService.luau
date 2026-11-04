--!strict
--[[
	프로필 요약(Snapshot)을 클라이언트에 보낸다. Bus.dirty 가 짧은 시간에 여러 번 와도 한 번만 보낸다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossService = require(script.Parent.BossService)
local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local NetService = require(script.Parent.NetService)
local PartyService = require(script.Parent.PartyService)
local RetentionService = require(script.Parent.RetentionService)

local Snapshot = require(ReplicatedStorage.Shared.Game.Snapshot)

local StateService = {}

local queued: { [Player]: boolean } = {}

function StateService.snapshot(player: Player): { [string]: any }?
	local profile = DataService.get(player)
	if profile == nil then
		return nil
	end
	RetentionService.ensureQuests(player) -- 접속 중 UTC 자정이 지나면 새 퀘스트
	local members = PartyService.members(player)
	local party = {}
	if #members > 1 then
		for index, member in members do
			table.insert(party, { userId = member.UserId, name = member.DisplayName, host = index == 1 })
		end
	end
	return Snapshot.build(profile, {
		passes = MonetizationService.passesFor(player),
		party = party,
		inFight = BossService.inFight(player),
		now = Clock.wall(),
		playSeconds = DataService.playSeconds(player),
		welcome = RetentionService.takeWelcome(player),
	})
end

function StateService.send(player: Player)
	queued[player] = nil
	local snap = StateService.snapshot(player)
	if snap then
		NetService.fire(player, "StateSync", snap)
	end
end

local function queue(player: Player)
	if queued[player] then
		return
	end
	queued[player] = true
	task.defer(StateService.send, player)
end

function StateService.start()
	Bus.dirty:connect(queue)
	Bus.profileLoaded:connect(queue)
	Bus.passesChanged:connect(queue)
	-- RequestSync 는 여기 한 곳에서만 받는다(보스 상태도 같이 다시 보냄)
	NetService.on("RequestSync", function(player: Player)
		queue(player)
		BossService.syncFor(player)
	end)
end

return StateService
