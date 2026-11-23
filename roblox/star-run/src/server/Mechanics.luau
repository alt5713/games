--[[
	서버에서 움직이는 장애물을 돌린다(모두 Anchored 파트를 CFrame 으로 옮김).
	  - 왕복 발판(move): 부드러운 왕복. AssemblyLinearVelocity 를 움직이는 속도로 맞춰 위에 탄 캐릭터가 같이 움직인다.
	  - 사라지는 발판(fade): 보임 → 깜빡(FADE_WARN) → 사라짐. 속성 FadeState = "on" | "warn" | "off".
	  - 회전 막대(spin): 기둥 중심으로 돈다. AssemblyAngularVelocity 로 부딪힌 캐릭터를 밀어낸다.
	  - 컨베이어(belt): 파트는 그대로, AssemblyLinearVelocity 만 준다.
	  - 용암(lava): 닿으면 onLava(player) 를 부른다.
	시간은 workspace:GetServerTimeNow() 기준이라 여러 서버·클라이언트가 같은 박자로 본다.
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Mechanics = {}

local TAU = math.pi * 2

-- 왕복 위치 비율(0~1)과 그 시간 미분
function Mechanics.moveAlpha(t: number, period: number, phase: number): (number, number)
	local w = TAU / period
	local a = (1 - math.cos(w * (t + phase))) / 2
	local da = (w / 2) * math.sin(w * (t + phase))
	return a, da
end

-- 사라지는 발판 상태
function Mechanics.fadeState(t: number, fade): string
	local local_t = (t + fade.phase) % fade.period
	if local_t < fade.on then
		return "on"
	elseif local_t < fade.on + fade.warn then
		return "warn"
	end
	return "off"
end

function Mechanics.start(data, byId: { [number]: BasePart }, onLava: (Player) -> ())
	local movers = {}
	local faders = {}
	local spinners = {}

	for _, p in data.pieces do
		local part = byId[p.id]
		if part then
			if p.move then
				table.insert(movers, {
					part = part,
					base = part.CFrame,
					offset = Vector3.new(p.move.dx, p.move.dy, p.move.dz),
					period = p.move.period,
					phase = p.move.phase,
				})
			end
			if p.fade then
				table.insert(faders, { part = part, fade = p.fade, state = "" })
			end
			if p.behavior == "spin" then
				table.insert(spinners, {
					part = part,
					center = Vector3.new(p.x, p.top - p.thick / 2, p.z),
					speed = p.speed,
				})
				part.AssemblyAngularVelocity = Vector3.new(0, p.speed, 0)
			end
			if p.belt then
				part.AssemblyLinearVelocity = Vector3.new(p.belt.vx, 0, p.belt.vz)
			end
			if p.behavior == "lava" then
				part.Touched:Connect(function(hit)
					local character = hit:FindFirstAncestorOfClass("Model")
					local player = character and Players:GetPlayerFromCharacter(character)
					if player then
						onLava(player)
					end
				end)
			end
		end
	end

	local moveParts = table.create(#movers + #spinners)
	local moveFrames = table.create(#movers + #spinners)

	RunService.Heartbeat:Connect(function()
		local t = workspace:GetServerTimeNow()
		local n = 0
		for _, m in movers do
			local a, da = Mechanics.moveAlpha(t, m.period, m.phase)
			n += 1
			moveParts[n] = m.part
			moveFrames[n] = m.base + m.offset * a
			m.velocity = m.offset * da
		end
		for _, s in spinners do
			n += 1
			moveParts[n] = s.part
			moveFrames[n] = CFrame.new(s.center) * CFrame.Angles(0, s.speed * t, 0)
		end
		if n > 0 then
			workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
		for _, m in movers do
			m.part.AssemblyLinearVelocity = m.velocity -- 위에 탄 캐릭터가 같이 움직이게
		end
		for _, sp in spinners do
			sp.part.AssemblyAngularVelocity = Vector3.new(0, sp.speed, 0) -- 부딪히면 밀어내게
		end
		for _, f in faders do
			local state = Mechanics.fadeState(t, f.fade)
			if state == "warn" then
				-- 깜빡임: 0.15초마다 반투명 ↔ 진하게
				f.part.Transparency = if math.floor(t / 0.15) % 2 == 0 then 0.55 else 0.15
			end
			if state ~= f.state then
				f.state = state
				f.part:SetAttribute("FadeState", state)
				if state == "on" then
					f.part.Transparency = 0
					f.part.CanCollide = true
				elseif state == "off" then
					f.part.Transparency = 0.9
					f.part.CanCollide = false
				end
			end
		end
	end)

	return { movers = movers, faders = faders, spinners = spinners }
end

return Mechanics
