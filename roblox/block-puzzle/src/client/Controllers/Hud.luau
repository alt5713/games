--!strict
--[[
	로비 화면: 별 합계·힌트·연속 출석 표시 + 메뉴 버튼(레벨 · 오늘의 퍼즐/주간 대결 · 친구 대결 · 자유 모드 · 쇼케이스 · 스킨 · 상점).
	판을 하는 중에는 메뉴를 숨기고 상단 요약만 남긴다. 결제 버튼은 여기 없다(상점 창 안에만).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)
local Targets = require(script.Parent.Parent.UI.Targets)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local Hud = {}

local statsLabel: TextLabel
local tutorialLabel: TextLabel
local goalLabel: TextLabel
local menuButtons: { [string]: TextButton } = {}
local menu: ScrollingFrame
local handlers: { [string]: () -> () } = {}

function Hud.onMenu(name: string, fn: () -> ())
	handlers[name] = fn
end

function Hud.render(state: { [string]: any })
	local hints = state.hints
	local hintText = if hints.unlimited
		then Strings.get("ui.unlimited_hints")
		else Strings.format("ui.free_hints", { free = hints.free, tokens = hints.tokens })
	statsLabel.Text = ("%s   ★ %d/%d   %s   %s"):format(
		Strings.gameTitle(),
		state.totalStars,
		state.maxStars,
		hintText,
		Strings.format("ui.streak", { streak = state.daily.streak })
	)
	-- 다음 목표: 로비·판 어디서나 늘 보인다(Game/NextGoal)
	local goal = state.nextGoal
	if goal then
		local args = table.clone(goal.args or {})
		if goal.levelId and args.name then
			args.name = Strings.named("level", goal.levelId, args.name)
		end
		goalLabel.Text = Strings.format("ui.next_goal", { goal = Strings.format(goal.textKey, args) })
		goalLabel.Visible = true
	else
		goalLabel.Visible = false
	end
	-- 받을 보상이 있으면 "오늘의 보상" 버튼에 숫자 표시
	local rewards = menuButtons.rewards
	if rewards then
		local count = state.claimable or 0
		rewards.Text = Strings.get("ui.rewards") .. (if count > 0 then (" (%d)"):format(count) else "")
		rewards.BackgroundColor3 = if count > 0 then Theme.GOOD else Theme.ACCENT
	end
	-- 튜토리얼 3단계 안내(끝나면 숨김). 서버가 실제 행동으로 단계를 판정한다.
	local tutorial = state.tutorial
	local text = tutorial and not tutorial.done and tutorial.text
	tutorialLabel.Visible = text ~= nil and text ~= false
	if tutorialLabel.Visible then
		tutorialLabel.Text = Strings.get(text :: string)
	end
end

function Hud.setPlaying(playing: boolean)
	menu.Visible = not playing
end

function Hud.mount(screen: ScreenGui)
	statsLabel = Make.label(Strings.gameTitle(), {
		Size = UDim2.new(0.6, 0, 0, 40),
		Position = UDim2.new(0, 12, 1, -52),
		BackgroundTransparency = 0.25,
		BackgroundColor3 = Theme.PANEL,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = screen,
	})
	Make.corner(10).Parent = statsLabel
	Make.sizeLimit(statsLabel, Vector2.new(280, 40), Vector2.new(620, 40))
	Make.padding(6).Parent = statsLabel

	tutorialLabel = Make.label("", {
		Name = "Tutorial",
		Size = UDim2.new(0.6, 0, 0, 48),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 60),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = Theme.ACCENT,
		TextColor3 = Theme.TEXT_DARK,
		TextWrapped = true,
		Visible = false,
		Parent = screen,
	})
	Make.corner(12).Parent = tutorialLabel
	Make.padding(6).Parent = tutorialLabel

	goalLabel = Make.label("", {
		Name = "NextGoal",
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.new(0.34, 0, 0, 40),
		Position = UDim2.new(1, -12, 0, 8),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.PANEL,
		TextColor3 = Theme.ACCENT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		ZIndex = 4,
		Parent = screen,
	})
	Make.corner(10).Parent = goalLabel
	Make.padding(6).Parent = goalLabel
	Make.sizeLimit(goalLabel, Vector2.new(220, 40), Vector2.new(420, 40))

	-- 작은 휴대폰 가로 화면(높이 360px 안팎)에서도 넘치지 않게 화면 높이에 맞춰 스크롤한다. 버튼 높이 50px(터치 48px 이상).
	menu = Make.new("ScrollingFrame", {
		Name = "Menu",
		Size = UDim2.new(0, 200, 1, -150),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		BackgroundTransparency = 1,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = screen,
	}, { Make.list(8), Make.new("UISizeConstraint", { MaxSize = Vector2.new(200, 540) }) })
	local entries: { { any } } = {
		{ "levels", "ui.play", Theme.GOOD },
		{ "rewards", "ui.rewards", Theme.ACCENT },
		{ "challenges", "ui.daily", Theme.ACCENT },
		{ "versus", "ui.versus", Theme.BLUE },
		{ "sandbox", "ui.sandbox", Theme.BLUE },
		{ "showcase", "ui.showcase", Theme.ROW },
		{ "skins", "ui.skins", Theme.ROW },
		{ "shop", "ui.shop", Theme.PAY },
		{ "invite", "ui.invite", Theme.ROW },
		{ "language", "ui.language", Theme.ROW },
	}
	for index, entry in entries do
		local name, key, color = entry[1], entry[2], entry[3]
		local text = Strings.get(key)
		if name == "challenges" then
			text = Strings.get("ui.daily") .. " · " .. Strings.get("ui.weekly")
		end
		local button = Make.button(text, color, function()
			local fn = handlers[name]
			if fn then
				fn()
			end
		end, { Size = UDim2.new(1, -8, 0, 50), LayoutOrder = index, Parent = menu })
		Targets.set("menu." .. name, button)
		menuButtons[name] = button
	end
	Hud.onMenu("sandbox", function()
		Net.send("OpenSandbox")
	end)
end

function Hud.start()
	Store.subscribe("state", function(state)
		Hud.render(state)
	end)
end

return Hud
