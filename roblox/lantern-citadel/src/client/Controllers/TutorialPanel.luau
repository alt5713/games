--!strict
--[[
	튜토리얼 3단계·다음 추천 목표 안내(화면 위 가운데 작은 띠). 진행은 서버가 정하고 StateSync 로 받는다.
	보스전·결투 중에는 숨긴다(전투 화면을 가리지 않게).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Make = require(script.Parent.Parent.UI.Make)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local TutorialPanel = {}

local frame: Frame
local label: TextLabel

function TutorialPanel.mount(screen: ScreenGui)
	frame = Make.new("Frame", {
		Name = "TutorialPanel",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromScale(0.5, 0.07),
		BackgroundColor3 = Theme.PANEL,
		BackgroundTransparency = 0.2,
		Visible = false,
		Parent = screen,
	}, { Make.corner(12), Make.padding(6) })
	Make.new(
		"UISizeConstraint",
		{ MinSize = Vector2.new(280, 36), MaxSize = Vector2.new(620, 48), Parent = frame } -- 위 16~64px
	)
	label = Make.label("", { Size = UDim2.fromScale(1, 1), TextColor3 = Theme.ACCENT, Parent = frame })
end

-- 보여 줄 문구(없으면 nil). 테스트에서도 부른다.
function TutorialPanel.textFor(state: { [string]: any }?): string?
	if state == nil or state.inFight then
		return nil
	end
	local tutorial = state.tutorial
	if tutorial and not tutorial.done and tutorial.key then
		return Strings.format(tutorial.key, tutorial)
	end
	-- 추천 목표를 다 해도 다음 목표(일일 할 일·오늘의 태엽 기록)가 늘 보인다(품질 Phase 5)
	local goal = state.goal or state.nextUp
	if goal then
		return Strings.get(goal)
	end
	return nil
end

function TutorialPanel.start()
	Store.subscribe("state", function(state)
		local text = TutorialPanel.textFor(state)
		frame.Visible = text ~= nil
		label.Text = text or ""
	end)
end

return TutorialPanel
