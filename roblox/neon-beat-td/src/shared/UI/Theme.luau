--!strict
-- 네온 테마 색상. 텍스트 대비 4.5:1 이상을 목표로 어두운 배경 + 밝은 글자 조합만 사용.
-- 상태 표시는 색만으로 구분하지 않고 아이콘/문구를 함께 쓴다 (색각 이상 배려).

local Theme = {
	background = Color3.fromRGB(14, 12, 28),
	panel = Color3.fromRGB(28, 24, 52),
	panelLight = Color3.fromRGB(44, 38, 80),
	text = Color3.fromRGB(245, 245, 255),
	textDim = Color3.fromRGB(190, 186, 220),
	accent = Color3.fromRGB(255, 70, 200),
	accent2 = Color3.fromRGB(70, 220, 255),
	good = Color3.fromRGB(80, 230, 140),
	bad = Color3.fromRGB(255, 90, 90),
	gold = Color3.fromRGB(255, 210, 80),
	rarity = {
		common = Color3.fromRGB(200, 200, 215),
		rare = Color3.fromRGB(90, 170, 255),
		epic = Color3.fromRGB(200, 120, 255),
		legendary = Color3.fromRGB(255, 200, 60),
	} :: { [string]: Color3 },
	corner = 10,
}

-- 상대 휘도 대비 (WCAG). 테스트에서 텍스트/배경 대비 검증용.
local function channel(c: number): number
	return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end
function Theme.luminance(c: Color3): number
	return 0.2126 * channel(c.R) + 0.7152 * channel(c.G) + 0.0722 * channel(c.B)
end
function Theme.contrast(a: Color3, b: Color3): number
	local la, lb = Theme.luminance(a), Theme.luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

return Theme
