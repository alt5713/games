--!strict
--[[
	흡입 입력과 연출.
	  - 입력: 화면의 큰 흡입 버튼(누르고 있기), 키보드 E, 게임패드 R2.
	  - 서버에는 켜기/끄기만 보낸다. 무엇을 빨아들였는지는 서버가 정한다.
	  - 연출: 반경 안 물체를 배 쪽으로 살짝 끌어오는 움직임(이 클라이언트 화면에서만).
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Flight = require(script.Parent.Flight)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)

local Suction = {}

local player = Players.LocalPlayer
local holding = false
local sent = false
local pulled: { [BasePart]: { origin: CFrame, t: number } } = {}

local function update()
	local want = holding and Flight.isSeated()
	if want ~= sent then
		sent = want
		Net.send("SetSuction", want)
	end
end

function Suction.setHolding(on: boolean)
	holding = on
	update()
end

function Suction.isOn(): boolean
	return sent
end

local function restoreAll()
	for part, info in pulled do
		if part.Parent then
			part.CFrame = info.origin
		end
	end
	table.clear(pulled)
end

local function visualStep(dt: number)
	local ship = Flight.myShip()
	local state = Store.state
	if not sent or ship == nil or ship.PrimaryPart == nil or state == nil then
		if next(pulled) then
			restoreAll()
		end
		return
	end
	local hull = ship.PrimaryPart :: BasePart
	local radius = (ship:GetAttribute("Radius") :: number?) or 10
	local folder = workspace:FindFirstChild("Collectibles")
	local zoneFolder = folder and folder:FindFirstChild(state.zone)
	if zoneFolder == nil then
		return
	end
	local seen: { [BasePart]: boolean } = {}
	for _, child in zoneFolder:GetChildren() do
		if child:IsA("BasePart") then
			local info = pulled[child]
			local origin = if info then info.origin else child.CFrame
			local offset = origin.Position - hull.Position
			local flat = Vector3.new(offset.X, offset.Y * 0.35, offset.Z).Magnitude
			local tier = (child:GetAttribute("Tier") :: number?) or 1
			if flat <= radius and tier <= (state.stats.power or 0) then
				seen[child] = true
				local t = math.min(0.7, (if info then info.t else 0) + dt * 0.8)
				pulled[child] = { origin = origin, t = t }
				local wobble = math.sin(os.clock() * 30) * 0.15
				child.CFrame = origin:Lerp(hull.CFrame, t) * CFrame.Angles(wobble, wobble, 0)
			end
		end
	end
	for part, info in pulled do
		if not seen[part] then
			if part.Parent then
				part.CFrame = info.origin
			end
			pulled[part] = nil
		end
	end
end

function Suction.start()
	ContextActionService:BindAction("StardustSuction", function(_name, inputState)
		if inputState == Enum.UserInputState.Begin then
			Suction.setHolding(true)
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			Suction.setHolding(false)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonR2)
	RunService.RenderStepped:Connect(visualStep)
	-- 내리면 서버에 끄기 전달
	task.spawn(function()
		while true do
			task.wait(0.5)
			update()
		end
	end)
	player.CharacterRemoving:Connect(function()
		holding = false
		update()
	end)
end

return Suction
