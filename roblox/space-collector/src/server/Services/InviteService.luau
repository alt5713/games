--!strict
--[[
	친구 초대 보너스(꾸미기만). 초대 링크로 들어오면 Player:GetJoinData().ReferredByPlayerId 가 초대한 사람이다.
	  - 들어온 사람: "친구" 꼬리 빛을 연다
	  - 초대한 사람이 같은 서버에 있으면 그 사람도 "친구" 꼬리 빛을 연다
	크레딧·능력치는 주지 않는다(초대 수로 이득을 보는 구조를 만들지 않음). 초대 버튼은 클라이언트 SocialService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MetricsService = require(script.Parent.MetricsService)
local NetService = require(script.Parent.NetService)

local Actions = require(ReplicatedStorage.Shared.Game.Actions)

local InviteService = {}

function InviteService.referrerOf(player: Player): number?
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	local referrer = if ok and type(data) == "table" then (data :: any).ReferredByPlayerId else nil
	if type(referrer) == "number" and referrer > 0 and referrer ~= player.UserId then
		return referrer
	end
	return nil
end

local function onLoaded(player: Player)
	local referrer = InviteService.referrerOf(player)
	local profile = DataService.get(player)
	if referrer == nil or profile == nil then
		return
	end
	MetricsService.custom(
		player,
		"invite_join",
		1,
		{ if profile.sessions.count <= 1 then "new" else "returning" }
	)
	if Actions.recordInvite(profile, referrer) then
		NetService.notify(player, "msg.invite_joined", { trailId = Actions.INVITE_TRAIL })
		Bus.dirty:fire(player)
	end
	local inviter = Players:GetPlayerByUserId(referrer)
	local inviterProfile = if inviter then DataService.get(inviter) else nil
	if inviter and inviterProfile and Actions.recordInvite(inviterProfile, player.UserId) then
		NetService.notify(inviter, "msg.invite_thanks", { trailId = Actions.INVITE_TRAIL })
		Bus.dirty:fire(inviter)
	end
end

function InviteService.start()
	Bus.profileLoaded:connect(onLoaded)
end

return InviteService
