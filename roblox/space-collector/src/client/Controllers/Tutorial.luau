--!strict
--[[
	첫 5분 튜토리얼 3단계 안내(화면 쪽). 진행 판정은 서버(StepFlow)가 하고, 여기서는
	  - 시작 화면의 큰 "출발" 버튼
	  - 지금 단계의 목표를 가리키는 표시(가까운 별가루 / 정거장 패드 / 메뉴 버튼 깜빡임)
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
local Strings = require(Game.Locale.Strings)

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

function Tutorial.mount(screen: ScreenGui)
	launch = Locale.bind(
		Layout.scaled(Make.button(Strings.get("ui.launch"), Theme.ACCENT, function()
			Effects.play("launch", nil, {})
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
	-- 첫 화면 아래 고지(팬메이드 오리지널). 출발 버튼과 함께만 보인다
	notice = Locale.bind(
		Layout.scaled(Make.label("", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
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
			Position = UDim2.new(0.5, 0, 1, -100),
			Size = UDim2.fromOffset(220, Layout.BUTTON),
			Visible = false,
			Parent = screen,
		})),
		"ui.skip_tutorial"
	)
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
	local justFinished = wasDone == false and tut.done
	local justJoined = wasDone == nil and tut.done
	if (justFinished or justJoined) and state.daily.canClaim and not dailyShown then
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

	-- 메뉴 버튼 깜빡임
	local blink = math.floor(os.clock() * 2) % 2 == 0
	for _, name in { "upgrades", "starmap" } do
		local button = Hud.menuButton(name)
		if button then
			local active = not tut.done
				and (
					(name == "upgrades" and tut.stepId == "upgrade")
					or (name == "starmap" and tut.stepId == "starmap")
				)
			button.BackgroundColor3 = if active and blink then Theme.ACCENT else Theme.BLUE
		end
	end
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
			task.wait(0.3)
			update()
			checkGate()
		end
	end)
end

return Tutorial
