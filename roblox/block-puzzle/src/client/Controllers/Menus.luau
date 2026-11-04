--!strict
--[[
	창 모음: 레벨 선택 · 도전(오늘의 퍼즐/주간 대결) · 친구 대결 · 쇼케이스 · 스킨 · 상점 · 결과 · 대결 초대.
	결제 버튼은 상점 창에만 있고, 다른 색(PAY)이며 두 번 눌러야 Roblox 결제 창이 열린다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)
local Fx = require(script.Parent.Fx)
local Targets = require(script.Parent.Parent.UI.Targets)

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Levels)
local ButtonState = require(Shared.Game.ButtonState)
local Feel = require(Shared.Game.Config.Feel)
local Monetization = require(Shared.Game.Config.Monetization)
local Sandbox = require(Shared.Game.Sandbox)
local Skins = require(Shared.Game.Config.Skins)
local Strings = require(Shared.Game.Locale.Strings)

local Menus = {}

local player = Players.LocalPlayer

local window: Frame
local titleLabel: TextLabel
local body: ScrollingFrame
local current: string? = nil
local inviteFrame: Frame
local resultFrame: Frame

local function close()
	window.Visible = false
	current = nil
end

local function starText(count: number): string
	return string.rep("★", count) .. string.rep("☆", 3 - count)
end

local function levelName(level: any): string
	return if level then Strings.named("level", level.id, level.name) else "?"
end

local function row(height: number?, order: number?): Frame
	return Make.new("Frame", {
		Size = UDim2.new(1, -8, 0, height or 56),
		BackgroundColor3 = Theme.ROW,
		LayoutOrder = order or 0,
		Parent = body,
	}, { Make.corner(10), Make.padding(4) })
end

-- ── 레벨 선택 ───────────────────────────────────────────

local function renderLevels()
	local state = Store.state
	if state == nil then
		return
	end
	local order = 0
	-- 다음에 할 레벨(열렸고 아직 못 깬 첫 레벨) — 온보딩 화살표가 가리킨다
	local nextId: string? = nil
	for _, level in Levels.list do
		local info = state.levels[level.id]
		if info and info.unlocked and info.stars == 0 and not info.skipped then
			nextId = level.id
			break
		end
	end
	Targets.set("levels.next", nil)
	for _, stageKey in { "tutorial", "rotation", "trap", "master" } do
		order += 1
		Make.label(Strings.get("ui.stage_" .. stageKey), {
			Size = UDim2.new(1, -8, 0, 30),
			TextColor3 = Theme.ACCENT,
			LayoutOrder = order,
			Parent = body,
		})
		order += 1
		local grid = Make.new("Frame", {
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = body,
		})
		Make.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(96, 74),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = grid,
		})
		for _, level in Levels.list do
			if level.stage == stageKey then
				local info = state.levels[level.id]
				local unlocked = info and info.unlocked
				local text = if unlocked
					then ("%d\n%s\n%s"):format(
						level.number,
						levelName(level),
						if info.skipped then "⏭" else starText(info.stars)
					)
					else ("%d\n🔒"):format(level.number)
				local button = Make.button(text, if unlocked then Theme.BLUE else Theme.DISABLED, function()
					if unlocked then
						Net.send("StartLevel", level.id)
						close()
					end
				end, { LayoutOrder = level.number, Parent = grid })
				button.TextWrapped = true
				if level.id == nextId then
					Targets.set("levels.next", button)
				end
			end
		end
	end
end

-- ── 도전: 오늘의 퍼즐 · 주간 대결 ─────────────────────────

local function renderChallenges()
	local state = Store.state
	if state == nil then
		return
	end
	local daily = state.daily
	local dailyLevel = Levels.byId[daily.levelId]
	local r1 = row(70, 1)
	Make.label(
		("%s — %s   (%s)"):format(
			Strings.get("ui.daily"),
			levelName(dailyLevel),
			Strings.format("ui.streak", { streak = daily.streak })
		),
		{ Size = UDim2.new(0.68, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, Parent = r1 }
	)
	Make.button(
		if daily.done then "✔ " .. Strings.get("ui.retry") else Strings.get("ui.play"),
		Theme.GOOD,
		function()
			Net.send("StartDaily")
			close()
		end,
		{ Size = UDim2.new(0.3, 0, 1, 0), Position = UDim2.new(0.7, 0, 0, 0), Parent = r1 }
	)

	local weekly = state.weekly
	local weeklyLevel = Levels.byId[weekly.levelId]
	local r2 = row(70, 2)
	Make.label(
		("%s — %s   %s"):format(
			Strings.get("ui.weekly"),
			levelName(weeklyLevel),
			if weekly.bestTime > 0
				then Strings.format("ui.best_time", { time = ("%.1f"):format(weekly.bestTime) })
				else ""
		),
		{ Size = UDim2.new(0.68, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, Parent = r2 }
	)
	Make.button(Strings.get("ui.play"), Theme.GOOD, function()
		Net.send("StartWeekly")
		close()
	end, { Size = UDim2.new(0.3, 0, 1, 0), Position = UDim2.new(0.7, 0, 0, 0), Parent = r2 })

	Make.label(Strings.get("ui.weekly_rank"), { TextColor3 = Theme.ACCENT, LayoutOrder = 3, Parent = body })
	local board = Store.leaderboard
	if board and board.rows then
		for i, entry in board.rows do
			local r = row(34, 3 + i)
			local text = Strings.format(
				"ui.rank_row",
				{ rank = entry.rank, name = entry.name, time = ("%.1f"):format(entry.time) }
			)
			Make.label(text, {
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = r,
			})
		end
	end
end

-- ── 친구 대결 ───────────────────────────────────────────

local versusLevelIndex = 1
local friendCache: { [number]: boolean } = {}

local function isFriend(userId: number): boolean
	local cached = friendCache[userId]
	if cached == nil then
		local ok, result = pcall(function()
			return player:IsFriendsWith(userId)
		end)
		cached = ok and result == true
		friendCache[userId] = cached
	end
	return cached :: boolean
end

local function unlockedLevels(): { any }
	local state = Store.state
	local list = {}
	if state then
		for _, level in Levels.list do
			if state.levels[level.id] and state.levels[level.id].unlocked then
				table.insert(list, level)
			end
		end
	end
	return list
end

local function renderVersus()
	local levels = unlockedLevels()
	if #levels == 0 then
		return
	end
	versusLevelIndex = math.clamp(versusLevelIndex, 1, #levels)
	local picker = row(56, 1)
	Make.button("◀", Theme.ROW, function()
		versusLevelIndex = (versusLevelIndex - 2) % #levels + 1
		Menus.open("versus")
	end, { Size = UDim2.new(0.15, 0, 1, 0), Parent = picker })
	local level = levels[versusLevelIndex]
	Make.label(Strings.format("ui.level_label", { number = level.number, name = levelName(level) }), {
		Size = UDim2.new(0.66, 0, 1, 0),
		Position = UDim2.new(0.17, 0, 0, 0),
		Parent = picker,
	})
	Make.button("▶", Theme.ROW, function()
		versusLevelIndex = versusLevelIndex % #levels + 1
		Menus.open("versus")
	end, { Size = UDim2.new(0.15, 0, 1, 0), Position = UDim2.new(0.85, 0, 0, 0), Parent = picker })

	local order = 2
	for _, other in Players:GetPlayers() do
		if other ~= player then
			order += 1
			local r = row(56, order)
			Make.label((if isFriend(other.UserId) then "👫 " else "") .. other.DisplayName, {
				Size = UDim2.new(0.6, 0, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = r,
			})
			Make.button(Strings.get("ui.versus"), Theme.GOOD, function()
				Net.send("VersusInvite", other.UserId, level.id)
			end, { Size = UDim2.new(0.38, 0, 1, 0), Position = UDim2.new(0.62, 0, 0, 0), Parent = r })
		end
	end
	if order == 2 then
		Make.label(Strings.get("ui.no_friends"), { LayoutOrder = 3, Parent = body })
	end
	local inviteRow = row(56, order + 1)
	Make.button(Strings.get("ui.invite"), Theme.ACCENT, function()
		Menus.inviteFriends()
	end, { Size = UDim2.fromScale(1, 1), Parent = inviteRow })
end

-- ── 쇼케이스 ────────────────────────────────────────────

local function renderShowcase()
	local list: { any } = Store.showcase or {}
	local mine = row(56, 0)
	Make.button(Strings.get("ui.go_showcase"), Theme.BLUE, function()
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if rootPart then
			rootPart.CFrame = CFrame.new(0, 5, 140)
		end
		close()
	end, { Size = UDim2.fromScale(1, 1), Parent = mine })
	if #list == 0 then
		Make.label(Strings.get("ui.no_builds"), { LayoutOrder = 1, Parent = body })
	end
	for i, entry in list do
		local r = row(56, i)
		local title = if entry.titleKey and Sandbox.TITLES[entry.titleKey]
			then Strings.named("title", entry.titleKey, Sandbox.TITLES[entry.titleKey])
			else entry.title
		Make.label(("%s · %s · ♥ %d"):format(entry.name, title, entry.likes), {
			Size = UDim2.new(0.6, 0, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = r,
		})
		if entry.userId ~= player.UserId then
			Make.button(Strings.get("ui.like"), Theme.GOOD, function()
				Net.send("LikeBuild", entry.userId)
			end, { Size = UDim2.new(0.18, 0, 1, 0), Position = UDim2.new(0.62, 0, 0, 0), Parent = r })
			Make.button(Strings.get("ui.report"), Theme.BAD, function()
				Net.send("ReportBuild", entry.userId)
			end, { Size = UDim2.new(0.18, 0, 1, 0), Position = UDim2.new(0.82, 0, 0, 0), Parent = r })
		end
	end
end

-- ── 스킨 ────────────────────────────────────────────────

local function renderSkins()
	local state = Store.state
	if state == nil then
		return
	end
	for i, skin in Skins.list do
		local r = row(56, i)
		local inviteLocked = skin.unlock == "invite" and not (state.invite and state.invite.rewarded)
		local loginLocked = skin.unlock == "login" and not (state.unlocks and state.unlocks[skin.key])
		local premiumLocked = skin.unlock == "premium" and not state.passes.premium
		local locked = (skin.pass ~= nil and not state.passes[skin.pass])
			or inviteLocked
			or loginLocked
			or premiumLocked
		Make.new("Frame", {
			Size = UDim2.fromOffset(38, 38),
			BackgroundColor3 = Color3.fromRGB(skin.palette[3][1], skin.palette[3][2], skin.palette[3][3]),
			Parent = r,
		}, { Make.corner(8) })
		local passNote = if premiumLocked
			then "ui.skin_premium_note"
			elseif skin.pass == "vip_style" then "ui.skin_vip_note"
			else "ui.skin_pack_note"
		local lockNote = if inviteLocked
			then "  " .. Strings.get("ui.skin_invite_note")
			elseif loginLocked then "  " .. Strings.get("ui.skin_login_note")
			elseif locked then "  " .. Strings.get(passNote)
			else ""
		Make.label(Strings.named("skin", skin.key, skin.name) .. lockNote, {
			Size = UDim2.new(0.5, 0, 1, 0),
			Position = UDim2.fromOffset(48, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = r,
		})
		local equipped = state.skin == skin.key
		Make.button(
			if equipped then "✔" else Strings.get("ui.select"),
			if locked then Theme.DISABLED else Theme.BLUE,
			function()
				if not locked then
					Net.send("SetSkin", skin.key)
				end
			end,
			{ Size = UDim2.new(0.3, 0, 1, 0), Position = UDim2.new(0.7, 0, 0, 0), Parent = r }
		)
	end
end

-- ── 오늘의 보상: 출석 달력 + 일일 퀘스트 3개 ─────────────────

local claimCooldownUntil = 0

local function rewardText(reward: { [string]: any }): string
	local parts = {}
	if reward.hints then
		table.insert(parts, Strings.format("ui.reward_hints", { n = reward.hints }))
	end
	if reward.skips then
		table.insert(parts, Strings.format("ui.reward_skips", { n = reward.skips }))
	end
	if reward.unlock then
		table.insert(parts, Strings.get("ui.reward_skin"))
	end
	return table.concat(parts, "\n")
end

local function renderRewards()
	local state = Store.state
	if state == nil or state.login == nil then
		return
	end
	local login = state.login
	Make.label(Strings.format("ui.login_title", { days = login.days }), {
		TextColor3 = Theme.ACCENT,
		LayoutOrder = 1,
		Parent = body,
	})
	local calendar = Make.new("Frame", {
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = body,
	})
	Make.new("UIGridLayout", {
		CellSize = UDim2.new(1 / 7, -6, 0, 72),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = calendar,
	})
	for i, reward in login.rewards do
		local isNext = i == login.slot
		local got = i < login.slot or (isNext and not login.available)
		local cell = Make.label(Strings.format("ui.login_day", { n = i }) .. "\n" .. rewardText(reward), {
			BackgroundTransparency = 0,
			BackgroundColor3 = if isNext and login.available
				then Theme.GOOD
				elseif got then Theme.DISABLED
				else Theme.ROW,
			TextWrapped = true,
			LayoutOrder = i,
			Parent = calendar,
		})
		Make.corner(10).Parent = cell
		if got then
			cell.Text = "✔ " .. cell.Text
		end
		if isNext and login.available then
			Fx.pulse(cell, true)
		end
	end
	local claimRow = row(60, 3)
	local loginView = ButtonState.claim(login.available, not login.available, claimCooldownUntil - os.clock())
	local loginButton = Make.button("", Theme.GOOD, function()
		if not ButtonState.enabled(loginView) then
			Fx.sound("error")
			return
		end
		claimCooldownUntil = os.clock() + Feel.COOLDOWN.claim
		Fx.sound("reward")
		Net.send("ClaimLogin")
	end, { Size = UDim2.fromScale(1, 1), Parent = claimRow })
	Make.applyState(loginButton, loginView, Theme.GOOD)

	Make.label(Strings.get("ui.quests_title"), { TextColor3 = Theme.ACCENT, LayoutOrder = 4, Parent = body })
	for i, q in state.quests or {} do
		local r = row(72, 4 + i)
		local text = Strings.format(q.textKey, { target = q.target })
		Make.label(("%s  (%d/%d)"):format(text, q.progress, q.target), {
			Size = UDim2.new(0.66, 0, 0.55, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = r,
		})
		-- 진행 막대
		local bar = Make.new("Frame", {
			Size = UDim2.new(0.62, 0, 0, 10),
			Position = UDim2.new(0, 0, 0.62, 0),
			BackgroundColor3 = Theme.BG,
			Parent = r,
		}, { Make.corner(5) })
		Make.new("Frame", {
			Size = UDim2.fromScale(math.clamp(q.progress / math.max(1, q.target), 0, 1), 1),
			BackgroundColor3 = if q.done then Theme.GOOD else Theme.BLUE,
			Parent = bar,
		}, { Make.corner(5) })
		Make.label(Strings.format("ui.quest_reward", { n = q.rewardHints }), {
			Size = UDim2.new(0.66, 0, 0.3, 0),
			Position = UDim2.new(0, 0, 0.72, 0),
			TextColor3 = Theme.SUB,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = r,
		})
		local view = ButtonState.claim(q.done, q.claimed, claimCooldownUntil - os.clock())
		local button = Make.button("", Theme.GOOD, function()
			if not ButtonState.enabled(view) then
				Fx.sound("error")
				return
			end
			claimCooldownUntil = os.clock() + Feel.COOLDOWN.claim
			Fx.sound("reward")
			Net.send("ClaimQuest", i)
		end, { Size = UDim2.new(0.32, 0, 1, 0), Position = UDim2.new(0.68, 0, 0, 0), Parent = r })
		Make.applyState(button, view, Theme.GOOD)
	end
end

-- ── 상점(2단계 확인) ─────────────────────────────────────

local armed: string? = nil
local lastResultHasNext = false

local function renderShop()
	local state = Store.state
	if state == nil then
		return
	end
	Make.label(Strings.get("ui.price_note"), { TextColor3 = Theme.SUB, LayoutOrder = 0, Parent = body })
	local order = 0
	local function item(def: { [string]: any }, owned: boolean)
		local key = def.key
		order += 1
		local r = row(74, order)
		local price = if def.priceStatus == "example"
			then Strings.format("shop.example_price", { price = def.examplePriceRobux })
			else ("R$ %d"):format(def.examplePriceRobux)
		Make.label(
			("[%s] %s  ·  %s"):format(Strings.get("shop.kind_" .. def.kind), Strings.get(def.nameKey), price),
			{
				Size = UDim2.new(0.66, 0, 0.45, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = r,
			}
		)
		Make.label(Strings.get(def.descKey), {
			Size = UDim2.new(0.66, 0, 0.5, 0),
			Position = UDim2.new(0, 0, 0.5, 0),
			TextColor3 = Theme.SUB,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = r,
		})
		local buyView = ButtonState.purchase(def :: any, owned, armed)
		local buy = Make.button("", Theme.PAY, function()
			if not ButtonState.enabled(buyView) then
				Fx.sound("error")
				return
			end
			Fx.sound("click")
			if armed == key then
				armed = nil
				Net.send("PromptPurchase", key)
			else
				armed = key
			end
			Menus.open("shop")
		end, { Size = UDim2.new(0.32, 0, 1, 0), Position = UDim2.new(0.68, 0, 0, 0), Parent = r })
		Make.applyState(buy, buyView, Theme.PAY)
	end
	-- 비활성(enabled = false) 상품은 상점에 보이지 않는다(결정 전까지 팔지 않음)
	for _, pass in Monetization.passes do
		if pass.enabled then
			item(pass :: any, state.passes[pass.key] == true)
		end
	end
	for _, product in Monetization.products do
		if product.enabled then
			item(product :: any, false)
		end
	end
	-- Roblox Premium 회원 혜택 안내(외형·편의만). 가입 버튼은 PREMIUM.upsellButton 이 켜졌을 때만.
	if Monetization.PREMIUM.enabled then
		order += 1
		local r = row(60, order)
		Make.label(Strings.get(if state.passes.premium then "ui.premium_active" else "ui.premium_note"), {
			Size = UDim2.new(if Monetization.PREMIUM.upsellButton then 0.66 else 1, 0, 1, 0),
			TextColor3 = Theme.SUB,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = r,
		})
		if Monetization.PREMIUM.upsellButton and not state.passes.premium then
			Make.button(Strings.get("ui.premium_join"), Theme.PAY, function()
				pcall(function()
					game:GetService("MarketplaceService"):PromptPremiumPurchase(player)
				end)
			end, { Size = UDim2.new(0.32, 0, 1, 0), Position = UDim2.new(0.68, 0, 0, 0), Parent = r })
		end
	end
	order += 1
	Make.label(
		Strings.format("shop.balance", { hints = state.hints.tokens, skips = state.skipTokens }),
		{ LayoutOrder = order, Parent = body }
	)
end

local renderers: { [string]: () -> () } = {
	levels = renderLevels,
	challenges = renderChallenges,
	versus = renderVersus,
	showcase = renderShowcase,
	skins = renderSkins,
	shop = renderShop,
	rewards = renderRewards,
}

local titles: { [string]: string } = {
	levels = "ui.play",
	challenges = "ui.daily",
	versus = "ui.versus",
	showcase = "ui.showcase",
	skins = "ui.skins",
	shop = "ui.shop",
	rewards = "ui.rewards",
}

function Menus.open(name: string)
	if name ~= "shop" then
		armed = nil
	end
	current = name
	titleLabel.Text = Strings.get(titles[name] or name)
	Make.clear(body)
	local renderer = renderers[name]
	if renderer then
		renderer()
	end
	window.Visible = true
end

function Menus.isOpen(): boolean
	return window.Visible
end

-- 온보딩이 읽는 화면 상태
function Menus.status(): { menuOpen: string?, resultOpen: boolean, hasNextLevel: boolean }
	return {
		menuOpen = if window and window.Visible then current else nil,
		resultOpen = (resultFrame :: Frame?) ~= nil and resultFrame.Visible,
		hasNextLevel = lastResultHasNext,
	}
end

function Menus.inviteFriends()
	local SocialService = game:GetService("SocialService")
	local ok, canSend = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	if ok and canSend then
		pcall(function()
			SocialService:PromptGameInvite(player)
		end)
	end
end

-- ── 복귀 안내 창 ────────────────────────────────────────

function Menus.showWelcome(data: { [string]: any })
	Make.clear(resultFrame)
	Make.label(Strings.get("ui.welcome_title"), {
		Size = UDim2.new(1, 0, 0, 44),
		TextColor3 = Theme.ACCENT,
		LayoutOrder = 1,
		Parent = resultFrame,
	})
	Make.label(Strings.format("ui.welcome_body", { days = data.daysAway }), {
		Size = UDim2.new(1, 0, 0, 56),
		TextWrapped = true,
		LayoutOrder = 2,
		Parent = resultFrame,
	})
	local state = Store.state
	local goal = state and state.nextGoal
	if goal then
		local args = table.clone(goal.args or {})
		if goal.levelId and args.name then
			args.name = Strings.named("level", goal.levelId, args.name)
		end
		Make.label(Strings.format("ui.next_goal", { goal = Strings.format(goal.textKey, args) }), {
			Size = UDim2.new(1, 0, 0, 40),
			TextColor3 = Theme.GOOD,
			LayoutOrder = 3,
			Parent = resultFrame,
		})
	end
	Make.button(Strings.get("ui.rewards"), Theme.ACCENT, function()
		resultFrame.Visible = false
		Menus.open("rewards")
	end, { Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 4, Parent = resultFrame })
	Make.button(Strings.get("ui.welcome_go"), Theme.GOOD, function()
		resultFrame.Visible = false
	end, { Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 5, Parent = resultFrame })
	lastResultHasNext = false
	resultFrame.Visible = true
	Fx.sound("reward")
end

-- ── 대결 초대 팝업 ──────────────────────────────────────

function Menus.showInvite(data: { [string]: any })
	Make.clear(inviteFrame)
	local level = Levels.byId[data.levelId]
	Make.label(
		Strings.format("ui.versus_invite", { name = data.fromName, level = levelName(level) }),
		{ Size = UDim2.new(1, 0, 0.5, 0), Parent = inviteFrame }
	)
	Make.button(Strings.get("ui.accept"), Theme.GOOD, function()
		Net.send("VersusRespond", data.fromUserId, true)
		inviteFrame.Visible = false
	end, { Size = UDim2.new(0.48, 0, 0.4, 0), Position = UDim2.new(0, 0, 0.58, 0), Parent = inviteFrame })
	Make.button(Strings.get("ui.decline"), Theme.BAD, function()
		Net.send("VersusRespond", data.fromUserId, false)
		inviteFrame.Visible = false
	end, { Size = UDim2.new(0.48, 0, 0.4, 0), Position = UDim2.new(0.52, 0, 0.58, 0), Parent = inviteFrame })
	inviteFrame.Visible = true
	task.delay(30, function()
		inviteFrame.Visible = false
	end)
end

-- ── 결과 ────────────────────────────────────────────────

function Menus.showResult(result: { [string]: any })
	Make.clear(resultFrame)
	local level = Levels.byId[result.levelId]
	Make.label(Strings.get("ui.result_title") .. (if level then "  " .. levelName(level) else ""), {
		Size = UDim2.new(1, 0, 0, 40),
		TextColor3 = Theme.ACCENT,
		LayoutOrder = 1,
		Parent = resultFrame,
	})
	-- 별: 하나씩 켜지며 소리가 한 칸씩 높아진다(Feel.starSequence)
	local starRow = Make.new("Frame", {
		Name = "Stars",
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = resultFrame,
	}, { Make.list(10, true) })
	local starLabels = {}
	for i = 1, 3 do
		starLabels[i] = Make.label("☆", {
			Size = UDim2.fromOffset(56, 56),
			TextColor3 = Theme.STAR_OFF,
			LayoutOrder = i,
			Parent = starRow,
		})
	end
	for i, step in Feel.starSequence(result.stars) do
		task.delay(0.25 + step.delay, function()
			local label = starLabels[i]
			label.Text = "★"
			label.TextColor3 = Theme.STAR_ON
			Fx.punch(label)
			Fx.sound("star", step.speed)
		end)
	end
	local rewardDelay = 0.4 + #Feel.starSequence(result.stars) * Feel.STAR_DELAY
	task.delay(rewardDelay, function()
		local offset = 0
		if result.firstClear then
			Fx.popup(Strings.get("fx.first_clear"), Theme.GOOD, offset)
			offset -= 44
		end
		local daily = result.daily
		if daily and daily.first and (daily.rewardHints or 0) > 0 then
			Fx.sound("reward")
			Fx.popup(Strings.format("fx.hints", { n = daily.rewardHints }), Theme.ACCENT, offset)
		end
	end)
	local function line(key: string, used: any, par: any, ok: boolean, order: number)
		Make.label((if ok then "✔ " else "✖ ") .. Strings.format(key, { used = used, par = par }), {
			TextColor3 = if ok then Theme.GOOD else Theme.SUB,
			LayoutOrder = order,
			Parent = resultFrame,
		})
	end
	line("ui.result_pieces", result.used.pieces, result.par.pieces, result.piecesOk, 3)
	line("ui.result_moves", result.used.moves, result.par.moves, result.movesOk, 4)
	line("ui.result_time", result.used.time, result.par.time, result.timeOk, 5)
	if result.hintCapped then
		Make.label(
			Strings.get("ui.result_hint"),
			{ TextColor3 = Theme.SUB, LayoutOrder = 6, Parent = resultFrame }
		)
	end
	local buttons = Make.new("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		LayoutOrder = 7,
		Parent = resultFrame,
	}, { Make.list(8, true) })
	Make.button(Strings.get("ui.retry"), Theme.BLUE, function()
		resultFrame.Visible = false
		if result.mode == "daily" then
			Net.send("StartDaily")
		elseif result.mode == "weekly" then
			Net.send("StartWeekly")
		else
			Net.send("StartLevel", result.levelId)
		end
	end, { Parent = buttons })
	Targets.set("result.next", nil)
	if result.nextLevelId then
		local nextButton = Make.button(Strings.get("ui.next"), Theme.GOOD, function()
			resultFrame.Visible = false
			Net.send("StartLevel", result.nextLevelId)
		end, { Parent = buttons })
		Targets.set("result.next", nextButton)
	end
	lastResultHasNext = result.nextLevelId ~= nil
	Make.button(Strings.get("ui.close"), Theme.ROW, function()
		resultFrame.Visible = false
		Net.send("LeaveBoard")
	end, { Parent = buttons })
	resultFrame.Visible = true
end

function Menus.mount(screen: ScreenGui)
	window = Make.new("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.new(0.62, 0, 0.74, 0),
		BackgroundColor3 = Theme.BG,
		Visible = false,
		Parent = screen,
	}, {
		Make.corner(18),
		Make.stroke(Theme.ACCENT, 3),
		Make.new("UISizeConstraint", { MinSize = Vector2.new(320, 300), MaxSize = Vector2.new(760, 620) }),
	})
	titleLabel = Make.label("", {
		Size = UDim2.new(1, -120, 0, 44),
		Position = UDim2.fromOffset(16, 8),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.ACCENT,
		Parent = window,
	})
	Make.button(Strings.get("ui.close"), Theme.BAD, close, {
		Size = UDim2.fromOffset(104, 48),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Parent = window,
	})
	body = Make.new("ScrollingFrame", {
		Size = UDim2.new(1, -20, 1, -74),
		Position = UDim2.fromOffset(10, 64),
		BackgroundTransparency = 1,
		ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = window,
	}, { Make.list(6) })

	inviteFrame = Make.new("Frame", {
		Name = "Invite",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 100),
		Size = UDim2.fromScale(0.5, 0.3),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = screen,
	}, {
		Make.corner(16),
		Make.padding(10),
		Make.stroke(Theme.ACCENT, 3),
		Make.new("UISizeConstraint", { MinSize = Vector2.new(300, 140), MaxSize = Vector2.new(480, 170) }),
	})

	resultFrame = Make.new("Frame", {
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.55, 0.8),
		BackgroundColor3 = Theme.BG,
		Visible = false,
		Parent = screen,
	}, {
		Make.corner(18),
		Make.padding(12),
		Make.list(6),
		Make.stroke(Theme.ACCENT, 3),
		Make.new("UISizeConstraint", { MinSize = Vector2.new(300, 340), MaxSize = Vector2.new(520, 440) }),
	})
end

function Menus.start()
	-- 열린 창은 상태가 바뀌면 다시 그린다.
	local function rerender()
		if current and window.Visible then
			Menus.open(current)
		end
	end
	Store.subscribe("state", rerender)
	Store.subscribe("showcase", function()
		if current == "showcase" then
			rerender()
		end
	end)
	Store.subscribe("leaderboard", function()
		if current == "challenges" then
			rerender()
		end
	end)
end

return Menus
