--!strict
--[[
	메뉴 창: 교역소, 계약 게시판, 업그레이드, 조선소, 성계 지도, 오늘(출석·의뢰·비행 상자·순위),
	광석 도감, 상점.
	버튼 가능 여부·가격·워프 비용은 서버가 보낸 상태(Store.state)만 보고 그린다(규칙 중복 없음).
	결제 버튼은 다른 색(Theme.PAY)이고, 두 번 눌러야 Roblox 결제 창을 연다. 가격은 "예시 가격" 표시.
	자동 항로 패스가 있으면 성계 지도·계약 창에 "가기" 버튼이 생긴다(같은 성계 안 목적지).
	버튼 상태(Quality Phase 2): 구매·받기·워프·급유·계약 버튼은 Game/Ui/ButtonState(순수, Feel.spec)가
	가능/모자람/쿨다운/최고/잠김을 정하고, 여기서는 색 + 글자로 그린다. 막힌 버튼도 눌러 보면 낮은 소리가 난다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Effects = require(script.Parent.Effects)
local Flight = require(script.Parent.Flight)
local Layout = require(script.Parent.Parent.UI.Layout)
local Locale = require(script.Parent.Parent.UI.Locale)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)
local Toast = require(script.Parent.Toast)

local Game = ReplicatedStorage.Shared.Game
local Config = Game.Config
local Items = require(Config.Items)
local Juice = require(Config.Juice)
local Monetization = require(Config.Monetization)
local Ships = require(Config.Ships)
local Sites = require(Config.Sites)
local Stations = require(Config.Stations)
local Systems = require(Config.Systems)
local Upgrades = require(Config.Upgrades)
local Strings = require(Game.Locale.Strings)
local Text = require(Game.Locale.Text)
local ButtonState = require(Game.Ui.ButtonState)
local StateDigest = require(Game.Ui.StateDigest)

local Menus = {}

local player = Players.LocalPlayer
local window: Frame
local title: TextLabel
local body: ScrollingFrame
local current: string? = nil
local confirmKey: string? = nil
local confirmAt = 0
local lastTouch = 0 -- 창을 누르거나 스크롤한 시각(그동안은 다시 그리지 않음: 탭·드래그가 끊기지 않게)
local pendingRedraw = false
local pressedAt: { [string]: number } = {} -- 버튼 키 → 마지막으로 누른 시각(쿨다운 표시)
local buttonsByKey: { [string]: GuiObject } = {} -- 지금 창에 그려진 버튼(온보딩 화살표용: row_power 등)
local redraw: (force: boolean?) -> ()
local lastDigest: string? = nil -- 마지막으로 그린 내용 요약(같으면 다시 그리지 않음, Ui/StateDigest)

-- 줄 높이는 버튼(Layout.BUTTON)이 들어가도록 최소 ROW_MIN
local ROW_MIN = 72

local function row(height: number?): Frame
	return Make.new("Frame", {
		BackgroundColor3 = Theme.ROW,
		Size = UDim2.new(1, -8, 0, math.max(height or ROW_MIN, ROW_MIN)),
		Parent = body,
	}, { Make.corner(12), Make.padding(8) })
end

local function rowText(parent: Instance, text: string, sub: string?, width: number?)
	local w = width or 0.6
	Make.label(text, {
		Size = UDim2.new(w, 0, 0, if sub then 26 else 44),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	})
	if sub then
		Make.label(sub, {
			Size = UDim2.new(w, 0, 0, 22),
			Position = UDim2.fromOffset(0, 26),
			TextColor3 = Theme.SUB,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = parent,
		})
	end
end

-- 오른쪽 버튼. slot 1 = 맨 오른쪽, 2 = 그 왼쪽(버튼 두 개짜리 줄)
local function rowButton(parent: Instance, text: string, color: Color3, onClick: (() -> ())?, slot: number?)
	local s = slot or 1
	local button: TextButton
	button = Make.button(text, if onClick then color else Theme.DISABLED, function()
		Effects.press(button, onClick ~= nil)
		if onClick then
			onClick()
		end
	end, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1 - (s - 1) * 0.21, 0, 0.5, 0),
		Size = UDim2.new(if slot then 0.2 else 0.36, 0, 0, Layout.BUTTON),
		AutoButtonColor = onClick ~= nil,
		Parent = parent,
	})
	if color == Theme.ACCENT and onClick then
		button.TextColor3 = Color3.fromRGB(60, 40, 0)
	end
	return button
end

-- 상태 판정(ButtonState) 결과로 버튼을 만든다: 색 + 글자, 누르면 소리·펀치, 가능한 버튼은 잠깐 쿨다운
local function stateButton(
	parent: Instance,
	key: string,
	state: ButtonState.View,
	onPress: () -> (),
	slot: number?
): TextButton
	local text = Strings.format(state.textKey, state.args)
	local color = (Theme :: any)[state.color] or Theme.DISABLED
	local button: TextButton
	button = Make.button(text, color, function()
		Effects.press(button, state.enabled)
		if not state.enabled then
			return
		end
		pressedAt[key] = os.clock()
		onPress()
		redraw(true)
		task.delay(Juice.BUTTON_COOLDOWN + 0.05, function()
			redraw(true)
		end)
	end, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1 - ((slot or 1) - 1) * 0.21, 0, 0.5, 0),
		Size = UDim2.new(if slot then 0.2 else 0.36, 0, 0, Layout.BUTTON),
		Parent = parent,
	})
	buttonsByKey[key] = button
	-- 막힌 버튼도 눌리게 둔다(왜 안 되는지 소리·글자로 알려 주기). AutoButtonColor 는 가능할 때만
	button.AutoButtonColor = state.enabled
	if state.color == "ACCENT" or state.color == "SHORT" then
		button.TextColor3 = Color3.fromRGB(60, 40, 0)
	end
	return button
end

local function cooldownFor(key: string): number
	return ButtonState.cooldownLeft(pressedAt[key], os.clock(), Juice.BUTTON_COOLDOWN)
end

local function header(text: string)
	Make.label(text, { Size = UDim2.new(1, -8, 0, 30), TextColor3 = Theme.ACCENT, Parent = body })
end

local function note(text: string)
	Make.label(text, {
		Size = UDim2.new(1, -8, 0, 40),
		TextColor3 = Theme.SUB,
		TextWrapped = true,
		Parent = body,
	})
end

local function trendArrow(trend: number): string
	return if trend > 0 then " ▲" elseif trend < 0 then " ▼" else ""
end

function Menus.close()
	current = nil
	lastDigest = nil
	window.Visible = false
end

local function autopilotTo(position: Vector3)
	Flight.setAutopilot(position)
	Menus.close()
end

local function sitePosition(siteId: string): Vector3
	local site = Sites.byId[siteId]
	local origin = Systems.info[site.system].origin
	return Vector3.new(origin[1] + site.offset[1], origin[2], origin[3] + site.offset[3])
end

local function stationPosition(stationId: string): Vector3
	local station = Stations.byId[stationId]
	local origin = Systems.info[station.system].origin
	return Vector3.new(origin[1], origin[2], origin[3] + 40)
end

---------------------------------------------------------------- 창별 그리기

local renderers: { [string]: (any) -> () } = {}

renderers.market = function(state)
	local stationId = state.dockedAt
	if stationId == nil then
		note(Strings.get("ui.go_station"))
	else
		local prices = state.prices[stationId] or {}
		header(Strings.format("ui.prices_title", { station = Text.stationName(stationId) }))
		-- 연료
		local fuel = row(56)
		rowText(fuel, ("%s %d / %d"):format(Strings.get("ui.fuel"), state.fuel, state.fuelCapacity))
		local station = Stations.byId[stationId]
		stateButton(
			fuel,
			"refuel",
			ButtonState.refuel(
				state.fuel,
				state.fuelCapacity,
				state.credits,
				if station then station.fuelPrice else 1,
				cooldownFor("refuel")
			),
			function()
				Net.send("Refuel")
			end
		)
		-- 내 화물 팔기
		header(Strings.get("ui.my_cargo"))
		local any = false
		for _, def in Items.list do
			local count = state.cargo.items[def.id]
			if count and count > 0 then
				any = true
				local r = row(60)
				local price = prices[def.id]
				local sub = if def.kind == "contract"
					then Strings.get("err.contract_cargo")
					elseif price then ("%s %s%s"):format(
						Strings.get("ui.sell_price"),
						Text.number(price.sell),
						trendArrow(price.trend)
					)
					else Strings.get("err.not_traded")
				rowText(r, ("%s ×%d"):format(Text.itemName(def.id), count), sub)
				if def.kind ~= "contract" and price then
					rowButton(r, Strings.get("ui.sell") .. " 1", Theme.ACCENT, function()
						Net.send("SellItem", def.id, 1, price.sell)
					end, 2)
					rowButton(r, Strings.get("ui.sell_all"), Theme.ACCENT, function()
						Net.send("SellItem", def.id, count, price.sell)
					end, 1)
				end
			end
		end
		if any then
			local all = row(50)
			rowText(all, Strings.get("ui.sell_all"))
			buttonsByKey.sell_all = rowButton(all, Strings.get("ui.sell_all"), Theme.ACCENT, function()
				Net.send("SellAll")
			end)
		end
		-- 교역품 사기
		header(Strings.get("ui.goods"))
		for _, def in Items.goods do
			local price = prices[def.id]
			if price and price.buy > 0 then
				local r = row(60)
				rowText(
					r,
					Text.itemName(def.id),
					("%s %s%s"):format(
						Strings.get("ui.buy_price"),
						Text.number(price.buy),
						trendArrow(price.trend)
					)
				)
				rowButton(r, Strings.format("ui.buy_n", { n = 1 }), Theme.GOOD, function()
					Net.send("BuyGood", def.id, 1, price.buy)
				end, 2)
				rowButton(r, Strings.format("ui.buy_n", { n = 5 }), Theme.GOOD, function()
					Net.send("BuyGood", def.id, 5, price.buy)
				end, 1)
			end
		end
	end
	-- 다른 정거장 시세(정보 부스트면 실시간, 아니면 마지막으로 본 값)
	for _, station in Stations.list do
		if station.id ~= stationId and state.prices[station.id] then
			local live = state.livePrices[station.id] == true
			header(
				Strings.format("ui.prices_title", { station = Text.stationName(station.id) })
					.. " · "
					.. Strings.get(if live then "ui.live" else "ui.last_seen")
			)
			for _, def in Items.list do
				local price = state.prices[station.id][def.id]
				if price then
					local r = row(40)
					rowText(r, Text.itemName(def.id))
					rowButton(r, Text.number(price.sell) .. trendArrow(price.trend), Theme.ROW, nil)
				end
			end
		end
	end
end

local function contractRow(entry: any, active: boolean, state: any)
	local r = row(76)
	local sub = ("+%s"):format(Text.number(entry.reward))
	if entry.bonusWithin then
		sub ..= " · " .. Strings.format("contract.fast", { seconds = entry.bonusWithin })
	end
	if active then
		sub = ("%d/%d · "):format(math.min(entry.have, entry.amount), entry.amount) .. sub
	end
	rowText(r, Text.contract(entry), sub, 0.56)
	if active then
		if entry.status == "ok" then
			rowButton(r, Strings.get("ui.deliver"), Theme.GOOD, function()
				Net.send("DeliverContract", entry.id)
			end, 1)
		elseif state.autoRoute and Stations.byId[entry.to].system == state.zone then
			rowButton(r, Strings.get("ui.go"), Theme.BLUE, function()
				autopilotTo(stationPosition(entry.to))
			end, 1)
		else
			rowButton(r, Text.stationName(entry.to), Theme.DISABLED, nil, 1)
		end
		rowButton(r, Strings.get("ui.abandon"), Theme.BAD, function()
			Net.send("AbandonContract", entry.id)
		end, 2)
	else
		local key = "contract_" .. entry.id
		local view = ButtonState.contract(entry.status, cooldownFor(key))
		local button = stateButton(r, key, view, function()
			Net.send("AcceptContract", entry.id)
		end)
		if view.enabled and not buttonsByKey.first_contract then
			buttonsByKey.first_contract = button
		end
	end
end

renderers.contracts = function(state)
	header(Strings.format("ui.active_contracts", { n = #state.contracts.active, max = state.contracts.max }))
	for _, entry in state.contracts.active do
		contractRow(entry, true, state)
	end
	header(Strings.get("ui.board_contracts"))
	if state.dockedAt == nil then
		note(Strings.get("ui.go_station"))
	elseif #state.contracts.board == 0 then
		note(Strings.get("ui.no_contracts"))
	end
	for _, entry in state.contracts.board do
		contractRow(entry, false, state)
	end
end

renderers.upgrades = function(state)
	for _, info in state.upgrades do
		local axis = Upgrades.byId[info.id]
		local r = row()
		local effect = if info.id == "power"
			then state.stats.power
			elseif info.id == "capacity" then state.cargo.capacity
			else state.stats.radius
		rowText(r, ("%s  %d/%d"):format(Text.axisName(axis.id), info.level, info.cap), tostring(effect))
		local key = "upgrade_" .. info.id
		local view = ButtonState.purchase(info.status, info.cost, state.credits, {
			free = info.free,
			cooldownLeft = cooldownFor(key),
		})
		stateButton(r, key, view, function()
			Net.send("BuyUpgrade", info.id)
		end)
	end
end

renderers.shipyard = function(state)
	for _, info in state.ships do
		local def = Ships.byId[info.id]
		local r = row(70)
		local sub = Strings.format("ui.ship_stats", {
			speed = def.speed,
			power = def.basePower,
			capacity = def.baseCapacity,
			fuel = def.fuelCapacity,
		})
		rowText(
			r,
			("%s  ★%d · %s"):format(Text.shipName(def.id), def.tier, Strings.get("role." .. def.role)),
			sub
		)
		if info.equipped then
			rowButton(r, Strings.get("ui.equipped"), Theme.DISABLED, nil)
		elseif info.owned then
			rowButton(r, Strings.get("ui.equip"), Theme.BLUE, function()
				Net.send("EquipShip", info.id)
			end)
		else
			local key = "ship_" .. info.id
			local view = ButtonState.purchase(info.status, info.price, state.credits, {
				cooldownLeft = cooldownFor(key),
			})
			stateButton(r, key, view, function()
				Net.send("BuyShip", info.id)
			end)
		end
	end
end

renderers.starmap = function(state)
	for _, info in state.systems do
		local r = row(70)
		local safety = Strings.get("safety." .. info.safety)
		local sub = if info.unlocked
				and not info.current
				and info.fuel
			then Strings.format("ui.warp_cost", { fuel = info.fuel, seconds = info.seconds }) .. " · " .. safety
			else safety
		rowText(r, Text.zoneName(info.id), sub)
		if info.current or info.unlocked then
			local key = "warp_" .. info.id
			local view = ButtonState.warp(info.current, info.fuel, state.fuel, nil, cooldownFor(key))
			local button = stateButton(r, key, view, function()
				Net.send("Warp", info.id)
				Menus.close()
			end)
			if view.kind == "ready" then
				button.BackgroundColor3 = Theme.PAY:Lerp(Theme.BLUE, 0.6)
			end
		else
			local key = "zone_" .. info.id
			local view = ButtonState.purchase(info.status, info.cost, state.credits, {
				cooldownLeft = cooldownFor(key),
				requiresTier = info.requiresShipTier,
			})
			local button = stateButton(r, key, view, function()
				Net.send("UnlockZone", info.id)
			end)
			if view.kind == "ready" then
				button.Text = Strings.get("ui.unlock") .. " " .. button.Text
			end
		end
	end
	-- 지금 성계 안 목적지(자동 항로)
	header(Text.zoneName(state.zone))
	local stationRow = row(56)
	rowText(
		stationRow,
		Text.stationName(state.station),
		Strings.get("ui.market") .. " · " .. Strings.get("ui.contracts")
	)
	if state.autoRoute then
		rowButton(stationRow, Strings.get("ui.go"), Theme.BLUE, function()
			autopilotTo(stationPosition(state.station))
		end)
	end
	for _, siteId in Systems.info[state.zone].sites do
		local r = row(56)
		local featured = state.featuredSite == siteId
		rowText(
			r,
			Text.siteName(siteId),
			if featured then Text.format("ui.featured_site", { siteId = siteId }) else nil
		)
		if state.autoRoute then
			rowButton(r, Strings.get("ui.go"), Theme.BLUE, function()
				autopilotTo(sitePosition(siteId))
			end)
		end
	end
	if not state.autoRoute then
		note(Strings.get("pass.auto_route.desc"))
	end
end

function Menus.invite()
	local ok, canSend = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	if ok and canSend then
		pcall(function()
			SocialService:PromptGameInvite(player)
		end)
	end
end

renderers.daily = function(state)
	header(Strings.get("ui.daily_login"))
	local login = row()
	rowText(
		login,
		Strings.format(
			"ui.streak",
			{ streak = state.daily.nextStreak, credits = Text.number(state.daily.reward.credits) }
		)
	)
	stateButton(
		login,
		"daily",
		ButtonState.claim(state.daily.canClaim, not state.daily.canClaim, nil, nil, cooldownFor("daily")),
		function()
			Net.send("ClaimDaily")
		end
	)
	if state.daily.tomorrow then
		-- 재방문 예고: 내일 받을 보상
		note(Text.format("ui.tomorrow", { credits = state.daily.tomorrow.credits }))
	end

	header(Strings.get("ui.daily_quests"))
	for _, quest in state.quests do
		local r = row()
		rowText(
			r,
			Text.quest(quest),
			("%d / %d · +%s"):format(quest.progress, quest.target, Text.number(quest.reward))
		)
		local key = "quest_" .. quest.index
		stateButton(
			r,
			key,
			ButtonState.claim(
				quest.progress >= quest.target,
				quest.claimed,
				quest.progress,
				quest.target,
				cooldownFor(key)
			),
			function()
				Net.send("ClaimQuest", quest.index)
			end
		)
	end

	header(Strings.get("ui.playtime"))
	local play = row()
	rowText(
		play,
		Strings.format("ui.playtime_progress", {
			minutes = math.min(state.playtime.goal, state.playtime.seconds) // 60,
			goal = state.playtime.goal // 60,
		}),
		"+" .. Text.number(state.playtime.reward)
	)
	stateButton(
		play,
		"playtime",
		ButtonState.claim(
			state.playtime.canClaim,
			state.playtime.claimed,
			math.min(state.playtime.goal, state.playtime.seconds) // 60,
			state.playtime.goal // 60,
			cooldownFor("playtime")
		),
		function()
			Net.send("ClaimPlaytime")
		end
	)

	header(Strings.get("ui.leaderboard"))
	for _, entry in Store.leaderboard do
		local r = row(40)
		rowText(r, ("%d. %s"):format(entry.rank, entry.name))
		rowButton(r, Text.number(entry.value), Theme.ROW, nil)
	end
	-- 친구 초대(꾸미기 보상만: 함께 들어오면 둘 다 "친구" 불꽃)
	header(Strings.get("ui.invite"))
	local invite = row(60)
	rowText(invite, Strings.get("ui.invite_desc"), Text.format("ui.invite_count", { n = state.invites or 0 }))
	rowButton(invite, Strings.get("ui.invite_button"), Theme.BLUE, function()
		Menus.invite()
	end)
end

renderers.book = function(state)
	header(Strings.format("ui.discovered", { found = state.discoveryFound, total = state.discoveryTotal }))
	for _, def in Items.ores do
		local count = state.discovery[def.id] or 0
		local r = row(48)
		if count > 0 then
			rowText(r, Text.itemName(def.id), Strings.get("rarity." .. def.rarity))
			rowButton(r, "×" .. Text.number(count), Theme.RARITY[def.rarity], nil)
		else
			rowText(r, Strings.get("ui.undiscovered"), Strings.get("rarity." .. def.rarity))
			rowButton(r, "?", Theme.DISABLED, nil)
		end
	end
end

local function purchaseButton(
	r: Frame,
	key: string,
	price: number,
	owned: boolean,
	ready: boolean,
	enabled: boolean
)
	if owned then
		rowButton(r, Strings.get("shop.owned"), Theme.DISABLED, nil)
		return
	end
	if not enabled then
		-- 애매한 상품(결정 대기, Config/Monetization enabled = false): 예시 가격과 함께 "결정 대기"만
		rowButton(r, Strings.format("shop.pending_price", { price = price }), Theme.DISABLED, nil)
		return
	end
	if not ready then
		-- Creator Hub 에서 아직 안 만든 상품: 예시 가격만 보여 주고 누를 수 없다
		rowButton(r, Strings.format("shop.not_ready_price", { price = price }), Theme.DISABLED, nil)
		return
	end
	rowButton(r, Strings.format("shop.example_price", { price = price }), Theme.PAY, function()
		-- 2단계 확인: 3초 안에 한 번 더 눌러야 결제 창을 연다
		local now = os.clock()
		if confirmKey == key and now - confirmAt < 3 then
			confirmKey = nil
			Net.send("PromptPurchase", key)
		else
			confirmKey = key
			confirmAt = now
			Toast.show(Strings.get("shop.confirm"), Theme.PAY)
		end
	end)
end

renderers.shop = function(state)
	note(Strings.get("ui.example_note"))
	for _, pass in Monetization.allPasses do
		local r = row(70)
		rowText(
			r,
			Strings.get(pass.nameKey),
			Strings.get("shop.kind." .. pass.kind) .. " · " .. Strings.get(pass.descKey)
		)
		purchaseButton(
			r,
			pass.key,
			pass.examplePriceRobux,
			state.passes[pass.key] == true,
			pass.id > 0,
			pass.enabled
		)
	end
	for _, product in Monetization.products do
		local r = row(70)
		rowText(
			r,
			Strings.get(product.nameKey),
			Strings.get("shop.kind." .. product.kind) .. " · " .. Strings.get(product.descKey)
		)
		purchaseButton(r, product.key, product.examplePriceRobux, false, product.id > 0, product.enabled)
	end
	-- Roblox Premium 회원 혜택(외형·편의만). 가입 권유 버튼은 결정 전까지 없음(D5)
	if Monetization.premium.ENABLED then
		header(Strings.get("shop.premium_title"))
		local premiumRow = row(70)
		rowText(premiumRow, Strings.get("shop.premium_perks"), Strings.get("shop.premium_note"))
		rowButton(
			premiumRow,
			Strings.get(if state.premium then "shop.premium_active" else "shop.premium_member_only"),
			Theme.DISABLED,
			nil
		)
	end
	header(Strings.get("ui.trail"))
	if not state.vip then
		note(Strings.get("ui.vip_only"))
	end
	local trailIds = { "default" }
	for _, trailId in Monetization.UNLOCK_TRAILS do
		table.insert(trailIds, trailId)
	end
	for _, trailId in Monetization.VIP_TRAILS do
		table.insert(trailIds, trailId)
	end
	if Monetization.premium.ENABLED then
		for _, trailId in Monetization.PREMIUM_TRAILS do
			table.insert(trailIds, trailId)
		end
	end
	for _, trailId in trailIds do
		local c = Monetization.trails[trailId]
		local r = row(48)
		local how = if table.find(Monetization.UNLOCK_TRAILS, trailId)
				or table.find(Monetization.PREMIUM_TRAILS, trailId)
			then Strings.get("trail." .. trailId .. ".how")
			else nil
		rowText(r, Strings.get("trail." .. trailId), how)
		local usable = state.trails ~= nil and state.trails[trailId] == true
		if state.trail == trailId then
			rowButton(r, Strings.get("ui.equipped"), Theme.DISABLED, nil)
		else
			rowButton(
				r,
				Strings.get("ui.equip"),
				Color3.fromRGB(c[1], c[2], c[3]),
				if usable
					then function()
						Net.send("SetTrail", trailId)
					end
					else nil
			)
		end
	end
end

local TITLES: { [string]: string } = {
	market = "ui.market",
	contracts = "ui.contracts",
	upgrades = "ui.upgrades",
	shipyard = "ui.shipyard",
	starmap = "ui.starmap",
	daily = "ui.daily",
	book = "ui.book",
	shop = "ui.shop",
}
Menus.NAMES =
	table.freeze({ "market", "contracts", "upgrades", "shipyard", "starmap", "daily", "book", "shop" })

function redraw(force: boolean?)
	local state = Store.state
	if current == nil or state == nil then
		return
	end
	if not force and os.clock() - lastTouch < 1.5 then
		if not pendingRedraw then
			pendingRedraw = true
			task.delay(1.6, function()
				pendingRedraw = false
				redraw()
			end)
		end
		return
	end
	-- 창 내용이 바뀌지 않았으면(HUD 전용 값만 바뀜) 다시 그리지 않는다(Quality Phase 8: 인스턴스 생성 줄이기)
	local cooling = false
	for _, at in pressedAt do
		if os.clock() - at < Juice.BUTTON_COOLDOWN + 0.1 then
			cooling = true
		end
	end
	local extra: { any } = { current, Strings.language(), Store.leaderboard, cooling }
	local digest = StateDigest.of(state, extra)
	if not force and digest == lastDigest then
		return
	end
	lastDigest = digest
	local keepScroll = body.CanvasPosition
	table.clear(buttonsByKey)
	Make.clear(body)
	Make.list(6).Parent = body
	renderers[current :: string](state)
	body.CanvasPosition = keepScroll
end

function Menus.open(name: string)
	if current == name then
		Menus.close()
		return
	end
	current = name
	title.Text = Strings.get(TITLES[name])
	window.Visible = true
	body.CanvasPosition = Vector2.zero
	lastTouch = 0
	redraw()
	if name == "starmap" then
		local state = Store.state
		if state and not state.tutorial.done and state.tutorial.stepId == "starmap" then
			Net.send("TutorialEvent", "open_starmap")
		end
	end
end

-- 온보딩 화살표가 가리킬 창 안 버튼(row_power → 업그레이드 "채굴 레이저", row_sell_all, row_contract)
local ROW_KEYS: { [string]: string } = {
	row_power = "upgrade_power",
	row_sell_all = "sell_all",
	row_contract = "first_contract",
}

function Menus.buttonFor(focus: string): GuiObject?
	local key = ROW_KEYS[focus]
	local button = if key then buttonsByKey[key] else nil
	if button and button.Parent then
		return button
	end
	return nil
end

function Menus.current(): string?
	return current
end

function Menus.isOpen(name: string): boolean
	return current == name
end

function Menus.mount(screen: ScreenGui)
	window = Make.new("Frame", {
		Name = "Window",
		BackgroundColor3 = Theme.PANEL,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(0.58, 0, 0.72, 0),
		Visible = false,
		Parent = screen,
	}, { Make.corner(18), Make.stroke(Theme.ACCENT, 3), Make.padding(10) })
	Make.new(
		"UISizeConstraint",
		{ MinSize = Vector2.new(320, 300), MaxSize = Vector2.new(760, 640), Parent = window }
	)
	title = Make.label(
		"",
		{ Size = UDim2.new(1, -256, 0, 44), TextXAlignment = Enum.TextXAlignment.Left, Parent = window }
	)
	Locale.bind(
		Make.button(Strings.get("ui.close"), Theme.BAD, Menus.close, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 0),
			Size = UDim2.fromOffset(90, Layout.BUTTON),
			Parent = window,
		}),
		"ui.close"
	)
	-- 언어 바꾸기(한국어 ↔ English). 메뉴 내용은 Store 를 다시 그려서, 고정 글자는 Locale.bind 로 바뀐다
	Make.button(Strings.get("ui.language"), Theme.ROW, function()
		Locale.toggle()
		Net.send("SetLanguage", Strings.language()) -- 다음 접속에도 이 언어로(서버 저장)
		if current then
			title.Text = Strings.get(TITLES[current :: string])
		end
	end, {
		Name = "Language",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -96, 0, 0),
		Size = UDim2.fromOffset(150, Layout.BUTTON),
		Parent = window,
	})
	body = Make.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, Layout.BUTTON + 8),
		Size = UDim2.new(1, 0, 1, -(Layout.BUTTON + 8)),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 8,
		BorderSizePixel = 0,
		Parent = window,
	})
	window.InputBegan:Connect(function()
		lastTouch = os.clock()
	end)
	body:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		lastTouch = os.clock()
	end)
end

function Menus.start()
	Store.subscribe(function()
		redraw()
	end)
end

return Menus
