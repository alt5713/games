--!strict
--[[
	일일 보상 패널 + 복귀 안내 창(품질 Phase 5).
	  - 왼쪽 위 "오늘" 버튼(받을 보상이 있으면 점·반짝임) → 패널: 출석 도장 7칸 + 오늘의 할 일 3개(진행/받기/받음)
	  - 오래 쉬다 오면(서버가 StateSync.welcome 을 한 번 보냄) 가운데 안내 창: 며칠 만인지·선물 불씨·레벨·다음 목표
	진행·보상은 서버가 정한다. 여기서는 받기(ClaimQuest 번호)만 보낸다. 결제·상점 버튼은 없다.
	보스전 중에는 버튼과 패널을 숨긴다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Shared = ReplicatedStorage.Shared
local Retention = require(Shared.Game.Retention)
local Strings = require(Shared.Game.Locale.Strings)

local DailyPanel = {}

local dock: Frame? = nil
local dailyButton: TextButton? = nil
local panel: Frame? = nil
local stampRow: Frame? = nil
local questList: Frame? = nil
local welcomeFrame: Frame? = nil
local welcomeBody: TextLabel? = nil
local welcomeLevel: TextLabel? = nil
local welcomeGoal: TextLabel? = nil
local lastWelcome: { [string]: any }? = nil

function DailyPanel.mount(screen: ScreenGui)
	local stats = screen:FindFirstChild("Stats")
	local holder = Make.new("Frame", {
		Name = "DailyDock",
		BackgroundTransparency = 1,
		Position = if stats then UDim2.new(0, 0, 1, 6) else UDim2.fromOffset(16, 180),
		Size = UDim2.new(0.4, 0, 0, 52),
		Parent = stats or screen,
	})
	dailyButton = Make.button(Strings.get("ui.daily_button"), Theme.BLUE, function()
		DailyPanel.toggle()
	end, { Name = "daily", Size = UDim2.fromOffset(96, 48), Parent = holder })
	dock = holder

	local frame = Make.new("Frame", {
		Name = "DailyPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.5, 0.64),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		ZIndex = 4,
		Parent = screen,
	}, { Make.corner(16), Make.padding(10) })
	Make.constrain(frame, 320, 300, 640, 520)
	Make.label(Strings.get("ui.daily_title"), { Size = UDim2.new(1, -60, 0, 36), ZIndex = 5, Parent = frame })
	Make.button("X", Theme.BAD, function()
		frame.Visible = false
	end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(48, 48),
		ZIndex = 5,
		Parent = frame,
	})
	Make.label(Strings.get("ui.stamps_title"), {
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 0, 24),
		TextColor3 = Theme.SUB,
		ZIndex = 5,
		Parent = frame,
	})
	stampRow = Make.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 80),
		Size = UDim2.new(1, 0, 0, 56),
		ZIndex = 5,
		Parent = frame,
	}, { Make.list(4, true) })
	Make.label(Strings.get("ui.quests_title"), {
		Position = UDim2.fromOffset(0, 144),
		Size = UDim2.new(1, 0, 0, 24),
		TextColor3 = Theme.SUB,
		ZIndex = 5,
		Parent = frame,
	})
	questList = Make.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 172),
		Size = UDim2.new(1, 0, 1, -172),
		ZIndex = 5,
		Parent = frame,
	}, { Make.list(6) })
	panel = frame

	local welcome = Make.new("Frame", {
		Name = "Welcome",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(0.44, 0.42),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		ZIndex = 12,
		Parent = screen,
	}, { Make.corner(18), Make.padding(12), Make.stroke(Theme.ACCENT, 3) })
	Make.constrain(welcome, 300, 220, 500, 320)
	Make.label(Strings.get("ui.welcome_title"), {
		Size = UDim2.fromScale(1, 0.22),
		TextColor3 = Theme.ACCENT,
		ZIndex = 13,
		Parent = welcome,
	})
	welcomeBody = Make.label("", {
		Position = UDim2.fromScale(0, 0.24),
		Size = UDim2.fromScale(1, 0.16),
		ZIndex = 13,
		Parent = welcome,
	})
	welcomeLevel = Make.label("", {
		Position = UDim2.fromScale(0, 0.41),
		Size = UDim2.fromScale(1, 0.13),
		TextColor3 = Theme.SUB,
		ZIndex = 13,
		Parent = welcome,
	})
	welcomeGoal = Make.label("", {
		Position = UDim2.fromScale(0, 0.55),
		Size = UDim2.fromScale(1, 0.13),
		TextColor3 = Theme.SUB,
		ZIndex = 13,
		Parent = welcome,
	})
	Make.button(Strings.get("ui.welcome_ok"), Theme.GOOD, function()
		welcome.Visible = false
	end, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(0.5, 0, 0, 52),
		ZIndex = 13,
		Parent = welcome,
	})
	welcomeFrame = welcome
end

local function renderStamps(state: { [string]: any })
	local row = stampRow
	if row == nil then
		return
	end
	Make.clear(row)
	local daily = state.daily or {}
	local rewards = state.dailyRewards or {}
	local cells = Retention.stampCells(daily.stamps or 0, daily.claimedToday == true)
	for _, cell in cells do
		local reward = rewards[cell.index] or {}
		local text = ("%d\n%s"):format(
			cell.index,
			if reward.cosmetic
				then Strings.get("ui.stamp_cloak")
				else Strings.format("ui.stamp_reward", reward)
		)
		if cell.filled then
			text = ("%d ✓"):format(cell.index)
		end
		local label = Make.label(text, {
			Name = "Stamp" .. cell.index,
			LayoutOrder = cell.index,
			Size = UDim2.new(1 / #cells, -4, 1, 0),
			BackgroundTransparency = 0,
			BackgroundColor3 = if cell.today
				then Theme.ACCENT
				elseif cell.filled then Theme.GOOD
				else Theme.ROW,
			ZIndex = 6,
			Parent = row,
		})
		Make.corner(10).Parent = label
	end
end

local function renderQuests(state: { [string]: any })
	local list = questList
	if list == nil then
		return
	end
	Make.clear(list)
	local quests = state.quests or {}
	if #quests == 0 then
		Make.label(Strings.get("ui.quests_locked"), {
			Size = UDim2.new(1, 0, 0, 40),
			TextColor3 = Theme.SUB,
			ZIndex = 6,
			Parent = list,
		})
		return
	end
	for _, q in quests do
		local rowFrame = Make.new("Frame", {
			Name = "Quest" .. tostring(q.index),
			Size = UDim2.new(1, -8, 0, 56),
			BackgroundColor3 = Theme.ROW,
			LayoutOrder = q.index,
			ZIndex = 6,
			Parent = list,
		}, { Make.corner(10) })
		Make.label(("%s · %s"):format(Strings.get(q.nameKey), Strings.format("ui.quest_progress", q)), {
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(0.62, 0, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 7,
			Parent = rowFrame,
		})
		local text, color = Strings.format("ui.stamp_reward", { embers = q.embers }), Theme.DISABLED
		if q.claimed then
			text = Strings.get("ui.claimed") .. " ✓"
		elseif q.done then
			text, color = Strings.get("ui.claim"), Theme.GOOD
		end
		local button = Make.button(text, color, function()
			if q.done and not q.claimed then
				Net.send("ClaimQuest", q.index)
			end
		end, {
			Name = "Claim",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.new(0.34, 0, 0, 48),
			ZIndex = 7,
			Parent = rowFrame,
		})
		button:SetAttribute(
			"LC_Status",
			if q.claimed then "claimed" elseif q.done then "ready" else "progress"
		)
	end
end

local function showWelcome(data: { [string]: any })
	local frame, body, level, goal = welcomeFrame, welcomeBody, welcomeLevel, welcomeGoal
	if frame == nil or body == nil or level == nil or goal == nil then
		return
	end
	body.Text = Strings.format("ui.welcome_body", { days = data.daysAway or 0, gift = data.gift or 0 })
	level.Text = Strings.format("ui.welcome_level", { level = data.level or 1 })
	goal.Text = if type(data.goal) == "string" then Strings.get(data.goal) else ""
	frame.Visible = true
end

function DailyPanel.render(state: { [string]: any }?)
	if state == nil then
		return
	end
	local inFight = state.inFight == true
	if dock then
		dock.Visible = not inFight
	end
	local button = dailyButton
	if button then
		local ready = (state.questsReady or 0) > 0
		button.Text = Strings.get("ui.daily_button") .. (if ready then " ●" else "")
		button.BackgroundColor3 = if ready then Theme.GOOD else Theme.BLUE
	end
	if panel and inFight then
		panel.Visible = false
	end
	if panel and panel.Visible then
		renderStamps(state)
		renderQuests(state)
	end
	local welcome = state.welcome
	if type(welcome) == "table" and welcome ~= lastWelcome then
		lastWelcome = welcome
		showWelcome(welcome)
	end
end

function DailyPanel.toggle()
	local frame = panel
	if frame == nil then
		return
	end
	frame.Visible = not frame.Visible
	DailyPanel.render(Store.state)
end

function DailyPanel.isOpen(): boolean
	return panel ~= nil and panel.Visible
end

function DailyPanel.start()
	Store.subscribe("state", DailyPanel.render)
end

return DailyPanel
