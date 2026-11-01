--!strict
--[[
	간단한 UI 생성 도우미.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)
local UiRules = require(ReplicatedStorage.Shared.Game.UiRules)
local Theme = require(script.Parent.Theme)

local Make = {}

function Make.new(className: string, props: { [string]: any }, children: { any }?): any
	local inst = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(inst :: any)[key] = value
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Make.corner(radius: number?): Instance
	return Make.new("UICorner", { CornerRadius = UDim.new(0, radius or 12) })
end

function Make.stroke(color: Color3?, thickness: number?): Instance
	return Make.new(
		"UIStroke",
		{ Color = color or Color3.new(0, 0, 0), Thickness = thickness or 2, Transparency = 0.3 }
	)
end

function Make.padding(px: number): Instance
	local u = UDim.new(0, px)
	return Make.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function Make.list(padding: number?, horizontal: boolean?): Instance
	return Make.new("UIListLayout", {
		Padding = UDim.new(0, padding or 6),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	})
end

function Make.label(text: string, props: { [string]: any }?): TextLabel
	local base: { [string]: any } = {
		BackgroundTransparency = 1,
		Text = text,
		Font = Theme.FONT,
		TextColor3 = Theme.TEXT,
		TextScaled = true,
		Size = UDim2.new(1, 0, 0, 28),
	}
	if props then
		for k, v in props do
			base[k] = v
		end
	end
	local label = Make.new("TextLabel", base)
	Make.new(
		"UITextSizeConstraint",
		{ MinTextSize = UiRules.MIN_TEXT, MaxTextSize = UiRules.MAX_TEXT, Parent = label }
	)
	return label
end

function Make.button(text: string, color: Color3, onClick: () -> (), props: { [string]: any }?): TextButton
	local base: { [string]: any } = {
		Text = text,
		Font = Theme.FONT,
		TextColor3 = Theme.TEXT,
		TextScaled = true,
		BackgroundColor3 = color,
		AutoButtonColor = true,
		Size = UDim2.fromOffset(120, UiRules.MIN_TOUCH),
	}
	if props then
		for k, v in props do
			base[k] = v
		end
	end
	local button = Make.new("TextButton", base, { Make.corner(12), Make.stroke(), Make.padding(4) })
	Make.new(
		"UITextSizeConstraint",
		{ MinTextSize = UiRules.MIN_TEXT, MaxTextSize = UiRules.MAX_BUTTON_TEXT, Parent = button }
	)
	button.Activated:Connect(onClick)
	return button
end

-- Game/ButtonState 결과를 버튼에 그린다: 색(style) + 글자(textKey). readyColor 로 "누를 수 있음" 색을 바꿀 수 있다.
function Make.applyState(button: TextButton, view: { [string]: any }, readyColor: Color3?)
	local style = view.style :: string
	local color = if view.state == "ready" and readyColor
		then readyColor
		else (Theme :: any)[style] or Theme.DISABLED
	button.BackgroundColor3 = color
	button.Text = Strings.format(view.textKey, view.args)
	button.AutoButtonColor = view.state == "ready" or view.state == "armed"
	button.Visible = view.state ~= "hidden"
	button:SetAttribute("State", view.state)
end

-- 화면 비율 크기 + 최소/최대 px (작은 폰에서 잘리지 않고, 큰 화면에서 너무 커지지 않게)
function Make.sizeLimit(gui: Instance, minSize: Vector2, maxSize: Vector2)
	Make.new("UISizeConstraint", { MinSize = minSize, MaxSize = maxSize, Parent = gui })
end

function Make.clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

return Make
