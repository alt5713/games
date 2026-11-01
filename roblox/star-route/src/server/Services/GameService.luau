--!strict
--[[
	클라이언트 요청 처리(교역·급유·업그레이드·배·성계·워프·계약·보상·튜토리얼·꾸미기).
	모든 규칙은 Game/Actions(테스트됨)에 있고, 여기서는 서버 컨텍스트를 만들고 결과를 알린다.
	워프 도착, 플레이 시간 목표, 일일 의뢰 갱신 루프도 여기서 돈다.
	(레이저 요청은 MiningService, 결제 요청은 재사용하는 A 의 MonetizationService 가 받는다)
	분석: 크레딧 획득·사용은 MetricsService.economy, 주요 행동은 MetricsService.custom 으로 남긴다.
	요청마다 Progress.after 가 튜토리얼 묶음 보상·온보딩 퍼널을 처리한다(진행이 바뀌었을 때만 실제로 무언가 함).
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
local Contracts = require(Game.Config.Contracts)
local Retention = require(Game.Retention)
local Ships = require(Game.Config.Ships)
local Systems = require(Game.Config.Systems)
local Text = require(Game.Locale.Text)

local GameService = {}

local PLAYTIME_TICK = 5
local WARP_TICK = 0.2

-- 편의 패스 "보상 자동 받기"(Quality Phase 6): 다 채운 의뢰·비행 상자를 저절로 받고 알린다
local function autoClaim(player: Player, profile: any, ctx: Actions.Context): boolean
	local claimed = Actions.autoClaim(profile, ctx)
	if claimed == nil then
		return false
	end
	NetService.notify(player, "msg.auto_claimed", { credits = claimed.credits })
	NetService.effect(player, "daily", nil, {})
	MetricsService.economy(player, true, claimed.credits, "TimedReward", "auto_claim")
	return true
end

local function withProfile(fn: (Player, any, Actions.Context, ...any) -> ()): (Player, ...any) -> ()
	return function(player: Player, ...: any)
		local profile = DataService.get(player)
		if profile == nil then
			return
		end
		local ctx = PlayerContext.build(player)
		fn(player, profile, ctx, ...)
		autoClaim(player, profile, ctx)
		Progress.after(player, profile)
		Bus.dirty:fire(player)
	end
end

local function fail(player: Player, reason: string)
	NetService.notify(player, "err." .. reason)
	if reason == "price_moved" then
		-- 다른 플레이어 거래로 시세가 움직였다: 새 시세를 바로 보낸다(withProfile 이 dirty 를 올림)
		Bus.dirty:fire(player)
	end
end

local function completeWarp(player: Player, force: boolean)
	local profile = DataService.get(player)
	local state = ShipService.peekWarp(player)
	if profile == nil or state == nil or state.target == nil then
		return
	end
	local now = if force then math.huge else os.clock()
	local wasTarget = state.target
	local arrived = Actions.completeWarp(profile, state, now, PlayerContext.build(player))
	if arrived then
		ShipService.finishWarp(player, arrived)
		NetService.notify(player, "msg.warped", { zoneId = arrived })
		MetricsService.custom(player, "warp_arrive", profile.stats.warps, { arrived })
		NetService.effect(player, "warp", nil, {})
		Progress.after(player, profile) -- 워프 배지
		Bus.dirty:fire(player)
	elseif wasTarget ~= nil and state.target == nil then
		-- 워프 상태는 끝났는데 도착 처리가 실패: 배가 묶인 채 남지 않게 지금 성계로 풀어 준다
		ShipService.finishWarp(player, profile.zones.current)
		Bus.dirty:fire(player)
	end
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

	---------------------------------------------------------------- 교역
	NetService.on(
		"SellItem",
		withProfile(function(player, profile, ctx, itemId: string, count: number, quoted: number?)
			local reason, sale = Actions.sellItem(profile, ctx, itemId, count, quoted)
			if reason == "ok" and sale then
				NetService.notify(
					player,
					"msg.sold",
					{ itemId = itemId, count = sale.count, credits = sale.earned }
				)
				MetricsService.economy(player, true, sale.earned, "Gameplay", "sell_" .. itemId)
				NetService.effect(player, "sell", ShipService.position(player), { credits = sale.earned })
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"SellAll",
		withProfile(function(player, profile, ctx)
			local reason, total = Actions.sellAll(profile, ctx)
			if reason == "ok" and total then
				NetService.notify(player, "msg.sold_all", { count = total.count, credits = total.earned })
				MetricsService.economy(player, true, total.earned, "Gameplay", "sell_all")
				NetService.effect(player, "sell", ShipService.position(player), { credits = total.earned })
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"BuyGood",
		withProfile(function(player, profile, ctx, itemId: string, count: number, quoted: number?)
			local reason, bought, cost = Actions.buyGood(profile, ctx, itemId, count, quoted)
			if reason == "ok" then
				NetService.notify(player, "msg.bought", { itemId = itemId, count = bought, credits = cost })
				MetricsService.economy(player, false, cost, "Gameplay", "buy_" .. itemId)
				NetService.effect(player, "buy", ShipService.position(player), {})
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"Refuel",
		withProfile(function(player, profile, ctx)
			local reason, units, cost = Actions.refuel(profile, ctx)
			if reason == "ok" then
				NetService.notify(player, "msg.refueled", { units = units, credits = cost })
				MetricsService.economy(player, false, cost, "Gameplay", "fuel")
				NetService.effect(player, "refuel", ShipService.position(player), {})
			elseif reason == "rescue" then
				NetService.notify(player, "msg.rescue_fuel")
			else
				fail(player, reason)
			end
		end)
	)

	---------------------------------------------------------------- 성장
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
			if ShipService.isWarping(player) then
				fail(player, "warping")
				return
			end
			local reason = Actions.buyShip(profile, shipId)
			if reason == "ok" then
				NetService.notify(player, "msg.ship_bought", { shipId = shipId })
				MetricsService.economy(player, false, Ships.byId[shipId].price, "Shop", "ship_" .. shipId)
				ShipService.spawn(player)
				NetService.effect(player, "ship", ShipService.position(player), {})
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
			if ShipService.isWarping(player) then
				fail(player, "warping")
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
				NetService.notify(player, "msg.zone_unlocked", { zoneId = zoneId })
				MetricsService.economy(
					player,
					false,
					Systems.byId[zoneId].unlockCost,
					"Shop",
					"zone_" .. zoneId
				)
				NetService.effect(player, "upgrade", ShipService.position(player), {})
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"Warp",
		withProfile(function(player, profile, _ctx, zoneId: string)
			if not ShipService.isSeated(player) then
				fail(player, "not_seated")
				return
			end
			local state = ShipService.warpState(player)
			local reason = Actions.beginWarp(profile, zoneId, os.clock(), state)
			if reason == "ok" then
				local seconds = math.max(0, state.completesAt - os.clock())
				ShipService.beginWarp(player, zoneId, seconds)
				NetService.notify(
					player,
					"msg.warp_charging",
					{ zoneId = zoneId, seconds = math.ceil(seconds) }
				)
				NetService.effect(player, "warp_charge", nil, { seconds = seconds })
			else
				fail(player, reason)
			end
		end)
	)

	---------------------------------------------------------------- 운송 계약
	NetService.on(
		"AcceptContract",
		withProfile(function(player, profile, ctx, contractId: string)
			local reason = Actions.acceptContract(profile, contractId, ctx)
			if reason == "ok" then
				local def = Contracts.byId[contractId]
				NetService.notify(player, "msg.contract_accepted", { stationId = def.to })
				NetService.effect(player, "contract", ShipService.position(player), {})
			else
				NetService.notify(player, Text.contractReasonKey(reason), { max = Contracts.MAX_ACTIVE })
			end
		end)
	)

	NetService.on(
		"DeliverContract",
		withProfile(function(player, profile, ctx, contractId: string)
			local reason, reward, fast = Actions.deliverContract(profile, contractId, ctx)
			if reason == "ok" then
				NetService.notify(player, "msg.contract_delivered", { credits = reward })
				MetricsService.economy(player, true, reward, "Gameplay", "contract_" .. contractId)
				MetricsService.custom(player, "contract_done", profile.stats.contractsDone, { contractId })
				if fast then
					NetService.notify(player, "msg.contract_fast")
				end
				NetService.effect(player, "sell", ShipService.position(player), { credits = reward })
			else
				fail(player, reason)
			end
		end)
	)

	NetService.on(
		"AbandonContract",
		withProfile(function(player, profile, _ctx, contractId: string)
			local reason = Actions.abandonContract(profile, contractId)
			if reason == "ok" then
				NetService.notify(player, "msg.contract_abandoned")
			else
				fail(player, reason)
			end
		end)
	)

	---------------------------------------------------------------- 보상·튜토리얼·꾸미기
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
				NetService.effect(player, "daily", nil, {})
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
			local wasDone = profile.tutorial.done
			Actions.tutorialClientEvent(profile, event)
			if event == "launch" then
				ShipService.board(player)
			end
			if not wasDone and profile.tutorial.done then
				task.delay(4, function()
					if player.Parent then
						NetService.notify(player, "tut.pirate_tease")
					end
				end)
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

	---------------------------------------------------------------- 리텐션·설정(Quality Phase 5)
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

	-- VIP 패스·Premium 이 끝난 뒤에는 그 전용 불꽃 대신 기본 불꽃으로 그린다(저장된 선택은 그대로 둠)
	ShipService.setTrailCheck(function(player: Player, profile: any): string
		local trailId = profile.cosmetics.trail
		return if Actions.canUseTrail(profile, trailId, PlayerContext.build(player))
			then trailId
			else "default"
	end)

	-- Premium 회원은 접속하면 출석 보상을 저절로(양은 같음, Quality Phase 6)
	Bus.profileLoaded:connect(function(player: Player)
		local profile = DataService.get(player)
		if profile == nil then
			return
		end
		local ctx = PlayerContext.build(player)
		local reward, streak = Actions.premiumDaily(profile, ctx)
		if reward then
			NetService.notify(player, "msg.premium_daily", { streak = streak, credits = reward.credits })
			MetricsService.economy(player, true, reward.credits, "TimedReward", "daily_login_premium")
			Progress.after(player, profile)
			Bus.dirty:fire(player)
		end
	end)

	-- 퇴장 직전: 워프 중이면 바로 도착 처리(연료를 쓰고 도착 못 하는 일이 없게)
	Bus.playerLeaving:connect(function(player: Player)
		completeWarp(player, true)
	end)

	-- 워프 도착
	task.spawn(function()
		while true do
			task.wait(WARP_TICK)
			for _, player in Players:GetPlayers() do
				if ShipService.isWarping(player) then
					local ok, err = pcall(completeWarp :: any, player, false)
					if not ok then
						warn("[GameService] warp " .. tostring(err))
					end
				end
			end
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
					if Actions.tickProtection(profile, PLAYTIME_TICK) then
						NetService.notify(player, "msg.protection_over")
						Bus.dirty:fire(player)
					end
					Actions.refreshDaily(profile, ctx)
					if autoClaim(player, profile, ctx) then
						Bus.dirty:fire(player)
					end
					if math.floor(before / 60) ~= math.floor(profile.playtime.seconds / 60) then
						Bus.dirty:fire(player)
					end
				end
			end
		end
	end)
end

return GameService
