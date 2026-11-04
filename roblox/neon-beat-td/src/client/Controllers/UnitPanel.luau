--!strict
-- 유닛 선택 패널: 업그레이드(비용) / 판매(환급) / 타겟팅 전환. 내 유닛만 조작 가능(서버도 검증).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ButtonState = require(ReplicatedStorage.Shared.UI.ButtonState)
local Targeting = require(ReplicatedStorage.Shared.Units.Targeting)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local UnitDefs = require(ReplicatedStorage.Shared.Units.UnitDefs)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)
local Fx = require(script.Parent.Fx)
local Placement = require(script.Parent.Placement)
local UnitRenderer = require(script.Parent.UnitRenderer)

local UnitPanel = {}

-- 오른쪽 위 (매치 버튼 묶음 자리). 열려 있는 동안 웨이브·배속 버튼은 숨는다. 버튼 2×2 → 휴대폰 가로 화면에 들어감
local PANEL_W = 300
local panel = Make.panel({
	Name = "UnitPanel",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -Layout.EDGE, 0, 72),
	Size = UDim2.fromOffset(PANEL_W, 20 + 30 + 6 + 2 * (Layout.BUTTON_H + 6)),
	Visible = false,
	Parent = Root.gui,
})
local title = Make.label({ Size = UDim2.new(1, 0, 0, 30), Parent = panel })
local grid = Make.new("Frame", {
	Name = "Buttons",
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 36),
	Size = UDim2.new(1, 0, 0, 2 * (Layout.BUTTON_H + 6)),
	Parent = panel,
}, {
	Make.new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -3, 0, Layout.BUTTON_H),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local upgradeBtn = Make.button({
	Name = "Upgrade",
	LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, Layout.BUTTON_H),
	Parent = grid,
})
local sellBtn =
	Make.button({ Name = "Sell", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, Layout.BUTTON_H), Parent = grid })
local targetBtn = Make.button({
	Name = "Target",
	LayoutOrder = 3,
	Size = UDim2.new(1, 0, 0, Layout.BUTTON_H),
	Parent = grid,
})
local closeBtn = Make.button({
	Name = "ClosePanel",
	LayoutOrder = 4,
	Size = UDim2.new(1, 0, 0, Layout.BUTTON_H),
	BackgroundColor3 = Theme.panel,
	Parent = grid,
})

local function selectedUnit()
	local id = Store.get("selectedUnitId")
	if not id then
		return nil
	end
	for _, u in Store.get("units") do
		if u.id == id then
			return u
		end
	end
	return nil
end

local function render()
	local u = selectedUnit()
	panel.Visible = u ~= nil
	if not u then
		return
	end
	local def = UnitDefs.byId[u.defId]
	local lang = Store.get("lang")
	local name = if u.evolved then def.evoName[lang] or def.evoName.en else def.name[lang] or def.name.en
	title.Text = name .. " " .. Store.t("unit.level", { n = u.level })
	title.TextColor3 = Theme.rarity[def.rarity]
	local mine = u.ownerId == Players.LocalPlayer.UserId
	local st = UnitPanel.upgradeState(u)
	local nextLevel = def.levels[u.level + 1]
	upgradeBtn.Text = if nextLevel
		then ButtonState.label("⬆ " .. Store.t("unit.upgrade", { cost = nextLevel.cost }), st, Store.t)
		else st.glyph .. " " .. Store.t("unit.maxLevel")
	Make.applyState(upgradeBtn, st)
	sellBtn.Text = "💰 " .. Store.t("unit.sell", { refund = UnitDefs.sellValue(def, u.level) })
	targetBtn.Text = "🎯 " .. Store.t("target." .. u.targeting)
	for _, b in { upgradeBtn, sellBtn, targetBtn } do
		b.Visible = mine
	end
	upgradeBtn.Active = nextLevel ~= nil
	closeBtn.Text = Store.t("menu.close")
end

-- 업그레이드 버튼 상태: 가능 / 볼트 부족 / 최대 레벨
function UnitPanel.upgradeState(u: any): ButtonState.State
	local def = UnitDefs.byId[u.defId]
	local nextLevel = def.levels[u.level + 1]
	local snap = Store.get("snapshot")
	return ButtonState.evaluate({
		maxed = nextLevel == nil,
		cost = if nextLevel then nextLevel.cost else nil,
		have = if snap then snap.volts else 0,
	})
end

function UnitPanel.init()
	upgradeBtn.Activated:Connect(function()
		local u = selectedUnit()
		if u then
			if UnitPanel.upgradeState(u).kind ~= "ready" then
				Fx.punch(upgradeBtn, "deny")
				Fx.sound("deny")
				return
			end
			Net.fire("UpgradeUnit", u.id)
		end
	end)
	sellBtn.Activated:Connect(function()
		local u = selectedUnit()
		if u then
			Net.fire("SellUnit", u.id)
			Store.set("selectedUnitId", nil)
		end
	end)
	targetBtn.Activated:Connect(function()
		local u = selectedUnit()
		if u then
			local i = table.find(Targeting.MODES, u.targeting) or 0
			Net.fire("SetTargeting", u.id, Targeting.MODES[i % #Targeting.MODES + 1])
		end
	end)
	closeBtn.Activated:Connect(function()
		Store.set("selectedUnitId", nil)
	end)
	Store.on("units", render)
	Store.on("selectedUnitId", render)
	local lastVolts = -1
	Store.on("snapshot", function(snap)
		-- 볼트가 바뀌면 업그레이드 가능/부족 표시를 다시 그린다
		if snap and snap.volts ~= lastVolts and Store.get("selectedUnitId") then
			lastVolts = snap.volts
			render()
		end
	end)
	Store.on("lang", render)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or Placement.isActive() or Store.get("match") == nil then
			return
		end
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
			return
		end
		local camera = workspace.CurrentCamera
		local ray = camera:ScreenPointToRay(input.Position.X, input.Position.Y)
		params.FilterDescendantsInstances = { UnitRenderer.folder() }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
		local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
		local id = model and model:GetAttribute("UnitId")
		if id then
			Store.set("selectedUnitId", id)
		end
	end)
end

return UnitPanel
