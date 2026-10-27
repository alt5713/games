--!strict
--[[
	메뉴 창: 업그레이드, 조선소, 성계 지도, 오늘(출석·의뢰·비행 상자·순위), 수집 노트, 상점.
	버튼 가능 여부·가격은 서버가 보낸 상태(Store.state)만 보고 그린다.
	결제 버튼은 다른 색(Theme.PAY)이고, 두 번 눌러야 Roblox 결제 창을 연다.
	창 위쪽에 언어 버튼(한국어 ↔ English)과 닫기 버튼. 모든 버튼은 Layout.BUTTON 높이.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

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
local Monetization = require(Config.Monetization)
local Ships = require(Config.Ships)
local Upgrades = require(Config.Upgrades)
local Strings = require(Game.Locale.Strings)
local Text = require(Game.Locale.Text)

local Menus = {}

local player = Players.LocalPlayer
local window: Frame
local title: TextLabel
local body: ScrollingFrame
local current: string? = nil
local confirmKey: string? = nil
local confirmAt = 0

-- 줄 높이는 버튼(56) + 위아래 여백(8 × 2) 이상
local ROW_MIN = Layout.BUTTON + 16

local function row(height: number?): Frame
	return Make.new("Frame", {
		BackgroundColor3 = Theme.ROW,
		Size = UDim2.new(1, -8, 0, math.max(height or ROW_MIN, ROW_MIN)),
		Parent = body,
	}, { Make.corner(12), Make.padding(8) })
end

local function rowText(parent: Instance, text: string, sub: string?)
	Make.label(text, {
		Size = UDim2.new(0.62, 0, 0, if sub then 26 else 44),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	})
	if sub then
		Make.label(sub, {
			Size = UDim2.new(0.62, 0, 0, 22),
			Position = UDim2.fromOffset(0, 26),
			TextColor3 = Theme.SUB,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = parent,
		})
	end
end

local function rowButton(parent: Instance, text: string, color: Color3, onClick: (() -> ())?)
	local button = Make.button(text, if onClick then color else Theme.DISABLED, function()
		if onClick then
			onClick()
		end
	end, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0.36, 0, 0, Layout.BUTTON),
		AutoButtonColor = onClick ~= nil,
		Parent = parent,
	})
	return button
end

local function header(text: string)
	Make.label(text, { Size = UDim2.new(1, -8, 0, 30), TextColor3 = Theme.ACCENT, Parent = body })
end

local function errText(status: string): string
	return Strings.get("err." .. status)
end

---------------------------------------------------------------- 창별 그리기

local renderers: { [string]: (any) -> () } = {}

renderers.upgrades = function(state)
	for _, info in state.upgrades do
		local axis = Upgrades.byId[info.id]
		local r = row()
		local effect = if info.id == "radius"
			then state.stats.radius
			elseif info.id == "capacity" then state.cargo.capacity
			else state.stats.power
		rowText(r, ("%s  %d/%d"):format(Text.axisName(axis.id), info.level, info.cap), tostring(effect))
		if info.status == "ok" then
			local label = if info.free then Strings.get("ui.free") else Text.number(info.cost)
			rowButton(r, label, Theme.GOOD, function()
				Net.send("BuyUpgrade", info.id)
			end)
		elseif info.status == "no_credits" then
			rowButton(r, Text.number(info.cost), Theme.DISABLED, nil)
		else
			rowButton(r, errText(info.status), Theme.DISABLED, nil)
		end
	end
end

renderers.shipyard = function(state)
	for _, info in state.ships do
		local def = Ships.byId[info.id]
		local r = row(70)
		local sub = Strings.format("ui.stats", {
			speed = def.speed,
			radius = def.baseRadius,
			capacity = def.baseCapacity,
			power = def.basePower,
		})
		rowText(r, ("%s  ★%d"):format(Text.shipName(def.id), def.tier), sub)
		if info.equipped then
			rowButton(r, Strings.get("ui.equipped"), Theme.DISABLED, nil)
		elseif info.owned then
			rowButton(r, Strings.get("ui.equip"), Theme.BLUE, function()
				Net.send("EquipShip", info.id)
			end)
		elseif info.status == "ok" then
			rowButton(r, Text.number(info.price), Theme.GOOD, function()
				Net.send("BuyShip", info.id)
			end)
		elseif info.status == "no_credits" then
			rowButton(r, Text.number(info.price), Theme.DISABLED, nil)
		else
			rowButton(r, errText(info.status), Theme.DISABLED, nil)
		end
	end
end

renderers.starmap = function(state)
	for _, info in state.zones do
		local r = row(70)
		local sub = if state.featuredZone == info.id
			then Strings.get("ui.featured")
			else Strings.get("ui.pve_zone")
		rowText(r, Text.zoneName(info.id), sub)
		if info.current then
			rowButton(r, Strings.get("ui.here"), Theme.DISABLED, nil)
		elseif info.unlocked then
			rowButton(r, Strings.get("ui.warp"), Theme.PAY:Lerp(Theme.BLUE, 0.6), function()
				Net.send("Warp", info.id)
				Menus.close()
			end)
		elseif info.status == "ok" then
			rowButton(r, Strings.get("ui.unlock") .. " " .. Text.number(info.cost), Theme.GOOD, function()
				Net.send("UnlockZone", info.id)
			end)
		elseif info.status == "requires_ship" then
			rowButton(
				r,
				Strings.format("ui.requires_tier", { tier = info.requiresShipTier }),
				Theme.DISABLED,
				nil
			)
		elseif info.status == "no_credits" then
			rowButton(r, Text.number(info.cost), Theme.DISABLED, nil)
		else
			rowButton(r, errText(info.status), Theme.DISABLED, nil)
		end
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
	if state.daily.canClaim then
		rowButton(login, Strings.get("ui.claim"), Theme.GOOD, function()
			Net.send("ClaimDaily")
		end)
	else
		rowButton(login, Strings.get("ui.claimed"), Theme.DISABLED, nil)
		-- 받은 뒤에는 내일 보상을 미리 보여 준다(다음 날 다시 오게)
		if state.daily.tomorrow then
			Make.label(
				Strings.format("ui.daily_tomorrow", { credits = Text.number(state.daily.tomorrow.credits) }),
				{ Size = UDim2.new(1, -8, 0, 26), TextColor3 = Theme.SUB, Parent = body }
			)
		end
	end

	header(Strings.get("ui.daily_quests"))
	for _, quest in state.quests do
		local r = row()
		rowText(
			r,
			Text.quest(quest),
			("%d / %d · +%s"):format(quest.progress, quest.target, Text.number(quest.reward))
		)
		if quest.claimed then
			rowButton(r, Strings.get("ui.claimed"), Theme.DISABLED, nil)
		elseif quest.progress >= quest.target then
			rowButton(r, Strings.get("ui.claim"), Theme.GOOD, function()
				Net.send("ClaimQuest", quest.index)
			end)
		else
			rowButton(r, "…", Theme.DISABLED, nil)
		end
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
	if state.playtime.canClaim then
		rowButton(play, Strings.get("ui.claim"), Theme.GOOD, function()
			Net.send("ClaimPlaytime")
		end)
	else
		rowButton(
			play,
			if state.playtime.claimed then Strings.get("ui.claimed") else "…",
			Theme.DISABLED,
			nil
		)
	end

	header(Strings.get("ui.leaderboard"))
	for _, entry in Store.leaderboard do
		local r = row(40)
		rowText(r, ("%d. %s"):format(entry.rank, entry.name))
		rowButton(r, Text.number(entry.value), Theme.ROW, nil)
	end
end

renderers.book = function(state)
	header(Strings.format("ui.discovered", { found = state.discoveryFound, total = state.discoveryTotal }))
	for _, def in Items.list do
		local count = state.discovery[def.id] or 0
		local r = row(48)
		if count > 0 then
			rowText(r, Text.itemName(def.id) .. (if def.rare then " ✦" else ""))
			rowButton(
				r,
				"×" .. Text.number(count),
				Color3.fromRGB(def.color[1], def.color[2], def.color[3]),
				nil
			)
		else
			rowText(r, Strings.get("ui.undiscovered"))
			rowButton(r, "?", Theme.DISABLED, nil)
		end
	end
end

local function purchaseButton(r: Frame, key: string, price: number, owned: boolean, ready: boolean)
	if owned then
		rowButton(r, Strings.get("shop.owned"), Theme.DISABLED, nil)
		return
	end
	if not ready then
		rowButton(r, Strings.get("shop.not_ready"), Theme.DISABLED, nil)
		return
	end
	local label = Strings.format("shop.example_price", { price = price })
	rowButton(r, label, Theme.PAY, function()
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
	Make.label(Strings.get("ui.example_note"), {
		Size = UDim2.new(1, -8, 0, 40),
		TextColor3 = Theme.SUB,
		TextWrapped = true,
		Parent = body,
	})

	for _, pass in Monetization.passes do
		local r = row(70)
		rowText(r, Strings.get(pass.nameKey), Strings.get(pass.descKey))
		purchaseButton(r, pass.key, pass.examplePriceRobux, state.passes[pass.key] == true, pass.id > 0)
	end
	for _, product in Monetization.products do
		local r = row(70)
		rowText(r, Strings.get(product.nameKey), Strings.get(product.descKey))
		purchaseButton(r, product.key, product.examplePriceRobux, false, product.id > 0)
	end
	header(Strings.get("ui.trail"))
	local order = { "default" }
	for _, id in Monetization.UNLOCK_TRAILS do
		table.insert(order, id)
	end
	for _, id in Monetization.VIP_TRAILS do
		table.insert(order, id)
	end
	for _, trailId in order do
		local c = Monetization.trails[trailId]
		local r = row(48)
		local usable = state.trails and state.trails[trailId] == true
		local hint = if usable
			then nil
			elseif table.find(Monetization.VIP_TRAILS, trailId) then Strings.get("ui.trail_locked.vip")
			else Strings.get("ui.trail_locked." .. trailId)
		rowText(r, Strings.get("trail." .. trailId), hint)
		if state.trail == trailId then
			rowButton(r, Strings.get("ui.equipped"), Theme.DISABLED, nil)
		else
			rowButton(
				r,
				Strings.get("ui.equip"),
				if usable then Color3.fromRGB(c[1], c[2], c[3]) else Theme.DISABLED,
				if usable
					then function()
						Net.send("SetTrail", trailId)
					end
					else nil
			)
		end
	end
	-- 고지(팬메이드 오리지널)는 상점 맨 아래에
	Make.label(Strings.get("ui.notice"), {
		Size = UDim2.new(1, -8, 0, 36),
		TextColor3 = Theme.SUB,
		TextWrapped = true,
		Parent = body,
	})
end

local TITLES: { [string]: string } = {
	upgrades = "ui.upgrades",
	shipyard = "ui.shipyard",
	starmap = "ui.starmap",
	daily = "ui.daily",
	book = "ui.book",
	shop = "ui.shop",
}

local function redraw()
	local state = Store.state
	if current == nil or state == nil then
		return
	end
	local keepScroll = body.CanvasPosition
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
	redraw()
	if name == "starmap" then
		local state = Store.state
		if state and not state.tutorial.done and state.tutorial.stepId == "starmap" then
			Net.send("TutorialEvent", "open_starmap")
		end
	end
end

function Menus.close()
	current = nil
	window.Visible = false
end

function Menus.isOpen(name: string): boolean
	return current == name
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

function Menus.mount(screen: ScreenGui)
	window = Make.new("Frame", {
		Name = "Window",
		BackgroundColor3 = Theme.PANEL,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.new(0.55, 0, 0.7, 0),
		Visible = false,
		Parent = screen,
	}, { Make.corner(18), Make.stroke(Theme.ACCENT, 3), Make.padding(10) })
	Make.new(
		"UISizeConstraint",
		{ MinSize = Vector2.new(320, 300), MaxSize = Vector2.new(720, 620), Parent = window }
	)
	Layout.scaled(window)
	title = Make.label("", {
		Size = UDim2.new(1, -230, 0, Layout.BUTTON),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = window,
	})
	Locale.bind(
		Make.button(Strings.get("ui.close"), Theme.BAD, Menus.close, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 0),
			Size = UDim2.fromOffset(96, Layout.BUTTON),
			Parent = window,
		}),
		"ui.close"
	)
	-- 언어 바꾸기: 버튼 글자는 "바꿀 언어" 이름(한국어 화면에서는 English)
	Locale.bind(
		Make.button(Strings.get("ui.language"), Theme.ROW, Locale.toggle, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -104, 0, 0),
			Size = UDim2.fromOffset(116, Layout.BUTTON),
			Parent = window,
		}),
		"ui.language"
	)
	Locale.onChanged(function()
		if current then
			title.Text = Strings.get(TITLES[current :: string])
			redraw()
		end
	end)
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
end

function Menus.start()
	Store.subscribe(function()
		redraw()
	end)
end

return Menus
