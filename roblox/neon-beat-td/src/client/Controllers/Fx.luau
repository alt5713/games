--!strict
-- 손맛 연출 (클라이언트 전용, 보기만 함): 버튼 펀치, 숫자 팝업, 파티클, 소리.
-- 모든 수치는 shared/UI/Juice, 팝업 합치기는 shared/UI/Popups 에 있다(스펙으로 테스트).
-- 인스턴스는 처음에 한 번 만들어 풀로 재사용한다 (팝업 24개, 파티클 8개, 사운드 종류별 1개).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Juice = require(ReplicatedStorage.Shared.UI.Juice)
local Popups = require(ReplicatedStorage.Shared.UI.Popups)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local Fx = {}

local fxFolder = workspace:FindFirstChild("ClientFX")
	or Make.new("Folder", { Name = "ClientFX", Parent = workspace })
local popupFolder = Make.new("Folder", { Name = "Popups", Parent = fxFolder })

local sounds: { [string]: Sound } = {}
local soundState: { [string]: number } = {}
local particleBudget = { windowStart = 0, used = 0 }
local queue = Popups.newQueue()

type PopupSlot = { anchor: Part, gui: BillboardGui, label: TextLabel, tween: any? }
local popupSlots: { [number]: PopupSlot } = {} -- Popups 항목 id → 슬롯
local freePopupSlots: { PopupSlot } = {}

local emitters: { { part: Part, emitter: ParticleEmitter } } = {}
local nextEmitter = 1
local EMITTER_POOL = 8

local function now(): number
	return os.clock()
end

local function reduced(): boolean
	return Store.get("reducedMotion") == true
end

local function tween(inst: Instance, duration: number, goal: { [string]: any }, style: any?)
	local ok, t = pcall(function()
		return TweenService:Create(
			inst,
			TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			goal
		)
	end)
	if ok and t then
		t:Play()
		return t
	end
	return nil
end

-- 소리 --------------------------------------------------------------------------

local function soundFor(kind: string): Sound?
	local existing = sounds[kind]
	if existing then
		return existing
	end
	local spec = Juice.SOUNDS[kind]
	if not spec then
		return nil
	end
	local s: Sound = Make.new("Sound", {
		Name = "Fx_" .. kind,
		SoundId = spec.id,
		Volume = spec.volume,
		Parent = SoundService,
	})
	sounds[kind] = s
	return s
end

-- kind 의 음(들)을 재생. offset = 추가 반음(콤보 등)
function Fx.sound(kind: string, offset: number?)
	if Store.get("sfx") == false then
		return
	end
	if not Juice.allowSound(soundState, kind, now()) then
		return
	end
	local spec = Juice.SOUNDS[kind]
	local s = soundFor(kind)
	if not spec or not s then
		return
	end
	local sound = s :: Sound
	for i, note in spec.notes do
		local function play()
			pcall(function()
				sound.PlaybackSpeed = Juice.pitch(note + (offset or 0))
				sound.TimePosition = 0
				sound:Play()
			end)
		end
		if i == 1 then
			play()
		else
			task.delay(spec.gap * (i - 1), play)
		end
	end
end

-- 펀치 (UI) ----------------------------------------------------------------------

-- 버튼·라벨을 살짝 키웠다 돌린다 (UIScale 자식 사용)
function Fx.punch(gui: GuiObject, kind: string?)
	local frames = Juice.punchFrames(kind or "button", reduced())
	if #frames == 0 then
		return
	end
	local scale = gui:FindFirstChild("Punch") :: UIScale?
	if not scale then
		scale = Make.new("UIScale", { Name = "Punch", Parent = gui })
	end
	local s = scale :: UIScale
	local first = frames[1]
	local t = tween(s, first[2], { Scale = first[1] })
	local back = frames[2]
	task.delay(first[2], function()
		tween(s, back[2], { Scale = back[1] }, Enum.EasingStyle.Back)
	end)
	return t
end

-- 월드 오브젝트 펀치 (유닛 몸통 등): 크기를 잠깐 키웠다 되돌린다
function Fx.punchPart(part: BasePart, kind: string?)
	local frames = Juice.punchFrames(kind or "unit", reduced())
	if #frames == 0 then
		return
	end
	local base = part.Size
	tween(part, frames[1][2], { Size = base * frames[1][1] })
	task.delay(frames[1][2], function()
		if part.Parent then
			tween(part, frames[2][2], { Size = base }, Enum.EasingStyle.Back)
		end
	end)
end

-- 숫자 팝업 (월드) ------------------------------------------------------------------

local function newPopupSlot(): PopupSlot
	local anchor: Part = Make.new("Part", {
		Name = "PopupAnchor",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = CFrame.new(0, -500, 0),
		Parent = popupFolder,
	})
	local gui: BillboardGui = Make.new("BillboardGui", {
		Size = UDim2.fromOffset(120, 36),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 220,
		Enabled = false,
		Parent = anchor,
	})
	local label: TextLabel = Make.label({
		Size = UDim2.fromScale(1, 1),
		TextStrokeTransparency = 0.2,
		Parent = gui,
	})
	return { anchor = anchor, gui = gui, label = label, tween = nil }
end

local function releasePopup(id: number)
	local slot = popupSlots[id]
	if slot then
		popupSlots[id] = nil
		slot.gui.Enabled = false
		slot.anchor.CFrame = CFrame.new(0, -500, 0)
		table.insert(freePopupSlots, slot)
	end
end

function Fx.popup(kind: Popups.Kind, amount: number, pos: Vector3)
	local t = now()
	for _, gone in Popups.prune(queue, t) do
		releasePopup(gone.id)
	end
	local entry, fresh = Popups.push(queue, kind, amount, pos.X, pos.Y, pos.Z, t)
	local slot = popupSlots[entry.id]
	if not slot then
		-- 새 항목이거나 가장 오래된 슬롯을 재사용한 경우
		for id, s in popupSlots do
			local alive = false
			for _, e in queue.entries do
				if e.id == id then
					alive = true
					break
				end
			end
			if not alive then
				popupSlots[id] = nil
				table.insert(freePopupSlots, s)
			end
		end
		slot = table.remove(freePopupSlots) or newPopupSlot()
		popupSlots[entry.id] = slot
	end
	local s = slot :: PopupSlot
	s.label.Text = Popups.text(entry.kind, entry.amount)
	s.label.TextColor3 = Popups.color(entry.kind)
	s.label.TextTransparency = 0
	s.anchor.CFrame = CFrame.new(entry.x, entry.y, entry.z)
	s.gui.StudsOffset = Vector3.new(0, 0, 0)
	s.gui.Enabled = true
	local rise = if reduced() then 0 else Juice.POPUP.rise
	if s.tween then
		pcall(function()
			s.tween:Cancel()
		end)
	end
	s.tween = tween(s.gui, Juice.POPUP.life, { StudsOffset = Vector3.new(0, rise, 0) })
	if not fresh then
		Fx.punch(s.label, "popup")
	end
	local id = entry.id
	local born = entry.bornAt
	task.delay(Juice.POPUP.life, function()
		-- 그 사이 합쳐져 갱신됐으면 그 갱신이 다시 예약한다
		if entry.bornAt == born and entry.id == id then
			for _, gone in Popups.prune(queue, now() + 1e-3) do
				releasePopup(gone.id)
			end
		end
	end)
end

-- 화면 가운데 큰 보상 팝업 (출석·퀘스트·결과 보석)
local rewardLabel = Make.label({
	Name = "RewardPopup",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.32),
	Size = UDim2.new(0.5, 0, 0, 64),
	TextColor3 = Theme.gold,
	TextStrokeTransparency = 0.2,
	Visible = false,
	ZIndex = 20,
	Parent = Root.gui,
})
local rewardToken = 0
function Fx.reward(text: string)
	rewardToken += 1
	local token = rewardToken
	rewardLabel.Text = text
	rewardLabel.TextTransparency = 0
	rewardLabel.Visible = true
	Fx.punch(rewardLabel, "popup")
	Fx.sound("reward")
	task.delay(1.6, function()
		if token == rewardToken then
			rewardLabel.Visible = false
		end
	end)
end

-- 파티클 ------------------------------------------------------------------------

local function emitterAt(i: number)
	local e = emitters[i]
	if e then
		return e
	end
	local part: Part = Make.new("Part", {
		Name = "Burst" .. i,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(0.5, 0.5, 0.5),
		CFrame = CFrame.new(0, -500, 0),
		Parent = fxFolder,
	})
	local emitter: ParticleEmitter = Make.new("ParticleEmitter", {
		Rate = 0,
		Lifetime = NumberRange.new(0.35, 0.7),
		Speed = NumberRange.new(8, 16),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
		Parent = part,
	})
	local entry = { part = part, emitter = emitter }
	emitters[i] = entry
	return entry
end

function Fx.burst(kind: string, pos: Vector3, color: Color3?)
	local n = Juice.particleCount(kind, reduced(), particleBudget, now())
	if n <= 0 then
		return
	end
	local e = emitterAt(nextEmitter)
	nextEmitter = nextEmitter % EMITTER_POOL + 1
	e.part.CFrame = CFrame.new(pos)
	pcall(function()
		e.emitter.Color = ColorSequence.new(color or Theme.accent2)
		e.emitter:Emit(n)
	end)
end

-- 테스트·디버그용 현황
function Fx.stats(): { popups: number, emitters: number, sounds: number }
	local p = 0
	for _ in popupSlots do
		p += 1
	end
	local s = 0
	for _ in sounds do
		s += 1
	end
	return { popups = p, emitters = #emitters, sounds = s }
end

function Fx.init()
	-- 모든 Make.button 누름에 펀치 + 클릭 소리
	Make.setPressHook(function(button: GuiObject)
		Fx.punch(button, "button")
		Fx.sound("click")
	end)
end

return Fx
