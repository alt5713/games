--!strict
-- 인스턴스 생성 헬퍼: Make("TextButton", { Text = "x" }, { child1, child2 })

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
	local label =
		Make("TextLabel", p, { Make("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = 12 }) })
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
	return Make("TextButton", p, {
		M.corner() :: any,
		M.padding(6),
		Make("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 12 }),
		Make(
			"UIStroke",
			{ Color = Theme.accent2, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
		),
	})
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
