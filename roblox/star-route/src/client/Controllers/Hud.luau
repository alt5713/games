--!strict
--[[
	탐험 HUD (컨셉 문서 9-2 절 배치).
	  좌상단: 크레딧, 화물칸 게이지, 연료 게이지, 총 거래액     상단 중앙: 지금 할 일 한 줄 + 해적 드론 막대
	  우상단: 성계 이름 + 구역 배지(색 + 글자: "안전 구역 · 해적 없음"), 정박 중 정거장, 오늘의 광맥·수요
	  왼쪽: 메뉴 버튼(교역소·계약 게시판은 정박 중일 때 강조)    우하단: 레이저(Laser 컨트롤러)
	  하단 중앙: 탑승 버튼(내렸을 때), 워프 충전 표시, 자동 항로 멈춤 버튼
	결제 버튼은 HUD 에 두지 않는다(상점 창에서만).
	터치: 누르는 버튼은 모두 Layout.BUTTON(56) 이상이라 작은 화면에서 0.86배로 줄어도 48px 아래로 내려가지 않는다(UI/Layout).
	고정 글자는 Locale.bind 로 묶어 언어를 바꾸면 바로 바뀐다.
	손맛(Quality Phase 2): 크레딧이 늘면 "+N" 팝업 + 펀치, 화물·연료·목표 줄은 Effects 펀치 대상으로 등록,
	배에 타는 순간 "출항" 소리. 팝업 글자·크기는 Ui/Feedback(순수)이 정한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(script.Parent.Effects)
local Flight = require(script.Parent.Flight)
local Layout = require(script.Parent.Parent.UI.Layout)
local Locale = require(script.Parent.Parent.UI.Locale)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Game = ReplicatedStorage.Shared.Game
local Strings = require(Game.Locale.Strings)
local Text = require(Game.Locale.Text)
local Feedback = require(Game.Ui.Feedback)

local Hud = {}

local refs: { [string]: any } = {}
local menuHandlers: { [string]: () -> () } = {}
local lastCredits: number? = nil
local wasSeated = false

local MENUS: { { any } } = {
	{ "market", "ui.market", Theme.ACCENT },
	{ "contracts", "ui.contracts", Theme.ACCENT },
	{ "upgrades", "ui.upgrades", Theme.BLUE },
	{ "shipyard", "ui.shipyard", Theme.BLUE },
	{ "starmap", "ui.starmap", Theme.BLUE },
	{ "daily", "ui.daily", Theme.GOOD },
	{ "book", "ui.book", Theme.GOOD },
	{ "shop", "ui.shop", Theme.PAY },
	{ "invite", "ui.invite", Theme.ROW },
}
Hud.MENUS = table.freeze(MENUS)
-- 화면 세로가 이보다 짧으면 왼쪽 메뉴를 2줄 격자로(버튼 9개 × 56px 이 한 줄로 안 들어감)
Hud.GRID_BELOW = 860

function Hud.onMenu(name: string, fn: () -> ())
	menuHandlers[name] = fn
end

function Hud.menuButton(name: string): TextButton?
	return refs["menu_" .. name]
end

function Hud.boardButton(): TextButton?
	return refs.board
end

function Hud.menuColor(name: string): Color3
	for _, entry in Hud.MENUS do
		if entry[1] == name then
			return entry[3]
		end
	end
	return Theme.ROW
end

local function pill(parent: Instance, name: string, position: UDim2, size: UDim2, anchor: Vector2?): Frame
	return Make.new("Frame", {
		Name = name,
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.2,
		Position = position,
		Size = size,
		AnchorPoint = anchor or Vector2.zero,
		Parent = parent,
	}, { Make.corner(14), Make.padding(6) })
end

local function meter(parent: Instance, name: string, color: Color3): (Frame, TextLabel)
	local bar = Make.new("Frame", {
		Name = name,
		BackgroundColor3 = Color3.fromRGB(20, 20, 40),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = parent,
	}, { Make.corner(10) })
	local fill = Make.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = color,
		Size = UDim2.fromScale(0, 1),
		Parent = bar,
	}, { Make.corner(10) })
	local text = Make.label("", { Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = bar })
	return fill, text
end

function Hud.mount(screen: ScreenGui)
	local status =
		Layout.scaled(pill(screen, "Status", UDim2.fromScale(0.01, 0.015), UDim2.fromOffset(260, 136)))
	Make.list(4).Parent = status
	refs.credits =
		Make.label("0", { TextColor3 = Theme.ACCENT, Size = UDim2.new(1, 0, 0, 28), Parent = status })
	refs.cargoFill, refs.cargoText = meter(status, "Cargo", Theme.CARGO)
	refs.fuelFill, refs.fuelText = meter(status, "Fuel", Theme.FUEL)
	refs.volume = Make.label("", { TextColor3 = Theme.SUB, Size = UDim2.new(1, 0, 0, 22), Parent = status })
	Effects.registerPunch("credits", refs.credits)
	Effects.registerPunch("cargo", refs.cargoFill.Parent)
	Effects.registerPunch("fuel", refs.fuelFill.Parent)

	-- 목표 줄(누르면 다음 목표의 창이 열림) + 진행 막대(Quality Phase 5: 튜토리얼 뒤에도 다음 목표가 항상 보임)
	local objective = Layout.scaled(Make.new("TextButton", {
		Name = "Objective",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.2,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.015),
		Size = UDim2.new(0.44, 0, 0, 60),
		Parent = screen,
	}, { Make.corner(14), Make.padding(6) }))
	objective.Activated:Connect(function()
		local menu = refs.goalMenu
		if menu and menuHandlers[menu] then
			Effects.press(objective, true)
			menuHandlers[menu]()
		end
	end)
	refs.objective = Make.label("", { Size = UDim2.new(1, 0, 1, -8), TextWrapped = true, Parent = objective })
	local goalBar = Make.new("Frame", {
		Name = "GoalBar",
		BackgroundColor3 = Color3.fromRGB(20, 20, 40),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 6),
		Visible = false,
		Parent = objective,
	}, { Make.corner(3) })
	refs.goalBar = goalBar
	refs.goalFill = Make.new("Frame", {
		BackgroundColor3 = Theme.ACCENT,
		Size = UDim2.fromScale(0, 1),
		Parent = goalBar,
	}, { Make.corner(3) })
	Effects.registerPunch("objective", objective)

	local raid = Layout.scaled(
		pill(screen, "Raid", UDim2.fromScale(0.5, 0.17), UDim2.new(0.44, 0, 0, 44), Vector2.new(0.5, 0))
	)
	raid.Visible = false
	refs.raid = raid
	refs.raidFill, refs.raidText = meter(raid, "Bar", Theme.PIRATE)

	local zone = Layout.scaled(
		pill(screen, "Zone", UDim2.fromScale(0.99, 0.015), UDim2.fromOffset(270, 124), Vector2.new(1, 0))
	)
	Make.list(2).Parent = zone
	refs.zoneName = Make.label("", { Size = UDim2.new(1, 0, 0, 28), Parent = zone })
	refs.zoneSafety = Make.label("", { Size = UDim2.new(1, 0, 0, 22), TextWrapped = true, Parent = zone })
	refs.docked = Make.label("", { TextColor3 = Theme.ACCENT, Size = UDim2.new(1, 0, 0, 22), Parent = zone })
	refs.zoneExtra = Make.label("", {
		TextColor3 = Theme.SUB,
		Size = UDim2.new(1, 0, 0, 40),
		TextWrapped = true,
		Parent = zone,
	})

	local menu = Layout.scaled(Make.new("Frame", {
		Name = "Menu",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.01, 0.55),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(130, #Hud.MENUS * (Layout.BUTTON + 5)),
		Parent = screen,
	}))
	for index, entry in Hud.MENUS do
		local name, key, color = entry[1], entry[2], entry[3]
		local button = Make.button(Strings.get(key), color, function()
			local fn = menuHandlers[name]
			if fn then
				fn()
			end
		end, { Size = UDim2.fromOffset(130, Layout.BUTTON), LayoutOrder = index })
		Locale.bind(button, key)
		if color == Theme.ACCENT then
			button.TextColor3 = Color3.fromRGB(60, 40, 0)
		end
		refs["menu_" .. name] = button
		button.Parent = menu
	end
	-- 넓은 화면: 세로 한 줄 / 세로가 짧은 화면(폰 가로·작은 태블릿): 2줄 격자(버튼 크기는 그대로)
	local menuLayout: Instance? = nil
	local wasCompact: boolean? = nil
	Layout.onChanged(function(viewport)
		local compact = Layout.compact(viewport) or viewport.Y < Hud.GRID_BELOW
		if compact == wasCompact then
			return
		end
		wasCompact = compact
		if menuLayout then
			menuLayout:Destroy()
		end
		local count = #Hud.MENUS
		if compact then
			local rows = math.ceil(count / 2)
			menuLayout = Make.new("UIGridLayout", {
				CellSize = UDim2.fromOffset(112, Layout.BUTTON),
				CellPadding = UDim2.fromOffset(6, 6),
				FillDirectionMaxCells = 2,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = menu,
			})
			menu.Size = UDim2.fromOffset(2 * 112 + 6, rows * Layout.BUTTON + (rows - 1) * 6)
		else
			local list = Make.list(5)
			list.Parent = menu
			menuLayout = list
			menu.Size = UDim2.fromOffset(130, count * Layout.BUTTON + (count - 1) * 5)
		end
	end)
	refs.dailyBadge = Make.new("Frame", {
		BackgroundColor3 = Theme.BAD,
		Size = UDim2.fromOffset(16, 16),
		Position = UDim2.new(1, -8, 0, -4),
		Visible = false,
		Parent = refs.menu_daily,
	}, { Make.corner(8) })

	refs.board = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.board"), Theme.GOOD, function()
			Net.send("Board")
		end, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.97),
			Size = UDim2.fromOffset(180, Layout.BUTTON + 4),
			Visible = false,
			Parent = screen,
		})),
		"ui.board"
	)
	refs.warp = Make.label("", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(420, 60),
		TextColor3 = Color3.fromRGB(220, 200, 255),
		Visible = false,
		Parent = screen,
	})
	refs.autopilot = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.autopilot_stop"), Theme.ROW, function()
			Flight.setAutopilot(nil)
		end, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.64),
			Size = UDim2.fromOffset(220, Layout.BUTTON),
			Visible = false,
			Parent = screen,
		})),
		"ui.autopilot_stop"
	)
end

-- 목표 줄 글자 + (다음 목표일 때) 진행 막대 정보
local function objectiveText(state: any): (string, any?)
	local tut = state.tutorial
	if not tut.done and tut.textKey then
		-- "1/3 단계 · 첫 채굴 — 목표" (묶음 보상은 메뉴·알림에서 안내)
		local stage = Strings.format("tut.stage_label", {
			stage = tut.stage,
			stages = tut.stages,
			name = Strings.get(tut.stageNameKey or "tut.stage1"),
		})
		return stage .. " — " .. Text.format(tut.textKey, { progress = tut.progress, count = tut.count }),
			nil
	end
	if state.raidProtection and state.raidProtection > 0 and state.safety == "yellow" then
		return Text.format("ui.protected", { minutes = math.max(1, math.ceil(state.raidProtection / 60)) }),
			nil
	end
	-- 급한 일(화물칸 가득·연료 부족)이 다음 목표보다 먼저
	if state.cargo.used >= state.cargo.capacity then
		return Strings.get("msg.cargo_full"), nil
	end
	if state.fuel < state.jumpFuel and state.dockedAt then
		return Strings.get("ui.refuel"), nil
	end
	local goal = state.nextGoal
	if goal then
		local text = Text.format(goal.textKey, goal.args)
		if goal.ready and (goal.kind == "ship" or goal.kind == "zone" or goal.kind == "upgrade") then
			text ..= " · " .. Strings.get("goal.ready")
		end
		return text, goal
	end
	for _, entry in state.contracts.active do
		return Text.contract(entry) .. (" (%d/%d)"):format(math.min(entry.have, entry.amount), entry.amount),
			nil
	end
	return Text.format("ui.featured_site", { siteId = state.featuredSite }), nil
end

function Hud.render(state: any)
	refs.credits.Text = Strings.get("ui.credits") .. " " .. Text.number(state.credits)
	-- 크레딧 변화 팝업(+N 은 크게, 쓴 돈은 작게). 첫 동기화(lastCredits = nil)는 팝업 없음
	local popup = Feedback.creditPopup(lastCredits, state.credits)
	lastCredits = state.credits
	if popup then
		Effects.popup(popup, refs.credits)
		if string.sub(popup.text, 1, 1) == "+" then
			Effects.punch("credits")
		end
	end
	local cargoRatio = if state.cargo.capacity > 0
		then math.clamp(state.cargo.used / state.cargo.capacity, 0, 1)
		else 1
	refs.cargoFill.Size = UDim2.fromScale(cargoRatio, 1)
	refs.cargoFill.BackgroundColor3 = if cargoRatio >= 1 then Theme.BAD else Theme.CARGO
	refs.cargoText.Text = ("%s %d / %d"):format(
		Strings.get("ui.cargo"),
		state.cargo.used,
		state.cargo.capacity
	)
	local fuelRatio = if state.fuelCapacity > 0 then math.clamp(state.fuel / state.fuelCapacity, 0, 1) else 0
	refs.fuelFill.Size = UDim2.fromScale(fuelRatio, 1)
	refs.fuelFill.BackgroundColor3 = if state.fuel < state.jumpFuel then Theme.BAD else Theme.FUEL
	refs.fuelText.Text = ("%s %d / %d"):format(Strings.get("ui.fuel"), state.fuel, state.fuelCapacity)
	refs.volume.Text = Strings.get("ui.trade_volume") .. " " .. Text.number(state.tradeVolume)
	local text, goal = objectiveText(state)
	refs.objective.Text = text
	refs.goalBar.Visible = goal ~= nil and goal.target > 0
	refs.goalMenu = if goal then goal.menu else nil
	if goal then
		refs.goalFill.Size = UDim2.fromScale(goal.ratio, 1)
		refs.goalFill.BackgroundColor3 = if goal.ready then Theme.GOOD else Theme.ACCENT
		if goal.ready and refs.lastGoalReady ~= goal.textKey .. tostring(goal.id) then
			Effects.punch("objective") -- 다음 목표를 지금 할 수 있게 된 순간
		end
		refs.lastGoalReady = if goal.ready then goal.textKey .. tostring(goal.id) else nil
	end

	refs.zoneName.Text = Text.zoneName(state.zone)
	refs.zoneSafety.Text = Strings.get("safety." .. state.safety)
	refs.zoneSafety.TextColor3 = if state.safety == "green" then Theme.SAFE else Theme.WARN
	refs.docked.Text = if state.dockedAt
		then Strings.get("ui.docked") .. ": " .. Text.stationName(state.dockedAt)
		else ""
	local extras = { Text.format("ui.featured_site", { siteId = state.featuredSite }) }
	table.insert(
		extras,
		Text.format("ui.demand", { stationId = state.demand.station, itemId = state.demand.itemId })
	)
	if state.friendBonus then
		table.insert(extras, Strings.get("ui.friend_bonus"))
	end
	if state.intelSeconds > 0 then
		table.insert(
			extras,
			("%s %d:%02d"):format(Strings.get("ui.intel"), state.intelSeconds // 60, state.intelSeconds % 60)
		)
	end
	refs.zoneExtra.Text = table.concat(extras, "\n")

	for _, name in { "market", "contracts" } do
		local button = refs["menu_" .. name]
		button.BackgroundColor3 = if state.dockedAt then Theme.ACCENT else Theme.ROW
		button.TextColor3 = if state.dockedAt then Color3.fromRGB(60, 40, 0) else Theme.TEXT
	end

	local hasClaim = state.daily.canClaim or state.playtime.canClaim
	for _, quest in state.quests do
		if not quest.claimed and quest.progress >= quest.target then
			hasClaim = true
		end
	end
	refs.dailyBadge.Visible = hasClaim
end

function Hud.renderRaid(raid: any)
	local state = Store.state
	if raid == nil or raid.phase ~= "active" then
		refs.raid.Visible = false
		return
	end
	refs.raid.Visible = true
	local ratio = if raid.maxHp > 0 then raid.hp / raid.maxHp else 0
	refs.raidFill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
	local left = math.max(0, raid.endsAt - os.time())
	local here = state ~= nil and state.zone == raid.systemId
	refs.raidText.Text = ("%s · %s · %ds"):format(
		Strings.get("ui.raid"),
		Text.zoneName(raid.systemId),
		left
	) .. (if here then "" else " (" .. Strings.get("ui.warp") .. ")")
end

function Hud.start()
	Store.subscribe(Hud.render)
	Flight.onAutopilot(function(on)
		refs.autopilot.Visible = on
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(Hud.tick :: any)
			if not ok then
				warn("[Hud] " .. tostring(err))
			end
		end
	end)
end

-- 0.25초마다: 탑승 버튼·워프 표시·해적 막대
function Hud.tick()
	local seated = Flight.isSeated()
	if seated and not wasSeated then
		Effects.play("launch")
	end
	wasSeated = seated
	local state = Store.state
	local ship = Flight.myShip()
	local inLaunch = state ~= nil and not state.tutorial.done and state.tutorial.stepId == "launch"
	refs.board.Visible = not seated and not inLaunch and ship ~= nil
	local warping = ship and ship:GetAttribute("Warping")
	refs.warp.Visible = type(warping) == "string"
	if type(warping) == "string" then
		refs.warp.Text = Strings.get("ui.warping") .. " → " .. Text.zoneName(warping)
	end
	if (Store :: any).raid then
		Hud.renderRaid((Store :: any).raid)
	end
end

return Hud
