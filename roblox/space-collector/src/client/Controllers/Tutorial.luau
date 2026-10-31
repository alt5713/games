--!strict
--[[
	첫 5분 튜토리얼 3단계 안내(화면 쪽). 진행 판정은 서버(StepFlow)가 하고, 여기서는
	  - 시작 화면의 큰 "출발" 버튼
	  - 지금 단계의 목표를 가리키는 표시(가까운 별가루 / 정거장 패드)
	  - ★ 첫 3분 코치: 짧은 한 문장 말풍선 + 누를 버튼을 가리키는 화살표 + 버튼 테두리 강조
	    (무엇을 가리킬지는 Game/Ui/Onboarding 이 정한다 — 순수 모듈, Onboarding.spec)
	  - 건너뛰기 버튼
	만 보여 준다. 워프 게이트 가까이 가면 성계 지도를 연다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(script.Parent.Effects)
local Flight = require(script.Parent.Flight)
local Hud = require(script.Parent.Hud)
local Layout = require(script.Parent.Parent.UI.Layout)
local Locale = require(script.Parent.Parent.UI.Locale)
local Make = require(script.Parent.Parent.UI.Make)
local Menus = require(script.Parent.Menus)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)
local Toast = require(script.Parent.Toast)

local Game = ReplicatedStorage.Shared.Game
local Onboarding = require(Game.Ui.Onboarding)
local Strings = require(Game.Locale.Strings)
local Suction = require(script.Parent.Suction)

local Tutorial = {}

local player = Players.LocalPlayer
local launch: TextButton
local skip: TextButton
local notice: TextLabel
local marker: BillboardGui
local highlight: Highlight
local wasDone: boolean? = nil
local dailyShown = false
local lastGateOpen = 0
local coach: Frame
local coachText: TextLabel
local arrow: TextLabel
local current: Onboarding.Hint? = nil
local focusGui: GuiObject? = nil
local focusStroke: { stroke: UIStroke, color: Color3, thickness: number }? = nil
local progressKey = ""
local progressAt = os.clock()
local joinedAt = os.clock()

function Tutorial.mount(screen: ScreenGui)
	launch = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.launch"), Theme.ACCENT, function()
			Effects.play("launch", nil, {})
			Net.send("TutorialEvent", "launch")
		end, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(260, 90),
			TextColor3 = Color3.fromRGB(60, 40, 0),
			Visible = false,
			Parent = screen,
		})),
		"ui.launch"
	)
	-- 첫 화면 아래 고지(팬메이드 오리지널). 출발 버튼과 함께만 보인다
	notice = Locale.bind(
		Layout.scaled(Make.label("", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.99),
			Size = UDim2.new(0.8, 0, 0, 22),
			TextColor3 = Theme.SUB,
			Visible = false,
			Parent = screen,
		})),
		"ui.notice"
	)
	skip = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.skip_tutorial"), Theme.ROW, function()
			Net.send("SkipTutorial")
		end, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.8),
			Size = UDim2.fromOffset(220, Layout.BUTTON),
			Visible = false,
			Parent = screen,
		})),
		"ui.skip_tutorial"
	)
	-- 코치 말풍선(지금 할 일 한 줄) — 목표 줄 아래, 화면 비율 위치
	coach = Layout.scaled(Make.new("Frame", {
		Name = "Coach",
		BackgroundColor3 = Theme.ACCENT,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(300, 50),
		Visible = false,
		Parent = screen,
	}, { Make.corner(16), Make.stroke(Color3.new(1, 1, 1), 3), Make.padding(6) }))
	coachText = Make.label("", {
		Size = UDim2.fromScale(1, 1),
		TextColor3 = Color3.fromRGB(60, 40, 0),
		Parent = coach,
	})
	-- 누를 버튼을 가리키는 화살표(화면 맨 위 층, 위치는 매 프레임 버튼 옆으로)
	arrow = Make.label(Onboarding.ARROW_GLYPH.down, {
		Name = "CoachArrow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		TextColor3 = Theme.ACCENT,
		TextStrokeTransparency = 0,
		ZIndex = 40,
		Visible = false,
		Parent = screen,
	})
	marker = Make.new("BillboardGui", {
		Name = "TutorialMarker",
		Size = UDim2.fromOffset(90, 50),
		StudsOffset = Vector3.new(0, 4, 0),
		AlwaysOnTop = true,
		Enabled = false,
	}, {
		Make.label("▼", { Size = UDim2.fromScale(1, 1), TextColor3 = Theme.ACCENT }),
	})
	marker.Parent = player:WaitForChild("PlayerGui")
	highlight = Instance.new("Highlight")
	highlight.FillColor = Theme.ACCENT
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.5
	highlight.Enabled = false
	highlight.Parent = player:WaitForChild("PlayerGui")
end

local function nearestItem(state: any): BasePart?
	local ship = Flight.myShip()
	local folder = workspace:FindFirstChild("Collectibles")
	local zoneFolder = folder and folder:FindFirstChild(state.zone)
	if ship == nil or ship.PrimaryPart == nil or zoneFolder == nil then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = math.huge
	local wantTier = if state.tutorial.stepId == "big_item" then 2 else 1
	for _, child in zoneFolder:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Tier") == wantTier then
			local d = (child.Position - (ship.PrimaryPart :: BasePart).Position).Magnitude
			if d < bestDist then
				best, bestDist = child, d
			end
		end
	end
	return best
end

local function pad(state: any): BasePart?
	local world = workspace:FindFirstChild("World")
	local zone = world and world:FindFirstChild(state.zone)
	return zone and zone:FindFirstChild("Pad") :: BasePart?
end

-- Onboarding 의 focus 이름 → 실제 GUI
local function focusFor(name: string): GuiObject?
	if name == "launch" then
		return launch
	elseif name == "suck" or name == "sell" then
		return Hud.element(name)
	elseif name == "row_power" then
		return Menus.buttonFor("upgrade_power")
	elseif name:sub(1, 5) == "menu_" then
		return Hud.menuButton(name:sub(6))
	end
	return nil
end

-- 강조할 버튼이 바뀌면 이전 버튼의 테두리를 되돌리고 새 버튼 테두리를 굵은 노란색으로
local function setFocus(gui: GuiObject?)
	if gui == focusGui then
		return
	end
	if focusStroke and focusStroke.stroke.Parent then
		focusStroke.stroke.Color = focusStroke.color
		focusStroke.stroke.Thickness = focusStroke.thickness
	end
	focusStroke = nil
	focusGui = gui
	if gui then
		local stroke = gui:FindFirstChildOfClass("UIStroke")
		if stroke then
			focusStroke = { stroke = stroke, color = stroke.Color, thickness = stroke.Thickness }
		end
	end
end

-- 매 프레임: 화살표를 버튼 옆에서 통통 튀게, 테두리는 숨 쉬듯 굵어졌다 가늘어졌다
local function animate()
	local hint = current
	local gui = focusGui
	if hint == nil or gui == nil or gui.Parent == nil or not gui.Visible then
		arrow.Visible = false
		return
	end
	local speed = if hint.nudge then 9 else 5
	local wave = math.sin(os.clock() * speed)
	if focusStroke then
		focusStroke.stroke.Color = Theme.ACCENT
		focusStroke.stroke.Thickness = 3 + 2 * (wave + 1) * (if hint.nudge then 1.5 else 1)
	end
	local ok, at, size = pcall(function()
		return gui.AbsolutePosition, gui.AbsoluteSize
	end)
	if not ok or size.X <= 0 then
		arrow.Visible = false
		return
	end
	local bounce = 6 + 6 * wave
	local center = at + size / 2
	local x, y = center.X, center.Y
	if hint.arrow == "left" then
		x = at.X + size.X + 26 + bounce -- 버튼 오른쪽에서 왼쪽(버튼)을 가리킴
	elseif hint.arrow == "right" then
		x = at.X - 26 - bounce
	elseif hint.arrow == "down" then
		y = at.Y - 26 - bounce
	else
		y = at.Y + size.Y + 26 + bounce
	end
	arrow.Text = Onboarding.ARROW_GLYPH[hint.arrow]
	arrow.Position = UDim2.fromOffset(x, y)
	arrow.Size = if hint.nudge then UDim2.fromOffset(56, 56) else UDim2.fromOffset(44, 44)
	arrow.Visible = true
end

local function update()
	local state = Store.state
	if state == nil then
		return
	end
	local tut = state.tutorial
	if wasDone == false and tut.done then
		Toast.show(Strings.get("tut.done"), Theme.GOOD)
	end
	-- 출석 보상 창: 튜토리얼을 마친 아이에게만, 접속(또는 수료) 직후 한 번 자동으로 연다
	-- 하루 이상 지나 다시 왔으면(Retention.welcome) 출석 창 대신 복귀 안내 창(출석 받기 버튼 포함)
	local justFinished = wasDone == false and tut.done
	local justJoined = wasDone == nil and tut.done
	if justJoined and state.welcome ~= nil and not dailyShown then
		dailyShown = true
		task.delay(1, function()
			if not Menus.isOpen("welcome") then
				Menus.open("welcome")
			end
		end)
	elseif (justFinished or justJoined) and state.daily.canClaim and not dailyShown then
		dailyShown = true
		task.delay(if justFinished then 2.5 else 1, function()
			if not Menus.isOpen("daily") then
				Menus.open("daily")
			end
		end)
	end
	wasDone = tut.done
	launch.Visible = not tut.done and tut.stepId == "launch"
	notice.Visible = launch.Visible
	skip.Visible = not tut.done

	local target: Instance? = nil
	if not tut.done then
		if tut.stepId == "first_suck" or tut.stepId == "fill_tank" or tut.stepId == "big_item" then
			target = nearestItem(state)
		elseif tut.stepId == "sell" then
			target = pad(state)
		end
	end
	marker.Adornee = target :: any
	marker.Enabled = target ~= nil
	highlight.Adornee = target :: any
	highlight.Enabled = target ~= nil

	-- 첫 3분 코치: 한 문장 + 화살표 + 버튼 테두리
	local key = tostring(tut.stepId) .. ":" .. tostring(tut.progress)
	if key ~= progressKey then
		progressKey = key
		progressAt = os.clock()
	end
	local hasClaim = state.daily.canClaim or state.playtime.canClaim
	for _, quest in state.quests do
		if not quest.claimed and quest.progress >= quest.target then
			hasClaim = true
		end
	end
	current = Onboarding.hint({
		tutorial = tut,
		cargoFull = state.cargo.used >= state.cargo.capacity,
		atSellPad = state.atSellPad ~= nil,
		sucking = Suction.isOn(),
		openMenu = Menus.currentName(),
		idleSeconds = os.clock() - progressAt,
		sinceJoin = os.clock() - joinedAt,
		hasClaim = hasClaim,
	})
	local hint = current
	coach.Visible = hint ~= nil and not launch.Visible
	if hint then
		coachText.Text = Strings.get(hint.hintKey)
	end
	setFocus(if hint and hint.focus then focusFor(hint.focus) else nil)
end

local function checkGate()
	local state = Store.state
	local ship = Flight.myShip()
	if state == nil or ship == nil or ship.PrimaryPart == nil then
		return
	end
	local world = workspace:FindFirstChild("World")
	local zone = world and world:FindFirstChild(state.zone)
	local gate = zone and zone:FindFirstChild("Gate") :: Model?
	if gate == nil or gate.PrimaryPart == nil then
		return
	end
	local d = ((gate.PrimaryPart :: BasePart).Position - (ship.PrimaryPart :: BasePart).Position).Magnitude
	if d < 16 and os.clock() - lastGateOpen > 6 and not Menus.isOpen("starmap") then
		lastGateOpen = os.clock()
		Menus.open("starmap")
	end
end

function Tutorial.start()
	task.spawn(function()
		while true do
			task.wait()
			animate()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.3)
			update()
			checkGate()
		end
	end)
end

return Tutorial
