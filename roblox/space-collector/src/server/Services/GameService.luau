--!strict
--[[
	클라이언트 요청 처리(판매·업그레이드·배·행성·보상·튜토리얼·꾸미기).
	모든 규칙은 Game/Actions(테스트됨)에 있고, 여기서는 서버 컨텍스트를 만들고 결과를 알린다.
	플레이 시간 목표와 일일 의뢰 갱신 루프도 여기서 돈다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MetricsService = require(script.Parent.MetricsService)
local NetService = require(script.Parent.NetService)
local PlayerContext = require(script.Parent.PlayerContext)
local Progress = require(script.Parent.Progress)
local ShipService = require(script.Parent.ShipService)

local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Retention = require(Game.Retention)
local Ships = require(Game.Config.Ships)
local Zones = require(Game.Config.Zones)

local GameService = {}

local PLAYTIME_TICK = 5

local function withProfile(fn: (Player, any, Actions.Context, ...any) -> ()): (Player, ...any) -> ()
	return function(player: Player, ...: any)
		local profile = DataService.get(player)
		if profile == nil then
			return
		end
		fn(player, profile, PlayerContext.build(player), ...)
		-- 튜토리얼 묶음 보상·온보딩 퍼널(진행이 바뀌었을 때만 실제로 무언가 한다)
		Progress.after(player, profile)
		Bus.dirty:fire(player)
	end
end

local function fail(player: Player, reason: string)
	NetService.notify(player, "err." .. reason)
end

function GameService.start()
	NetService.on(
		"Board",
		withProfile(function(player, profile)
			if not profile.tutorial.done and profile.tutorial.step == 1 then
				Actions.tutorialClientEvent(profile, "launch")
			end
			ShipService.board(player)
		end)
	)

	NetService.on("SetSuction", function(player: Player, on: boolean)
		ShipService.setSuction(player, on)
	end)

	NetService.on(
		"Sell",
		withProfile(function(player, profile, ctx)
			local reason, sale = Actions.sell(profile, ctx, false)
			if reason == "ok" and sale then
				NetService.notify(player, "msg.sold", { count = sale.itemCount, credits = sale.earned })
				MetricsService.economy(
					player,
					true,
					sale.earned,
					"Gameplay",
					"sell_" .. (ctx.atSellPad or "?")
				)
				NetService.effect(player, "sell", ShipService.position(player), { credits = sale.earned })
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"BuyUpgrade",
		withProfile(function(player, profile, _ctx, axisId: string)
			local reason, cost, level = Actions.buyUpgrade(profile, axisId)
			if reason == "ok" then
				MetricsService.economy(player, false, cost, "Shop", "upgrade_" .. axisId)
				NetService.notify(player, "msg.upgraded", { axisId = axisId, level = level })
				NetService.effect(player, "upgrade", ShipService.position(player), {})
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"BuyShip",
		withProfile(function(player, profile, _ctx, shipId: string)
			local reason = Actions.buyShip(profile, shipId)
			if reason == "ok" then
				MetricsService.economy(player, false, Ships.byId[shipId].price, "Shop", "ship_" .. shipId)
				NetService.notify(player, "msg.ship_bought", { shipId = shipId })
				ShipService.spawn(player)
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"EquipShip",
		withProfile(function(player, profile, _ctx, shipId: string)
			if profile.ships.equipped == shipId then
				return
			end
			local reason = Actions.equipShip(profile, shipId)
			if reason == "ok" then
				NetService.notify(player, "msg.ship_equipped", { shipId = shipId })
				ShipService.spawn(player)
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"UnlockZone",
		withProfile(function(player, profile, _ctx, zoneId: string)
			local reason = Actions.unlockZone(profile, zoneId)
			if reason == "ok" then
				MetricsService.economy(
					player,
					false,
					Zones.byId[zoneId].unlockCost,
					"Shop",
					"zone_" .. zoneId
				)
				NetService.notify(player, "msg.zone_unlocked", { zoneId = zoneId })
				NetService.effect(player, "upgrade", ShipService.position(player), {})
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"Warp",
		withProfile(function(player, profile, ctx, zoneId: string)
			local reason = Actions.travel(profile, zoneId, ctx)
			if reason == "ok" then
				ShipService.warp(player, zoneId)
				NetService.notify(player, "msg.warped", { zoneId = zoneId })
				NetService.effect(player, "warp", nil, {})
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"ClaimDaily",
		withProfile(function(player, profile, ctx)
			local reward, streak = Actions.claimDaily(profile, ctx)
			if reward then
				NetService.notify(player, "msg.daily", { streak = streak, credits = reward.credits })
				MetricsService.economy(player, true, reward.credits, "TimedReward", "daily_login")
				MetricsService.custom(player, "daily_claim", streak)
				NetService.effect(player, "daily", nil, {})
			else
				fail(player, "generic")
			end
		end)
	)

	NetService.on(
		"ClaimQuest",
		withProfile(function(player, profile, ctx, index: number)
			local reward = Actions.claimQuest(profile, index, ctx)
			if reward then
				NetService.notify(player, "msg.quest_claimed", { credits = reward })
				MetricsService.economy(player, true, reward, "TimedReward", "daily_quest")
				NetService.effect(player, "sell", nil, {})
			else
				fail(player, "generic")
			end
		end)
	)

	NetService.on(
		"ClaimPlaytime",
		withProfile(function(player, profile, ctx)
			local reward = Actions.claimPlaytime(profile, ctx)
			if reward then
				NetService.notify(player, "msg.playtime", { credits = reward })
				MetricsService.economy(player, true, reward, "TimedReward", "playtime_box")
				NetService.effect(player, "daily", nil, {})
			else
				fail(player, "generic")
			end
		end)
	)

	NetService.on(
		"TutorialEvent",
		withProfile(function(player, profile, _ctx, event: string)
			Actions.tutorialClientEvent(profile, event)
			if event == "launch" then
				ShipService.board(player)
			end
		end)
	)

	NetService.on(
		"SkipTutorial",
		withProfile(function(player, profile)
			Actions.skipTutorial(profile)
			ShipService.board(player)
		end)
	)

	NetService.on(
		"SetTrail",
		withProfile(function(player, profile, ctx, trailId: string)
			if Actions.setTrail(profile, trailId, ctx) then
				NetService.notify(player, "msg.trail")
				ShipService.spawn(player)
			else
				fail(player, "not_vip")
			end
		end)
	)

	-- Quality Phase 5: 복귀 안내 창 닫기 · 언어 저장
	NetService.on(
		"AckWelcome",
		withProfile(function(_player, profile, ctx)
			Retention.ackWelcome(profile, ctx.now)
		end)
	)

	NetService.on(
		"SetLanguage",
		withProfile(function(_player, profile, _ctx, choice: string)
			Actions.setLanguage(profile, choice)
		end)
	)

	-- Quality Phase 6: Premium 회원은 접속하면 출석 보상을 저절로(양은 같음)
	Bus.profileLoaded:connect(function(player: Player)
		local profile = DataService.get(player)
		if profile == nil then
			return
		end
		local ctx = PlayerContext.build(player)
		local reward, streak = Actions.premiumAutoDaily(profile, ctx)
		if reward then
			NetService.notify(player, "msg.premium_daily", { streak = streak, credits = reward.credits })
			MetricsService.economy(player, true, reward.credits, "TimedReward", "daily_login_premium")
			MetricsService.custom(player, "daily_claim", streak)
			Bus.dirty:fire(player)
		end
	end)

	-- 플레이 시간 누적(오늘의 비행 10분) + 날짜가 바뀌면 의뢰 갱신
	task.spawn(function()
		while true do
			task.wait(PLAYTIME_TICK)
			for _, player in Players:GetPlayers() do
				local profile = DataService.get(player)
				if profile then
					local ctx = PlayerContext.build(player)
					local before = profile.playtime.seconds
					Actions.tickPlaytime(profile, ctx, PLAYTIME_TICK)
					Actions.refreshDaily(profile, ctx)
					-- 편의 패스: 다 채운 의뢰·비행 상자를 저절로 받기(양은 손으로 받을 때와 같음)
					local auto = Actions.autoClaim(profile, ctx)
					if auto then
						for _, q in auto.quests do
							NetService.notify(player, "msg.auto_claimed", { credits = q.credits })
							MetricsService.economy(player, true, q.credits, "TimedReward", "daily_quest_auto")
						end
						if auto.playtime then
							NetService.notify(player, "msg.auto_claimed", { credits = auto.playtime })
							MetricsService.economy(
								player,
								true,
								auto.playtime,
								"TimedReward",
								"playtime_box_auto"
							)
						end
						Bus.dirty:fire(player)
					end
					-- 1분마다, 그리고 목표 달성 순간에 화면 갱신
					if math.floor(before / 60) ~= math.floor(profile.playtime.seconds / 60) then
						Bus.dirty:fire(player)
					end
				end
			end
		end
	end)
end

return GameService
