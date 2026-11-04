--!strict
--[[
	UI 규칙(모바일 가독성) — 클라이언트 UI 와 스모크 검사(tests/smoke.luau)가 같이 쓴다.
	  - 터치로 누르는 것은 한 변 MIN_TOUCH(48px) 이상
	  - 글자는 MIN_TEXT(14px) 아래로 줄어들지 않는다(TextScaled + UITextSizeConstraint.MinTextSize)
	  - 창·패널은 Scale(화면 비율) 크기 + UISizeConstraint(최소·최대 px)로 만든다 → 작은 폰·큰 모니터 모두
]]

local UiRules = {}

UiRules.MIN_TOUCH = 48
UiRules.MIN_TEXT = 14
UiRules.MAX_TEXT = 28
UiRules.MAX_BUTTON_TEXT = 26

-- 이 크기의 버튼이 터치 기준을 넘는지(px)
function UiRules.touchOk(width: number, height: number): boolean
	return width >= UiRules.MIN_TOUCH and height >= UiRules.MIN_TOUCH
end

-- Scale 크기 + 최소 px → 실제 px (스모크·레이아웃 계산용)
function UiRules.resolve(
	scale: number,
	offset: number,
	parentPx: number,
	minPx: number?,
	maxPx: number?
): number
	local px = scale * parentPx + offset
	if minPx then
		px = math.max(px, minPx)
	end
	if maxPx then
		px = math.min(px, maxPx)
	end
	return px
end

return table.freeze(UiRules)
