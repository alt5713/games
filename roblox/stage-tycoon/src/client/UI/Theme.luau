--!strict
-- 색·글꼴·크기. 대비가 높은 색 조합을 쓰고, 색만으로 정보를 전달하지 않는다(항상 글자 병기).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TouchTarget = require(ReplicatedStorage.Shared.UI.TouchTarget)

local Theme = {}

Theme.Font = Enum.Font.GothamBold
Theme.FontBody = Enum.Font.Gotham

Theme.Background = Color3.fromRGB(28, 24, 44)
Theme.Panel = Color3.fromRGB(44, 38, 68)
Theme.PanelLight = Color3.fromRGB(62, 54, 94)
Theme.Text = Color3.fromRGB(255, 255, 255)
Theme.TextDim = Color3.fromRGB(205, 200, 225)
Theme.Accent = Color3.fromRGB(255, 120, 190)
Theme.Good = Color3.fromRGB(80, 210, 120)
Theme.Warn = Color3.fromRGB(255, 190, 70)
Theme.Disabled = Color3.fromRGB(100, 96, 120)

Theme.RarityColor = {
	common = Color3.fromRGB(200, 200, 210),
	rare = Color3.fromRGB(90, 170, 255),
	epic = Color3.fromRGB(190, 110, 255),
	legendary = Color3.fromRGB(255, 200, 60),
}

-- 터치 대상 최소 크기(px, UIScale 적용 전). 0.75 배율에서도 48px 이상 (UI/TouchTarget)
Theme.TouchSize = TouchTarget.SIZE
Theme.Corner = UDim.new(0, 12)

return Theme
