--!strict
--[[
	등불 메뉴(등불에서 쉬면 열림). 근거 문서 9-2 "등불 메뉴": 강해지기·협동·슬롯·외형·상점·순위.
	상점은 여기에만 있다(전투 HUD·보스 아레나·쓰러짐 화면에는 결제 버튼 없음).
	결제 버튼은 다른 색(Theme.PAY)이고, 실제 결제 창은 Roblox 가 한 번 더 확인한다(2단계).
	서버가 모든 요청을 다시 검사한다(등불 근처·보스전 아님 등).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local LanternMenu = {}

local panel: Frame
local body: ScrollingFrame
local tabBar: Frame
local currentTab = "main"

local TABS = { "main", "signs", "slots", "looks", "shop", "ranking" }
local TAB_LABEL = {
	main = "ui.lantern_menu",
	signs = "ui.signs",
	slots = "ui.slots",
	looks = "ui.looks",
	shop = "ui.shop",
	ranking = "ui.ranking",
}

local function row(text: string, order: number, color: Color3?): Frame
	local frame = Make.new("Frame", {
		Size = UDim2.new(1, -8, 0, 56),
		BackgroundColor3 = Theme.ROW,
		LayoutOrder = order,
		Parent = body,
	}, { Make.corner(10) })
	Make.label(text, {
		Size = UDim2.new(0.62, 0, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color or Theme.TEXT,
		Parent = frame,
	})
	return frame
end

local function rowButton(frame: Frame, text: string, color: Color3, onClick: () -> ())
	Make.button(text, color, onClick, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.new(0.34, 0, 0, 48),
		Parent = frame,
	})
end

local function note(text: string, order: number)
	Make.label(text, {
		Size = UDim2.new(1, -8, 0, 30),
		LayoutOrder = order,
		TextColor3 = Theme.SUB,
		Parent = body,
	})
end

local function renderMain(state: { [string]: any })
	local r1 = row(("Lv %d / %d"):format(state.level, state.maxLevel), 1)
	if state.levelCost > 0 then
		rowButton(r1, ("%s (%d)"):format(Strings.get("ui.level_up"), state.levelCost), Theme.GOOD, function()
			Net.send("LevelUp")
		end)
	end
	local r2 = row(
		("%s %d · %s %d"):format(
			Strings.get("ui.embers"),
			state.embers,
			Strings.get("ui.banked"),
			state.banked
		),
		2,
		Theme.ACCENT
	)
	rowButton(r2, Strings.get("ui.bank"), Theme.BLUE, function()
		Net.send("BankEmbers")
	end)
	if state.shadow then
		note(Strings.format("ui.shadow_left", { amount = state.shadow.amount }), 3)
	end
	note(Strings.format("ui.best", { best = state.records.best, today = state.records.today }), 4)
	note(Strings.format("ui.today_mod", { mod = Strings.get("mod." .. tostring(state.modifier)) }), 5)
	local daily = state.daily
	if daily then
		note(
			if daily.claimedToday
				then Strings.get("ui.daily_today")
				else Strings.format(
					"ui.daily",
					{ stamps = daily.stamps, next = daily.nextSlot, total = daily.total }
				),
			6
		)
	end
	-- 언어 바꾸기(한국어 ↔ English). Main.client 가 화면을 다시 그린다.
	local language = row("한국어 / English", 8, Theme.SUB)
	rowButton(language, Strings.get("ui.language"), Theme.ROW, function()
		Store.set("locale", Strings.otherLocale())
	end)
	-- 친구 초대(Roblox 초대 창). 보상은 외형만.
	local invite = row(Strings.get("ui.invite_note"), 7, Theme.SUB)
	rowButton(invite, Strings.get("ui.invite"), Theme.BLUE, function()
		pcall(function()
			local localPlayer = Players.LocalPlayer
			if SocialService:CanSendGameInviteAsync(localPlayer) then
				SocialService:PromptGameInvite(localPlayer)
			end
		end)
	end)
end

local function renderSigns(state: { [string]: any })
	local r = row(Strings.get("ui.signs"), 1)
	rowButton(r, Strings.get("ui.place_sign"), Theme.GOOD, function()
		Net.send("PlaceSign")
	end)
	local r2 = row("", 2)
	rowButton(r2, Strings.get("ui.remove_sign"), Theme.DISABLED, function()
		Net.send("RemoveSign")
	end)
	if #(state.party or {}) > 0 then
		local r3 = row("", 3)
		rowButton(r3, Strings.get("ui.leave_party"), Theme.BAD, function()
			Net.send("LeaveParty")
		end)
	end
	local signs = Store.signs or {}
	local me = game:GetService("Players").LocalPlayer.UserId
	local shown = 0
	for i, sign in signs do
		if sign.userId ~= me then
			shown += 1
			local r4 = row(sign.name, 10 + i)
			rowButton(r4, Strings.get("ui.summon"), Theme.ACCENT, function()
				Net.send("Summon", sign.userId)
			end)
		end
	end
	if shown == 0 then
		note(Strings.get("ui.no_signs"), 9)
	end
end

local function renderSlots(state: { [string]: any })
	for _, slot in state.slots do
		local text = if slot.exists
			then Strings.format("ui.slot_row", { slot = slot.index, level = slot.level }) .. (if slot.bossCleared
				then " ★"
				else "")
			else Strings.format("ui.slot_empty", { slot = slot.index })
		local r = row(text, slot.index)
		if slot.locked then
			rowButton(r, Strings.get("ui.locked"), Theme.DISABLED, function()
				LanternMenu.show("shop")
			end)
		elseif slot.index ~= state.slot then
			rowButton(r, Strings.get("ui.choose"), Theme.BLUE, function()
				Net.send("SelectSlot", slot.index)
			end)
		end
	end
end

local function renderLooks(state: { [string]: any })
	for i, item in state.cosmetics do
		local r = row(
			Strings.get(item.nameKey or item.name),
			i,
			Color3.fromRGB(item.color[1], item.color[2], item.color[3])
		)
		if item.equipped then
			rowButton(r, Strings.get("ui.equipped"), Theme.DISABLED, function() end)
		elseif item.owned then
			rowButton(r, Strings.get("ui.equip"), Theme.GOOD, function()
				Net.send("Equip", item.category, item.key)
			end)
		elseif item.source == "premium" or item.source == "wish" or item.source:sub(1, 7) == "reward:" then
			-- 판매하지 않는 외형: 상점으로 보내지 않는다(Premium 회원·소원·보상으로만)
			rowButton(r, Strings.get("ui.locked"), Theme.DISABLED, function() end)
		else
			rowButton(r, Strings.get("ui.locked"), Theme.DISABLED, function()
				LanternMenu.show("shop")
			end)
		end
	end
	local count = #state.cosmetics
	-- 불씨 소원(게임 재화 뽑기): 켜져 있을 때만 보인다(품질 Phase 6, 기본 꺼짐)
	local wish = state.wish
	if wish and wish.enabled then
		if wish.left > 0 then
			local r = row(Strings.format("ui.wish", wish), count + 1, Theme.ACCENT)
			rowButton(r, Strings.get("ui.wish_button"), Theme.GOOD, function()
				Net.send("EmberWish")
			end)
		else
			note(Strings.get("ui.wish_done"), count + 1)
		end
	end
	if not state.premium then
		note(Strings.get("ui.premium_note"), count + 2)
	end
end

local function renderShop(state: { [string]: any })
	note(Strings.get("ui.shop_note"), 0)
	for i, item in state.shop do
		local priceLabel = if item.priceStatus == "final"
			then ("R$ %d"):format(item.price)
			else Strings.format("ui.price_example", { price = item.price })
		local r = row(("%s · %s"):format(Strings.get(item.nameKey or item.name), priceLabel), i)
		if item.owned then
			rowButton(r, Strings.get("ui.owned"), Theme.DISABLED, function() end)
		elseif not item.ready then
			rowButton(r, Strings.get("ui.not_ready"), Theme.DISABLED, function()
				Net.send("PromptPurchase", item.key)
			end)
		else
			rowButton(r, Strings.get("ui.buy"), Theme.PAY, function()
				Net.send("PromptPurchase", item.key)
			end)
		end
	end
end

local function renderRanking(_state: { [string]: any })
	local ranking = Store.ranking
	if ranking == nil or #ranking.rows == 0 then
		note(Strings.get("ui.rank_none_today"), 1)
		return
	end
	note(Strings.format("ui.today_mod", { mod = Strings.get("mod." .. tostring(ranking.modifier)) }), 0)
	for i, entry in ranking.rows do
		row(Strings.format("ui.rank_row", { rank = entry.rank, name = entry.name, time = entry.time }), i)
	end
end

local renderers: { [string]: ({ [string]: any }) -> () } = {
	main = renderMain,
	signs = renderSigns,
	slots = renderSlots,
	looks = renderLooks,
	shop = renderShop,
	ranking = renderRanking,
}

local function render()
	if panel == nil or not panel.Visible then
		return
	end
	Make.clear(body)
	local state = Store.state
	if state == nil then
		return
	end
	for _, button in tabBar:GetChildren() do
		if button:IsA("TextButton") then
			button.BackgroundColor3 = if button.Name == currentTab then Theme.ACCENT else Theme.ROW
		end
	end
	renderers[currentTab](state)
end

function LanternMenu.mount(screen: ScreenGui)
	panel = Make.new("Frame", {
		Name = "LanternMenu",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.56, 0, 0.66, 0),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = screen,
	}, { Make.corner(16), Make.padding(10) })
	Make.new(
		"UISizeConstraint",
		{ MinSize = Vector2.new(340, 300), MaxSize = Vector2.new(760, 600), Parent = panel }
	)
	Make.label(Strings.get("ui.lantern_menu"), { Size = UDim2.new(1, -60, 0, 36), Parent = panel })
	Make.button("X", Theme.BAD, function()
		panel.Visible = false
	end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(48, 48),
		Parent = panel,
	})
	tabBar = Make.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 0, 48),
		Parent = panel,
	}, { Make.list(4, true) })
	for i, tab in TABS do
		Make.button(Strings.get(TAB_LABEL[tab]), Theme.ROW, function()
			LanternMenu.show(tab)
		end, { Name = tab, Size = UDim2.new(1 / #TABS, -4, 1, 0), LayoutOrder = i, Parent = tabBar })
	end
	body = Make.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 106),
		Size = UDim2.new(1, 0, 1, -106),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = panel,
	}, { Make.list(6) })
end

function LanternMenu.show(tab: string?)
	if tab then
		currentTab = tab
	end
	panel.Visible = true
	if currentTab == "ranking" then
		Net.send("RequestRanking")
	end
	render()
end

function LanternMenu.hide()
	panel.Visible = false
end

function LanternMenu.start()
	Store.subscribe("state", function(state)
		if state.inFight then
			LanternMenu.hide()
		end
		render()
	end)
	Store.subscribe("signs", function()
		render()
	end)
	Store.subscribe("ranking", function()
		render()
	end)
end

return LanternMenu
