--[[
	별길 달리기 화면(HUD) 만들기. 만들기(create)와 연결(bind)을 나눠서, 만들기는 Lune 스모크 테스트에서도 돈다.

	배치(휴대폰 조이스틱·점프 버튼이 있는 아래 모서리는 비워 둔다)
	  위 가운데 : 구역 진행 막대(구역 아이콘 3개 + 스테이지 칸 24개 + 지금 위치 점), 스테이지 이름, 다음 목표
	  위 왼쪽   : 타이머(전체·구역), 최고 기록
	  위 오른쪽 : 소리 켜기/끄기 버튼
	  가운데    : 알림, 클리어 결과 화면(걸린 시간·떨어진 횟수·구역 기록·다시 하기)
	  아래 가운데: 처음 조작법 안내(휴대폰은 조금 위로)
	모든 덩어리는 오프셋 크기 + UIScale(화면 크기에 맞춤) + 안전 영역(ScreenInsets) 안.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local Records = require(Shared:WaitForChild("Records"))
local Theme = require(Shared:WaitForChild("Theme"))

local Hud = {}

local PANEL = Color3.fromRGB(38, 32, 82)
local GOLD = Color3.fromRGB(255, 220, 110)
local DIM = Color3.fromRGB(80, 72, 130)
local TOTAL = Course.STAGE_COUNT
local PER_ZONE = Course.STAGES_PER_ZONE

local function rgb(c): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function corner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: GuiObject, color: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 2
	s.Transparency = 0.3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.5
	l.TextScaled = true
	local maxSize = props.MaxTextSize or 20
	props.MaxTextSize = nil
	for key, value in props do
		(l :: any)[key] = value
	end
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = maxSize
	c.MinTextSize = 9
	c.Parent = l
	return l
end

local function button(props: { [string]: any }): TextButton
	local b = Instance.new("TextButton")
	b.Font = Enum.Font.GothamBlack
	b.TextColor3 = Color3.fromRGB(60, 40, 0)
	b.BackgroundColor3 = Color3.fromRGB(255, 205, 80)
	b.AutoButtonColor = true
	b.TextScaled = true
	for key, value in props do
		(b :: any)[key] = value
	end
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 22
	c.MinTextSize = 10
	c.Parent = b
	corner(b, 12)
	return b
end

local function frame(props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	return f
end

-- opts: { touch = bool }
function Hud.create(parent: Instance, opts)
	opts = opts or {}
	local touch = opts.touch == true
	local hud = { scales = {} }

	local gui = Instance.new("ScreenGui")
	gui.Name = "StarRunHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	end)
	hud.gui = gui

	local function scaled(obj: GuiObject)
		local s = Instance.new("UIScale")
		s.Parent = obj
		table.insert(hud.scales, s)
		return s
	end

	-- 위 가운데: 진행 막대
	local top = frame({
		Name = "Progress",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(440, 92),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		Parent = gui,
	})
	corner(top, 14)
	stroke(top, GOLD)
	scaled(top)
	hud.stageLabel = label({
		Name = "Stage",
		Size = UDim2.new(1, -20, 0, 28),
		Position = UDim2.fromOffset(10, 4),
		MaxTextSize = 22,
		Font = Enum.Font.GothamBlack,
		Parent = top,
	})
	local track = frame({
		Name = "Track",
		Position = UDim2.fromOffset(24, 40),
		Size = UDim2.fromOffset(392, 16),
		BackgroundTransparency = 1,
		Parent = top,
	})
	hud.zoneFills = {}
	hud.zoneIcons = {}
	hud.ticks = {}
	local segW = 392 / Course.ZONE_COUNT
	for z = 1, Course.ZONE_COUNT do
		local theme = Theme.zone(z)
		local seg = frame({
			Name = "Zone" .. z,
			Position = UDim2.fromOffset((z - 1) * segW + 14, 3),
			Size = UDim2.fromOffset(segW - 20, 10),
			BackgroundColor3 = DIM,
			Parent = track,
		})
		corner(seg, 5)
		local fill = frame({
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = rgb(theme.checkpoint),
			Parent = seg,
		})
		corner(fill, 5)
		hud.zoneFills[z] = fill
		for i = 1, PER_ZONE - 1 do
			local tick = frame({
				Name = "Tick",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(i / PER_ZONE, 0, 0, 0),
				Size = UDim2.new(0, 2, 1, 0),
				BackgroundColor3 = PANEL,
				BackgroundTransparency = 0.3,
				ZIndex = 3,
				Parent = seg,
			})
			table.insert(hud.ticks, tick)
		end
		local icon = frame({
			Name = "ZoneIcon" .. z,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset((z - 1) * segW + 8, 8),
			Size = UDim2.fromOffset(24, 24),
			BackgroundColor3 = DIM,
			ZIndex = 4,
			Parent = track,
		})
		corner(icon, 12)
		stroke(icon, rgb(theme.checkpoint), 2)
		label({
			Size = UDim2.fromScale(1, 1),
			Text = tostring(z),
			Font = Enum.Font.GothamBlack,
			MaxTextSize = 16,
			ZIndex = 5,
			Parent = icon,
		})
		hud.zoneIcons[z] = icon
	end
	local goalFlag = frame({
		Name = "Goal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, 2, 0, 8),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = GOLD,
		Rotation = 45,
		ZIndex = 4,
		Parent = track,
	})
	corner(goalFlag, 3)
	hud.dot = frame({
		Name = "You",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 6,
		Parent = track,
	})
	corner(hud.dot, 6)
	hud.goalLabel = label({
		Name = "Next",
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.fromOffset(10, 64),
		MaxTextSize = 17,
		TextColor3 = GOLD,
		Parent = top,
	})

	-- 위 왼쪽: 타이머
	local timer = frame({
		Name = "Timer",
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.fromOffset(176, 92),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		Parent = gui,
	})
	corner(timer, 14)
	stroke(timer, GOLD)
	scaled(timer)
	hud.totalLabel = label({
		Name = "Total",
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 36),
		MaxTextSize = 30,
		Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0:00.00",
		Parent = timer,
	})
	hud.zoneLabel = label({
		Name = "Zone",
		Position = UDim2.fromOffset(10, 42),
		Size = UDim2.new(1, -20, 0, 20),
		MaxTextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "구역 --:--",
		Parent = timer,
	})
	hud.bestLabel = label({
		Name = "Best",
		Position = UDim2.fromOffset(10, 64),
		Size = UDim2.new(1, -20, 0, 20),
		MaxTextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = GOLD,
		Text = "최고 --:--",
		Parent = timer,
	})

	-- 위 오른쪽: 소리 버튼
	hud.soundButton = button({
		Name = "SoundButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
		Size = UDim2.fromOffset(112, 44),
		Text = "소리 켬",
		Parent = gui,
	})
	scaled(hud.soundButton)

	-- 방향 화살표 + 거리
	local nav = frame({
		Name = "StarRunNav",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 104),
		Size = UDim2.fromOffset(180, 86),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	scaled(nav)
	hud.nav = nav
	hud.arrow = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(58, 58),
		Text = "▲",
		MaxTextSize = 54,
		TextColor3 = GOLD,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = Color3.fromRGB(70, 40, 0),
		Parent = nav,
	})
	hud.distanceLabel = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 60),
		Size = UDim2.new(1, 0, 0, 24),
		MaxTextSize = 17,
		TextStrokeTransparency = 0.2,
		Parent = nav,
	})

	-- 가운데 알림
	hud.toast = label({
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(560, 56),
		MaxTextSize = 38,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 232, 120),
		TextStrokeTransparency = 1,
		TextTransparency = 1,
		TextStrokeColor3 = Color3.fromRGB(70, 40, 0),
		Parent = gui,
	})
	hud.toastScale = scaled(hud.toast)

	-- 아래: 처음 조작법 안내
	local tutorial = frame({
		Name = "Tutorial",
		AnchorPoint = Vector2.new(0.5, 1),
		-- 휴대폰: 조이스틱·점프 버튼(아래 모서리)과 겹치지 않게 조금 위로
		Position = if touch then UDim2.new(0.5, 0, 1, -120) else UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(400, 132),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.12,
		Parent = gui,
	})
	corner(tutorial, 16)
	stroke(tutorial, GOLD)
	scaled(tutorial)
	hud.tutorial = tutorial
	label({
		Size = UDim2.new(1, -24, 0, 74),
		Position = UDim2.fromOffset(12, 6),
		Text = if touch
			then "왼쪽 조이스틱: 이동 · 오른쪽 버튼: 점프\n화면을 끌면 카메라가 돌아요\n떨어져도 마지막 체크포인트에서 다시 시작!"
			else "WASD: 이동 · 스페이스바: 점프\n마우스 오른쪽 끌기: 카메라 · 휠: 확대/축소\n떨어져도 마지막 체크포인트에서 다시 시작!",
		TextWrapped = true,
		MaxTextSize = 17,
		LineHeight = 1.1,
		Parent = tutorial,
	})
	hud.okButton = button({
		Name = "OkButton",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.fromOffset(150, 42),
		Text = "알겠어요!",
		Parent = tutorial,
	})

	-- 가운데: 클리어 결과 화면
	local result = frame({
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(420, 330),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 10,
		Parent = gui,
	})
	corner(result, 18)
	stroke(result, GOLD, 3)
	scaled(result)
	hud.result = result
	label({
		Name = "Title",
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.new(1, -40, 0, 44),
		Text = "★ 모두 클리어! ★",
		Font = Enum.Font.GothamBlack,
		MaxTextSize = 34,
		TextColor3 = GOLD,
		ZIndex = 11,
		Parent = result,
	})
	local function row(name: string, y: number, caption: string)
		label({
			Position = UDim2.fromOffset(28, y),
			Size = UDim2.fromOffset(150, 30),
			Text = caption,
			MaxTextSize = 20,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 11,
			Parent = result,
		})
		return label({
			Name = name,
			Position = UDim2.fromOffset(180, y),
			Size = UDim2.fromOffset(212, 30),
			MaxTextSize = 22,
			Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 11,
			Parent = result,
		})
	end
	hud.resultTime = row("Time", 70, "걸린 시간")
	hud.resultFalls = row("Falls", 106, "떨어진 횟수")
	hud.resultZones = row("Zones", 142, "구역 기록")
	hud.resultBest = row("BestTime", 178, "최고 기록")
	hud.resultNote = label({
		Name = "Note",
		Position = UDim2.fromOffset(20, 214),
		Size = UDim2.new(1, -40, 0, 26),
		MaxTextSize = 18,
		TextColor3 = Color3.fromRGB(150, 255, 190),
		ZIndex = 11,
		Parent = result,
	})
	hud.restartButton = button({
		Name = "RestartButton",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, -84, 1, -18),
		Size = UDim2.fromOffset(156, 48),
		Text = "다시 하기",
		ZIndex = 11,
		Parent = result,
	})
	hud.closeButton = button({
		Name = "CloseButton",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 84, 1, -18),
		Size = UDim2.fromOffset(156, 48),
		Text = "닫기",
		BackgroundColor3 = Color3.fromRGB(200, 196, 240),
		ZIndex = 11,
		Parent = result,
	})

	gui.Parent = parent

	-- ===== 바꾸기 함수들(이벤트 없이 속성만 바꾼다) =====

	-- 진행: 지금 체크포인트 번호
	function hud.setProgress(index: number, best: number)
		local nextIndex = math.min(index + 1, TOTAL)
		local zone = Course.ZONES[Course.zoneOf(nextIndex)]
		for z = 1, Course.ZONE_COUNT do
			local first = (z - 1) * PER_ZONE
			local inZone = math.clamp(index - first, 0, PER_ZONE)
			hud.zoneFills[z].Size = UDim2.fromScale(inZone / PER_ZONE, 1)
			local done = index >= z * PER_ZONE
			local here = Course.zoneOf(nextIndex) == z and index < TOTAL
			hud.zoneIcons[z].BackgroundColor3 = if done then rgb(Theme.zone(z).checkpoint) elseif here then Color3.fromRGB(120, 108, 200) else DIM
		end
		-- 지금 위치 점: 구역 막대 안 비율
		local z = math.clamp(Course.zoneOf(math.max(index, 1)), 1, Course.ZONE_COUNT)
		if index > 0 and index % PER_ZONE == 0 and index < TOTAL then
			z = index // PER_ZONE + 1
		end
		local inZone = math.clamp(index - (z - 1) * PER_ZONE, 0, PER_ZONE)
		local x = (z - 1) * segW + 14 + (segW - 20) * inZone / PER_ZONE
		hud.dot.Position = UDim2.fromOffset(x, 8)
		if index >= TOTAL then
			hud.stageLabel.Text = "★ 모든 구역 클리어! ★"
			hud.goalLabel.Text = "파란 발판을 밟으면 광장으로 돌아가요"
		else
			hud.stageLabel.Text = string.format("%d구역 %s · 스테이지 %d / %d", zone.id, zone.name, nextIndex, TOTAL)
			hud.goalLabel.Text = if index == 0 and best >= TOTAL
				then string.format("다시 도전! ▶ %s", Course.stageName(1))
				elseif index == 0 then string.format("화살표를 따라가요 ▶ %s", Course.stageName(1))
				else string.format("다음 ▶ 체크포인트 %d · %s", nextIndex, Course.stageName(nextIndex))
		end
	end

	-- 타이머: total·zone 은 초(nil = 아직), best 는 초(0 = 없음)
	function hud.setTimer(total: number?, zone: number?, best: number?)
		hud.totalLabel.Text = if total then Records.format(total) else "0:00.00"
		hud.zoneLabel.Text = "구역 " .. (if zone then Records.format(zone) else "--:--")
		hud.bestLabel.Text = "최고 " .. (if best and best > 0 then Records.format(best) else "--:--")
	end

	function hud.setSound(on: boolean)
		hud.soundButton.Text = if on then "소리 켬" else "소리 끔"
		hud.soundButton.BackgroundColor3 = if on then Color3.fromRGB(255, 205, 80) else Color3.fromRGB(170, 164, 200)
	end

	-- r = { time, falls, zones = {..}, best, newBest, valid }
	function hud.showResult(r)
		hud.resultTime.Text = Records.format(r.time)
		hud.resultFalls.Text = string.format("%d번", r.falls or 0)
		local parts = {}
		for z = 1, Course.ZONE_COUNT do
			local t = r.zones and r.zones[z]
			table.insert(parts, if t and t > 0 then Records.format(t) else "--")
		end
		hud.resultZones.Text = table.concat(parts, " · ")
		hud.resultBest.Text = if r.best and r.best > 0 then Records.format(r.best) else "--:--"
		hud.resultNote.Text = if not r.valid
			then "이어 한 기록은 최고 기록에 안 들어가요"
			elseif r.newBest then "★ 새 최고 기록! ★"
			elseif (r.falls or 0) == 0 then "한 번도 안 떨어졌어요!"
			else "다음엔 더 빨리 갈 수 있어요!"
		hud.result.Visible = true
	end

	function hud.hideResult()
		hud.result.Visible = false
	end

	function hud.setNav(visible: boolean, rotation: number?, text: string?, below: boolean?)
		nav.Visible = visible
		if visible then
			hud.arrow.Text = if below then "▼" else "▲"
			hud.arrow.Rotation = if below then 0 else (rotation or 0)
			hud.distanceLabel.Text = text or ""
		end
	end

	-- 화면 크기에 맞춰 줄이기
	function hud.updateScale(viewport: Vector2)
		local k = math.clamp(math.min(viewport.X / 760, viewport.Y / 560), 0.6, 1.15)
		for _, s in hud.scales do
			s.Scale = k
		end
		nav.Position = UDim2.new(0.5, 0, 0, math.floor(8 + 98 * k))
		return k
	end

	hud.setProgress(0, 0)
	hud.setTimer(nil, nil, 0)
	hud.setSound(true)
	return hud
end

--[[
	버튼·트윈 연결(Roblox 에서만). handlers = { onRestart, onSound, onTutorialDone, tween = TweenService }
]]
function Hud.bind(hud, handlers)
	local TweenService = handlers.tween
	local toastToken = 0
	function hud.showToast(text: string, seconds: number)
		toastToken += 1
		local token = toastToken
		hud.toast.Text = text
		hud.toast.TextTransparency = 0
		hud.toast.TextStrokeTransparency = 0
		local pop = hud.toastScale
		local base = hud.scales[1] and hud.scales[1].Scale or 1
		pop.Scale = base * 0.8
		TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = base }):Play()
		task.delay(seconds, function()
			if token ~= toastToken then
				return
			end
			TweenService:Create(hud.toast, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
	end

	local tutorialDone = false
	function hud.closeTutorial()
		if tutorialDone then
			return
		end
		tutorialDone = true
		TweenService:Create(hud.tutorial, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
		task.delay(0.2, function()
			hud.tutorial.Visible = false
		end)
		if handlers.onTutorialDone then
			handlers.onTutorialDone()
		end
	end
	hud.okButton.Activated:Connect(hud.closeTutorial)
	hud.restartButton.Activated:Connect(function()
		hud.hideResult()
		if handlers.onRestart then
			handlers.onRestart()
		end
	end)
	hud.closeButton.Activated:Connect(hud.hideResult)
	hud.soundButton.Activated:Connect(function()
		if handlers.onSound then
			handlers.onSound()
		end
	end)
end

return Hud
