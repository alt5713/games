--!strict
--[[
	첫 5분 튜토리얼 안내(화면 쪽). 진행 판정은 서버(엔진 StepFlow)가 하고, 여기서는
	  - 시작 화면의 큰 "출항하기" 버튼
	  - 지금 단계의 목표를 가리키는 ▼ 표시(가까운 바위 / 광석 조각 / 정거장)
	  - 메뉴 버튼 깜빡임(교역소·업그레이드·계약 게시판·성계 지도)
	  - 건너뛰기 버튼
	만 보여 준다. 워프 게이트 장식 가까이 가면 성계 지도를 연다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
local Systems = require(Game.Config.Systems)

local Tutorial = {}

local player = Players.LocalPlayer
local launch: TextButton
local skip: TextButton
local marker: BillboardGui
local wasDone: boolean? = nil
local lastGateOpen = 0

local BLINK: { [string]: string } = {
	sell = "market",
	upgrade = "upgrades",
	contract = "contracts",
	starmap = "starmap",
}

function Tutorial.mount(screen: ScreenGui)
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
		StudsOffset = Vector3.new(0, 8, 0),
		AlwaysOnTop = true,
		Enabled = false,
	}, {
		Make.label("▼", { Size = UDim2.fromScale(1, 1), TextColor3 = Theme.ACCENT }),
	})
	marker.Parent = player:WaitForChild("PlayerGui")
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

local function targetFor(state: any): Instance?
	local stepId = state.tutorial.stepId
	if stepId == "first_break" then
		local nodes = workspace:FindFirstChild("Nodes")
		local site = Systems.info[state.zone].sites[1]
		return nearestIn(nodes and nodes:FindFirstChild(site), function(part)
			return part:GetAttribute("Hardness") == 1
		end)
	elseif stepId == "scoop" then
		local fragments = workspace:FindFirstChild("Fragments")
		return nearestIn(fragments and fragments:FindFirstChild(state.zone), function(part)
			return part:GetAttribute("Owner") == player.UserId
		end)
	elseif stepId == "sell" or stepId == "contract" then
		if state.dockedAt then
			return nil
		end
		local world = workspace:FindFirstChild("World")
		local system = world and world:FindFirstChild(state.zone)
		local station = system and system:FindFirstChild("Station")
		return station and station:FindFirstChild("Lamp")
	end
	return nil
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

	local target: Instance? = if tut.done then nil else targetFor(state)
	marker.Adornee = target :: any
	marker.Enabled = target ~= nil

	local blink = math.floor(os.clock() * 2) % 2 == 0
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

function Tutorial.start()
	task.spawn(function()
		while true do
			task.wait(0.3)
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
