--!strict
--[[
	첫 3분 튜토리얼·온보딩 안내(화면 쪽). 진행 판정은 서버(엔진 StepFlow)가 하고, "어디를 누를지"는
	Game/Ui/Onboarding(순수, UiOnboarding.spec)이 정한다. 여기서는 그 결과를 그리기만 한다.
	  - 시작 화면의 큰 "출항하기" 버튼, 건너뛰기 버튼
	  - 코치 화살표(◀ ▶ ▼) + 짧은 한 문장 말풍선: 지금 눌러야 할 버튼 옆에 선다
	  - 하이라이트: 그 버튼 테두리가 금색으로 깜빡인다(오래 멈춰 있으면 더 굵고 빠르게)
	  - 월드 ▼ 표시: 가까운 바위 / 내 광석 조각 / 정거장 등
	  - 메뉴 버튼 깜빡임(교역소·업그레이드·계약 게시판·성계 지도)
	워프 게이트 장식 가까이 가면 성계 지도를 연다.
	화살표·말풍선 위치는 화면 크기 대비 비율(UDim2.fromScale)로 놓는다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Flight = require(script.Parent.Flight)
local Hud = require(script.Parent.Hud)
local Laser = require(script.Parent.Laser)
local Layout = require(script.Parent.Parent.UI.Layout)
local Locale = require(script.Parent.Parent.UI.Locale)
local Make = require(script.Parent.Parent.UI.Make)
local Menus = require(script.Parent.Menus)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)
local Toast = require(script.Parent.Toast)

local Game = ReplicatedStorage.Shared.Game
local Strings = require(Game.Locale.Strings)
local Systems = require(Game.Config.Systems)
local Onboarding = require(Game.Ui.Onboarding)

local Tutorial = {}

local player = Players.LocalPlayer
local screenGui: ScreenGui
local launch: TextButton
local skip: TextButton
local marker: BillboardGui
local coach: Frame
local coachArrow: TextLabel
local coachText: TextLabel
local stroke: UIStroke? = nil
local strokeTarget: GuiObject? = nil
local wasDone: boolean? = nil
local lastGateOpen = 0
local joinedAt = os.clock()
local lastProgressKey = ""
local lastProgressAt = os.clock()

local BLINK: { [string]: string } = {
	sell = "market",
	upgrade = "upgrades",
	contract = "contracts",
	starmap = "starmap",
}

function Tutorial.mount(screen: ScreenGui)
	screenGui = screen
	launch = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.launch"), Theme.ACCENT, function()
			Net.send("TutorialEvent", "launch")
		end, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.62),
			Size = UDim2.fromOffset(260, 90),
			TextColor3 = Color3.fromRGB(60, 40, 0),
			Visible = false,
			Parent = screen,
		})),
		"ui.launch"
	)
	skip = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.skip_tutorial"), Theme.ROW, function()
			Net.send("SkipTutorial")
		end, {
			Name = "SkipTutorial",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(0.99, 0.36),
			Size = UDim2.fromOffset(200, Layout.BUTTON),
			Visible = false,
			Parent = screen,
		})),
		"ui.skip_tutorial"
	)
	marker = Make.new("BillboardGui", {
		Name = "TutorialMarker",
		Size = UDim2.fromOffset(90, 50),
		StudsOffset = Vector3.new(0, 8, 0),
		AlwaysOnTop = true,
		Enabled = false,
	}, {
		Make.label("▼", { Size = UDim2.fromScale(1, 1), TextColor3 = Theme.ACCENT }),
	})
	marker.Parent = player:WaitForChild("PlayerGui")

	-- 코치 화살표 + 말풍선(가리키는 버튼 옆으로 옮겨 다닌다)
	coach = Layout.scaled(Make.new("Frame", {
		Name = "CoachArrow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(240, 96),
		Visible = false,
		ZIndex = 40,
		Parent = screen,
	}))
	coachArrow = Make.label("▼", {
		Name = "Arrow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.75),
		Size = UDim2.fromOffset(52, 52),
		TextColor3 = Theme.ACCENT,
		TextStrokeTransparency = 0,
		ZIndex = 41,
		Parent = coach,
	})
	coachText = Make.label("", {
		Name = "Bubble",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.1,
		TextColor3 = Theme.ACCENT,
		ZIndex = 41,
		Parent = coach,
	})
	Make.corner(12).Parent = coachText
	Make.padding(4).Parent = coachText
end

local function nearestIn(folder: Instance?, filter: ((BasePart) -> boolean)?): BasePart?
	local position = Flight.position()
	if folder == nil or position == nil then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = math.huge
	for _, child in folder:GetDescendants() do
		if child:IsA("BasePart") and (filter == nil or filter(child)) then
			local d = (child.Position - position).Magnitude
			if d < bestDist then
				best, bestDist = child, d
			end
		end
	end
	return best
end

-- 월드에서 가리킬 곳(Onboarding.hint().world)
local function worldTarget(kind: string?, state: any): Instance?
	if kind == "rock" then
		local nodes = workspace:FindFirstChild("Nodes")
		local site = Systems.info[state.zone].sites[1]
		return nearestIn(nodes and nodes:FindFirstChild(site), function(part)
			return part:GetAttribute("Hardness") == 1
		end)
	elseif kind == "fragment" then
		local fragments = workspace:FindFirstChild("Fragments")
		return nearestIn(fragments and fragments:FindFirstChild(state.zone), function(part)
			return part:GetAttribute("Owner") == player.UserId
		end)
	elseif kind == "station" then
		local world = workspace:FindFirstChild("World")
		local system = world and world:FindFirstChild(state.zone)
		local station = system and system:FindFirstChild("Station")
		return station and station:FindFirstChild("Lamp")
	end
	return nil
end

-- 화면에서 가리킬 버튼(Onboarding.hint().focus)
local function focusGui(focus: string?): GuiObject?
	if focus == nil then
		return nil
	elseif focus == "launch" then
		return launch
	elseif focus == "board" then
		return Hud.boardButton()
	elseif focus == "laser" then
		return Laser.button()
	elseif string.sub(focus, 1, 5) == "menu_" then
		return Hud.menuButton(string.sub(focus, 6))
	end
	return Menus.buttonFor(focus)
end

local function hasClaim(state: any): boolean
	if state.daily.canClaim or state.playtime.canClaim then
		return true
	end
	for _, quest in state.quests do
		if not quest.claimed and quest.progress >= quest.target then
			return true
		end
	end
	return false
end

local function setStroke(target: GuiObject?, nudge: boolean, blink: boolean)
	if strokeTarget ~= target then
		if stroke then
			stroke:Destroy()
			stroke = nil
		end
		strokeTarget = target
		if target then
			local s = Instance.new("UIStroke")
			s.Name = "CoachStroke"
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Color = Theme.ACCENT
			s.Parent = target
			stroke = s
		end
	end
	if stroke then
		stroke.Thickness = if blink then (if nudge then 6 else 4) else 2
		stroke.Transparency = if blink then 0 else 0.4
	end
end

-- 화살표를 버튼 옆에 놓는다(화면 비율 위치). 화면 크기를 아직 모르면(첫 프레임) 숨긴다
local function placeCoach(target: GuiObject, arrow: Onboarding.Arrow, bounce: number): boolean
	local ok, x, y = pcall(function(): (number?, number?)
		local size = screenGui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return nil, nil
		end
		local pos = target.AbsolutePosition
		local box = target.AbsoluteSize
		local cx, cy = pos.X + box.X / 2, pos.Y + box.Y / 2
		local gap = 70 + bounce * 8
		if arrow == "left" then
			cx = pos.X + box.X + gap * 1.6
		elseif arrow == "right" then
			cx = pos.X - gap * 1.6
		elseif arrow == "down" then
			cy = pos.Y - gap
		else
			cy = pos.Y + box.Y + gap
		end
		return math.clamp(cx / size.X, 0.08, 0.92), math.clamp(cy / size.Y, 0.08, 0.92)
	end)
	if not ok or x == nil or y == nil then
		return false
	end
	coach.Position = UDim2.fromScale(x, y)
	return true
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
	wasDone = tut.done
	launch.Visible = not tut.done and tut.stepId == "launch"
	skip.Visible = not tut.done

	local progressKey = tostring(tut.stepId) .. ":" .. tostring(tut.progress)
	if progressKey ~= lastProgressKey then
		lastProgressKey = progressKey
		lastProgressAt = os.clock()
	end
	local hint = Onboarding.hint({
		tutorial = tut,
		seated = Flight.isSeated(),
		holding = Laser.isHolding(),
		docked = state.dockedAt ~= nil,
		cargoFull = state.cargo.used >= state.cargo.capacity,
		openMenu = Menus.current(),
		idleSeconds = os.clock() - lastProgressAt,
		sinceJoin = os.clock() - joinedAt,
		hasClaim = hasClaim(state),
	})

	local target = if hint then worldTarget(hint.world, state) else nil
	if target then
		marker.Adornee = target :: any
	end
	marker.Enabled = target ~= nil

	local blink = math.floor(os.clock() * (if hint and hint.nudge then 4 else 2)) % 2 == 0
	local gui = if hint then focusGui(hint.focus) else nil
	if gui and not gui.Visible then
		gui = nil
	end
	setStroke(gui, hint ~= nil and hint.nudge, blink)
	if hint then
		coachText.Text = Strings.get(hint.hintKey)
		coachArrow.Text = Onboarding.ARROW_GLYPH[hint.arrow]
		local placed = if gui then placeCoach(gui, hint.arrow, if blink then 1 else 0) else false
		if not placed then
			-- 가리킬 버튼이 없으면(월드 목표) 화면 가운데 위쪽에 문장만
			coach.Position = UDim2.fromScale(0.5, 0.3)
			coachArrow.Text = if hint.world then "▼" else ""
		end
		coach.Visible = true
	else
		coach.Visible = false
	end

	local active = if tut.done then nil else BLINK[tut.stepId]
	for _, name in { "market", "upgrades", "contracts", "starmap" } do
		local button = Hud.menuButton(name)
		if button and active == name then
			button.BackgroundColor3 = if blink then Theme.ACCENT else Theme.BLUE
		elseif button and (name == "upgrades" or name == "starmap") then
			button.BackgroundColor3 = Hud.menuColor(name)
		end
	end
end

local function checkGate()
	local state = Store.state
	local position = Flight.position()
	if state == nil or position == nil then
		return
	end
	local world = workspace:FindFirstChild("World")
	local system = world and world:FindFirstChild(state.zone)
	local station = system and system:FindFirstChild("Station")
	local gate = station and station:FindFirstChild("Gate") :: Model?
	if gate == nil or gate.PrimaryPart == nil then
		return
	end
	local d = ((gate.PrimaryPart :: BasePart).Position - position).Magnitude
	if d < 26 and os.clock() - lastGateOpen > 6 and not Menus.isOpen("starmap") then
		lastGateOpen = os.clock()
		Menus.open("starmap")
	end
end

-- 스모크 테스트용: 한 번 그리기
Tutorial._update = update

function Tutorial.start()
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(function()
				update()
				checkGate()
			end)
			if not ok then
				warn("[Tutorial] " .. tostring(err))
			end
		end
	end)
end

return Tutorial
