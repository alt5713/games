--!strict
--[[
	작업대 조작(퍼즐·자유 모드 공용): 조각 고르기 → 고스트 미리보기 → 놓기/빼기.
	  - PC: 마우스로 자리 고르기, 왼쪽 클릭 놓기, 오른쪽 클릭 빼기
	        R 돌리기 · T 눕히기(카메라 기준) · Q/E 아래/위층 · Z/C 시점 · V 위에서 · Backspace 되돌리기 · H 힌트 · 1~9 조각
	  - 모바일(터치): 판 위를 손가락으로 누른 채 끌면 고스트가 따라온다 → 큰 "놓기" 버튼.
	        트레이의 조각을 눌러 판 위로 끌어다 놓으면 바로 놓기(놓을 수 없는 자리면 안 놓음).
	        조각을 누르고 "빼기", 두 손가락 벌리기/모으기로 확대·축소.
	        버튼 배치는 Game/Layout(엄지 영역 2×2 큰 버튼, 나머지 48px 이상, 더보기 패널)을 따른다.
	고스트는 놓을 수 있으면 조각 색, 겹치거나 범위 밖이면 빨강. 실제 판정은 서버가 한다.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)
local Targets = require(script.Parent.Parent.UI.Targets)
local CameraRig = require(script.Parent.CameraRig)
local Fx = require(script.Parent.Fx)
local Toast = require(script.Parent.Toast)

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Levels)
local Pieces = require(Shared.Puzzle.Pieces)
local Rotation = require(Shared.Puzzle.Rotation)
local Shape = require(Shared.Puzzle.Shape)
local Solver = require(Shared.Puzzle.Solver)
local ButtonState = require(Shared.Game.ButtonState)
local Feel = require(Shared.Game.Config.Feel)
local Layout = require(Shared.Game.Layout)
local Milestones = require(Shared.Puzzle.Milestones)
local Pacing = require(Shared.Game.Pacing)
local HoverCache = require(Shared.Game.HoverCache)
local Sandbox = require(Shared.Game.Sandbox)
local Skins = require(Shared.Game.Config.Skins)
local Strings = require(Shared.Game.Locale.Strings)
local Visual = require(Shared.Game.Visual)

local Builder = {}

local player = Players.LocalPlayer

local root: Frame
local tray: ScrollingFrame
local infoLabel: TextLabel
local tipLabel: TextLabel
local controls: Frame
local sandboxPanel: Frame
local versusLabel: TextLabel
local hintButton: TextButton
local skipButton: TextButton
local buttonsByKey: { [string]: TextButton } = {}
local moreButton: TextButton
local morePanel: Frame
local touchLayout: Layout.TouchLayout? = nil
local trayCellSize = Vector2.new(86, 96)
local trayDrag = false
local trayDragLeft = false -- 트레이 밖(판 쪽)으로 손가락이 나갔는지: 그냥 누르기만 하면 놓지 않는다
local touchDragging = false

local board: { [string]: any }? = nil
local boardModel: Model? = nil
local occupied: { [number]: number } = {}
local selected: string? = nil
local rot = 1
local layer = 0
local timerBase = 0
local pointer: Vector2? = nil
local pointerIsViewport = true

local ghostFolder: Folder
local ghost: Model? = nil
local ghostSignature = ""
local hover: { valid: boolean, offset: { number }?, removeId: number? } = { valid = false }
local hintModel: Model? = nil
local hintCooldownUntil = 0
local skipCooldownUntil = 0
local lastInfoAt = 0
local layersDone: { [number]: boolean } = {}
local lastProgressAt = 0
local boardVersion = 0
local lastHoverKey: HoverCache.Key? = nil
local rayParams: RaycastParams? = nil
local rayParamsFor: Model? = nil
local nudged: { [string]: boolean } = {}
local hintUntil = 0
local sandboxSlot = 1
local sandboxTitle = 1
local titleKeys: { string } = {}
for key in Sandbox.TITLES :: { [string]: string } do
	table.insert(titleKeys, key :: string)
end
table.sort(titleKeys)

local function skinKey(): string
	local state = Store.state
	return if state and state.skin then state.skin else Skins.DEFAULT
end

local function origin(): Vector3
	return if board then board.origin else Vector3.zero
end

-- ── 회전(카메라 기준 눕히기) ─────────────────────────────

local function yawPower(k: number): number
	local r = 1
	for _ = 1, k % 4 do
		r = Rotation.yaw(r)
	end
	return r
end

local function rotateYaw()
	rot = Rotation.yaw(rot)
	Fx.sound("rotate")
	Fx.punch(buttonsByKey.rotate)
end

local function rotateTilt()
	local k = CameraRig.yawStep
	local yk = yawPower(k)
	local tilt = Rotation.compose(Rotation.compose(yk, Rotation.pitch(1)), Rotation.inverse(yk))
	rot = Rotation.compose(tilt, rot)
	Fx.sound("rotate", Feel.SOUNDS.rotate.speed * 0.85)
	Fx.punch(buttonsByKey.tilt)
end

-- ── 판 상태 ─────────────────────────────────────────────

local function rebuildOccupied()
	occupied = {}
	if board == nil then
		return
	end
	for _, p in board.placements do
		for _, c in Solver.placementCells(p) do
			occupied[Shape.key(c.x, c.y, c.z)] = p.id
		end
	end
end

local function countOf(key: string): number
	if board == nil then
		return 0
	end
	if board.unlimited then
		return if board.allowed and board.allowed[key] then math.huge else 0
	end
	return board.inventory[key] or 0
end

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostSignature = ""
end

local function clearHint()
	if hintModel then
		hintModel:Destroy()
		hintModel = nil
	end
end

local function thumbnail(parent: Instance, key: string)
	local viewport = Make.new("ViewportFrame", {
		Size = UDim2.new(1, 0, 0.7, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local cells = Pieces.oriented(key, 1)
	local model = Visual.buildPiece(Vector3.zero, key, cells, skinKey(), { canQuery = false })
	model.Parent = viewport
	local camera = Instance.new("Camera")
	local center = model:GetBoundingBox().Position
	local size = model:GetExtentsSize().Magnitude
	camera.CFrame = CFrame.lookAt(center + Vector3.new(size * 0.9, size * 0.8, size * 1.1), center)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local function renderTray()
	Make.clear(tray)
	if board == nil then
		return
	end
	local index = 0
	for _, def in Pieces.list do
		local count = countOf(def.key)
		local show = if board.unlimited then count > 0 else board.inventory[def.key] ~= nil
		if show then
			index += 1
			local isSelected = selected == def.key
			local button = Make.new("TextButton", {
				Name = def.key,
				Text = "",
				AutoButtonColor = true,
				Size = UDim2.fromOffset(trayCellSize.X, trayCellSize.Y),
				LayoutOrder = index,
				BackgroundColor3 = if isSelected
					then Theme.ACCENT
					elseif count > 0 then Theme.ROW
					else Theme.DISABLED,
				Parent = tray,
			}, {
				Make.corner(12),
				Make.stroke(if isSelected then Theme.TEXT else nil, if isSelected then 3 else 2),
			})
			thumbnail(button, def.key)
			local name = Strings.named("piece", def.key, def.name)
			local countText = if board.unlimited
				then name
				else Strings.format("ui.piece_count", { name = name, count = count })
			Make.label(("%d %s"):format(index, countText), {
				Size = UDim2.new(1, -6, 0.28, 0),
				Position = UDim2.new(0, 3, 0.7, 0),
				Parent = button,
			})
			button.Activated:Connect(function()
				if count > 0 then
					selected = def.key
					clearGhost()
					renderTray()
					Fx.sound("pick")
				else
					Fx.sound("error")
				end
			end)
			-- 터치: 트레이에서 판 위로 끌어다 놓기
			button.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch and count > 0 then
					selected = def.key
					trayDrag = true
					trayDragLeft = false
					clearGhost()
				end
			end)
		end
	end
end

local function refreshInfo()
	if board == nil then
		return
	end
	local level = board.levelId and Levels.byId[board.levelId]
	local parts = {}
	if level then
		table.insert(
			parts,
			Strings.format(
				"ui.level_label",
				{ number = level.number, name = Strings.named("level", level.id, level.name) }
			)
		)
	elseif board.mode == "sandbox" then
		table.insert(parts, Strings.get("ui.sandbox"))
	end
	table.insert(parts, Strings.format("ui.moves", { moves = board.moves }))
	if board.total > 0 then
		table.insert(parts, ("%d/%d"):format(board.filled, board.total))
	end
	local t = if board.locked then 0 elseif board.finished then board.elapsed else os.clock() - timerBase
	if board.mode ~= "sandbox" then
		table.insert(parts, Strings.format("ui.time", { time = math.floor(t) }))
	end
	local state = Store.state
	if board.hintsAllowed and state then
		local hints = state.hints
		table.insert(
			parts,
			if hints.unlimited
				then Strings.get("ui.unlimited_hints")
				else Strings.format("ui.free_hints", { free = hints.free, tokens = hints.tokens })
		)
	end
	infoLabel.Text = table.concat(parts, "   ·   ")
	-- 힌트·건너뛰기 버튼: 가능 / 부족 / 쿨다운을 색 + 글자로
	local now = os.clock()
	local hintView = ButtonState.hint(
		if state then state.hints else nil,
		board.hintsAllowed == true and not board.finished,
		hintCooldownUntil - now
	)
	Make.applyState(hintButton, hintView, Theme.ACCENT)
	local skipInfo = nil
	if state then
		local skip = state.skip
		skipInfo = {
			tokens = state.skipTokens or 0,
			free = if skip then skip.free else 0,
			waitLeft = if skip then math.max(0, skip.minSeconds - t) else 0,
		}
	end
	local skipView =
		ButtonState.skip(skipInfo, board.skipAllowed == true and not board.finished, skipCooldownUntil - now)
	Make.applyState(skipButton, skipView, Theme.ROW)
	-- 막힘 안내(Game/Pacing): 진전 없이 오래 있으면 힌트 → (힌트가 없으면) 건너뛰기를 깜빡인다
	local nudge = if board.finished
			or board.locked
			or board.mode == "sandbox"
		then "none"
		else Pacing.nudge(now - lastProgressAt, hintView.state == "ready", skipView.state == "ready")
	Fx.pulse(hintButton, nudge == "hint")
	Fx.pulse(skipButton, nudge == "skip")
	if nudge ~= "none" and not nudged[nudge] then
		nudged[nudge] = true
		Toast.show(Strings.get(if nudge == "hint" then "msg.stuck_hint" else "msg.stuck_skip"), Theme.ACCENT)
	end
end

local function renderVersus()
	local v = Store.versus
	if board == nil or board.mode ~= "versus" or v == nil then
		versusLabel.Visible = false
		return
	end
	versusLabel.Visible = true
	local lines = {}
	if v.state == "countdown" then
		table.insert(lines, Strings.format("ui.versus_wait", { sec = math.ceil(v.startIn) }))
	end
	for _, p in v.players do
		local mark = if p.finished
			then " " .. Strings.format("ui.finished_time", { time = ("%.1f"):format(p.time) })
			else ""
		table.insert(
			lines,
			Strings.format("ui.versus_opponent", { name = p.name, filled = p.filled, total = p.total })
				.. mark
		)
	end
	if v.state == "playing" then
		table.insert(lines, Strings.format("ui.time", { time = math.floor(v.timeLeft) }))
	elseif v.state == "done" then
		local winner = nil
		for _, p in v.players do
			if p.userId == v.winner then
				winner = p.name
			end
		end
		table.insert(
			lines,
			if winner
				then Strings.format("ui.versus_win", { name = winner })
				else Strings.get("ui.versus_draw")
		)
	end
	versusLabel.Text = table.concat(lines, "\n")
end

function Builder.setBoard(payload: { [string]: any }?)
	local previous = board
	board = payload
	clearGhost()
	if payload == nil then
		root.Visible = false
		boardModel = nil
		selected = nil
		clearHint()
		CameraRig.setFocus(nil)
		return
	end
	root.Visible = true
	boardVersion += 1 -- 판이 바뀌면 고스트를 다시 계산
	timerBase = os.clock() - payload.elapsed
	boardModel = workspace:WaitForChild("Boards"):WaitForChild("Board_" .. player.UserId, 5) :: Model?
	rebuildOccupied()
	if previous == nil or previous.levelId ~= payload.levelId or previous.mode ~= payload.mode then
		selected = nil
		rot = 1
		layer = 0
		clearHint()
		local b = payload.bounds
		local cell = Visual.CELL
		local center = payload.origin
			+ Vector3.new((b.minX + b.maxX + 1) * cell / 2, 2 * cell, (b.minZ + b.maxZ + 1) * cell / 2)
		CameraRig.setFocus(center, math.max(b.maxX - b.minX, b.maxZ - b.minZ, b.maxY) * cell / 2)
		local level = payload.levelId and Levels.byId[payload.levelId]
		tipLabel.Text = if level and level.tip then Strings.named("tip", level.id, level.tip) else ""
		tipLabel.Visible = tipLabel.Text ~= ""
	end
	-- 다 쓴 조각은 선택 해제
	if selected and countOf(selected) <= 0 then
		selected = nil
	end
	if selected == nil then
		for _, def in Pieces.list do
			if countOf(def.key) > 0 then
				selected = def.key
				break
			end
		end
	end
	if previous and #payload.placements ~= #previous.placements then
		clearHint()
	end
	Builder.feedback(previous, payload)
	sandboxPanel.Visible = payload.mode == "sandbox"
	renderTray()
	refreshInfo()
	renderVersus()
end

function Builder.showHint(hint: { [string]: any })
	clearHint()
	if board == nil then
		return
	end
	hintUntil = os.clock() + 8
	lastProgressAt = os.clock() -- 힌트를 받으면 다시 생각할 시간을 준다
	if hint.kind == "place" and hint.placement then
		local p = hint.placement
		selected = p.piece
		rot = p.rot
		layer = 0
		local model = Visual.buildPiece(origin(), p.piece, Solver.placementCells(p), skinKey(), {
			color = Visual.rgb(Skins.HINT),
			transparency = 0.35,
			material = Enum.Material.Neon,
			canQuery = false,
		})
		model.Parent = ghostFolder
		hintModel = model
		renderTray()
	elseif hint.kind == "remove" and hint.removeId and boardModel then
		local pieces = boardModel:FindFirstChild("Pieces")
		local target = pieces and pieces:FindFirstChild("p_" .. hint.removeId)
		if target then
			local model = Instance.new("Model")
			local box = Instance.new("SelectionBox")
			box.Color3 = Visual.rgb(Skins.HINT)
			box.LineThickness = 0.2
			box.Adornee = target :: any
			box.Parent = model
			model.Parent = ghostFolder
			hintModel = model
		end
	end
end

-- ── 고스트 ──────────────────────────────────────────────

local function rayFromPointer(): Ray?
	local camera = workspace.CurrentCamera
	if pointerIsViewport or pointer == nil then
		local location = UserInputService:GetMouseLocation()
		return camera:ViewportPointToRay(location.X, location.Y)
	end
	local p = pointer :: Vector2
	return camera:ScreenPointToRay(p.X, p.Y)
end

local function computeHover()
	hover = { valid = false }
	if board == nil or boardModel == nil or board.finished or board.locked then
		return
	end
	local ray = rayFromPointer()
	if ray == nil then
		return
	end
	-- RaycastParams 는 판 모델이 바뀔 때만 새로 만든다(매 프레임 생성하지 않음)
	if rayParams == nil or rayParamsFor ~= boardModel then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { boardModel :: Model }
		rayParams, rayParamsFor = params, boardModel
	end
	local result = workspace:Raycast(ray.Origin, ray.Direction * 600, rayParams :: RaycastParams)
	if result == nil then
		return
	end
	local inst = result.Instance
	local o = origin()
	local cx, cy, cz
	local placementId = inst:GetAttribute("PlacementId")
	if inst.Name == "S" and typeof(inst:GetAttribute("Cell")) == "Vector3" then
		local c = inst:GetAttribute("Cell") :: Vector3
		cx, cy, cz = c.X, c.Y, c.Z
	else
		cx, cy, cz = Visual.toCell(o, result.Position + result.Normal * (Visual.CELL * 0.5))
	end
	if type(placementId) == "number" then
		hover.removeId = placementId
	end
	if selected == nil then
		return
	end
	cy = math.max(0, cy + layer)
	local cells = Pieces.oriented(selected :: string, rot)
	local first = cells[1]
	local ox, oy, oz = cx - first.x, cy - first.y, cz - first.z
	local b = board.bounds
	local valid = countOf(selected :: string) > 0
	for _, c in cells do
		local x, y, z = c.x + ox, c.y + oy, c.z + oz
		local outside = x < b.minX or x > b.maxX or y < b.minY or y > b.maxY or z < b.minZ or z > b.maxZ
		if outside or occupied[Shape.key(x, y, z)] ~= nil then
			valid = false
		end
	end
	hover.valid = valid
	hover.offset = { ox, oy, oz }
end

local function updateGhost()
	if selected == nil or hover.offset == nil then
		clearGhost()
		return
	end
	local off = hover.offset :: { number }
	local signature = ("%s|%d|%d,%d,%d|%s"):format(
		selected :: string,
		rot,
		off[1],
		off[2],
		off[3],
		tostring(hover.valid)
	)
	if signature == ghostSignature then
		return
	end
	clearGhost()
	ghostSignature = signature
	local cells =
		Solver.placementCells({ piece = selected :: string, rot = rot, x = off[1], y = off[2], z = off[3] })
	local model = Visual.buildPiece(origin(), selected :: string, cells, skinKey(), {
		transparency = 0.45,
		canQuery = false,
		color = if hover.valid then nil else Visual.rgb(Skins.WRONG),
	})
	model.Parent = ghostFolder
	ghost = model
end

local function placeGhost()
	if board == nil or selected == nil or hover.offset == nil then
		return
	end
	if not hover.valid then
		Fx.sound("error")
		return
	end
	local off = hover.offset :: { number }
	Net.send("Place", selected, rot, off[1], off[2], off[3])
end

local function removeHovered()
	if hover.removeId then
		Net.send("Remove", hover.removeId)
	end
end

-- ── 화면 ────────────────────────────────────────────────

local function controlButton(textKey: string, color: Color3, onClick: () -> (), order: number): TextButton
	local button = Make.button(Strings.get(textKey), color, onClick, {
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = order,
		Parent = controls,
	})
	buttonsByKey[textKey:gsub("^ui%.", "")] = button
	return button
end

-- 터치 화면이면 Game/Layout 의 배치를, 아니면 오른쪽 세로 목록(PC)을 쓴다. 화면이 돌면 다시 부른다.
function Builder.applyLayout(width: number, height: number, touch: boolean)
	if not touch then
		touchLayout = nil
		controls.Visible = true
		moreButton.Visible = false
		morePanel.Visible = false
		for _, button in buttonsByKey do
			button.Parent = controls
			button.Size = UDim2.new(1, 0, 0, 40)
			button.Position = UDim2.new()
		end
		tray.Position = UDim2.new(0.02, 0, 1, -122)
		tray.Size = UDim2.new(0.72, 0, 0, 112)
		trayCellSize = Vector2.new(86, 96)
		infoLabel.Position = UDim2.new(0.15, 0, 0, 8)
		infoLabel.Size = UDim2.new(0.7, 0, 0, 40)
		return
	end
	local layout = Layout.touch(width, height)
	touchLayout = layout
	controls.Visible = false
	for key, r in layout.buttons do
		local button = if key == "more" then moreButton else buttonsByKey[key]
		if button then
			button.Parent = root
			button.Position = UDim2.fromOffset(r.x, r.y)
			button.Size = UDim2.fromOffset(r.w, r.h)
		end
	end
	moreButton.Visible = true
	local panel = layout.morePanel
	morePanel.Position = UDim2.fromOffset(panel.x, panel.y)
	morePanel.Size = UDim2.fromOffset(panel.w, panel.h)
	for key, r in layout.more do
		local button = buttonsByKey[key]
		if button then
			button.Parent = morePanel
			button.Position = UDim2.fromOffset(r.x - panel.x, r.y - panel.y)
			button.Size = UDim2.fromOffset(r.w, r.h)
		end
	end
	tray.Position = UDim2.fromOffset(layout.tray.x, layout.tray.y)
	tray.Size = UDim2.fromOffset(layout.tray.w, layout.tray.h)
	trayCellSize = Vector2.new(layout.trayCell.w, layout.trayCell.h)
	infoLabel.Position = UDim2.fromOffset(layout.info.x, layout.info.y)
	infoLabel.Size = UDim2.fromOffset(layout.info.w, layout.info.h)
	if board then
		renderTray()
	end
end

-- 배치는 ScreenGui 좌표(상단 바·안전 영역을 뺀 영역) 기준이어야 한다. 화면 전체(ViewportSize)를 쓰면
-- GUI 좌표가 상단 바만큼 아래에서 시작해 맨 아래 놓기·빼기 버튼과 트레이가 화면 밖으로 밀린다.
function Builder.relayout()
	local width, height = 0, 0
	if root and root.AbsoluteSize.X > 0 and root.AbsoluteSize.Y > 0 then
		width, height = root.AbsoluteSize.X, root.AbsoluteSize.Y
	else
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local inset = GuiService:GetGuiInset()
		width, height = camera.ViewportSize.X - inset.X, camera.ViewportSize.Y - inset.Y
	end
	Builder.applyLayout(width, height, UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
end

function Builder.hasSelection(): boolean
	return board ~= nil and selected ~= nil
end

function Builder.touchLayout(): Layout.TouchLayout?
	return touchLayout
end

function Builder.mount(screen: ScreenGui)
	if ghostFolder then
		ghostFolder:Destroy() -- 언어를 바꿔 화면을 다시 만들 때
	end
	buttonsByKey = {}
	ghostFolder = Instance.new("Folder")
	ghostFolder.Name = "LocalGhost"
	ghostFolder.Parent = workspace

	root = Make.new("Frame", {
		Name = "Builder",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = screen,
	})
	infoLabel = Make.label("", {
		Size = UDim2.new(0.7, 0, 0, 40),
		Position = UDim2.new(0.15, 0, 0, 8),
		BackgroundTransparency = 0.25,
		BackgroundColor3 = Theme.PANEL,
		Parent = root,
	})
	Make.corner(12).Parent = infoLabel
	tipLabel = Make.label("", {
		Size = UDim2.new(0.6, 0, 0, 34),
		Position = UDim2.new(0.2, 0, 0, 54),
		TextColor3 = Theme.ACCENT,
		BackgroundTransparency = 0.4,
		BackgroundColor3 = Theme.BG,
		Parent = root,
	})
	Make.corner(10).Parent = tipLabel
	versusLabel = Make.label("", {
		Size = UDim2.new(0, 260, 0, 120),
		Position = UDim2.new(0, 12, 0, 100),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.PANEL,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		Parent = root,
	})
	Make.corner(12).Parent = versusLabel

	tray = Make.new("ScrollingFrame", {
		Name = "Tray",
		Size = UDim2.new(0.72, 0, 0, 112),
		Position = UDim2.new(0.02, 0, 1, -122),
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.2,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.X,
		Parent = root,
	}, { Make.corner(14), Make.padding(6), Make.list(6, true) })
	Targets.set("tray", tray)

	controls = Make.new("Frame", {
		Name = "Controls",
		Size = UDim2.new(0, 150, 0, 600),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 60),
		BackgroundTransparency = 1,
		Parent = root,
	}, { Make.list(5) })
	Targets.set(
		"place",
		controlButton("ui.place", Theme.GOOD, function()
			placeGhost()
		end, 1)
	)
	controlButton("ui.remove", Theme.BAD, removeHovered, 2)
	Targets.set("rotate", controlButton("ui.rotate", Theme.BLUE, rotateYaw, 3))
	controlButton("ui.tilt", Theme.BLUE, rotateTilt, 4)
	controlButton("ui.up", Theme.ROW, function()
		layer += 1
	end, 5)
	controlButton("ui.down", Theme.ROW, function()
		layer = math.max(-8, layer - 1)
	end, 6)
	controlButton("ui.undo", Theme.ROW, function()
		Net.send("Undo")
	end, 7)
	hintButton = controlButton("ui.hint", Theme.ACCENT, function()
		Builder.requestHint()
	end, 8)
	controlButton("ui.cam_left", Theme.ROW, function()
		CameraRig.turn(-1)
	end, 9)
	controlButton("ui.cam_right", Theme.ROW, function()
		CameraRig.turn(1)
	end, 10)
	controlButton("ui.top_view", Theme.ROW, CameraRig.toggleTop, 11)
	controlButton("ui.reset", Theme.ROW, function()
		Net.send("ResetBoard")
	end, 12)
	skipButton = controlButton("ui.skip", Theme.DISABLED, function()
		if skipButton:GetAttribute("State") ~= "ready" then
			Fx.sound("error")
			return
		end
		skipCooldownUntil = os.clock() + Feel.COOLDOWN.skip
		Net.send("UseSkip")
	end, 13)
	controlButton("ui.leave", Theme.BAD, function()
		Net.send("LeaveBoard")
	end, 14)

	-- 터치 화면 전용: 더보기(⋯) 버튼과 패널(시점·위에서·처음부터·건너뛰기·나가기)
	morePanel = Make.new("Frame", {
		Name = "MorePanel",
		BackgroundColor3 = Theme.PANEL,
		BackgroundTransparency = 0.1,
		Visible = false,
		ZIndex = 5,
		Parent = root,
	}, { Make.corner(14) })
	moreButton = Make.button("⋯", Theme.ROW, function()
		morePanel.Visible = not morePanel.Visible
	end, { Name = "More", Visible = false, Parent = root })
	sandboxPanel = Make.new("Frame", {
		Name = "SandboxPanel",
		Size = UDim2.new(0.24, 0, 0, 176),
		Position = UDim2.new(0.75, 0, 1, -186),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = root,
	}, { Make.corner(14), Make.padding(6) })
	Make.new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -4, 0, 48),
		CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = sandboxPanel,
	})
	local slotButton: TextButton
	local titleButton: TextButton
	local function refreshSandboxLabels()
		slotButton.Text = Strings.format("ui.slot", { n = sandboxSlot })
		local titleKey = titleKeys[sandboxTitle]
		titleButton.Text = Strings.named("title", titleKey, Sandbox.TITLES[titleKey])
	end
	slotButton = Make.button("", Theme.ROW, function()
		local state = Store.state
		local slots = Sandbox.slotsFor(if state and state.passes then state.passes else {})
		sandboxSlot = sandboxSlot % slots + 1
		refreshSandboxLabels()
	end, { LayoutOrder = 1, Parent = sandboxPanel })
	titleButton = Make.button("", Theme.ROW, function()
		sandboxTitle = sandboxTitle % #titleKeys + 1
		refreshSandboxLabels()
	end, { LayoutOrder = 2, Parent = sandboxPanel })
	Make.button(Strings.get("ui.save"), Theme.GOOD, function()
		Net.send("SaveBuild", Sandbox.SLOTS[sandboxSlot], titleKeys[sandboxTitle])
	end, { LayoutOrder = 3, Parent = sandboxPanel })
	Make.button(Strings.get("ui.load"), Theme.BLUE, function()
		Net.send("LoadBuild", Sandbox.SLOTS[sandboxSlot])
	end, { LayoutOrder = 4, Parent = sandboxPanel })
	Make.button(Strings.get("ui.publish"), Theme.ACCENT, function()
		Net.send("PublishBuild", Sandbox.SLOTS[sandboxSlot])
	end, { LayoutOrder = 5, Parent = sandboxPanel })
	Make.button(Strings.get("ui.unpublish"), Theme.ROW, function()
		Net.send("PublishBuild", "none")
	end, { LayoutOrder = 6, Parent = sandboxPanel })
	refreshSandboxLabels()
end

-- 힌트 요청: 버튼이 "가능" 상태일 때만 보내고 쿨다운을 건다(부족·쿨다운이면 소리만).
function Builder.requestHint()
	if hintButton:GetAttribute("State") == "cooldown" or hintButton:GetAttribute("State") == "short" then
		Fx.sound("error")
		Fx.punch(hintButton)
		return
	end
	hintCooldownUntil = os.clock() + Feel.COOLDOWN.hint
	Net.send("RequestHint")
	refreshInfo()
end

local function pieceCenter(p: { [string]: any }): Vector3
	local sum = Vector3.zero
	local cells = Solver.placementCells({ piece = p.piece, rot = p.rot, x = p.x, y = p.y, z = p.z })
	for _, c in cells do
		sum += Visual.cellCenter(origin(), c.x, c.y, c.z)
	end
	return sum / math.max(1, #cells)
end

-- 서버가 보낸 판이 바뀐 순간의 손맛: 놓기(소리·파티클·+N칸), 빼기, 층 완성. 판정은 서버가 이미 끝냈다.
function Builder.feedback(previous: { [string]: any }?, payload: { [string]: any })
	local level = payload.levelId and Levels.byId[payload.levelId]
	local target = if level then Levels.target(level) else nil
	local sameBoard = previous ~= nil
		and previous.levelId == payload.levelId
		and previous.mode == payload.mode
	local after = if target then Milestones.completedLayers(target, payload.placements) else {}
	if not sameBoard or previous == nil then
		layersDone = after
		lastProgressAt = os.clock()
		nudged = {}
		return
	end
	local prev = previous :: { [string]: any }
	if (payload.filled or 0) > (prev.filled or 0) then
		lastProgressAt = os.clock()
		nudged = {}
	end
	local placed = #payload.placements - #prev.placements
	if placed > 0 then
		local last = payload.placements[#payload.placements]
		local color = Visual.pieceColor(last.piece, skinKey())
		Fx.sound("place")
		Fx.burst(pieceCenter(last), "place", color)
		local gained = (payload.filled or 0) - (prev.filled or 0)
		if gained > 0 then
			Fx.popup(Strings.format("fx.cells", { n = gained }), Theme.TEXT, 0, Feel.popupScale(gained))
		end
		for _, y in Milestones.newlyCompleted(layersDone, after) do
			task.delay(0.15, function()
				Fx.sound("layer", Feel.SOUNDS.layer.speed + y * 0.08)
				Fx.popup(Strings.format("fx.layer", { n = y + 1 }), Theme.ACCENT, -50, 1.2)
				Fx.burst(pieceCenter(last), "layer", Theme.ACCENT)
			end)
		end
	elseif placed < 0 then
		Fx.sound("remove")
	end
	if payload.finished and not prev.finished and target then
		Fx.sound("clear")
		local b = payload.bounds
		local center = payload.origin
			+ Vector3.new(
				(b.minX + b.maxX + 1) * Visual.CELL / 2,
				Visual.CELL,
				(b.minZ + b.maxZ + 1) * Visual.CELL / 2
			)
		Fx.burst(center, "clear", Theme.STAR_ON)
	end
	layersDone = after
end

local KEY_INDEX = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}

local function selectByIndex(index: number)
	local buttons = {}
	for _, child in tray:GetChildren() do
		if child:IsA("TextButton") then
			table.insert(buttons, child)
		end
	end
	table.sort(buttons, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	local button = buttons[index]
	if button and countOf(button.Name) > 0 then
		selected = button.Name
		clearGhost()
		renderTray()
	end
end

function Builder.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if board == nil or processed then
			return
		end
		local key = input.KeyCode
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			pointerIsViewport = true
			computeHover()
			placeGhost()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			pointerIsViewport = true
			computeHover()
			removeHovered()
		elseif key == Enum.KeyCode.R then
			rotateYaw()
		elseif key == Enum.KeyCode.T then
			rotateTilt()
		elseif key == Enum.KeyCode.E then
			layer += 1
		elseif key == Enum.KeyCode.Q then
			layer = math.max(-8, layer - 1)
		elseif key == Enum.KeyCode.Z then
			CameraRig.turn(-1)
		elseif key == Enum.KeyCode.C then
			CameraRig.turn(1)
		elseif key == Enum.KeyCode.V then
			CameraRig.toggleTop()
		elseif key == Enum.KeyCode.Backspace then
			Net.send("Undo")
		elseif key == Enum.KeyCode.H and board.hintsAllowed then
			Builder.requestHint()
		elseif KEY_INDEX[key] then
			selectByIndex(KEY_INDEX[key])
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			pointerIsViewport = true
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, processedByUI)
		if processedByUI or board == nil then
			return
		end
		pointer = position
		pointerIsViewport = false
	end)
	-- 터치 끌기: 판 위에서 누른 채 움직이면 고스트가 손가락을 따라온다(놓기는 버튼으로).
	-- 트레이에서 시작한 끌기는 손을 뗀 자리에 놓을 수 있으면 바로 놓는다.
	UserInputService.TouchStarted:Connect(function(input, processed)
		if board == nil or processed then
			return
		end
		touchDragging = true
		pointer = Vector2.new(input.Position.X, input.Position.Y)
		pointerIsViewport = false
	end)
	UserInputService.TouchMoved:Connect(function(input)
		if board == nil or not (touchDragging or trayDrag) then
			return
		end
		pointer = Vector2.new(input.Position.X, input.Position.Y)
		pointerIsViewport = false
		if trayDrag then
			local p, size = tray.AbsolutePosition, tray.AbsoluteSize
			local x, y = input.Position.X, input.Position.Y
			if x < p.X or x > p.X + size.X or y < p.Y or y > p.Y + size.Y then
				trayDragLeft = true
			end
		end
	end)
	UserInputService.TouchEnded:Connect(function()
		if trayDrag and trayDragLeft and board then
			computeHover()
			placeGhost()
			renderTray()
		end
		trayDrag = false
		trayDragLeft = false
		touchDragging = false
	end)
	UserInputService.TouchPinch:Connect(function(_positions, scale, _velocity, state)
		if board == nil then
			return
		end
		if state == Enum.UserInputState.Begin then
			CameraRig.pinch(scale, true)
		elseif state == Enum.UserInputState.Change then
			CameraRig.pinch(scale, false)
		end
	end)

	Builder.relayout()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			task.defer(Builder.relayout) -- GUI 크기가 먼저 바뀐 뒤 다시 잰다
		end)
	end

	RunService.RenderStepped:Connect(function()
		if board == nil then
			return
		end
		-- 포인터·카메라·선택·회전·층·판이 그대로면 레이캐스트를 건너뛴다(Game/HoverCache)
		local camera = workspace.CurrentCamera
		local location = if pointerIsViewport or pointer == nil
			then UserInputService:GetMouseLocation()
			else pointer :: Vector2
		local key = HoverCache.key(
			location.X,
			location.Y,
			if camera
				then {
					camera.CFrame.Position.X,
					camera.CFrame.Position.Y,
					camera.CFrame.Position.Z,
					camera.CFrame.LookVector.X,
					camera.CFrame.LookVector.Y,
					camera.CFrame.LookVector.Z,
				}
				else nil,
			selected,
			rot,
			layer,
			boardVersion
		)
		if not HoverCache.same(lastHoverKey, key) then
			lastHoverKey = key
			computeHover()
			updateGhost()
		end
		local now = os.clock()
		if now - lastInfoAt >= Feel.INFO_REFRESH then
			lastInfoAt = now
			refreshInfo()
		end
		if hintModel and os.clock() > hintUntil then
			clearHint()
		end
	end)

	Store.subscribe("versus", function()
		renderVersus()
	end)
	Store.subscribe("state", function()
		if board then
			renderTray()
		end
	end)
end

return Builder
