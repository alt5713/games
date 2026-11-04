--!strict
-- 비트 펄스 + 박자 탭(하이프 게이지).
-- 서버 스냅샷의 beatSteps/serverTime 으로 BeatSync 를 보정해 화면 펄스가 서버 박자와 어긋나지 않게 한다.
-- 탭: 화면 버튼(모바일 큰 버튼) 또는 Space / 게임패드 X.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeatClock = require(ReplicatedStorage.Shared.Beat.BeatClock)
local BeatSync = require(ReplicatedStorage.Shared.Beat.BeatSync)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local ServerTime = require(ReplicatedStorage.Shared.Util.ServerTime)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local BeatController = {}

local sync: BeatSync.BeatSync? = nil
local lastTapBeat = -1

local holder = Make.new("Frame", {
	Name = "Beat",
	BackgroundTransparency = 1,
	-- 왼쪽 아래 (오른쪽 아래는 유닛 패널·웨이브 버튼 자리). 매치 중 세로 메뉴는 접혀 있다
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 16, 1, -110), -- 가이드 띠 아래 · 핫바 왼쪽
	Size = UDim2.fromOffset(Layout.TAP_BUTTON, Layout.TAP_BUTTON + 30),
	Visible = false,
	Parent = Root.gui,
})
local ring = Make.new("Frame", {
	Name = "Ring",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, Layout.TAP_BUTTON / 2),
	Size = UDim2.fromOffset(Layout.TAP_BUTTON, Layout.TAP_BUTTON),
	BackgroundTransparency = 1,
	Parent = holder,
}, {
	Make.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
	Make.new("UIStroke", { Color = Theme.accent, Thickness = 3 }),
})
local tapButton: TextButton = Make.button({
	Name = "Tap",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, Layout.TAP_BUTTON / 2),
	Size = UDim2.fromOffset(Layout.TAP_BUTTON - 12, Layout.TAP_BUTTON - 12),
	BackgroundColor3 = Theme.accent2,
	TextColor3 = Theme.background,
	Parent = holder,
})
local meter = Make.label({
	Name = "Hype",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, 0),
	Size = UDim2.new(1, 40, 0, 24),
	TextColor3 = Theme.gold,
	Parent = holder,
})

local function refreshText()
	tapButton.Text = Store.t("beat.tap")
end

local function tap()
	local s = sync
	if not s or Store.get("match") == nil then
		return
	end
	local beat = s:nearestBeat()
	if beat <= lastTapBeat then
		return -- 같은 박을 두 번 보내지 않는다 (서버도 거부)
	end
	lastTapBeat = beat
	Net.fire("BeatTap", beat)
end

local function pulse(beat: number)
	local drop = BeatClock.isDrop(beat)
	local stroke = ring:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if drop then Theme.gold else Theme.accent
	end
	if Store.get("reducedMotion") then
		ring.Size = UDim2.fromOffset(Layout.TAP_BUTTON, Layout.TAP_BUTTON)
		return
	end
	local grow = if drop then 1.35 else 1.15
	ring.Size = UDim2.fromOffset(Layout.TAP_BUTTON * grow, Layout.TAP_BUTTON * grow)
end

local function onRender(dt: number)
	local s = sync
	if not s then
		return
	end
	local pos, newBeat = s:update(dt)
	if newBeat then
		pulse(newBeat)
	end
	-- 펄스 감쇠: 박 위치의 소수부로 크기를 줄인다 (프레임레이트와 무관)
	if not Store.get("reducedMotion") then
		local frac = pos - math.floor(pos)
		local k = 1 + 0.15 * math.max(0, 1 - frac * 4)
		ring.Size = UDim2.fromOffset(Layout.TAP_BUTTON * k, Layout.TAP_BUTTON * k)
	end
end

local function onMatch(match: any)
	holder.Visible = match ~= nil
	lastTapBeat = -1
	sync = if match then BeatSync.new(match.bpm or 120) else nil
	meter.Text = Store.t("beat.hypeMeter", { n = 0, max = BeatClock.HYPE_MAX })
end

local function onSnapshot(snap: any)
	local s = sync
	if not s or not snap then
		return
	end
	s:onSnapshot(snap.beatSteps, snap.serverTime, ServerTime.now(), snap.speed, snap.status == "playing")
	if snap.hypeBeats > 0 then
		meter.Text = Store.t("beat.hype")
	else
		meter.Text = Store.t("beat.hypeMeter", { n = snap.hypeMeter, max = BeatClock.HYPE_MAX })
	end
end

function BeatController.onTapResult(e: any)
	local key = "beat." .. tostring(e.judgement)
	tapButton.Text = Store.t(key)
	task.delay(0.35, refreshText)
end

function BeatController.init()
	refreshText()
	Store.on("lang", refreshText)
	Store.on("match", onMatch)
	Store.on("snapshot", onSnapshot)
	tapButton.Activated:Connect(tap)
	ContextActionService:BindAction("NeonBeatTap", function(_name, state)
		if state == Enum.UserInputState.Begin then
			tap()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Space, Enum.KeyCode.ButtonX)
	RunService.RenderStepped:Connect(onRender)
end

return BeatController
