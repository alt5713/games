--!strict
--[[
	UI 색·글꼴. 결제 관련 버튼은 일반 버튼과 다른 색(PAY)을 쓴다.
	(공통 UI 도우미 Make 와 Toast 는 A 의 파일을 재사용하며, 이 Theme 를 읽는다)
	구역 배지는 색만으로 구분하지 않고 글자도 함께 쓴다(SAFE/WARN + 문구).
]]

return table.freeze({
	FONT = Enum.Font.FredokaOne,
	BG = Color3.fromRGB(20, 22, 46),
	PANEL = Color3.fromRGB(34, 38, 76),
	ROW = Color3.fromRGB(48, 54, 100),
	TEXT = Color3.fromRGB(255, 255, 255),
	SUB = Color3.fromRGB(190, 200, 240),
	ACCENT = Color3.fromRGB(255, 210, 90),
	GOOD = Color3.fromRGB(90, 210, 140),
	BAD = Color3.fromRGB(240, 110, 110),
	BLUE = Color3.fromRGB(90, 160, 255),
	PAY = Color3.fromRGB(190, 110, 255),
	DISABLED = Color3.fromRGB(100, 104, 130),
	-- 버튼 상태(Game/Ui/ButtonState): 모자람 = 주황, 쿨다운 = 회청. 글자도 함께 바뀌어 색만으로 구분하지 않는다
	SHORT = Color3.fromRGB(235, 150, 60),
	COOL = Color3.fromRGB(110, 140, 170),
	CARGO = Color3.fromRGB(255, 190, 110),
	FUEL = Color3.fromRGB(120, 230, 255),
	LASER = Color3.fromRGB(255, 120, 90),
	GAUGE_GREEN = Color3.fromRGB(80, 220, 120),
	SAFE = Color3.fromRGB(90, 210, 140),
	WARN = Color3.fromRGB(255, 200, 80),
	PIRATE = Color3.fromRGB(230, 70, 90),
	RARITY = table.freeze({
		common = Color3.fromRGB(200, 200, 210),
		uncommon = Color3.fromRGB(120, 220, 140),
		rare = Color3.fromRGB(110, 170, 255),
		epic = Color3.fromRGB(200, 120, 255),
		legendary = Color3.fromRGB(255, 200, 70),
	}),
})
