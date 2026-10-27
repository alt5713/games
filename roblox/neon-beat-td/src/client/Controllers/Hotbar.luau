--!strict
-- 유닛 핫바: 로드아웃 슬롯 버튼. 누르면 배치 모드. 화면 폭/터치에 맞춰 크기 조정.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local UnitDefs = require(ReplicatedStorage.Shared.Units.UnitDefs)
local Make = require(script.Parent.Parent.UI.Make)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)
local Placement = require(script.Parent.Placement)

local Hotbar = {}

local frame = Make.new("Frame", {
	Name = "Hotbar",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Visible = false,
	Parent = Root.gui,
})
local grid = Make.new("UIGridLayout", {
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = frame,
})

local function entries(): { { defId: string, evolved: boolean } }
	local match = Store.get("match")
	if match and match.loadout then
		return match.loadout -- 서버가 매치 시작 때 고정한 로드아웃
	end
	local profile = Store.get("profile")
	local out = {}
	if not profile then
		return out
	end
	for i, uid in profile.loadout do
		if i > (profile.slotCount or 4) then
			break
		end
		local u = profile.units[uid]
		if u then
			table.insert(out, { defId = u.defId, evolved = u.evolved })
		end
	end
	return out
end

local buttons: { { button: TextButton, cost: number } } = {}

-- 볼트 변화에 따라 구매 가능 표시만 갱신 (버튼을 다시 만들지 않음 → 누르는 중인 버튼이 사라지지 않게)
local function refreshAffordable()
	local snap = Store.get("snapshot")
	local volts = if snap then snap.volts else 0
	for _, entry in buttons do
		local affordable = volts >= entry.cost
		entry.button.BackgroundColor3 = if affordable then Theme.panelLight else Theme.panel
		entry.button.TextColor3 = if affordable then Theme.text else Theme.textDim
	end
end

local function rebuild()
	for _, child in frame:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	table.clear(buttons)
	local list = entries()
	local layout = Layout.hotbar(math.max(#list, 1), Root.viewport().X, Root.isTouch, Root.uiScale())
	grid.CellSize = UDim2.fromOffset(layout.buttonSize, layout.buttonSize)
	grid.CellPadding = UDim2.fromOffset(layout.spacing, layout.spacing)
	frame.Size = UDim2.fromOffset(layout.totalWidth, layout.rows * (layout.buttonSize + layout.spacing))
	local lang = Store.get("lang")
	for slot, entry in list do
		local def = UnitDefs.byId[entry.defId]
		local cost = def.levels[1].cost
		local name = if entry.evolved
			then def.evoName[lang] or def.evoName.en
			else def.name[lang] or def.name.en
		local key = if slot <= 9 then tostring(slot) .. ". " else ""
		local btn = Make.button({
			Name = "Slot" .. slot,
			LayoutOrder = slot,
			Text = key .. name .. "\n⚡" .. cost,
			Parent = frame,
		})
		table.insert(buttons, { button = btn, cost = cost })
		local stroke = btn:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = Theme.rarity[def.rarity]
			stroke.Thickness = if entry.evolved then 3 else 1.5
		end
		btn.Activated:Connect(function()
			Placement.begin(slot, entry)
		end)
	end
	refreshAffordable()
end

local lastVolts = -1
function Hotbar.init()
	Store.on("profile", rebuild)
	Store.on("lang", rebuild)
	Store.on("match", function(m)
		frame.Visible = m ~= nil
		rebuild()
	end)
	Store.on("snapshot", function(snap)
		if snap and snap.volts ~= lastVolts then
			lastVolts = snap.volts
			refreshAffordable()
		end
	end)
	-- 숫자 키로 슬롯 선택 (PC)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or Store.get("match") == nil then
			return
		end
		local n = input.KeyCode.Value - Enum.KeyCode.One.Value + 1
		local list = entries()
		if n >= 1 and n <= #list then
			Placement.begin(n, list[n])
		end
	end)
end

return Hotbar
