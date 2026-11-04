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
	Make.new("UIListLayout", {
		Padding = UDim.new(0, 6),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

-- 라벨 풀: 최대 5개를 돌려 쓴다 (알림이 몰려도 인스턴스를 새로 만들지 않음)
local POOL = 5
local labels: { TextLabel } = {}
local tokens: { [TextLabel]: number } = {}
local order = 0
local nextIndex = 1

local function labelAt(i: number): TextLabel
	local existing = labels[i]
	if existing then
		return existing
	end
	local label = Make.label({
		Name = "Toast" .. i,
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = Color3.fromRGB(30, 26, 60),
		Visible = false,
		Parent = container,
	})
	Make.corner(8).Parent = label
	labels[i] = label
	return label
end

function Toast.show(key: string, args: { [string]: any }?)
	local label = labelAt(nextIndex)
	nextIndex = nextIndex % POOL + 1
	order += 1
	local token = order
	tokens[label] = token
	label.LayoutOrder = token
	label.Text = Store.t(key, args)
	label.TextTransparency = 0
	label.BackgroundTransparency = 0.15
	label.Visible = true
	task.delay(2.5, function()
		if tokens[label] ~= token then
			return -- 그 사이 다른 알림이 이 라벨을 재사용
		end
		if Store.get("reducedMotion") then
			label.Visible = false
			return
		end
		local tween = TweenService:Create(
			label,
			TweenInfo.new(0.4),
			{ TextTransparency = 1, BackgroundTransparency = 1 }
		)
		tween:Play()
		tween.Completed:Wait()
		if tokens[label] == token then
			label.Visible = false
		end
	end)
end

function Toast.count(): number
	return #labels
end

return Toast
