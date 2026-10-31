--!strict
-- 메뉴: 상점(패스·상품·Premium) / 소환(확률 공개) / 유닛(장착·진화) / 퀘스트 / 설정.
-- 화면 왼쪽 세로 버튼 + 가운데 모달. 내용은 프로필 변경 시 다시 그린다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ButtonState = require(ReplicatedStorage.Shared.UI.ButtonState)
local Config = require(ReplicatedStorage.Shared.Monetization.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Meta.Cosmetics)
local Evolution = require(ReplicatedStorage.Shared.Meta.Evolution)
local Format = require(ReplicatedStorage.Shared.UI.Format)
local Inventory = require(ReplicatedStorage.Shared.Meta.Inventory)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Profile = require(ReplicatedStorage.Shared.Meta.Profile)
local Summon = require(ReplicatedStorage.Shared.Meta.Summon)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local UnitDefs = require(ReplicatedStorage.Shared.Units.UnitDefs)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)
local Welcome = require(script.Parent.Welcome)

local Menu = {}

local TABS = { "shop", "summon", "units", "cosmetics", "quests", "settings" }
local ICONS =
	{ shop = "🛒", summon = "✨", units = "🎵", cosmetics = "🌈", quests = "📋", settings = "⚙" }

-- 왼쪽 아래 메뉴 버튼. 화면 높이가 낮으면(휴대폰 가로) 2열로 접는다 (Layout.menuColumns)
local SIDE_W = 150
local side = Make.new("Frame", {
	Name = "MenuButtons",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, Layout.EDGE, 1, -40),
	Size = UDim2.fromOffset(SIDE_W, #TABS * (Layout.BUTTON_H + 8) - 8),
	Parent = Root.gui,
})
local sideGrid = Make.new("UIGridLayout", {
	CellSize = UDim2.fromOffset(SIDE_W, Layout.BUTTON_H),
	CellPadding = UDim2.fromOffset(8, 8),
	FillDirection = Enum.FillDirection.Horizontal,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = side,
})

local function layoutSide()
	local cols = Layout.menuColumns(#TABS, Layout.BUTTON_H, 8, Root.viewport().Y, Root.uiScale())
	local rows = math.ceil(#TABS / cols)
	sideGrid.FillDirectionMaxCells = cols
	side.Size = UDim2.fromOffset(cols * (SIDE_W + 8) - 8, rows * (Layout.BUTTON_H + 8) - 8)
end

local modal = Make.panel({
	Name = "Menu",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(0.7, 0, 0.75, 0),
	Visible = false,
	ZIndex = 5,
	Parent = Root.gui,
}, { Make.new("UISizeConstraint", { MaxSize = Vector2.new(820, 620), MinSize = Vector2.new(320, 300) }) })
local header = Make.label({
	Size = UDim2.new(1, -120, 0, Layout.BUTTON_H),
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = modal,
})
local closeBtn = Make.button({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 0, 0, 0),
	Size = UDim2.fromOffset(110, Layout.BUTTON_H),
	Parent = modal,
})
local scroll = Make.new("ScrollingFrame", {
	Position = UDim2.new(0, 0, 0, Layout.BUTTON_H + 8),
	Size = UDim2.new(1, 0, 1, -(Layout.BUTTON_H + 8)),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 8,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = modal,
}, { Make.new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })

local currentTab: string? = nil
local toggleBtn = Make.button({
	Name = "MenuToggle",
	Text = "☰",
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0, 8, 0, 8),
	Size = UDim2.fromOffset(Layout.BUTTON_H, Layout.BUTTON_H),
	Visible = false,
	Parent = Root.gui,
})
local tabButtons: { [string]: TextButton } = {}

local function clear()
	for _, c in scroll:GetChildren() do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
end

local order = 0
local function row(height: number?): Frame
	order += 1
	return Make.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = Theme.panelLight,
		BackgroundTransparency = 0.3,
		Size = UDim2.new(1, -12, 0, height or 56),
		Parent = scroll,
	}, {
		Make.corner(8) :: any,
		Make.padding(6),
		Make.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
		}),
	})
end

local function text(parent: Instance, str: string, width: number, color: Color3?)
	return Make.label({
		Text = str,
		Size = UDim2.new(width, -8, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color or Theme.text,
		Parent = parent,
	})
end

local function action(parent: Instance, str: string, onClick: () -> (), enabled: boolean?)
	-- 버튼이 있는 줄은 터치 최소 높이를 보장 (패딩 6×2 포함)
	local frame = parent :: Frame
	if frame.Size.Y.Offset < Layout.BUTTON_H + 12 then
		frame.Size = UDim2.new(frame.Size.X.Scale, frame.Size.X.Offset, 0, Layout.BUTTON_H + 12)
	end
	local b = Make.button({ Text = str, Size = UDim2.new(0.3, 0, 1, 0), Parent = parent })
	if enabled == false then
		b.AutoButtonColor = false
		b.BackgroundTransparency = 0.6
		b.TextColor3 = Theme.textDim
	else
		b.Activated:Connect(onClick)
	end
	return b
end

-- 상태(ButtonState)가 있는 버튼: 색 + 기호 + 부가 문구. 누를 수 없는 상태면 누를 때 거절 연출만
local function stateAction(parent: Instance, base: string, st: ButtonState.State, onClick: () -> ())
	local b = action(parent, ButtonState.label(base, st, Store.t), function()
		if st.enabled then
			onClick()
		end
	end)
	Make.applyState(b, st)
	return b
end

local function unitName(defId: string, evolved: boolean): string
	local def = UnitDefs.byId[defId]
	local lang = Store.get("lang")
	return if evolved then def.evoName[lang] or def.evoName.en else def.name[lang] or def.name.en
end

local renderers = {}

function renderers.shop(profile)
	local t = Store.t
	text(row(44), t("shop.fairNote"), 1, Theme.good)
	text(row(30), t("shop.exampleData"), 1, Theme.textDim)
	local function category(c: string): string
		return t("shop.category" .. string.upper(string.sub(c, 1, 1)) .. string.sub(c, 2))
	end
	local function price(p: number): string
		return t("shop.buy", { price = p }) .. " · " .. Config.EXAMPLE_DATA_LABEL
	end
	text(row(34), t("shop.passes"), 1, Theme.accent2)
	for _, pass in Config.enabledPasses() do
		local r = row(64)
		text(r, "[" .. category(pass.category) .. "] " .. t(pass.nameKey) .. "\n" .. t(pass.descKey), 0.68)
		local owned = profile.passes and profile.passes[pass.key]
		action(r, if owned then t("shop.owned") else price(pass.price), function()
			Net.fire("PromptPurchase", "pass", pass.key)
		end, not owned)
	end
	text(row(34), t("shop.products"), 1, Theme.accent2)
	local cos = profile.cosmetics or { owned = {} }
	for _, product in Config.enabledProducts() do
		local r = row()
		text(r, "[" .. category(product.category) .. "] " .. t(product.nameKey), 0.68)
		local owned = product.oneTime
			and product.grant.cosmetic ~= nil
			and cos.owned[product.grant.cosmetic] == true
		action(r, if owned then t("shop.owned") else price(product.price), function()
			Net.fire("PromptPurchase", "product", product.key)
		end, not owned)
	end
	local r = row(64)
	text(r, t("shop.premiumPerk"), 0.68, Theme.gold)
	action(r, t("shop.premium"), function()
		Net.fire("PromptPurchase", "premium")
	end, not profile.premium)
end

function renderers.summon(profile)
	local t = Store.t
	local banner = Summon.banners.standard
	text(
		row(34),
		"💎 "
			.. t("hud.gems", { n = Format.number(profile.gems) })
			.. "   🎟 "
			.. t("summon.ticket", { n = profile.summonTickets }),
		1,
		Theme.gold
	)
	text(row(30), t("summon.pity", { n = banner.pity - profile.pity }), 1, Theme.textDim)
	local r = row(60)
	-- 소환권이 있으면 1회는 소환권으로 (보석 부족 표시 안 함)
	local oneState = if profile.summonTickets > 0
		then ButtonState.evaluate({})
		else ButtonState.evaluate({ cost = banner.costOne, have = profile.gems })
	stateAction(r, t("summon.one", { cost = banner.costOne }), oneState, function()
		Net.fire("Summon", "standard", 1)
	end)
	stateAction(
		r,
		t("summon.ten", { cost = banner.costTen }),
		ButtonState.evaluate({ cost = banner.costTen, have = profile.gems }),
		function()
			Net.fire("Summon", "standard", 10)
		end
	)
	-- 확률 공개 (소환 화면에 항상 표시)
	text(row(34), t("rates.title"), 1, Theme.accent2)
	local rates: { any } = Summon.ratesTable("standard") or {}
	for _, entry in rates do
		local rr = row(34)
		text(
			rr,
			t(
				"rates.rarity",
				{ rarity = t("rarity." .. entry.rarity), percent = Format.percent(entry.percent) }
			),
			0.35,
			Theme.rarity[entry.rarity]
		)
		local names = {}
		for _, u in entry.units do
			table.insert(names, unitName(u.defId, false) .. " " .. Format.percent(u.percent))
		end
		text(rr, table.concat(names, " · "), 0.65)
	end
end

function renderers.units(profile)
	local t = Store.t
	local slotCount = profile.slotCount or Inventory.BASE_SLOTS
	text(row(30), t("units.slots", { n = #profile.loadout, max = slotCount }), 1, Theme.accent2)
	-- 로드아웃 프리셋 (편의 패스)
	local hasPresets = profile.passes and profile.passes.loadoutPresets
	-- Premium 편의 훅: 패스가 없어도 1번 칸은 사용 가능
	local presetCount = if hasPresets then Inventory.PRESET_COUNT elseif profile.premiumPreset then 1 else 0
	if presetCount > 0 then
		if not hasPresets then
			text(row(30), t("preset.premium"), 1, Theme.gold)
		end
		for i = 1, presetCount do
			local pr = row(44)
			text(pr, t("preset.title") .. " " .. i, 0.38, Theme.textDim)
			action(pr, t("preset.save", { n = i }), function()
				Net.fire("LoadoutPreset", "save", i)
			end)
			action(pr, t("preset.load", { n = i }), function()
				Net.fire("LoadoutPreset", "load", i)
			end, profile.presets ~= nil and profile.presets[i] ~= nil)
		end
	else
		text(row(30), t("preset.locked"), 1, Theme.textDim)
	end
	local uids = {}
	for uid in profile.units do
		table.insert(uids, uid)
	end
	table.sort(uids, function(a, b)
		local ua, ub = profile.units[a], profile.units[b]
		local ia, ib = table.find(profile.loadout, a) or 99, table.find(profile.loadout, b) or 99
		if ia ~= ib then
			return ia < ib
		end
		local da, db = UnitDefs.byId[ua.defId], UnitDefs.byId[ub.defId]
		if da.index ~= db.index then
			return da.index < db.index
		end
		return a < b
	end)
	for _, uid in uids do
		local u = profile.units[uid]
		local def = UnitDefs.byId[u.defId]
		if not def then
			continue
		end
		local r = row(64)
		local equippedAt = table.find(profile.loadout, uid)
		local label = unitName(u.defId, u.evolved)
			.. "\n"
			.. t("rarity." .. def.rarity)
			.. (if u.evolved then " · " .. t("units.evolved") else "")
			.. (if equippedAt then " · " .. t("units.equipped") .. " #" .. equippedAt else "")
		text(r, label, 0.4, Theme.rarity[def.rarity])
		action(r, if equippedAt then t("units.equipped") else t("units.equip"), function()
			Net.fire("EquipUnit", uid, math.min(#profile.loadout + 1, slotCount))
		end, equippedAt == nil)
		local req = Evolution.requirementFor(u.defId)
		local can = Evolution.canEvolve(profile, uid)
		action(
			r,
			if u.evolved
				then "★"
				else t("evolve.button") .. "\n" .. t(
					"evolve.need",
					{ dupes = req and req.dupes or 0, gems = req and req.gems or 0 }
				),
			function()
				Net.fire("EvolveUnit", uid)
			end,
			can and not u.evolved
		)
	end
end

function renderers.cosmetics(profile)
	local t = Store.t
	local lang = Store.get("lang")
	local cos = profile.cosmetics or { owned = {}, equipped = {} }
	local r0 = row(64)
	text(r0, t("invite.note"), 0.68, Theme.textDim)
	action(r0, "💌 " .. t("invite.button"), Welcome.invite)
	for _, kind in Cosmetics.KINDS do
		text(row(30), t("cosmetics.kind." .. kind), 1, Theme.accent2)
		for _, c in Cosmetics.list do
			if c.kind ~= kind then
				continue
			end
			local r = row()
			local owned = cos.owned[c.id] == true
			local equipped = cos.equipped[kind] == c.id
			local source = if string.find(c.source, ":", 1, true) then "shop" else c.source
			text(
				r,
				"■ "
					.. (c.name[lang] or c.name.en)
					.. (if owned then "" else "  · " .. t("cosmetics.source." .. source)),
				0.68,
				c.color
			)
			action(
				r,
				if equipped
					then t("cosmetics.equipped")
					elseif owned then t("cosmetics.equip")
					else t("cosmetics.locked"),
				function()
					Net.fire("EquipCosmetic", c.id)
				end,
				owned and not equipped
			)
		end
	end
end

function renderers.quests(profile)
	local t = Store.t
	local daily = profile.daily
	local r = row(56)
	text(r, t("quest.daily", { day = daily.nextStreak or daily.streak or 1 }), 0.68, Theme.gold)
	stateAction(
		r,
		if daily.canClaim then t("quest.claim") else t("quest.claimed"),
		ButtonState.evaluate({ done = daily.canClaim ~= true }),
		function()
			Net.fire("ClaimDaily")
		end
	)
	text(row(34), t("quest.title"), 1, Theme.accent2)
	for _, q: any in (profile.quests.list or {}) :: { any } do
		local qr = row(56)
		local progress = math.min(q.progress, q.target)
		text(
			qr,
			t("quest." .. q.kind, { n = q.target })
				.. string.format("  (%d/%d)  💎%d", progress, q.target, q.reward),
			0.68
		)
		stateAction(
			qr,
			if q.claimed then t("quest.claimed") else t("quest.claim"),
			ButtonState.evaluate({ done = q.claimed, locked = q.progress < q.target }),
			function()
				Net.fire("ClaimQuest", q.id)
			end
		)
	end
end

function renderers.settings(profile)
	local t = Store.t
	local settings = profile.settings
	local r1 = row()
	text(r1, t("settings.language"), 0.68)
	action(r1, if Store.get("lang") == "ko" then "English" else "한국어", function()
		Net.fire("SetSetting", "lang", if Store.get("lang") == "ko" then "en" else "ko")
	end)
	local r2 = row()
	text(r2, t("settings.reducedMotion"), 0.68)
	action(r2, if settings.reducedMotion then t("settings.on") else t("settings.off"), function()
		Net.fire("SetSetting", "reducedMotion", not settings.reducedMotion)
	end)
	local rs = row()
	text(rs, t("settings.sfx"), 0.68)
	action(rs, if settings.sfx ~= false then t("settings.on") else t("settings.off"), function()
		Net.fire("SetSetting", "sfx", settings.sfx == false)
	end)
	local r3 = row()
	text(r3, t("settings.textScale") .. " ×" .. tostring(settings.textScale or 1), 0.68)
	action(r3, "A+", function()
		local scales = Profile.TEXT_SCALES
		local i = table.find(scales, settings.textScale or 1) or 2
		Net.fire("SetSetting", "textScale", scales[i % #scales + 1])
	end)
	text(row(60), t("game.disclaimer"), 1, Theme.textDim)
end

local function render()
	local profile = Store.get("profile")
	for _, key in TABS do
		local b = tabButtons[key]
		if b then
			b.Text = ICONS[key] .. " " .. Store.t("menu." .. key)
		end
	end
	closeBtn.Text = Store.t("menu.close")
	if not currentTab or not profile then
		modal.Visible = false
		return
	end
	modal.Visible = true
	header.Text = ICONS[currentTab] .. " " .. Store.t("menu." .. currentTab)
	clear()
	order = 0
	renderers[currentTab](profile)
end

function Menu.open(tab: string?)
	currentTab = if currentTab == tab then nil else tab
	render()
end

function Menu.init()
	layoutSide()
	Store.on("textScale", layoutSide)
	for i, key in TABS do
		local b = Make.button({
			Name = key,
			LayoutOrder = i,
			Size = UDim2.fromOffset(SIDE_W, Layout.BUTTON_H),
			Parent = side,
		})
		b.Activated:Connect(function()
			Menu.open(key)
		end)
		tabButtons[key] = b
	end
	closeBtn.Activated:Connect(function()
		Menu.open(nil)
	end)
	-- 매치 중에는 화면을 가리지 않도록 세로 메뉴를 접고 ☰ 버튼 하나만 둔다
	toggleBtn.Activated:Connect(function()
		side.Visible = not side.Visible
	end)
	Store.on("match", function(match)
		toggleBtn.Visible = match ~= nil
		side.Visible = match == nil
		if match ~= nil then
			currentTab = nil
			render()
		end
	end)
	Store.on("profile", render)
	Store.on("lang", render)
	render()
end

return Menu
