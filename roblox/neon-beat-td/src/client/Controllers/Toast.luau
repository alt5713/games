--!strict
-- 화면 상단 알림 (문자열 키 기반 → 언어 전환에 맞춰 표시)

local TweenService = game:GetService("TweenService")

local Make = require(script.Parent.Parent.UI.Make)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local Toast = {}

local container = Make.new("Frame", {
	Name = "Toasts",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 142), -- 가이드 띠(72~136) 아래
	Size = UDim2.new(0.46, 0, 0, 200),
	Parent = Root.gui,
}, {
	Make.new(
		"UIListLayout",
		{ Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }
	),
})

function Toast.show(key: string, args: { [string]: any }?)
	local label = Make.label({
		Text = Store.t(key, args),
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = Color3.fromRGB(30, 26, 60),
		Parent = container,
	})
	Make.corner(8).Parent = label
	task.delay(2.5, function()
		if Store.get("reducedMotion") then
			label:Destroy()
			return
		end
		local tween = TweenService:Create(
			label,
			TweenInfo.new(0.4),
			{ TextTransparency = 1, BackgroundTransparency = 1 }
		)
		tween:Play()
		tween.Completed:Wait()
		label:Destroy()
	end)
	while #container:GetChildren() > 5 do
		local first = container:FindFirstChildOfClass("TextLabel")
		if first then
			first:Destroy()
		else
			break
		end
	end
end

return Toast
