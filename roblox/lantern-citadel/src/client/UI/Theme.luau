--!strict
--[[
	UI 색·글꼴. 결제 관련 버튼은 일반 버튼과 다른 색(PAY)을 쓴다.
	예고 색은 바닥 텔레그래프와 같다: YELLOW = 막기·쳐내기 / RED = 구르기
]]

return table.freeze({
	FONT = Enum.Font.FredokaOne,
	BG = Color3.fromRGB(34, 30, 46),
	PANEL = Color3.fromRGB(52, 46, 70),
	ROW = Color3.fromRGB(70, 62, 94),
	TEXT = Color3.fromRGB(255, 255, 255),
	SUB = Color3.fromRGB(214, 206, 230),
	ACCENT = Color3.fromRGB(255, 205, 110),
	HP = Color3.fromRGB(230, 80, 80),
	STAMINA = Color3.fromRGB(110, 210, 120),
	BOSS = Color3.fromRGB(230, 170, 70),
	GOOD = Color3.fromRGB(90, 200, 130),
	BAD = Color3.fromRGB(235, 100, 100),
	BLUE = Color3.fromRGB(110, 170, 250),
	YELLOW = Color3.fromRGB(255, 214, 70),
	RED = Color3.fromRGB(255, 70, 60),
	PAY = Color3.fromRGB(180, 100, 250),
	DISABLED = Color3.fromRGB(110, 106, 130),
	WARN = Color3.fromRGB(120, 96, 40), -- 버튼 "기력 부족"(노랑 테두리와 함께)
})
