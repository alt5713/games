--!strict
--[[
	첫 3분 온보딩(클라이언트): Game/Onboarding 이 고른 곳에 노란 화살표 + 하이라이트 + 짧은 문장.
	튜토리얼(서버 판정)이 끝나면 저절로 사라진다. 판정이 아니라 안내만 한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Store = require(script.Parent.Parent.Store)
local Make = require(script.Parent.Parent.UI.Make)
local Targets = require(script.Parent.Parent.UI.Targets)
local Theme = require(script.Parent.Parent.UI.Theme)
local Fx = require(script.Parent.Fx)

local Shared = ReplicatedStorage.Shared
local Guide = require(Shared.Game.Onboarding)
local Strings = require(Shared.Game.Locale.Strings)

local Onboarding = {}

local arrow: TextLabel? = nil
local bubble: TextLabel? = nil
local highlighted: GuiObject? = nil
local provider: (() -> { [string]: any })? = nil

-- Menus/Builder 상태(창이 열렸는지, 조각을 골랐는지)를 알려 주는 함수
function Onboarding.setProvider(fn: () -> { [string]: any })
	provider = fn
end

function Onboarding.mount(screen: ScreenGui)
	local newArrow = Make.label("▼", {
		Name = "OnboardingArrow",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(48, 48),
		TextColor3 = Theme.ACCENT,
		TextStrokeTransparency = 0,
		Visible = false,
		ZIndex = 30,
		Parent = screen,
	})
	local newBubble = Make.label("", {
		Name = "OnboardingBubble",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 112),
		Size = UDim2.new(0.5, 0, 0, 48),
		BackgroundTransparency = 0.05,
		BackgroundColor3 = Theme.ACCENT,
		TextColor3 = Theme.TEXT_DARK,
		Visible = false,
		ZIndex = 30,
		Parent = screen,
	})
	Make.corner(14).Parent = newBubble
	Make.padding(6).Parent = newBubble
	Make.new(
		"UISizeConstraint",
		{ MinSize = Vector2.new(260, 48), MaxSize = Vector2.new(560, 64), Parent = newBubble }
	)
	arrow, bubble = newArrow, newBubble
	highlighted = nil
end

local function setHighlight(gui: GuiObject?)
	if highlighted == gui then
		return
	end
	Fx.pulse(highlighted, false)
	highlighted = gui
	Fx.pulse(gui, true)
end

function Onboarding.update(now: number)
	local state = Store.state
	local arrowLabel, bubbleLabel = arrow, bubble
	if not arrowLabel or not bubbleLabel or state == nil or state.tutorial == nil then
		return
	end
	local extra: { [string]: any } = if provider then provider() else {}
	local board = Store.board
	local guide = Guide.guide({
		tutorialStep = state.tutorial.step,
		tutorialDone = state.tutorial.done,
		onBoard = board ~= nil,
		boardMode = if board then board.mode else nil,
		menuOpen = extra.menuOpen,
		resultOpen = extra.resultOpen == true,
		hasNextLevel = extra.hasNextLevel == true,
		selected = extra.selected == true,
		touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled,
	})
	if guide == nil then
		arrowLabel.Visible = false
		bubbleLabel.Visible = false
		setHighlight(nil)
		return
	end
	bubbleLabel.Text = Strings.get(guide.textKey)
	bubbleLabel.Visible = true
	local target = if guide.target then Targets.get(guide.target) else nil
	setHighlight(target)
	if target then
		-- 배치 계산 전(첫 프레임·헤드리스 검사)에는 절대 좌표를 못 읽을 수 있다
		local ok, pos, size = pcall(function()
			return target.AbsolutePosition, target.AbsoluteSize
		end)
		if not ok then
			pos, size = Vector2.zero, Vector2.zero
		end
		arrowLabel.Position = UDim2.fromOffset(pos.X + size.X / 2, pos.Y - 4 + Guide.bob(now))
		arrowLabel.Visible = true
	else
		arrowLabel.Visible = false
	end
end

function Onboarding.start()
	task.spawn(function()
		while true do
			-- 튜토리얼이 끝나면 거의 쉬고(1초), 진행 중에만 자주 갱신한다
			local state = Store.state
			local done = state ~= nil and state.tutorial ~= nil and state.tutorial.done
			task.wait(if done then 1 else 0.1)
			Onboarding.update(os.clock())
		end
	end)
end

return Onboarding
