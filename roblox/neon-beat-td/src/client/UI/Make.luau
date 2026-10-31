--!strict
-- 인스턴스 생성 헬퍼: Make("TextButton", { Text = "x" }, { child1, child2 })

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ButtonState = require(ReplicatedStorage.Shared.UI.ButtonState)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)

local function Make(className: string, props: { [string]: any }?, children: { any }?): any
	local inst = Instance.new(className)
	local parent = nil
	for k, v in (props or {}) :: { [string]: any } do
		if k == "Parent" then
			parent = v
		elseif type(v) == "function" and typeof((inst :: any)[k]) == "RBXScriptSignal" then
			(inst :: any)[k]:Connect(v)
		else
			(inst :: any)[k] = v
		end
	end
	for _, child in (children or {}) :: { any } do
		child.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local M = {}
M.new = Make

-- 버튼 누름 연출 훅 (Fx 컨트롤러가 등록). Make 는 Fx 를 모르므로 순환 의존이 없다.
local pressHook: ((GuiObject) -> ())? = nil
function M.setPressHook(fn: ((GuiObject) -> ())?)
	pressHook = fn
end

function M.corner(radius: number?): UICorner
	return Make("UICorner", { CornerRadius = UDim.new(0, radius or Theme.corner) })
end

function M.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return Make("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function M.label(props: { [string]: any }): TextLabel
	local p = {
		BackgroundTransparency = 1,
		TextColor3 = Theme.text,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		Size = UDim2.new(1, 0, 0, 24),
	}
	for k, v in props do
		p[k] = v
	end
	local label = Make(
		"TextLabel",
		p,
		{ Make("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = Layout.MIN_TEXT }) }
	)
	return label
end

function M.button(props: { [string]: any }): TextButton
	local p = {
		BackgroundColor3 = Theme.panelLight,
		TextColor3 = Theme.text,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		AutoButtonColor = true,
		Size = UDim2.fromOffset(160, 48),
	}
	for k, v in props do
		p[k] = v
	end
	local button = Make("TextButton", p, {
		M.corner() :: any,
		M.padding(6),
		Make("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = Layout.MIN_TEXT }),
		Make(
			"UIStroke",
			{ Color = Theme.accent2, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
		),
	})
	button.Activated:Connect(function()
		local hook = pressHook
		if hook then
			hook(button)
		end
	end)
	return button
end

-- 버튼 상태(ButtonState) 색 적용: 배경·글자·테두리 + 누름 가능 여부
function M.applyState(button: TextButton, state: ButtonState.State)
	local colors = ButtonState.COLORS[state.kind]
	button.BackgroundColor3 = colors.bg
	button.TextColor3 = colors.text
	button.AutoButtonColor = state.enabled
	button.BackgroundTransparency = 0
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = colors.stroke
	end
	button:SetAttribute("State", state.kind)
end

function M.panel(props: { [string]: any }, children: { any }?): Frame
	local p = { BackgroundColor3 = Theme.panel, BackgroundTransparency = 0.08, BorderSizePixel = 0 }
	for k, v in props do
		p[k] = v
	end
	local list: { any } = { M.corner(), M.padding(10) }
	for _, c in (children or {}) :: { any } do
		table.insert(list, c)
	end
	return Make("Frame", p, list)
end

return M
