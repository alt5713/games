--!strict
--[[
	UI 색·글꼴. 결제 관련 버튼은 일반 버튼과 다른 색(PAY)을 쓴다.
]]

return table.freeze({
	FONT = Enum.Font.FredokaOne,
	BG = Color3.fromRGB(24, 26, 52),
	PANEL = Color3.fromRGB(36, 40, 78),
	ROW = Color3.fromRGB(50, 56, 104),
	TEXT = Color3.fromRGB(255, 255, 255),
	SUB = Color3.fromRGB(190, 200, 240),
	ACCENT = Color3.fromRGB(255, 210, 90),
	GOOD = Color3.fromRGB(90, 210, 140),
	BAD = Color3.fromRGB(240, 110, 110),
	BLUE = Color3.fromRGB(90, 160, 255),
	PAY = Color3.fromRGB(190, 110, 255),
	DISABLED = Color3.fromRGB(100, 104, 130),
	SHORT = Color3.fromRGB(235, 150, 60), -- 크레딧 부족(주황): 회색 "못 함"과 구분
	COOL = Color3.fromRGB(110, 130, 170), -- 방금 눌러서 잠깐 대기
	TANK = Color3.fromRGB(120, 230, 255),
	SAFE = Color3.fromRGB(90, 210, 140),
})
