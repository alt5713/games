--!strict
--[[
	리텐션 화면(Quality Phase 5). 내용은 서버 Snapshot(Game/Retention, 순수·Return.spec)이 계산하고 여기서는 그리기만 한다.
	  - HUD "오늘" 패널(오른쪽): 출석 1줄 + 오늘의 의뢰 3줄 + 비행 10분 상자 1줄, 줄마다 진행 막대.
	    받을 수 있는 줄은 초록 + "받기!" 글자. 패널을 누르면 "오늘" 창이 열린다.
	    세로가 짧은 화면(폰 가로)에서는 한 줄 요약("오늘 받을 것 2")만 보여 화면을 덜 가린다.
	  - 복귀 안내 창: 하루 이상 지나 다시 오면 한 번. "알겠어요"(AckWelcome) / "오늘 창 열기".
	튜토리얼 중에는 둘 다 숨긴다(튜토리얼 안내가 먼저).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(script.Parent.Effects)
local Layout = require(script.Parent.Parent.UI.Layout)
local Locale = require(script.Parent.Parent.UI.Locale)
local Make = require(script.Parent.Parent.UI.Make)
local Menus = require(script.Parent.Menus)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Game = ReplicatedStorage.Shared.Game
local Strings = require(Game.Locale.Strings)
local Text = require(Game.Locale.Text)

local Today = {}

local panel: TextButton
local panelTitle: TextLabel
local rowsFrame: Frame
local rowViews: { { frame: Frame, label: TextLabel, fill: Frame } } = {}
local welcome: Frame
local welcomeBody: Frame
local compact = false
local dismissedDay: number? = nil -- 이 화면에서 이미 닫은 복귀 안내(서버 응답 전 다시 뜨지 않게)

local ROW_HEIGHT = 24
local MAX_ROWS = 5

function Today.mount(screen: ScreenGui)
	panel = Layout.scaled(Make.new("TextButton", {
		Name = "TodayPanel",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.2,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.99, 0.33),
		Size = UDim2.fromOffset(250, 28 + MAX_ROWS * (ROW_HEIGHT + 2) + 12),
		Visible = false,
		Parent = screen,
	}, { Make.corner(14), Make.padding(6) }))
	panel.Activated:Connect(function()
		Effects.press(panel, true)
		Menus.open("daily")
	end)
	panelTitle = Make.label(Strings.get("panel.title"), {
		Size = UDim2.new(1, 0, 0, 26),
		TextColor3 = Theme.ACCENT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel,
	})
	rowsFrame = Make.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 1, -28),
		Parent = panel,
	}, { Make.list(2) })
	for index = 1, MAX_ROWS do
		local frame = Make.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(20, 20, 40),
			Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
			LayoutOrder = index,
			Parent = rowsFrame,
		}, { Make.corner(8) })
		local fill = Make.new("Frame", {
			BackgroundColor3 = Theme.BLUE,
			BackgroundTransparency = 0.35,
			Size = UDim2.fromScale(0, 1),
			Parent = frame,
		}, { Make.corner(8) })
		local label = Make.label("", {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 2,
			Parent = frame,
		})
		Make.padding(4).Parent = label
		table.insert(rowViews, { frame = frame, label = label, fill = fill })
	end
	Layout.onChanged(function(viewport)
		compact = Layout.compact(viewport)
		local rows = if compact then 0 else MAX_ROWS
		panel.Size = UDim2.fromOffset(250, if compact then 56 else 28 + rows * (ROW_HEIGHT + 2) + 12)
		rowsFrame.Visible = not compact
		if Store.state then
			Today.render(Store.state)
		end
	end)

	-- 복귀 안내 창(가운데)
	welcome = Make.new("Frame", {
		Name = "Welcome",
		BackgroundColor3 = Theme.PANEL,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.5, 0.62),
		Visible = false,
		ZIndex = 30,
		Parent = screen,
	}, { Make.corner(18), Make.stroke(Theme.ACCENT, 3), Make.padding(12) })
	Make.new(
		"UISizeConstraint",
		{ MinSize = Vector2.new(320, 300), MaxSize = Vector2.new(620, 520), Parent = welcome }
	)
	welcomeBody = Make.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -(Layout.BUTTON + 10)),
		Parent = welcome,
	}, { Make.list(6) })
	local function close()
		local state = Store.state
		dismissedDay = if state and state.welcome then state.welcome.days else 0
		welcome.Visible = false
		Net.send("AckWelcome")
	end
	Locale.bind(
		Make.button(Strings.get("welcome.ok"), Theme.GOOD, function()
			Effects.playSound("click")
			close()
		end, {
			Name = "WelcomeOk",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(0.48, 0, 0, Layout.BUTTON),
			ZIndex = 31,
			Parent = welcome,
		}),
		"welcome.ok"
	)
	Locale.bind(
		Make.button(Strings.get("welcome.open_daily"), Theme.BLUE, function()
			Effects.playSound("click")
			close()
			Menus.open("daily")
		end, {
			Name = "WelcomeDaily",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(1, 1),
			Size = UDim2.new(0.48, 0, 0, Layout.BUTTON),
			ZIndex = 31,
			Parent = welcome,
		}),
		"welcome.open_daily"
	)
end

local function rowText(row: any): string
	local text = Text.format(row.textKey, row.args)
	if row.claimed then
		return "✓ " .. text
	elseif row.claimable then
		return text .. " · " .. Strings.get("btn.claim")
	end
	if row.kind == "playtime" then
		return ("%s %d/%d"):format(text, row.progress // 60, row.target // 60)
	end
	return ("%s %d/%d"):format(text, row.progress, row.target)
end

local function renderWelcome(info: any)
	Make.clear(welcomeBody)
	Make.list(6).Parent = welcomeBody
	local function line(text: string, color: Color3?, height: number?)
		Make.label(text, {
			Size = UDim2.new(1, 0, 0, height or 30),
			TextColor3 = color or Theme.TEXT,
			TextWrapped = true,
			ZIndex = 31,
			Parent = welcomeBody,
		})
	end
	line(Strings.get("welcome.title"), Theme.ACCENT, 40)
	line(Strings.format("welcome.days", { n = info.days }), Theme.SUB)
	line(
		if info.streakKept
			then Strings.format("welcome.streak_kept", { streak = info.nextStreak })
			else Strings.get("welcome.streak_new"),
		Theme.GOOD
	)
	if info.canClaim then
		line(Text.format("welcome.login", { credits = info.loginCredits }), Theme.ACCENT)
	end
	line(Strings.format("welcome.quests", { n = info.questCount }))
	line(Text.format("welcome.featured", { siteId = info.featuredSite }))
	line(Text.format("welcome.demand", { stationId = info.demandStation, itemId = info.demandItem }))
end

function Today.render(state: any)
	local inTutorial = not state.tutorial.done
	panel.Visible = not inTutorial and state.dailyPanel ~= nil
	if panel.Visible then
		local claimable = 0
		for index, view in rowViews do
			local row = state.dailyPanel[index]
			view.frame.Visible = row ~= nil
			if row then
				view.label.Text = rowText(row)
				view.fill.Size = UDim2.fromScale(row.ratio, 1)
				view.fill.BackgroundColor3 = if row.claimable
					then Theme.GOOD
					elseif row.claimed then Theme.DISABLED
					else Theme.BLUE
				if row.claimable then
					claimable += 1
				end
			end
		end
		panelTitle.Text = Strings.get("panel.title")
			.. (if claimable > 0 then " · " .. Strings.get("btn.claim") .. " " .. claimable else "")
		panelTitle.TextColor3 = if claimable > 0 then Theme.GOOD else Theme.ACCENT
	end
	local info = state.welcome
	if info and not inTutorial and dismissedDay ~= info.days then
		if not welcome.Visible then
			renderWelcome(info)
			welcome.Visible = true
			Effects.play("daily")
		end
	elseif info == nil then
		welcome.Visible = false
	end
end

function Today.start()
	Store.subscribe(Today.render)
	Locale.onChanged(function()
		if Store.state and Store.state.welcome and welcome.Visible then
			renderWelcome(Store.state.welcome)
		end
	end)
end

return Today
