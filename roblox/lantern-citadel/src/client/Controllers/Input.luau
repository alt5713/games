--!strict
--[[
	전투 입력(키보드·마우스·게임패드·터치). 서버에는 "하고 싶은 행동"만 보낸다.
	  약공격 왼쪽 클릭 / R1      강공격 F / R2       구르기 Space / B
	  가드 Shift 누르기 / L1     쳐내기 Q / L2       물약 R / X       대상 고정 Tab·가운데 클릭 / R3
	터치 버튼은 TouchControls(Phase 7: 오른손 엄지 부채꼴 배치)가 만들고 Input.handle 로 넘긴다.
	ContextActionService 는 키보드·게임패드만 묶는다(기본 터치 버튼은 만들지 않음 — 겹침 방지).

	반응을 빠르게 보이게 하는 로컬 예측:
	  - 구르기: 서버에 보내는 동시에 캐릭터를 짧게 밀어낸다(무적 판정은 서버가 따로 계산).
	  - 콤보 입력 버퍼: 다음 공격을 조금 일찍 눌러도 가능해지는 순간에 보낸다.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(script.Parent.Parent.Net)

local Shared = ReplicatedStorage.Shared
local Moves = require(Shared.Combat.Moves)
local Tuning = require(Shared.Game.Config.Tuning)

local Input = {}

local player = Players.LocalPlayer
local lastMove: Moves.Move? = nil
local lastActionAt = -math.huge
local busyUntil = -math.huge
local buffered: string? = nil
local bufferedAt = 0
local rollUntil = -math.huge
local rollDirection = Vector3.zero
local guardHeld = false
local onLockToggle: () -> () = function() end

local BUFFER_TIME = 0.35

local function character(): (Model?, BasePart?, Humanoid?)
	local char = player.Character
	if char == nil then
		return nil, nil, nil
	end
	return char, char:FindFirstChild("HumanoidRootPart") :: BasePart?, char:FindFirstChildOfClass("Humanoid")
end

local function serverState(): string
	return (player:GetAttribute("LC_State") :: string?) or "idle"
end

local function hasStamina(): boolean
	return ((player:GetAttribute("LC_Stamina") :: number?) or 0) > 0
end

-- 지금 보내면 서버가 받아 줄 것 같은가(예측). 서버가 최종 판단한다.
local function ready(action: string, now: number): boolean
	local state = serverState()
	if state == "dead" or state == "stagger" then
		return false
	end
	if lastMove and now < lastActionAt + lastMove.total then
		local elapsed = now - lastActionAt
		if action == "light" or action == "heavy" then
			return elapsed >= lastMove.comboFrom - 0.05
		elseif action == "roll" then
			return elapsed >= lastMove.windup + lastMove.active
		end
		return false
	end
	return now >= busyUntil
end

local function startRoll(now: number)
	local _, root, humanoid = character()
	if root == nil or humanoid == nil then
		return
	end
	local dir = humanoid.MoveDirection
	if dir.Magnitude < 0.1 then
		dir = -root.CFrame.LookVector
	end
	rollDirection = Vector3.new(dir.X, 0, dir.Z).Unit
	rollUntil = now + Tuning.ROLL_IFRAME_END
end

local function send(action: string)
	local now = os.clock()
	if not ready(action, now) then
		if action == "light" or action == "heavy" then
			buffered = action
			bufferedAt = now
		end
		return
	end
	if
		(action == "light" or action == "heavy" or action == "roll" or action == "parry") and not hasStamina()
	then
		return
	end
	buffered = nil
	Net.send("Action", action)
	-- 콤보 예측: 직전 공격이 아직 끝나지 않았으면 다음 동작, 아니면 처음부터
	local previous = lastMove
	local chaining = previous ~= nil and now < lastActionAt + previous.total
	lastActionAt = now
	if action == "light" then
		local key = if chaining and previous and previous.next then previous.next else "light1"
		lastMove = Moves.byKey[key]
	elseif action == "heavy" then
		lastMove = Moves.byKey.heavy
	else
		lastMove = nil
		if action == "roll" then
			busyUntil = now + Tuning.ROLL_DURATION
			startRoll(now)
		elseif action == "parry" then
			busyUntil = now + Tuning.PARRY_DURATION
		elseif action == "flask" then
			busyUntil = now + Tuning.FLASK_DRINK_TIME
		end
	end
end

local handlers: { [string]: (Enum.UserInputState) -> () } = {}

local function bind(name: string, fn: (Enum.UserInputState) -> (), ...: any)
	handlers[name] = fn
	ContextActionService:BindAction("LC_" .. name, function(_name, state, _input)
		fn(state)
		return Enum.ContextActionResult.Sink
	end, false, ...)
end

-- 터치 버튼 등 다른 입력에서 같은 동작을 부른다(name: light·heavy·roll·parry·flask·guard·lock)
function Input.handle(name: string, state: Enum.UserInputState)
	local fn = handlers[name]
	if fn then
		fn(state)
	end
end

-- 쳐내기 성공처럼 서버가 후딜레이를 없앤 경우
function Input.clearBusy()
	busyUntil = -math.huge
	lastMove = nil
end

-- 버튼 상태 표시(쿨다운)용: 이 시각(os.clock)까지 구르기·쳐내기·물약 후딜레이
function Input.busyUntil(): number
	return busyUntil
end

function Input.onLockToggle(fn: () -> ())
	onLockToggle = fn
end

function Input.start()
	bind("light", function(state)
		if state == Enum.UserInputState.Begin then
			send("light")
		end
	end, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR1)
	bind("heavy", function(state)
		if state == Enum.UserInputState.Begin then
			send("heavy")
		end
	end, Enum.KeyCode.F, Enum.KeyCode.ButtonR2)
	bind("roll", function(state)
		if state == Enum.UserInputState.Begin then
			send("roll")
		end
	end, Enum.KeyCode.Space, Enum.KeyCode.ButtonB)
	bind("parry", function(state)
		if state == Enum.UserInputState.Begin then
			send("parry")
		end
	end, Enum.KeyCode.Q, Enum.KeyCode.ButtonL2)
	bind("flask", function(state)
		if state == Enum.UserInputState.Begin then
			send("flask")
		end
	end, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
	bind("guard", function(state)
		local held = state == Enum.UserInputState.Begin
		if state == Enum.UserInputState.Begin or state == Enum.UserInputState.End then
			if held ~= guardHeld then
				guardHeld = held
				Net.send("Guard", held)
			end
		end
	end, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL1)
	bind("lock", function(state)
		if state == Enum.UserInputState.Begin then
			onLockToggle()
		end
	end, Enum.KeyCode.Tab, Enum.UserInputType.MouseButton3, Enum.KeyCode.ButtonR3)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if buffered and now - bufferedAt > BUFFER_TIME then
			buffered = nil
		end
		if buffered and ready(buffered, now) then
			send(buffered :: string)
		end
		if now < rollUntil then
			local _, root = character()
			if root then
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = rollDirection * Tuning.ROLL_SPEED + Vector3.new(0, v.Y, 0)
			end
		end
	end)

	player.CharacterAdded:Connect(function()
		lastMove = nil
		busyUntil = -math.huge
		rollUntil = -math.huge
		buffered = nil
		if guardHeld then
			guardHeld = false
		end
	end)
end

return Input
