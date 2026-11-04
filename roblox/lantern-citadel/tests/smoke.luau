--!nonstrict
--[[
	클라이언트 스모크 테스트: Main.client 를 Lune 의 Roblox 인스턴스(@lune/roblox, 실제 API 덤프로 속성·열거형
	이름을 검사함)로 실행하고, 서버가 보내는 원격(StateSync·CombatFx·BossCue 등)을 흉내 내어 모든 화면을 그려 본다.
	물리·카메라·입력 장치는 없으므로 동작 검증이 아니라 "잘못된 속성/열거형/nil 접근" 검사용이다.
	사용: lune run tests/smoke.luau
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local VirtualGame = require("./lib/VirtualGame")

local real = roblox.Instance.new("DataModel")
local realWorkspace = real:GetService("Workspace")

local function signal()
	local callbacks = {}
	return {
		Connect = function(_self, fn)
			table.insert(callbacks, fn)
			return { Disconnect = function() end }
		end,
		Wait = function() end,
		fire = function(...)
			for _, fn in callbacks do
				fn(...)
			end
		end,
	}
end

-- 버튼 이벤트는 인스턴스마다 같은 신호를 돌려준다(검사에서 눌러 볼 수 있게)
local buttonSignals = {}
for _, className in { "TextButton", "ImageButton" } do
	for _, eventName in { "Activated", "MouseButton1Click", "InputBegan", "InputEnded" } do
		roblox.implementProperty(className, eventName, function(self)
			buttonSignals[self] = buttonSignals[self] or {}
			buttonSignals[self][eventName] = buttonSignals[self][eventName] or signal()
			return buttonSignals[self][eventName]
		end)
	end
end
roblox.implementMethod("Instance", "WaitForChild", function(self, name)
	local child = self:FindFirstChild(name)
	if child == nil then
		error("no child " .. tostring(name) .. " in " .. self.Name)
	end
	return child
end)
roblox.implementMethod("Instance", "GetAttributeChangedSignal", function()
	return signal()
end)
for _, eventName in { "ChildAdded", "DescendantAdded" } do
	roblox.implementProperty("Instance", eventName, function()
		return signal()
	end)
end

local playerGui = roblox.Instance.new("Folder")
playerGui.Name = "PlayerGui"
local attributes = {
	LC_HP = 90,
	LC_MaxHP = 120,
	LC_Stamina = 60,
	LC_MaxStamina = 100,
	LC_Flasks = 3,
	LC_MaxFlasks = 4,
	LC_State = "idle",
}
local localPlayer = {
	UserId = 1,
	Name = "Tester",
	DisplayName = "Tester",
	LocaleId = "ko-kr",
	Character = nil,
	CharacterAdded = signal(),
	GetAttribute = function(_self, key)
		return attributes[key]
	end,
	WaitForChild = function(_self, name)
		if name == "PlayerGui" then
			return playerGui
		end
		error("no child " .. name)
	end,
}

local bound = {}
local stubs = {
	Players = {
		LocalPlayer = localPlayer,
		PlayerAdded = signal(),
		GetPlayers = function()
			return { localPlayer }
		end,
	},
	RunService = {
		Heartbeat = signal(),
		RenderStepped = signal(),
		BindToRenderStep = function(_self, name, _priority, fn)
			bound[name] = fn
		end,
	},
	ContextActionService = {
		BindAction = function(_self, name, fn)
			bound[name] = fn
		end,
		SetTitle = function() end,
	},
	TweenService = {
		Create = function()
			return { Play = function() end, Completed = signal() }
		end,
	},
	UserInputService = {
		TouchEnabled = true, -- 모바일처럼: 터치 버튼을 그린다
		KeyboardEnabled = false,
	},
	SocialService = {
		CanSendGameInviteAsync = function()
			return true
		end,
		PromptGameInvite = function() end,
	},
}

local virtualGame, virtualRequire
local gameProxy = {
	GetService = function(_self, name)
		if name == "Workspace" then
			return realWorkspace
		elseif stubs[name] then
			return stubs[name]
		end
		return virtualGame:GetService(name)
	end,
}

virtualGame, virtualRequire = VirtualGame.create(process.cwd, "default.project.json", {
	game = gameProxy,
	workspace = realWorkspace,
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
	TweenInfo = roblox.TweenInfo,
	ColorSequence = roblox.ColorSequence,
	NumberSequence = roblox.NumberSequence,
	NumberRange = roblox.NumberRange,
	task = task,
	typeof = typeof,
	warn = function(...)
		print("[warn]", ...)
	end,
})

-- 서버가 만드는 Remotes 폴더 자리
local remotesFolder = VirtualGame._newNode("Remotes", "Folder", virtualGame:GetService("ReplicatedStorage"))
local Shared = virtualGame:GetService("ReplicatedStorage").Shared
local Remotes = virtualRequire(Shared.Game.Net.Remotes)
local sent = {}
local clientHandlers = {}
for _, group in { Remotes.ToServer, Remotes.ToClient } do
	for name in group do
		local node = VirtualGame._newNode(name, "RemoteEvent", remotesFolder)
		rawset(node, "FireServer", function(_self, ...)
			table.insert(sent, { name = name, args = table.pack(...) })
		end)
		rawset(node, "OnClientEvent", {
			Connect = function(_self, fn)
				clientHandlers[name] = fn
				return { Disconnect = function() end }
			end,
		})
	end
end

local checks = 0
local function check(name, fn)
	local ok, err = pcall(fn)
	checks += 1
	if not ok then
		print("SMOKE FAIL " .. name .. ": " .. tostring(err))
		process.exit(1)
	end
	print("ok  " .. name)
end

local function serverSends(name, ...)
	local handler = clientHandlers[name]
	assert(handler, "client does not listen to " .. name)
	handler(...)
	task.wait()
end

local function find(root, name)
	for _, d in root:GetDescendants() do
		if d.Name == name then
			return d
		end
	end
	return nil
end

check("Main.client mounts the HUD and listens to every ToClient remote", function()
	local main = virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client.Main
	rawset(main, "ClassName", "ModuleScript")
	virtualRequire(main)
	assert(playerGui:FindFirstChild("CitadelHud"), "screen gui")
	for name in Remotes.ToClient do
		assert(clientHandlers[name], "no client handler for " .. name)
	end
	assert(sent[#sent].name == "RequestSync", "requests a sync")
	for _, action in { "LC_light", "LC_heavy", "LC_roll", "LC_guard", "LC_parry", "LC_flask", "LC_lock" } do
		assert(bound[action], "input bound: " .. action)
	end
end)

check("HUD bars and boss bar draw", function()
	stubs.RunService.Heartbeat.fire(1 / 60)
	local hud = playerGui.CitadelHud
	assert(find(hud, "Stats"), "stats")
	assert(find(hud, "BossBar"), "boss bar")
end)

local function snapshot(inFight)
	local Snapshot = virtualRequire(Shared.Game.Snapshot)
	local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
	local profile = ProfileTemplate.new()
	profile.slots[1].embers = 120
	profile.slots[1].shadow = { amount = 30, x = 0, y = 0, z = 50, droppedAt = 0 }
	return Snapshot.build(profile, {
		passes = { weapon_skin_pack = true },
		party = { { userId = 1, name = "Tester", host = true }, { userId = 2, name = "Bom", host = false } },
		inFight = inFight,
		now = 1800000000,
	})
end

check("StateSync, lantern menu tabs (main · co-op · slots · looks · shop · ranking)", function()
	serverSends("StateSync", snapshot(false))
	serverSends("Signs", { { userId = 2, name = "Bom" } })
	serverSends(
		"Ranking",
		{ day = 1, modifier = "steady", rows = { { rank = 1, name = "Ari", time = 61.2 } } }
	)
	serverSends("LanternMenu", { open = true })
	local LanternMenu = virtualRequire(
		virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.LanternMenu
	)
	for _, tab in { "main", "signs", "slots", "looks", "shop", "ranking" } do
		LanternMenu.show(tab)
	end
	local menu = find(playerGui, "LanternMenu")
	assert(menu and menu.Visible, "menu visible")
	local tutorial = find(playerGui, "TutorialPanel")
	assert(tutorial and tutorial.Visible, "tutorial step shown for a fresh profile")
end)

check("combat feedback, notifications and boss cues all render", function()
	for _, kind in
		{
			"dealt",
			"crit",
			"embers",
			"recovered",
			"healed",
			"hit",
			"dead",
			"guard",
			"dodge",
			"parry",
			"guardBreak",
			"immune",
			"no_stamina",
			"no_flask",
		}
	do
		serverSends("CombatFx", kind, { amount = 12, damage = 7 })
	end
	serverSends("CombatFx", "died", { dropped = 40, respawnIn = 0.01 })
	for _, key in { "msg.rested", "err.need_lantern", "msg.daily_best", "msg.summoned_helper" } do
		serverSends("Notify", key, { time = 61.2, name = "Bom" })
	end
	serverSends("StateSync", snapshot(true))
	for _, cue in
		{
			{ kind = "start", modifier = "quick_gears" },
			{ kind = "intro", duration = 0.01 },
			{ kind = "telegraph", pattern = "gear_slam", color = "red", duration = 0.01 },
			{ kind = "telegraph", pattern = "needle_jabs", color = "yellow", duration = 0.01 },
			{ kind = "opening" },
			{ kind = "stagger" },
			{ kind = "parried" },
			{ kind = "transition", duration = 0.01 },
			{ kind = "phase2" },
			{ kind = "victory", time = 61.2 },
			{ kind = "reset" },
			{ kind = "sync", inFight = false, phase = 1, hp = 10, maxHp = 10, state = "dormant" },
			{ kind = "end", fightId = "1", won = false },
		}
	do
		serverSends("BossCue", cue)
	end
	-- 지난 보스전의 늦은 예고는 무시된다(오류 없이)
	serverSends("BossCue", { kind = "start", fightId = "2", modifier = "steady" })
	serverSends("BossCue", { kind = "telegraph", fightId = "1", pattern = "gear_slam", color = "red" })
	-- 결투 신청 카드·카운트다운·끝
	for _, duel in
		{
			{ kind = "request", from = 2, name = "Bom" },
			{ kind = "countdown", seconds = 0.01 },
			{ kind = "fight" },
			{ kind = "end", result = "win", reason = "defeat" },
			{ kind = "expired" },
		}
	do
		serverSends("Duel", duel)
	end
	assert(find(playerGui, "DuelCard"), "duel card")
	assert(find(playerGui, "DuelPanel"), "duel panel")
	stubs.RunService.Heartbeat.fire(1 / 60)
	task.wait(0.05)
end)

check("touch controls: big attack button and a roll button laid out without overlaps", function()
	local touch = find(playerGui, "TouchControls")
	assert(touch, "touch controls on a touch device")
	local TouchLayout = virtualRequire(Shared.UI.TouchLayout)
	for _, name in TouchLayout.NAMES do
		assert(touch:FindFirstChild(name), "touch button " .. name)
	end
	local light, roll = touch.light, touch.roll
	assert(light.Size.X.Offset > roll.Size.X.Offset, "attack is the biggest button")
	assert(light.Text == "공격" and roll.Text == "구르기", "Korean labels")
end)

check(
	"button states: color + text change for no stamina / no potion, popups stack (quality phase 2)",
	function()
		local ActionBar = virtualRequire(
			virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.ActionBar
		)
		local touch = find(playerGui, "TouchControls")
		attributes.LC_Stamina = 0
		attributes.LC_Flasks = 0
		ActionBar.repaint()
		assert(touch.roll.Text == "기력 없음", "roll shows no stamina: " .. tostring(touch.roll.Text))
		assert(touch.roll:GetAttribute("LC_Status") == "empty", "roll status")
		assert(touch.flask.Text == "물약 없음", "flask shows no potion")
		assert(touch.lock.Text == "고정", "lock is never blocked")
		local readyColor = touch.lock.BackgroundColor3
		assert(touch.roll.BackgroundColor3 ~= readyColor, "empty buttons change color too")
		attributes.LC_Stamina = 10
		ActionBar.repaint()
		assert(
			touch.heavy.Text == "기력 부족" and touch.heavy:GetAttribute("LC_Status") == "low",
			"heavy is low"
		)
		attributes.LC_Stamina = 60
		attributes.LC_Flasks = 3
		ActionBar.repaint()
		assert(touch.roll.Text == "구르기" and touch.flask.Text == "물약", "labels come back")
		local popups = find(playerGui, "Popups")
		assert(popups and #popups:GetChildren() > 1, "number popups were drawn and stacked")
		assert(find(playerGui, "Flash"), "screen flash layer")
	end
)

check(
	"readability: Scale-based top-level layout, 48px buttons, minimum text size on every tab (phase 3)",
	function()
		local UiAudit = require("./lib/UiAudit")
		local Readability = virtualRequire(Shared.UI.Readability)
		local LanternMenu = virtualRequire(
			virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.LanternMenu
		)
		serverSends("StateSync", snapshot(false))
		local problems = {}
		for _, tab in { "main", "signs", "slots", "looks", "shop", "ranking" } do
			LanternMenu.show(tab)
			for _, p in UiAudit.run(playerGui.CitadelHud, Readability) do
				table.insert(problems, tab .. " " .. p)
			end
		end
		LanternMenu.hide()
		assert(#problems == 0, table.concat(problems, "\n"))
		-- 온보딩 안내: 새 프로필이면 등불로 가라는 짧은 문장 + 화살표
		local guide = find(playerGui, "Guide")
		assert(guide and guide.Visible, "guide shown for a fresh profile")
		assert(guide.Sentence.Text ~= "", "guide sentence")
		-- 튜토리얼 2단계: 공격 버튼이 반짝이는 고리를 쓴다(버튼 자체 테두리는 그대로)
		local Guide = virtualRequire(
			virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.Guide
		)
		local step2 = snapshot(false)
		step2.tutorial = {
			step = 2,
			done = false,
			lights = 1,
			rolls = 0,
			needLights = 3,
			needRolls = 1,
			key = "tutorial.moves",
		}
		serverSends("StateSync", step2)
		Guide.refresh()
		local touch = find(playerGui, "TouchControls")
		assert(touch.light:FindFirstChild("LC_GuideRing"), "attack button highlighted")
		assert(guide.Sentence.Text:find("2"), "says how many attacks are left")
		assert(
			#UiAudit.run(playerGui.CitadelHud, Readability) == 0,
			"highlight ring keeps the screen readable"
		)
		serverSends("StateSync", snapshot(false))
		Guide.refresh()
		assert(touch.light:FindFirstChild("LC_GuideRing") == nil, "highlight removed when the step changes")
	end
)

check(
	"daily panel: 7 stamps + 3 quests with claim states, welcome-back window, next goal always shown (phase 5)",
	function()
		local DailyPanel = virtualRequire(
			virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.DailyPanel
		)
		local DailyQuests = virtualRequire(Shared.Game.DailyQuests)
		local Snapshot = virtualRequire(Shared.Game.Snapshot)
		local ProfileTemplate = virtualRequire(Shared.Game.Data.ProfileTemplate)
		local profile = ProfileTemplate.new()
		profile.tutorial = { step = 4, done = true, lights = 0, rolls = 0 }
		for _, key in { "cloister_lantern", "ante_lantern" } do
			profile.slots[1].litLanterns[key] = true
		end
		profile.slots[1].midbossCleared = true
		profile.slots[1].bossCleared = true
		profile.daily = { lastDay = 20000, stamps = 3 }
		DailyQuests.ensureDay(profile.quests, 20833)
		profile.quests.list[1].progress = DailyQuests.byKey[profile.quests.list[1].key].target
		profile.quests.list[2].progress = DailyQuests.byKey[profile.quests.list[2].key].target
		profile.quests.list[2].claimed = true
		local snap = Snapshot.build(profile, {
			passes = {},
			party = {},
			inFight = false,
			now = 1800000000,
			welcome = { daysAway = 4, gift = 50, level = 1, goal = nil },
		})
		serverSends("StateSync", snap)
		local welcome = find(playerGui, "Welcome")
		assert(welcome and welcome.Visible, "welcome-back window")
		local dock = find(playerGui, "DailyDock")
		assert(dock and dock.daily.Text:find("●"), "today button shows a dot when a reward is ready")
		DailyPanel.toggle()
		assert(DailyPanel.isOpen(), "panel opens")
		local panel = find(playerGui, "DailyPanel")
		assert(find(panel, "Stamp7"), "seven stamps")
		local q1, q2, q3 = find(panel, "Quest1"), find(panel, "Quest2"), find(panel, "Quest3")
		assert(q1 and q2 and q3, "three quests")
		assert(q1.Claim:GetAttribute("LC_Status") == "ready", "quest 1 ready to claim")
		assert(q2.Claim:GetAttribute("LC_Status") == "claimed", "quest 2 claimed")
		assert(q3.Claim:GetAttribute("LC_Status") == "progress", "quest 3 in progress")
		local before = #sent
		q1.Claim.Activated.fire()
		assert(
			#sent == before + 1 and sent[#sent].name == "ClaimQuest" and sent[#sent].args[1] == 1,
			"claim sends the index"
		)
		q3.Claim.Activated.fire()
		assert(#sent == before + 1, "an unfinished quest sends nothing")
		local tutorial = find(playerGui, "TutorialPanel")
		assert(
			tutorial.Visible and tutorial:FindFirstChildOfClass("TextLabel").Text ~= "",
			"next goal still shown"
		)
		DailyPanel.toggle()
		welcome.Visible = false
		local UiAudit = require("./lib/UiAudit")
		local Readability = virtualRequire(Shared.UI.Readability)
		DailyPanel.toggle()
		local problems = UiAudit.run(playerGui.CitadelHud, Readability)
		DailyPanel.toggle()
		assert(#problems == 0, table.concat(problems, "\n"))
	end
)

check("language switch redraws the screen in English and back", function()
	local Store = virtualRequire(virtualGame:GetService("StarterPlayer").StarterPlayerScripts.Client.Store)
	local Strings = virtualRequire(Shared.Game.Locale.Strings)
	-- 서버가 만드는 월드 표지판(키 속성 포함)
	local citadel = roblox.Instance.new("Folder")
	citadel.Name = "Citadel"
	local promptPart = roblox.Instance.new("Part")
	promptPart.Parent = citadel
	local prompt = roblox.Instance.new("ProximityPrompt")
	prompt.ActionText = "쉬기"
	prompt:SetAttribute("LC_ActionKey", "prompt.rest")
	prompt:SetAttribute("LC_ObjectKey", "object.lantern")
	prompt.Parent = promptPart
	local rankLabel = roblox.Instance.new("TextLabel")
	rankLabel:SetAttribute("LC_TextKey", "ui.rank_row")
	rankLabel:SetAttribute("LC_Arg_rank", 1)
	rankLabel:SetAttribute("LC_Arg_name", "Ari")
	rankLabel:SetAttribute("LC_Arg_time", 61.2)
	rankLabel.Parent = citadel
	citadel.Parent = realWorkspace
	Store.set("locale", "en")
	task.wait()
	assert(Strings.getLocale() == "en", "locale en")
	local touch = find(playerGui, "TouchControls")
	assert(touch and touch.light.Text == "Attack", "touch labels in English")
	serverSends("StateSync", snapshot(false))
	local tutorial = find(playerGui, "TutorialPanel")
	local label = tutorial and tutorial:FindFirstChildOfClass("TextLabel")
	assert(
		label and label.Text:find("Tutorial", 1, true),
		"tutorial text in English: " .. tostring(label and label.Text)
	)
	serverSends("LanternMenu", { open = true })
	Store.set("locale", "ko")
	task.wait()
	assert(find(playerGui, "TouchControls").light.Text == "공격", "back to Korean")
end)

check("every string key the server can send has a Korean text", function()
	local Strings = virtualRequire(Shared.Game.Locale.Strings)
	local fs = require("@lune/fs")
	local missing = {}
	local function scan(dir)
		for _, entry in fs.readDir(dir) do
			local path = dir .. "/" .. entry
			if fs.isDir(path) then
				scan(path)
			elseif entry:match("%.luau$") then
				local text = fs.readFile(path)
				for key in text:gmatch('notify%([%w_:]+, "([%w_%.]+)"[,%)]') do
					if not Strings.has(key) then
						table.insert(missing, key)
					end
				end
			end
		end
	end
	scan("src/server")
	-- 동적으로 만드는 키(err.boss_*, err.party_* 등)는 가능한 값을 모두 확인한다
	for _, key in
		{
			"err.boss_busy",
			"err.boss_resetting",
			"err.boss_dead",
			"err.party_in_party",
			"err.party_hosting",
			"err.party_self",
			"err.party_no_sign",
			"err.party_full",
			"err.party_host_is_helper",
			"err.rest_dead",
			"err.rest_boss",
			"err.rest_combat",
			"err.level_max",
			"err.level_embers",
			"err.slot_locked",
			"err.slot_range",
			"err.cosmetic_unknown",
			"err.cosmetic_not_owned",
			"err.rest_unknown",
			"err.pvp_new_player",
			"err.pvp_need_boss",
			"msg.duel_win",
			"msg.duel_lose",
			"msg.duel_draw",
			"err.duel_self",
			"err.duel_busy",
			"err.duel_off",
			"err.duel_new_player",
			"err.duel_need_boss",
			"err.duel_ring",
			"err.duel_target_unavailable",
			"err.duel_level_gap",
			"err.duel_cooldown",
			"err.duel_blocked",
			"err.duel_no_request",
			"msg.daily_claimed",
			"msg.daily_claimed_cosmetic",
			"msg.tutorial_step",
			"msg.tutorial_done",
			"msg.friend_bonus",
			"msg.midboss_first_clear",
			"msg.midboss_clear",
			"tutorial.light",
			"tutorial.moves",
			"tutorial.fight",
			"goal.cloister",
			"goal.midboss",
			"goal.ante",
			"goal.boss",
		}
	do
		if not Strings.has(key) then
			table.insert(missing, key)
		end
	end
	local BossDefs = virtualRequire(Shared.Enemies.BossDefs)
	for _, p in BossDefs.patterns do
		if not Strings.has("pattern." .. p.key) then
			table.insert(missing, "pattern." .. p.key)
		end
	end
	local TimeAttack = virtualRequire(Shared.Game.TimeAttack)
	for _, m in TimeAttack.modifiers do
		if not Strings.has("mod." .. m.key) then
			table.insert(missing, "mod." .. m.key)
		end
	end
	assert(#missing == 0, "missing strings: " .. table.concat(missing, ", "))
end)

print(("\nsmoke OK: %d checks"):format(checks))
process.exit(0)
