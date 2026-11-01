--!strict
--[[
	짧은 알림(토스트). 같은 문구가 이어지면 하나로 합친다.
]]

local TweenService = game:GetService("TweenService")

local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)

local Toast = {}

local container: Frame
local lastText = ""
local lastAt = 0

function Toast.mount(screen: ScreenGui)
	container = Make.new("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 142), -- 튜토리얼 띠·온보딩 안내 아래
		Size = UDim2.fromScale(0.6, 0.32),
		Parent = screen,
	}, { Make.list(6) })
	Make.constrain(container, 280, 160, 760, 260)
end

function Toast.show(text: string, color: Color3?)
	local now = os.clock()
	if text == lastText and now - lastAt < 1.5 then
		return
	end
	lastText, lastAt = text, now
	local label = Make.label(text, {
		BackgroundTransparency = 0.15,
		BackgroundColor3 = color or Theme.PANEL,
		Size = UDim2.new(1, 0, 0, 40),
		Parent = container,
	})
	Make.corner(14).Parent = label
	Make.padding(6).Parent = label
	task.delay(2.6, function()
		local tween = TweenService:Create(
			label,
			TweenInfo.new(0.4),
			{ BackgroundTransparency = 1, TextTransparency = 1 }
		)
		tween:Play()
		tween.Completed:Wait()
		label:Destroy()
	end)
	local children = container:GetChildren()
	local labels = 0
	for _, child in children do
		if child:IsA("TextLabel") then
			labels += 1
		end
	end
	if labels > 4 then
		for _, child in children do
			if child:IsA("TextLabel") and child ~= label then
				child:Destroy()
				break
			end
		end
	end
end

return Toast
