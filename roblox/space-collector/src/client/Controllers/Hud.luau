--!strict
--[[
	탐험 HUD (컨셉 문서 9-3 절 배치).
	  좌상단: 크레딧, 탱크 게이지, 부스트 시간      상단 중앙: 지금 할 일 한 줄 + 거대 잔해 막대
	  우상단: 현재 행성 + "안전 구역" 배지, 오늘의 행성·친구 보너스
	  왼쪽: 메뉴 버튼                            우하단: 흡입(가장 큰 버튼, 누르고 있기), 판매
	  하단 중앙: 탑승 버튼(내렸을 때)
	결제 버튼은 HUD 에 두지 않는다(상점 창에서만).
	터치: 누르는 버튼은 모두 Layout.BUTTON(56) 이상, 작은 화면에서도 44pt 아래로 줄지 않는다(UI/Layout).
	세로가 짧은 화면(폰 가로)은 왼쪽 메뉴를 2줄 격자로 바꾼다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Effects = require(script.Parent.Effects)
local Flight = require(script.Parent.Flight)
local Layout = require(script.Parent.Parent.UI.Layout)
local Locale = require(script.Parent.Parent.UI.Locale)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Suction = require(script.Parent.Suction)
local Theme = require(script.Parent.Parent.UI.Theme)

local Game = ReplicatedStorage.Shared.Game
local ButtonState = require(Game.Ui.ButtonState)
local Feedback = require(Game.Ui.Feedback)
local Strings = require(Game.Locale.Strings)
local Text = require(Game.Locale.Text)

local Hud = {}

local refs: { [string]: any } = {}
local lastCredits: number? = nil
local lastBossHp: number? = nil
local menuHandlers: { [string]: () -> () } = {}

function Hud.onMenu(name: string, fn: () -> ())
	menuHandlers[name] = fn
end

function Hud.menuButton(name: string): TextButton?
	return refs["menu_" .. name]
end

-- 온보딩이 가리킬 화면 요소("suck" | "sell" | "board")
function Hud.element(name: string): GuiObject?
	return refs[name]
end

local function pill(parent: Instance, name: string, position: UDim2, size: UDim2, anchor: Vector2?): Frame
	local frame = Make.new("Frame", {
		Name = name,
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.2,
		Position = position,
		Size = size,
		AnchorPoint = anchor or Vector2.zero,
		Parent = parent,
	}, { Make.corner(14), Make.padding(6) })
	return frame
end

function Hud.mount(screen: ScreenGui)
	-- 좌상단: 크레딧 + 탱크
	local topLeft =
		Layout.scaled(pill(screen, "Status", UDim2.fromScale(0.01, 0.02), UDim2.fromOffset(250, 104)))
	Make.list(4).Parent = topLeft
	refs.credits =
		Make.label("0", { TextColor3 = Theme.ACCENT, Size = UDim2.new(1, 0, 0, 30), Parent = topLeft })
	local bar = Make.new("Frame", {
		Name = "TankBar",
		BackgroundColor3 = Color3.fromRGB(20, 20, 40),
		Size = UDim2.new(1, 0, 0, 26),
		Parent = topLeft,
	}, { Make.corner(10) })
	refs.tankFill = Make.new("Frame", {
		BackgroundColor3 = Theme.TANK,
		Size = UDim2.fromScale(0, 1),
		Parent = bar,
	}, { Make.corner(10) })
	refs.tankText = Make.label("", { Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = bar })
	refs.boost = Make.label("", { TextColor3 = Theme.PAY, Size = UDim2.new(1, 0, 0, 22), Parent = topLeft })

	-- 상단 중앙: 지금 할 일(튜토리얼) 또는 다음 목표(Game/NextGoal) + 진행 막대. 누르면 그 창을 연다
	local objective = Layout.scaled(
		pill(screen, "Objective", UDim2.fromScale(0.5, 0.02), UDim2.new(0.42, 0, 0, 62), Vector2.new(0.5, 0))
	)
	refs.objective = Make.label("", { Size = UDim2.new(1, 0, 0, 34), Parent = objective })
	local goalBar = Make.new("Frame", {
		Name = "GoalBar",
		BackgroundColor3 = Color3.fromRGB(20, 20, 40),
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 12),
		Visible = false,
		Parent = objective,
	}, { Make.corner(6) })
	refs.goalBar = goalBar
	refs.goalFill = Make.new("Frame", {
		BackgroundColor3 = Theme.ACCENT,
		Size = UDim2.fromScale(0, 1),
		Parent = goalBar,
	}, { Make.corner(6) })
	-- 막대·글자 위를 덮는 투명 버튼(패드 바깥까지 → 손가락 48px 이상)
	refs.goalButton = Make.new("TextButton", {
		Name = "GoalButton",
		Text = "",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-6, -6),
		Size = UDim2.new(1, 12, 1, 12),
		ZIndex = 3,
		Parent = objective,
	})
	refs.goalButton.Activated:Connect(function()
		local state = Store.state
		local goal = state and state.nextGoal
		local fn = goal and goal.menu and menuHandlers[goal.menu]
		if fn then
			fn()
		end
	end)

	-- 거대 잔해 막대
	local boss = Layout.scaled(
		pill(screen, "Boss", UDim2.fromScale(0.5, 0.19), UDim2.new(0.42, 0, 0, 44), Vector2.new(0.5, 0))
	)
	boss.Visible = false
	refs.boss = boss
	local bossBar = Make.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(20, 20, 40),
		Size = UDim2.fromScale(1, 1),
		Parent = boss,
	}, { Make.corner(10) })
	refs.bossFill = Make.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(200, 130, 255),
		Size = UDim2.fromScale(1, 1),
		Parent = bossBar,
	}, { Make.corner(10) })
	refs.bossText = Make.label("", { Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = bossBar })

	-- 우상단: 행성 배지
	local zone = Layout.scaled(
		pill(screen, "Zone", UDim2.fromScale(0.99, 0.02), UDim2.fromOffset(240, 96), Vector2.new(1, 0))
	)
	Make.list(2).Parent = zone
	refs.zoneName = Make.label("", { Size = UDim2.new(1, 0, 0, 28), Parent = zone })
	refs.zoneSafe = Locale.bind(
		Make.label("", { TextColor3 = Theme.SAFE, Size = UDim2.new(1, 0, 0, 22), Parent = zone }),
		"ui.pve_zone"
	)
	refs.zoneExtra = Make.label(
		"",
		{ TextColor3 = Theme.ACCENT, Size = UDim2.new(1, 0, 0, 36), TextWrapped = true, Parent = zone }
	)

	-- 우상단 아래: "오늘" 패널(출석·의뢰 3개·10분 상자, Game/Retention.dailyPanel). 누르면 오늘 창
	local today = Layout.scaled(Make.new("TextButton", {
		Name = "TodayPanel",
		Text = "",
		AutoButtonColor = true,
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.2,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.99, 0.27),
		Size = UDim2.fromOffset(240, 160),
		Parent = screen,
	}, { Make.corner(14), Make.padding(6), Make.list(2) }))
	today.Activated:Connect(function()
		local fn = menuHandlers.daily
		if fn then
			fn()
		end
	end)
	refs.today = today
	refs.todayTitle = Make.label("", {
		Size = UDim2.new(1, 0, 0, 26),
		TextColor3 = Theme.GOOD,
		LayoutOrder = 0,
		Parent = today,
	})
	refs.todayRows = {}
	for i = 1, 5 do
		local rowFrame = Make.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = i,
			Parent = today,
		})
		local back = Make.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(20, 20, 40),
			BackgroundTransparency = 0.3,
			Size = UDim2.fromScale(1, 1),
			Parent = rowFrame,
		}, { Make.corner(6) })
		local fill = Make.new("Frame", {
			BackgroundColor3 = Theme.ROW,
			Size = UDim2.fromScale(0, 1),
			Parent = back,
		}, { Make.corner(6) })
		local text = Make.label("", {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 2,
			Parent = back,
		})
		refs.todayRows[i] = { frame = rowFrame, fill = fill, text = text }
	end
	-- 세로가 짧은 화면: 제목 줄만(받을 것 개수) — 판매 버튼과 겹치지 않게
	Layout.onChanged(function(viewport)
		-- 판매 버튼(오른쪽 0.62)과 겹치지 않을 만큼 세로가 넉넉할 때만 줄을 다 보여 준다
		local compact = viewport.Y < 600
		refs.todayCompact = compact
		today.Size = if compact then UDim2.fromOffset(200, 56) else UDim2.fromOffset(240, 160)
		if Store.state then
			Hud.render(Store.state)
		end
	end)

	-- 왼쪽 메뉴
	local menu = Layout.scaled(Make.new("Frame", {
		Name = "Menu",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.01, 0.5),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(130, 7 * Layout.BUTTON + 6 * 6),
		Parent = screen,
	}))
	local menuEntries: { { any } } = {
		{ "upgrades", "ui.upgrades", Theme.BLUE },
		{ "shipyard", "ui.shipyard", Theme.BLUE },
		{ "starmap", "ui.starmap", Theme.BLUE },
		{ "daily", "ui.daily", Theme.GOOD },
		{ "book", "ui.book", Theme.GOOD },
		{ "shop", "ui.shop", Theme.PAY },
		{ "invite", "ui.invite", Theme.ROW },
	}
	for index, entry in menuEntries do
		local name, key, color = entry[1], entry[2], entry[3]
		local button = Make.button(Strings.get(key), color, function()
			local fn = menuHandlers[name]
			if fn then
				fn()
			end
		end, { Size = UDim2.fromOffset(130, Layout.BUTTON), LayoutOrder = index })
		Locale.bind(button, key)
		refs["menu_" .. name] = button
		button.Parent = menu
	end
	-- 넓은 화면: 세로 한 줄 / 세로가 짧은 화면: 2줄 격자(버튼 크기는 그대로)
	local menuLayout: Instance? = nil
	local wasCompact: boolean? = nil
	Layout.onChanged(function(viewport)
		local compact = Layout.compact(viewport)
		if compact == wasCompact then
			return
		end
		wasCompact = compact
		if menuLayout then
			menuLayout:Destroy()
		end
		local rows = math.ceil(#menuEntries / 2)
		if compact then
			menuLayout = Make.new("UIGridLayout", {
				CellSize = UDim2.fromOffset(110, Layout.BUTTON),
				CellPadding = UDim2.fromOffset(6, 6),
				FillDirectionMaxCells = 2,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = menu,
			})
			menu.Size = UDim2.fromOffset(2 * 110 + 6, rows * Layout.BUTTON + (rows - 1) * 6)
		else
			local list = Make.list(6)
			list.Parent = menu
			menuLayout = list
			menu.Size = UDim2.fromOffset(130, #menuEntries * Layout.BUTTON + (#menuEntries - 1) * 6)
		end
	end)
	refs.dailyBadge = Make.new("Frame", {
		BackgroundColor3 = Theme.BAD,
		Size = UDim2.fromOffset(16, 16),
		Position = UDim2.new(1, -8, 0, -4),
		Visible = false,
		Parent = refs.menu_daily,
	}, { Make.corner(8) })

	-- 우하단: 흡입 + 판매
	local suck = Layout.scaled(Make.new("TextButton", {
		Name = "Suck",
		Text = Strings.get("ui.suck"),
		Font = Theme.FONT,
		TextScaled = true,
		TextColor3 = Theme.TEXT,
		BackgroundColor3 = Theme.TANK,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.98, 0.96),
		Size = UDim2.fromOffset(130, 130),
		AutoButtonColor = false,
		Parent = screen,
	}, {
		Make.corner(65),
		Make.stroke(Color3.new(1, 1, 1), 3),
		Make.padding(26),
		Make.new("UITextSizeConstraint", { MinTextSize = Layout.TEXT_MIN, MaxTextSize = 32 }),
	}))
	Locale.bind(suck, "ui.suck")
	-- 버튼을 누른 그 입력(손가락)이 떨어질 때만 끈다(조이스틱 손가락과 구분)
	local holdInput: InputObject? = nil
	suck.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			holdInput = input
			Suction.setHolding(true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if holdInput ~= nil and input == (holdInput :: any) then
			holdInput = nil
			Suction.setHolding(false)
		end
	end)
	refs.suck = suck

	refs.sell = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.sell"), Theme.ACCENT, function()
			Net.send("Sell")
		end, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(0.98, 0.62),
			Size = UDim2.fromOffset(130, Layout.BUTTON + 8),
			TextColor3 = Color3.fromRGB(60, 40, 0),
			Visible = false,
			Parent = screen,
		})),
		"ui.sell"
	)

	-- 하단 중앙: 탑승
	refs.board = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.board"), Theme.GOOD, function()
			Net.send("Board")
		end, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.96),
			Size = UDim2.fromOffset(180, Layout.BUTTON + 4),
			Visible = false,
			Parent = screen,
		})),
		"ui.board"
	)

	-- 손맛: 동작 순간 살짝 커졌다 돌아오는 요소(Config/Juice 의 punch 이름)
	Effects.registerPunch("credits", refs.credits)
	Effects.registerPunch("tank", bar)
	Effects.registerPunch("suck", suck)
	Effects.registerPunch("objective", refs.objective)
end

-- "오늘" 패널: 줄마다 진행 막대, 받을 수 있는 줄은 초록 + "받기!"
function Hud.renderToday(state: any)
	local rows = state.dailyPanel or {}
	local claimable = 0
	for _, r in rows do
		if r.claimable then
			claimable += 1
		end
	end
	local compact = refs.todayCompact == true
	refs.todayTitle.Text = Strings.get("panel.title")
		.. (if claimable > 0 then "  " .. Strings.format("btn.claim", {}) .. " ×" .. claimable else "")
	refs.todayTitle.TextColor3 = if claimable > 0 then Theme.ACCENT else Theme.GOOD
	for i, slot in refs.todayRows do
		local r = rows[i]
		slot.frame.Visible = r ~= nil and not compact
		if r then
			local label = Text.format(r.textKey, r.args)
			local tail = if r.claimed
				then " ✓"
				elseif r.claimable then "  " .. Strings.get("btn.claim")
				elseif r.kind == "quest" then (" %d/%d"):format(r.progress, r.target)
				else ""
			slot.text.Text = label .. tail
			slot.fill.Size = UDim2.fromScale(r.ratio, 1)
			slot.fill.BackgroundColor3 = if r.claimable
				then Theme.GOOD
				elseif r.claimed then Theme.DISABLED
				else Theme.ROW
		end
	end
end

local function objectiveText(state: any): string
	local tut = state.tutorial
	if not tut.done and tut.textKey then
		local stage = if tut.stageNameKey
			then Strings.format(
				"tut.stage_label",
				{ stage = tut.stage, stages = tut.stages, name = Strings.get(tut.stageNameKey) }
			) .. "  "
			else ""
		return stage .. Text.format(tut.textKey, { progress = tut.progress, count = tut.count })
	end
	if state.cargo.used >= state.cargo.capacity then
		return Strings.get("msg.tank_full")
	end
	-- 다음 목표(서버 NextGoal): "다음 목표: 토끼호 900" + 살 수 있으면 "지금 살 수 있어요!"
	local goal = state.nextGoal
	if goal then
		local text = Text.format(goal.textKey, goal.args)
		if goal.ready and goal.kind ~= "claim" and goal.kind ~= "done" then
			text ..= "  " .. Strings.get("goal.ready")
		elseif goal.kind ~= "claim" and goal.kind ~= "done" then
			text ..= (" (%s/%s)"):format(Text.number(goal.current), Text.number(goal.target))
		end
		return text
	end
	for _, quest in state.quests do
		if not quest.claimed and quest.progress < quest.target then
			return Text.quest(quest) .. (" (%d/%d)"):format(quest.progress, quest.target)
		end
	end
	return Strings.get("ui.featured") .. ": " .. Text.zoneName(state.featuredZone)
end

function Hud.render(state: any)
	refs.credits.Text = Strings.get("ui.credits") .. " " .. Text.number(state.credits)
	-- 크레딧이 늘면 숫자 팝업 + 펀치(줄면 작은 회색 팝업)
	local popup = Feedback.creditPopup(lastCredits, state.credits)
	lastCredits = state.credits
	if popup then
		Effects.popup(popup, refs.credits)
		Effects.punch("credits")
	end
	local ratio = if state.cargo.capacity > 0
		then math.clamp(state.cargo.used / state.cargo.capacity, 0, 1)
		else 1
	refs.tankFill.Size = UDim2.fromScale(ratio, 1)
	refs.tankFill.BackgroundColor3 = if ratio >= 1 then Theme.BAD else Theme.TANK
	refs.tankText.Text = ("%s %d / %d"):format(Strings.get("ui.tank"), state.cargo.used, state.cargo.capacity)
	if state.boostSeconds > 0 then
		refs.boost.Text = ("%s %d:%02d"):format(
			Strings.get("ui.boost"),
			state.boostSeconds // 60,
			state.boostSeconds % 60
		)
	else
		refs.boost.Text = ""
	end
	refs.objective.Text = objectiveText(state)
	-- 다음 목표 막대(튜토리얼이 끝난 뒤)
	local goal = state.nextGoal
	local showGoal = state.tutorial.done and goal ~= nil
	refs.goalBar.Visible = showGoal
	refs.goalButton.Visible = showGoal and goal.menu ~= nil
	if showGoal then
		refs.goalFill.Size = UDim2.fromScale(goal.ratio, 1)
		refs.goalFill.BackgroundColor3 = if goal.ready then Theme.GOOD else Theme.ACCENT
	end
	Hud.renderToday(state)
	refs.zoneName.Text = Text.zoneName(state.zone)
	local extras = {}
	if state.featuredZone == state.zone then
		table.insert(extras, Strings.get("ui.featured"))
	end
	if state.friendBonus then
		table.insert(extras, Strings.get("ui.friend_bonus"))
	end
	refs.zoneExtra.Text = table.concat(extras, "\n")
	refs.sell.Visible = state.atSellPad ~= nil and state.cargo.used > 0
	if refs.sell.Visible then
		refs.sell.Text = Strings.get("ui.sell") .. " +" .. Text.number(state.sellQuote)
	end
	local hasClaim = state.daily.canClaim or state.playtime.canClaim
	for _, quest in state.quests do
		if not quest.claimed and quest.progress >= quest.target then
			hasClaim = true
		end
	end
	refs.dailyBadge.Visible = hasClaim
end

function Hud.renderBoss(boss: any)
	local state = Store.state
	if boss == nil or boss.phase ~= "active" then
		refs.boss.Visible = false
		lastBossHp = nil
		return
	end
	refs.boss.Visible = true
	-- 깎은 만큼 잔해 위에 숫자(같은 행성에 있을 때만)
	local hitPopup = Feedback.bossHitPopup(lastBossHp, boss.hp)
	lastBossHp = boss.hp
	if hitPopup and boss.position and state ~= nil and state.zone == boss.zoneId then
		Effects.worldPopup(boss.position + Vector3.new(0, 14, 0), hitPopup)
		Effects.play("boss_hit", boss.position, {})
	end
	local ratio = if boss.maxHp > 0 then boss.hp / boss.maxHp else 0
	refs.bossFill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
	local left = math.max(0, boss.endsAt - os.time())
	local here = state ~= nil and state.zone == boss.zoneId
	refs.bossText.Text = ("%s · %s · %ds"):format(Strings.get("ui.boss"), Text.zoneName(boss.zoneId), left)
		.. (if here then "" else " (" .. Strings.get("ui.warp") .. ")")
end

function Hud.start()
	Store.subscribe(Hud.render)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local seated = Flight.isSeated()
			local state = Store.state
			local inTutorialLaunch = state ~= nil
				and not state.tutorial.done
				and state.tutorial.stepId == "launch"
			refs.board.Visible = not seated and not inTutorialLaunch and Flight.myShip() ~= nil
			-- 흡입 버튼 상태: 색 + 글자(타야 함 / 가득 / 흡입 중 / 흡입)
			local full = state ~= nil and state.cargo.used >= state.cargo.capacity
			local view = ButtonState.suck(seated, Suction.isOn(), full)
			refs.suck.BackgroundColor3 = (Theme :: any)[view.color] or Theme.TANK
			refs.suck.Text = Strings.format(view.textKey, view.args)
			if Store.boss then
				Hud.renderBoss(Store.boss)
			end
		end
	end)
end

return Hud
