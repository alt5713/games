--!strict
-- 첫 3분 가이드: 화면 위쪽 짧은 문장 띠 + 눌러야 할 버튼 하이라이트 + 통통 튀는 화살표.
-- 월드 목표(튜토리얼 패드·내 첫 유닛)는 그 위에 BillboardGui 화살표를 띄운다.
-- 무엇을 보여 줄지는 shared/Meta/Guide.evaluate 가 정한다(스펙으로 테스트). 진행 판정은 서버 튜토리얼.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GuideLogic = require(ReplicatedStorage.Shared.Meta.Guide)
local Onboarding = require(ReplicatedStorage.Shared.Meta.Onboarding)
local Retention = require(ReplicatedStorage.Shared.Meta.Retention)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)
local Placement = require(script.Parent.Placement)
local UnitPanel = require(script.Parent.UnitPanel)
local UnitRenderer = require(script.Parent.UnitRenderer)
local Welcome = require(script.Parent.Welcome)

local Guide = {}

-- 왼쪽 위 안내 띠 (☰ 버튼 오른쪽·HUD 아래). 오른쪽 위는 웨이브 버튼·유닛 패널 자리라 비워 둔다.
-- 이름은 예전 튜토리얼 띠와 같게 유지
local hint = Make.panel({
	Name = "TutorialHint",
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0, 76, 0, 72),
	Size = UDim2.new(0.42, 0, 0, 64),
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = 0.05,
	Visible = false,
	ZIndex = 9,
	Parent = Root.gui,
}, { Make.new("UIStroke", { Color = Theme.gold, Thickness = 2 }) })
local hintLabel = Make.label({
	Name = "GuideText",
	Size = UDim2.fromScale(1, 1),
	TextWrapped = true,
	ZIndex = 9,
	Parent = hint,
})

-- 하이라이트·화살표는 UIScale 이 없는 별도 ScreenGui (대상의 AbsolutePosition 을 그대로 쓰기 위해)
local overlay: ScreenGui = Make.new("ScreenGui", {
	Name = "NeonBeatGuide",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	DisplayOrder = 10,
	Parent = Root.gui.Parent,
})
local highlight = Make.new("Frame", {
	Name = "GuideHighlight",
	BackgroundTransparency = 1,
	Visible = false,
	Parent = overlay,
}, {
	Make.new("UICorner", { CornerRadius = UDim.new(0, 12) }),
	Make.new("UIStroke", { Color = Theme.gold, Thickness = 4 }),
})
local arrow = Make.label({
	Name = "GuideArrow",
	Text = "▼",
	Size = UDim2.fromOffset(48, 48),
	AnchorPoint = Vector2.new(0.5, 1),
	TextColor3 = Theme.gold,
	TextStrokeTransparency = 0,
	Visible = false,
	Parent = overlay,
})

-- 월드 화살표 (패드·유닛 위)
local worldArrow: BillboardGui = Make.new("BillboardGui", {
	Name = "GuideWorldArrow",
	Size = UDim2.fromOffset(200, 90),
	StudsOffset = Vector3.new(0, 6, 0),
	AlwaysOnTop = true,
	Enabled = false,
	Parent = overlay,
})
local worldLabel = Make.label({
	Size = UDim2.fromScale(1, 1),
	Text = "▼",
	TextColor3 = Theme.gold,
	TextStrokeTransparency = 0,
	Parent = worldArrow,
})

local ARROW_GLYPH = { down = "▼", up = "▲", left = "◀", right = "▶" }
local current: GuideLogic.Hint? = nil
local bounce = 0

local function myFirstUnitId(): number?
	local me = Players.LocalPlayer.UserId
	for _, u in Store.get("units") or {} do
		if u.ownerId == me then
			return u.id
		end
	end
	return nil
end

local function selectedUnit(): any
	local id = Store.get("selectedUnitId")
	for _, u in Store.get("units") or {} do
		if u.id == id then
			return u
		end
	end
	return nil
end

function Guide.context(): GuideLogic.Context
	local profile = Store.get("profile")
	local snap = Store.get("snapshot")
	local sel = selectedUnit()
	local wavesCleared = 0
	if snap then
		wavesCleared = math.max(0, snap.wave - (if snap.simState == "running" then 1 else 0))
	end
	return {
		tutorial = if profile then profile.tutorial else nil,
		inMatch = Store.get("match") ~= nil,
		placing = Placement.isActive(),
		pointerChosen = Placement.hasPointer(),
		isTouch = Root.isTouch,
		hasOwnUnit = myFirstUnitId() ~= nil,
		unitSelected = sel ~= nil and sel.ownerId == Players.LocalPlayer.UserId,
		canAffordUpgrade = sel ~= nil and UnitPanel.upgradeState(sel).kind == "ready",
		simState = if snap then snap.simState else nil,
		wavesCleared = wavesCleared,
		dailyPopupOpen = Welcome.dailyOpen(),
	}
end

-- 하이라이트 대상 GUI (이름으로 찾음)
local function targetGui(name: string): GuiObject?
	local found = Root.gui:FindFirstChild(name, true)
	if not found or not found:IsA("GuiObject") then
		return nil
	end
	-- 부모 중 하나라도 숨겨져 있으면 화면에 없는 것
	local node: Instance? = found
	while node and node ~= Root.gui do
		if node:IsA("GuiObject") and not (node :: GuiObject).Visible then
			return nil
		end
		node = node.Parent
	end
	return found :: GuiObject
end

local function worldTarget(name: string): Instance?
	if name == "pad" then
		local lobby = workspace:FindFirstChild("Lobby")
		return if lobby then lobby:FindFirstChild(GuideLogic.PAD) else nil
	elseif name == "unit" then
		local id = myFirstUnitId()
		local folder = UnitRenderer.folder()
		local model: Instance? = if id then folder:FindFirstChild("Unit" .. id) else nil
		if model == nil then
			return nil
		end
		return (model :: Instance):FindFirstChild("Base")
	end
	return nil
end

local function refresh()
	local h = GuideLogic.evaluate(Guide.context())
	current = h
	local profile = Store.get("profile")
	if not h then
		highlight.Visible = false
		arrow.Visible = false
		worldArrow.Enabled = false
		-- 가이드가 끝나면 같은 자리에 "다음 목표" 를 항상 보여 준다
		if not profile then
			hint.Visible = false
			return
		end
		local snap = Store.get("snapshot")
		local goal = Retention.nextGoal(profile, Store.get("match") ~= nil, if snap then snap.wave else nil)
		local args = goal.args
		if args and args.quest then
			args = table.clone(args)
			args.quest = Store.t(args.quest, { n = args.n })
		end
		hintLabel.Text = Store.t("goal.prefix") .. "\n" .. Store.t(goal.key, args)
		hint:SetAttribute("Goal", goal.key)
		hint.Visible = true
		return
	end
	hint:SetAttribute("Goal", nil)
	local stepKey = if profile and Store.get("match") ~= nil then Onboarding.currentKey(profile) else nil
	local sentence = Store.t(h.textKey, h.args)
	hintLabel.Text = if stepKey then Store.t(stepKey) .. "\n" .. sentence else sentence
	hint.Visible = true
	arrow.Text = ARROW_GLYPH[h.arrow] or "▼"
	worldLabel.Text = sentence .. "\n▼"
end

local function follow(dt: number)
	local h = current
	if not h or not h.target then
		-- 대상이 없으면 이미 숨겨져 있을 때 아무것도 쓰지 않는다 (매 프레임 비용 0)
		if highlight.Visible or arrow.Visible or worldArrow.Enabled then
			highlight.Visible = false
			arrow.Visible = false
			worldArrow.Enabled = false
		end
		return
	end
	bounce += dt
	local wobble = if Store.get("reducedMotion") then 0 else math.abs(math.sin(bounce * 5)) * 10
	if h.world then
		highlight.Visible = false
		arrow.Visible = false
		local adornee = worldTarget(h.target)
		worldArrow.Adornee = adornee :: any
		worldArrow.Enabled = adornee ~= nil
		worldArrow.StudsOffset = Vector3.new(0, 6 + wobble / 10, 0)
		return
	end
	worldArrow.Enabled = false
	local gui = targetGui(h.target)
	if not gui then
		highlight.Visible = false
		arrow.Visible = false
		return
	end
	local target = gui :: GuiObject
	local pos, size = target.AbsolutePosition, target.AbsoluteSize
	highlight.Position = UDim2.fromOffset(pos.X - 6, pos.Y - 6)
	highlight.Size = UDim2.fromOffset(size.X + 12, size.Y + 12)
	highlight.Visible = true
	arrow.Visible = true
	if h.arrow == "right" then
		-- 오른쪽 버튼: 왼쪽에서 가리키는 ▶
		arrow.AnchorPoint = Vector2.new(1, 0.5)
		arrow.Position = UDim2.fromOffset(pos.X - 8 - wobble, pos.Y + size.Y / 2)
	else
		arrow.AnchorPoint = Vector2.new(0.5, 1)
		arrow.Position = UDim2.fromOffset(pos.X + size.X / 2, pos.Y - 8 - wobble)
	end
end

function Guide.current(): GuideLogic.Hint?
	return current
end

function Guide.init()
	for _, key in
		{ "profile", "match", "placing", "selectedUnitId", "units", "lang", "dailyPopup", "pointer" }
	do
		Store.on(key, refresh)
	end
	local lastSim: string? = nil
	local lastVolts = -1
	local lastWave = -1
	Store.on("snapshot", function(snap)
		-- 인터미션 ↔ 진행, 볼트 변화(업그레이드 가능 여부)일 때만 다시 판정
		if snap and (snap.simState ~= lastSim or snap.volts ~= lastVolts or snap.wave ~= lastWave) then
			lastSim, lastVolts, lastWave = snap.simState, snap.volts, snap.wave
			refresh()
		end
	end)
	RunService.RenderStepped:Connect(follow)
	refresh()
end

return Guide
