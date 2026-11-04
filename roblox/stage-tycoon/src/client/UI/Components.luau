--!strict
--[[
	간단한 UI 생성 도우미. 모든 UI 는 코드로 만든다(외부 에셋 없음).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Layout = require(ReplicatedStorage.Shared.UI.Layout)

local Theme = require(script.Parent.Theme)

local Components = {}

function Components.create(className: string, props: { [string]: any }, children: { any }?): any
	local instance = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	if props.Parent then
		instance.Parent = props.Parent
	end
	return instance
end

function Components.corner(radius: UDim?): Instance
	return Components.create("UICorner", { CornerRadius = radius or Theme.Corner })
end

function Components.padding(px: number): Instance
	return Components.create("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
	})
end

function Components.label(props: { [string]: any }): TextLabel
	local defaults: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextColor3 = Theme.Text,
		TextScaled = true,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 28),
	}
	for key, value in props do
		defaults[key] = value
	end
	-- MaxTextSize 는 TextLabel 속성이 아니라 UITextSizeConstraint 로 옮긴다.
	local maxTextSize = defaults.MaxTextSize or 28
	defaults.MaxTextSize = nil
	local label = Components.create("TextLabel", defaults)
	Components.create(
		"UITextSizeConstraint",
		{ MaxTextSize = maxTextSize, MinTextSize = Layout.MIN_TEXT, Parent = label }
	)
	return label
end

function Components.button(text: string, onClick: () -> (), props: { [string]: any }?): TextButton
	local defaults: { [string]: any } = {
		Text = text,
		Font = Theme.Font,
		TextColor3 = Theme.Text,
		TextScaled = true,
		BackgroundColor3 = Theme.Accent,
		AutoButtonColor = true,
		Size = UDim2.fromOffset(Theme.TouchSize * 2, Theme.TouchSize),
	}
	for key, value in props or ({} :: { [string]: any }) do
		defaults[key] = value
	end
	local button = Components.create("TextButton", defaults, {
		Components.corner(),
		Components.padding(6),
	})
	Components.create(
		"UITextSizeConstraint",
		{ MaxTextSize = 24, MinTextSize = Layout.MIN_TEXT, Parent = button }
	)
	-- 모바일 터치 대상 최소 크기 보장(UI/TouchTarget)
	Components.create(
		"UISizeConstraint",
		{ MinSize = Vector2.new(Theme.TouchSize, Theme.TouchSize), Parent = button }
	)
	button.Activated:Connect(onClick)
	return button
end

function Components.setEnabled(button: TextButton, enabled: boolean, color: Color3?)
	button.Active = enabled
	-- Interactable=false 면 Activated 가 확실히 발생하지 않는다(ID 0 상품 구매창 방지).
	button.Interactable = enabled
	button.AutoButtonColor = enabled
	button.BackgroundColor3 = if enabled then (color or Theme.Accent) else Theme.Disabled
end

export type Panel = {
	frame: Frame,
	content: ScrollingFrame,
	title: TextLabel,
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
}

local openPanel: Panel? = nil

-- 화면 중앙의 모달 패널. 한 번에 하나만 열린다.
function Components.panel(parent: Instance, titleText: string, closeText: string): Panel
	local box = Layout.panel()
	local frame = Components.create("Frame", {
		Name = "Panel",
		AnchorPoint = box.anchor,
		Position = box.position,
		Size = box.size,
		BackgroundColor3 = Theme.Panel,
		Visible = false,
		ZIndex = 10,
		Parent = parent,
	}, {
		Components.corner(),
		Components.create("UISizeConstraint", { MaxSize = box.maxSize }),
		Components.create("UIStroke", { Color = Theme.Accent, Thickness = 2 }),
	})
	local title = Components.label({
		Name = "Title",
		Text = titleText,
		Size = UDim2.new(1, -140, 0, 44),
		Position = UDim2.fromOffset(16, 14),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 11,
		Parent = frame,
	})
	local panel: Panel
	local closeButton = Components.button(closeText, function()
		panel.close()
	end, {
		Size = UDim2.fromOffset(110, Theme.TouchSize),
		Position = UDim2.new(1, -122, 0, 4),
		BackgroundColor3 = Theme.PanelLight,
		ZIndex = 11,
	})
	closeButton.Parent = frame
	local content = Components.create("ScrollingFrame", {
		Name = "Content",
		Position = UDim2.fromOffset(12, Theme.TouchSize + 12),
		Size = UDim2.new(1, -24, 1, -(Theme.TouchSize + 24)),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 8,
		ZIndex = 11,
		Parent = frame,
	}, {
		Components.create("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	panel = {
		frame = frame,
		content = content,
		title = title,
		open = function()
			if openPanel and openPanel ~= panel then
				openPanel.close()
			end
			openPanel = panel
			frame.Visible = true
		end,
		close = function()
			frame.Visible = false
			if openPanel == panel then
				openPanel = nil
			end
		end,
		isOpen = function()
			return frame.Visible
		end,
	}
	return panel
end

function Components.clear(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIGridLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

-- 패널 내용 한 줄 (가로 배치 Frame)
function Components.row(parent: Instance, height: number, order: number): Frame
	return Components.create("Frame", {
		Size = UDim2.new(1, -8, 0, height),
		BackgroundColor3 = Theme.PanelLight,
		LayoutOrder = order,
		ZIndex = 11,
		Parent = parent,
	}, { Components.corner(UDim.new(0, 8)) })
end

return Components
