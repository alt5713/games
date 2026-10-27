--!strict
--[[
	간단한 UI 생성 도우미.
]]

local Theme = require(script.Parent.Theme)

local Make = {}

function Make.new(className: string, props: { [string]: any }, children: { any }?): any
	local inst = Instance.new(className :: any)
	for key, value in props do
		if key ~= "Parent" then
			(inst :: any)[key] = value
		end
	end
	local list: { any } = children or {}
	for _, child in list do
		child.Parent = inst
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
	local base = {
		BackgroundTransparency = 1,
		Text = text,
		Font = Theme.FONT,
		TextColor3 = Theme.TEXT,
		TextScaled = true,
		Size = UDim2.new(1, 0, 0, 28),
	}
	local extra: { [string]: any } = props or {}
	for k, v in extra do
		base[k] = v
	end
	local label = Make.new("TextLabel", base)
	Make.new("UITextSizeConstraint", { MaxTextSize = 28, Parent = label })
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
		Size = UDim2.fromOffset(120, 44),
	}
	local extra: { [string]: any } = props or {}
	for k, v in extra do
		base[k] = v
	end
	local button = Make.new("TextButton", base, { Make.corner(12), Make.stroke(), Make.padding(4) })
	Make.new("UITextSizeConstraint", { MaxTextSize = 26, Parent = button })
	button.Activated:Connect(onClick)
	return button
end

function Make.clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

return Make
