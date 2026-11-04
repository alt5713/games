--!strict
--[[
	간단한 UI 생성 도우미.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent.Theme)
local Readability = require(ReplicatedStorage.Shared.UI.Readability)

local Make = {}

function Make.new(className: string, props: { [string]: any }, children: { Instance }?): any
	local inst = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(inst :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Make.corner(radius: number?): UICorner
	return Make.new("UICorner", { CornerRadius = UDim.new(0, radius or 12) })
end

function Make.stroke(color: Color3?, thickness: number?): UIStroke
	return Make.new(
		"UIStroke",
		{ Color = color or Color3.new(0, 0, 0), Thickness = thickness or 2, Transparency = 0.3 }
	)
end

function Make.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return Make.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function Make.list(padding: number?, horizontal: boolean?): UIListLayout
	return Make.new("UIListLayout", {
		Padding = UDim.new(0, padding or 6),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	})
end

function Make.label(text: string, props: { [string]: any }?): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Text = text,
		Font = Theme.FONT,
		TextColor3 = Theme.TEXT,
		TextScaled = true,
		Size = UDim2.new(1, 0, 0, 28),
	}
	for k, v in props or {} do
		base[k] = v
	end
	local label = Make.new("TextLabel", base)
	-- 글자가 아주 작아지지 않게(품질 Phase 3: Readability.MIN_TEXT)
	Make.new(
		"UITextSizeConstraint",
		{ MaxTextSize = Readability.MAX_TEXT, MinTextSize = Readability.MIN_TEXT, Parent = label }
	)
	return label
end

function Make.button(text: string, color: Color3, onClick: () -> (), props: { [string]: any }?): TextButton
	local base = {
		Text = text,
		Font = Theme.FONT,
		TextColor3 = Theme.TEXT,
		TextScaled = true,
		BackgroundColor3 = color,
		AutoButtonColor = true,
		Size = UDim2.fromOffset(120, Readability.MIN_TOUCH),
	}
	for k, v in props or {} do
		base[k] = v
	end
	local button = Make.new("TextButton", base, { Make.corner(12), Make.stroke(), Make.padding(4) })
	Make.new(
		"UITextSizeConstraint",
		{ MaxTextSize = 26, MinTextSize = Readability.MIN_TEXT_BUTTON, Parent = button }
	)
	-- 아이 손가락으로 누르기 충분히 크게(가로·세로 MIN_TOUCH 이상, 품질 Phase 3)
	Make.new("UISizeConstraint", {
		MinSize = Vector2.new(Readability.MIN_TOUCH, Readability.MIN_TOUCH),
		Parent = button,
	})
	button.Activated:Connect(onClick)
	return button
end

-- 화면 바로 아래 요소용: Scale 크기 + 최소·최대 픽셀
function Make.constrain(
	gui: GuiObject,
	minX: number,
	minY: number,
	maxX: number?,
	maxY: number?
): UISizeConstraint
	return Make.new("UISizeConstraint", {
		MinSize = Vector2.new(minX, minY),
		MaxSize = Vector2.new(maxX or math.huge, maxY or math.huge),
		Parent = gui,
	})
end

function Make.clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

return Make
