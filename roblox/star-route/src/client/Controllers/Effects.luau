--!strict
--[[
	손맛 연출(화면·소리). 무엇을 얼마나 할지는 Game/Config/Juice + Game/Ui/Feedback(순수, Feel.spec)이 정하고
	여기서는 그대로 옮기기만 한다.
	  - 소리: Config/Audio 의 업로드 id 가 있으면 그것, 없으면 Roblox 기본 내장 소리 + 피치 변화(화음·아르페지오)
	  - 파티클: 미리 만든 PARTICLE_POOL 개의 투명 부품을 돌려 쓴다(이펙트마다 Part 를 새로 만들지 않음)
	  - 숫자 팝업: 화면 팝업(크레딧 +N)과 월드 팝업(수거 +1, 약탈 -1) 모두 미리 만든 칸을 돌려 쓴다
	  - 펀치: HUD 요소가 살짝 커졌다 돌아온다(Feedback.punchScale 곡선)
	  - 번쩍임·흔들림: 워프·새 발견·쩍!·해적
	  - 레이저 충전음: Laser 가 누르는 동안 laserTick(압력)을 부르면 압력만큼 높은 소리를 낸다
	Laser 를 require 하지 않는다(Laser → Effects 방향만, 순환 없음).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Flight = require(script.Parent.Flight)
local Theme = require(script.Parent.Parent.UI.Theme)

local Game = ReplicatedStorage.Shared.Game
local Audio = require(Game.Config.Audio)
local Juice = require(Game.Config.Juice)
local Feedback = require(Game.Ui.Feedback)

local Effects = {}

type WorldSlot = { part: BasePart, label: TextLabel, busyUntil: number }

local player = Players.LocalPlayer
local rng = Random.new()
local fxFolder: Folder? = nil
local particlePool: { { part: BasePart, emitter: ParticleEmitter } } = {}
local particleNext = 0
local worldPool: { WorldSlot } = {}
local worldNext = 0
local screenLayer: Frame? = nil
local screenPool: { { label: TextLabel, busyUntil: number } } = {}
local screenNext = 0
local soundPool: { [string]: { Sound } } = {}
local soundNext: { [string]: number } = {}
local punchTargets: { [string]: GuiObject } = {}
local punching: { [GuiObject]: { scale: UIScale, base: number, startedAt: number } } = {}
local flashEffect: ColorCorrectionEffect? = nil
local flashUntil = 0
local collectMerge: Feedback.MergeState? = nil
local collectSlot: WorldSlot? = nil
local lastTick = 0
local loop: Sound? = nil

local function color(token: string): Color3
	local value = (Theme :: any)[token]
	return if typeof(value) == "Color3" then value else Theme.TEXT
end

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function folder(): Folder
	if fxFolder == nil or fxFolder.Parent == nil then
		local f = Instance.new("Folder")
		f.Name = "ClientFx"
		f.Parent = workspace
		fxFolder = f
	end
	return fxFolder :: Folder
end

local function anchorPart(name: string): BasePart
	local anchor = Instance.new("Part")
	anchor.Name = name
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Material = Enum.Material.SmoothPlastic
	anchor.Size = Vector3.one
	anchor.Parent = folder()
	return anchor
end

---------------------------------------------------------------- 소리

local function soundFor(id: string): Sound
	local pool = soundPool[id]
	if pool == nil then
		pool = {}
		for _ = 1, 3 do
			local sound = Instance.new("Sound")
			sound.SoundId = id
			sound.Parent = SoundService
			table.insert(pool, sound)
		end
		soundPool[id] = pool
		soundNext[id] = 0
	end
	local index = (soundNext[id] % #pool) + 1
	soundNext[id] = index
	return pool[index]
end

local function playSpec(name: string, spec: Juice.SoundSpec, pitchOverride: number?)
	local uploaded = Audio.sounds[name]
	local id = if uploaded ~= nil and uploaded ~= "" then uploaded else spec.id
	for index, note in spec.notes do
		local function play()
			local sound = soundFor(id)
			sound.Volume = spec.volume * Juice.MASTER_VOLUME
			sound.PlaybackSpeed = pitchOverride or Feedback.pitch(note, spec.jitter, rng:NextNumber())
			sound.TimePosition = 0
			sound:Play()
		end
		if index == 1 or spec.gap <= 0 then
			play()
		else
			task.delay(spec.gap * (index - 1), play)
		end
	end
end

-- 이벤트 이름(Juice.events) 또는 소리 이름(Juice.sounds)
function Effects.playSound(name: string)
	local spec = Feedback.sound(name)
	if spec then
		local event = Juice.events[name]
		playSpec(if event and event.sound then event.sound else name, spec)
	end
end

-- 레이저를 누르는 동안 부른다(Laser 컨트롤러). 압력이 오를수록 높은 딸깍
function Effects.laserTick(pressure: number)
	local now = os.clock()
	if now - lastTick < Juice.LASER_TICK_SECONDS then
		return
	end
	lastTick = now
	playSpec("laser_tick", Juice.sounds.laser_tick, Feedback.laserTickPitch(pressure))
end

---------------------------------------------------------------- 파티클

function Effects.burst(position: Vector3, c: { number }, amount: number)
	if amount <= 0 then
		return
	end
	if #particlePool < Juice.PARTICLE_POOL then
		local anchor = anchorPart("Burst")
		local emitter = Instance.new("ParticleEmitter")
		emitter.LightEmission = 1
		emitter.Size = NumberSequence.new(0.9, 0)
		emitter.Speed = NumberRange.new(8, 18)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Lifetime = NumberRange.new(0.4, 0.8)
		emitter.Rate = 0
		emitter.Parent = anchor
		table.insert(particlePool, { part = anchor, emitter = emitter })
	end
	particleNext = (particleNext % #particlePool) + 1
	local slot = particlePool[particleNext]
	slot.part.Position = position
	slot.emitter.Color = ColorSequence.new(rgb(c))
	slot.emitter:Emit(math.min(amount, Juice.PARTICLE_MAX))
end

---------------------------------------------------------------- 숫자 팝업

local function worldSlot(): WorldSlot
	if #worldPool < Juice.POPUP_MAX then
		local part = anchorPart("Popup")
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(90, 40)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 200
		gui.Parent = part
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Theme.FONT
		label.TextScaled = true
		label.TextStrokeTransparency = 0.2
		label.Text = ""
		label.Parent = gui
		table.insert(worldPool, { part = part, label = label, busyUntil = 0 })
	end
	worldNext = (worldNext % #worldPool) + 1
	return worldPool[worldNext]
end

local function rise(slot: WorldSlot, from: Vector3)
	local started = os.clock()
	local token = started + Juice.POPUP_SECONDS
	slot.busyUntil = token
	slot.label.TextTransparency = 0
	slot.label.TextStrokeTransparency = 0.2
	task.spawn(function()
		while os.clock() < token and slot.busyUntil == token do
			local t = (os.clock() - started) / Juice.POPUP_SECONDS
			slot.part.Position = from + Vector3.new(0, Juice.POPUP_WORLD_RISE * t, 0)
			slot.label.TextTransparency = math.max(0, t * 1.4 - 0.4)
			task.wait()
		end
		if slot.busyUntil == token then
			slot.label.Text = ""
		end
	end)
end

function Effects.worldPopup(position: Vector3, popup: Feedback.Popup)
	local slot = worldSlot()
	slot.label.Text = popup.text
	slot.label.TextColor3 = color(popup.color)
	slot.label.Size = if popup.big then UDim2.fromScale(1.3, 1.3) else UDim2.fromScale(1, 1)
	rise(slot, position)
end

-- 수거 +1 은 짧은 시간 안에 이어지면 한 팝업에 더한다(화면이 숫자로 덮이지 않게)
function Effects.collectPopup(position: Vector3)
	local merged, fresh = Feedback.merge(collectMerge, 1, os.clock())
	collectMerge = merged
	local popup = Feedback.collectPopup(merged.amount)
	if fresh or collectSlot == nil then
		Effects.worldPopup(position, popup)
		collectSlot = worldPool[worldNext]
	else
		local slot = collectSlot :: WorldSlot
		slot.label.Text = popup.text
		rise(slot, position)
	end
end

function Effects.mount(screen: ScreenGui)
	local layer = Instance.new("Frame")
	layer.Name = "Popups"
	layer.BackgroundTransparency = 1
	layer.Size = UDim2.fromScale(1, 1)
	layer.ZIndex = 50
	layer.Parent = screen
	screenLayer = layer
end

-- 화면 팝업: anchor(GUI) 아래쪽에서 떠오른다. anchor 가 없으면 화면 가운데
function Effects.popup(popup: Feedback.Popup, anchor: GuiObject?)
	local layer = screenLayer
	if layer == nil then
		return
	end
	if #screenPool < Juice.POPUP_MAX then
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Font = Theme.FONT
		label.TextScaled = true
		label.TextStrokeTransparency = 0.2
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Size = UDim2.fromScale(0.16, 0.06)
		label.ZIndex = 51
		label.Text = ""
		label.Parent = layer
		local limit = Instance.new("UITextSizeConstraint")
		limit.MinTextSize = 18
		limit.MaxTextSize = 40
		limit.Parent = label
		table.insert(screenPool, { label = label, busyUntil = 0 })
	end
	screenNext = (screenNext % #screenPool) + 1
	local slot = screenPool[screenNext]
	local x, y = 0.5, 0.4
	if anchor then
		-- 화면 배치 결과(Absolute*)가 아직 없으면(첫 프레임·헤드리스) 화면 가운데에 띄운다
		local ok, ax, ay = pcall(function()
			local size = layer.AbsoluteSize
			if size.X <= 0 or size.Y <= 0 then
				return 0.5, 0.4
			end
			local center = anchor.AbsolutePosition + anchor.AbsoluteSize / 2 - layer.AbsolutePosition
			return center.X / size.X, (center.Y + anchor.AbsoluteSize.Y) / size.Y
		end)
		if ok then
			x, y = ax, ay
		end
	end
	slot.label.Text = popup.text
	slot.label.TextColor3 = color(popup.color)
	slot.label.Size = if popup.big then UDim2.fromScale(0.22, 0.08) else UDim2.fromScale(0.16, 0.06)
	local started = os.clock()
	local token = started + Juice.POPUP_SECONDS
	slot.busyUntil = token
	task.spawn(function()
		while os.clock() < token and slot.busyUntil == token do
			local t = (os.clock() - started) / Juice.POPUP_SECONDS
			slot.label.Position = UDim2.fromScale(x, y - Juice.POPUP_RISE * t)
			slot.label.TextTransparency = math.max(0, t * 1.4 - 0.4)
			slot.label.TextStrokeTransparency = 0.2 + 0.8 * t
			task.wait()
		end
		if slot.busyUntil == token then
			slot.label.Text = ""
		end
	end)
end

---------------------------------------------------------------- 펀치

function Effects.registerPunch(name: string, gui: GuiObject)
	punchTargets[name] = gui
end

function Effects.punchTarget(name: string): GuiObject?
	return punchTargets[name]
end

-- gui 가 살짝 커졌다 돌아온다. 화면 배율(UIScale)이 이미 있으면 그 값을 기준으로 곱한다
function Effects.punch(target: GuiObject | string)
	local gui: GuiObject? = if type(target) == "string" then punchTargets[target] else target :: GuiObject
	if gui == nil then
		return
	end
	local g = gui :: GuiObject
	local active = punching[g]
	if active then
		active.startedAt = os.clock() -- 이어지는 펀치는 처음부터 다시(배율이 쌓이지 않게)
		return
	end
	local scale = g:FindFirstChildOfClass("UIScale")
	if scale == nil then
		local created = Instance.new("UIScale")
		created.Name = "Punch"
		created.Parent = g
		scale = created
	end
	local record = { scale = scale :: UIScale, base = (scale :: UIScale).Scale, startedAt = os.clock() }
	punching[g] = record
	task.spawn(function()
		while true do
			local t = (os.clock() - record.startedAt) / Juice.PUNCH_SECONDS
			if t >= 1 then
				break
			end
			record.scale.Scale = record.base * Feedback.punchScale(t)
			task.wait()
		end
		record.scale.Scale = record.base
		punching[g] = nil
	end)
end

-- 버튼 누름: 가능한 버튼은 딸깍 + 펀치, 막힌 버튼은 낮은 소리(왜 막혔는지는 버튼 글자가 알려 줌)
function Effects.press(button: GuiObject, enabled: boolean)
	Effects.playSound(if enabled then "click" else "deny")
	Effects.punch(button)
end

---------------------------------------------------------------- 번쩍임·흔들림

local function flash(c: { number })
	local cc = flashEffect
	if cc == nil or cc.Parent == nil then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "FxFlash"
		created.Parent = Lighting
		cc = created
		flashEffect = created
	end
	local effect = cc :: ColorCorrectionEffect
	local tint = rgb(c)
	local started = os.clock()
	local token = started + Juice.FLASH_SECONDS
	flashUntil = token
	task.spawn(function()
		while os.clock() < token and flashUntil == token do
			local t = (os.clock() - started) / Juice.FLASH_SECONDS
			effect.Brightness = Juice.FLASH_BRIGHTNESS * (1 - t)
			effect.TintColor = tint:Lerp(Color3.new(1, 1, 1), t)
			task.wait()
		end
		if flashUntil == token then
			effect.Brightness = 0
			effect.TintColor = Color3.new(1, 1, 1)
		end
	end)
end

local function shake(strength: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or strength <= 0 then
		return
	end
	local h = humanoid :: Humanoid
	local started = os.clock()
	task.spawn(function()
		while os.clock() - started < Juice.SHAKE_SECONDS do
			local fade = 1 - (os.clock() - started) / Juice.SHAKE_SECONDS
			h.CameraOffset = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), 0) * strength * fade
			task.wait()
		end
		h.CameraOffset = Vector3.zero
	end)
end

---------------------------------------------------------------- 이벤트

-- 서버 Effect 원격 또는 클라이언트 자체 이벤트(launch, click, fizzle 등)
function Effects.play(name: string, position: Vector3?, _extra: { [string]: any }?)
	local spec = Feedback.event(name)
	if spec == nil then
		return
	end
	if spec.sound then
		Effects.playSound(name)
	end
	local at = position or Flight.position()
	local count = Feedback.particles(name)
	if at and count > 0 then
		Effects.burst(at, spec.color, count)
	end
	if spec.flash then
		flash(spec.flash)
	end
	if spec.shake then
		shake(spec.shake)
	end
	if spec.punch then
		Effects.punch(spec.punch)
	end
	if name == "pop" and at then
		Effects.collectPopup(at + Vector3.new(0, 2, 0))
	elseif name == "plundered" and at then
		Effects.worldPopup(at + Vector3.new(0, 3, 0), Feedback.plunderPopup())
	end
end

-- 업로드한 레이저 루프 소리가 있을 때만 쓴다(없으면 Laser 가 laserTick 으로 합성음을 낸다)
function Effects.setLaserLoop(on: boolean)
	local current = loop
	if current == nil then
		return
	end
	if on and not current.IsPlaying then
		current:Play()
	elseif not on and current.IsPlaying then
		current:Stop()
	end
end

function Effects.hasLaserLoop(): boolean
	return loop ~= nil
end

function Effects.start()
	local id = Audio.sounds.laser_loop
	if id ~= "" then
		local sound = Instance.new("Sound")
		sound.SoundId = id
		sound.Looped = true
		sound.Volume = 0.4 * Juice.MASTER_VOLUME
		sound.Parent = SoundService
		loop = sound
	end
end

return Effects
