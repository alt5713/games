--!nonstrict
--[[
	화면 읽기 쉬움 검사(품질 Phase 3, 스모크에서 씀). Shared/UI/Readability 의 숫자로 실제 만든 화면을 훑는다.
	  1. ScreenGui 바로 아래 요소는 Scale 기반 크기(가로·세로 Scale > 0)
	  2. 모든 버튼은 가로·세로 MIN_TOUCH 이상(UISizeConstraint.MinSize, 또는 픽셀로 배치한 터치 버튼은 그 크기)
	  3. TextScaled 글자는 UITextSizeConstraint.MinTextSize ≥ MIN_TEXT
	반환: 문제 목록(비면 통과)
]]

local UiAudit = {}

local function minSizeOf(gui)
	for _, child in gui:GetChildren() do
		if child.ClassName == "UISizeConstraint" then
			return child.MinSize
		end
	end
	return nil
end

local function minTextOf(gui)
	for _, child in gui:GetChildren() do
		if child.ClassName == "UITextSizeConstraint" then
			return child.MinTextSize
		end
	end
	return nil
end

function UiAudit.run(screen, Readability)
	local problems = {}
	for _, child in screen:GetChildren() do
		if child:IsA("GuiObject") then
			local size = child.Size
			if size.X.Scale <= 0 or size.Y.Scale <= 0 then
				table.insert(problems, child.Name .. ": top-level size is not Scale-based")
			end
		end
	end
	for _, gui in screen:GetDescendants() do
		if gui.ClassName == "TextButton" then
			local min = minSizeOf(gui)
			local size = gui.Size
			local pixelOk = size.X.Scale == 0
				and size.Y.Scale == 0
				and Readability.touchOk(size.X.Offset, size.Y.Offset)
			local constraintOk = min ~= nil and Readability.touchOk(min.X, min.Y)
			if not (pixelOk or constraintOk) then
				table.insert(problems, gui:GetFullName() .. ": button smaller than " .. Readability.MIN_TOUCH)
			end
		end
		if (gui.ClassName == "TextButton" or gui.ClassName == "TextLabel") and gui.TextScaled then
			local minText = minTextOf(gui)
			if minText == nil or minText < Readability.MIN_TEXT then
				table.insert(
					problems,
					gui:GetFullName() .. ": text can shrink below " .. Readability.MIN_TEXT
				)
			end
		end
	end
	return problems
end

return UiAudit
