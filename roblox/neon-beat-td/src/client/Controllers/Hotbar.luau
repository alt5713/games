--!strict
-- 유닛 핫바: 로드아웃 슬롯 버튼. 누르면 배치 모드. 화면 폭/터치에 맞춰 크기 조정.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ButtonState = require(ReplicatedStorage.Shared.UI.ButtonState)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local UnitDefs = require(ReplicatedStorage.Shared.Units.UnitDefs)
local Make = require(script.Parent.Parent.UI.Make)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)
local Fx = require(script.Parent.Fx)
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

type SlotButton = {
	button: TextButton,
	cost: number,
	defId: string,
	title: string,
	rarity: string,
	evolved: boolean,
}
local buttons: { SlotButton } = {}

-- 내가 이미 놓은 같은 종류 유닛 수 (배치 한도 표시용)
local function ownedCount(defId: string): number
	local me = game:GetService("Players").LocalPlayer.UserId
	local n = 0
	for _, u in Store.get("units") or {} do
		if u.ownerId == me and u.defId == defId then
			n += 1
		end
	end
	return n
end

function Hotbar.slotState(entry: SlotButton): ButtonState.State
	local snap = Store.get("snapshot")
	local def = UnitDefs.byId[entry.defId]
	return ButtonState.evaluate({
		cost = entry.cost,
		have = if snap then snap.volts else 0,
		maxed = ownedCount(entry.defId) >= def.placementLimit,
	})
end

-- 볼트 변화에 따라 상태(가능/부족/최대) 표시만 갱신 (버튼을 다시 만들지 않음 → 누르는 중인 버튼이 사라지지 않게)
local function refreshAffordable()
	for _, entry in buttons do
		local st = Hotbar.slotState(entry)
		Make.applyState(entry.button, st)
		local costLine = st.glyph .. " ⚡" .. entry.cost
		if st.kind == "short" then
			costLine ..= " (-" .. st.missing .. ")"
		elseif st.kind == "maxed" then
			costLine = st.glyph .. " " .. Store.t("state.maxed")
		end
		entry.button.Text = entry.title .. "\n" .. costLine
		-- 등급 색 테두리는 유지 (상태는 배경·글자·기호로 표시)
		local stroke = entry.button:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if st.kind == "ready" then Theme.rarity[entry.rarity] else stroke.Color
			stroke.Thickness = if entry.evolved then 3 else 1.5
		end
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
		local entryButton: SlotButton = {
			button = btn,
			cost = cost,
			defId = entry.defId,
			title = key .. name,
			rarity = def.rarity,
			evolved = entry.evolved,
		}
		table.insert(buttons, entryButton)
		btn.Activated:Connect(function()
			local st = Hotbar.slotState(entryButton)
			if st.kind ~= "ready" then
				-- 부족/최대: 배치 모드로 들어가지 않고 이유를 바로 알려 준다
				Fx.punch(btn, "deny")
				Fx.sound("deny")
				return
			end
			Placement.begin(slot, entry)
		end)
	end
	refreshAffordable()
end

local lastVolts = -1
function Hotbar.init()
	Store.on("profile", rebuild)
	Store.on("lang", rebuild)
	Store.on("units", function()
		refreshAffordable()
	end)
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
