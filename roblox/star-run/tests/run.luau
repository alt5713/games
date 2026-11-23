-- 순수 계산 모듈 검사(Roblox API 없음): 코스·물리·꾸밈·테마·저장 로직
local process = require("@lune/process")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Physics = require("../src/shared/Physics")
local Course = require("../src/shared/Course")
local Decor = require("../src/shared/Decor")

local failures, passes = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passes += 1
		print("  ok   " .. name)
	else
		failures += 1
		print("  FAIL " .. name .. (if detail then (" — " .. detail) else ""))
	end
end
local function info(text: string)
	print("  info " .. text)
end

local data = Course.build()

print("Physics")
do
	check("최대 점프 높이 ≈ 7.7 (점프력 55, 중력 196.2)", math.abs(Physics.maxHeight(55) - 7.709) < 0.01)
	check("같은 높이 최대 거리 ≈ 10.1 (속도 18)", math.abs(Physics.reach(18, 55, 0) - 10.09) < 0.02)
	check("너무 높으면 닿을 수 없음", Physics.airTime(55, 8) == nil and Physics.tightness(1, 8) == math.huge)
	check("아래로 뛰면 더 멀리", Physics.reach(18, 55, -5) > Physics.reach(18, 55, 0))
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local props = project.tree.StarterPlayer["$properties"]
	check(
		"프로젝트 이동 속도·점프력이 Physics 값과 같음",
		props.CharacterWalkSpeed == Physics.WALK_SPEED
			and props.CharacterJumpPower == Physics.JUMP_POWER
			and props.CharacterUseJumpPower == true
	)
end

print("Course 구조")
do
	check("3구역 × 8스테이지 = 24", Course.STAGE_COUNT == 24 and #data.stages == 24 and #Course.ZONES == 3)
	local names = {}
	local dup = false
	for _, z in Course.ZONES do
		if names[z.name] then
			dup = true
		end
		names[z.name] = true
	end
	check("구역 이름 서로 다름", not dup)
	local missing = {}
	for i = 0, 24 do
		if data.checkpoints[i] == nil then
			table.insert(missing, tostring(i))
		end
	end
	check("체크포인트 0~24 모두 존재", #missing == 0, table.concat(missing, ","))

	-- 체크포인트 순서: 길(path) 안에서 1..24 순서, 스테이지마다 마지막이 그 체크포인트, 갈수록 높아짐
	local seen = {}
	for _, p in data.path do
		if p.kind == "checkpoint" then
			table.insert(seen, p.index)
		end
	end
	local ordered = #seen == 24
	for i, index in seen do
		if index ~= i or data.checkpoints[i].stage ~= i then
			ordered = false
		end
	end
	check("체크포인트 번호 1..24 가 코스 순서대로", ordered, table.concat(seen, ","))
	check("마지막 조각이 체크포인트 24(도착)", data.path[#data.path] == data.checkpoints[24])
	local rising = true
	for i = 1, 24 do
		if data.checkpoints[i].top <= data.checkpoints[i - 1].top then
			rising = false
		end
	end
	check("체크포인트가 갈수록 높아짐", rising)
	local gatesOk = true
	for i = 1, 24 do
		if data.checkpoints[i].gate ~= (i % 8 == 0) then
			gatesOk = false
		end
	end
	check("구역 끝(8·16·24)은 큰 체크포인트", gatesOk)
	local linked = true
	for i = 2, #data.path do
		local l = data.links[i - 1]
		if l == nil or l.from ~= data.path[i - 1] or l.to ~= data.path[i] then
			linked = false
		end
	end
	check("이음(link)이 길 순서와 하나씩 맞음", linked and #data.links == #data.path - 1)
end

print("점프 물리: 모든 칸에 닿을 수 있음(여유 20% 이상)")
do
	local bad = {}
	local zoneMax = { 0, 0, 0 }
	local jumps = 0
	for _, l in data.links do
		if l.kind ~= "climb" then
			jumps += 1
			if l.tightness > Physics.LIMIT + 1e-9 then
				table.insert(
					bad,
					string.format("s%d %d→%d 간격 %.1f 높이 %.1f 빠듯함 %.2f", l.stage, l.from.id, l.to.id, l.gap, l.rise, l.tightness)
				)
			end
			local z = Course.zoneOf(l.stage)
			zoneMax[z] = math.max(zoneMax[z], l.tightness)
		end
	end
	check(string.format("점프 %d개 모두 빠듯함 ≤ %.3f", jumps, Physics.LIMIT), #bad == 0, table.concat(bad, "; "))
	info(string.format("구역별 가장 빠듯한 점프: %.2f / %.2f / %.2f", zoneMax[1], zoneMax[2], zoneMax[3]))
	check("1구역은 넉넉함(가장 빠듯해도 ≤ 0.6)", zoneMax[1] <= 0.6)
	check("2구역 ≤ 0.75", zoneMax[2] <= 0.75)
	check("구역마다 더 빠듯해짐(1 < 2 ≤ 3)", zoneMax[1] < zoneMax[2] and zoneMax[2] <= zoneMax[3])

	-- 패드·컨베이어 보정이 실제로 쓰였는지(패드 없으면 못 가는 칸이 있어야 의미가 있다)
	local padNeeded = 0
	for _, l in data.links do
		if l.from.boost and Physics.tightness(l.gap, l.rise) > Physics.LIMIT then
			padNeeded += 1
		end
	end
	check("패드가 있어야 건너는 칸이 있음(패드가 장식이 아님)", padNeeded >= 3, tostring(padNeeded))

	-- 사다리: 아래 발판에서 바로 잡고, 꼭대기가 위 발판 윗면 높이
	local trussBad = {}
	local climbs = 0
	for _, l in data.links do
		if l.kind == "climb" then
			climbs += 1
			local t = l.truss
			local bottom = t.top - t.thick
			local g1 = Course.edgeGap(l.from, l.from.x, l.from.z, t, t.x, t.z)
			local g2 = Course.edgeGap(t, t.x, t.z, l.to, l.to.x, l.to.z)
			if bottom > l.from.top or math.abs(t.top - l.to.top) > 0.01 or g1 > 0.01 or g2 > 0.01 or t.thick % 2 ~= 0 then
				table.insert(trussBad, tostring(t.id))
			end
		end
	end
	check("사다리 " .. climbs .. "개: 아래에서 잡고 위 발판에 바로 닿음(높이 짝수)", climbs >= 2 and #trussBad == 0, table.concat(trussBad, ","))
end

print("장애물")
do
	local types = {}
	for _, p in data.pieces do
		local t = Course.obstacleType(p)
		if t then
			types[t] = (types[t] or 0) + 1
		end
	end
	local list = {}
	for t, n in types do
		table.insert(list, t .. "×" .. n)
	end
	table.sort(list)
	info("장애물 종류: " .. table.concat(list, ", "))
	check("장애물 종류 8가지 이상", #list >= 8, tostring(#list))
	local required = { "moving", "fading", "spinner", "lava", "jumppad", "speedpad", "conveyor", "beam", "wedge", "truss" }
	local miss = {}
	for _, t in required do
		if types[t] == nil then
			table.insert(miss, t)
		end
	end
	check("요청한 10종 모두 있음", #miss == 0, table.concat(miss, ","))

	-- 발판 모양 섞기
	local shapes = {}
	for _, p in data.pieces do
		if p.kind == "land" then
			shapes[p.shape] = true
		end
	end
	check("발판 모양 네모·원기둥·빔·쐐기", shapes.box and shapes.cyl and shapes.beam and shapes.wedge or false)

	-- 스테이지마다 새 기능 1개, 서로 다름, 그 장애물이 실제로 있음
	local features, featureBad = {}, {}
	for i, s in data.stages do
		if features[s.feature] then
			table.insert(featureBad, i .. " 중복 " .. s.feature)
		end
		features[s.feature] = true
		local need = Course.featureType(s.feature)
		if need and not table.find(s.obstacles, need) then
			table.insert(featureBad, i .. " " .. s.feature .. " 없음")
		end
		if need == nil and #s.obstacles < 3 then
			table.insert(featureBad, i .. " 마무리 스테이지는 장애물 3종 이상")
		end
	end
	check("스테이지마다 서로 다른 새 장애물·변형", #featureBad == 0, table.concat(featureBad, "; "))

	-- 아이도 즐길 수 있는 선
	local soft = {}
	for _, p in data.pieces do
		if p.fade and (p.fade.on < 2.4 or p.fade.period - p.fade.on - p.fade.warn > p.fade.on) then
			table.insert(soft, "깜빡 " .. p.id)
		end
		if p.belt and p.belt.speed > Physics.WALK_SPEED * 0.45 then
			table.insert(soft, "컨베이어 " .. p.id)
		end
		if p.behavior == "spin" then
			local owner = data.pieces[p.owner]
			if math.abs(p.speed) > 2 or p.radius > math.min(owner.len, owner.wid) / 2 or p.top - owner.top > 2.5 then
				table.insert(soft, "막대 " .. p.id)
			end
		end
		if p.move and p.move.period < 4 then
			table.insert(soft, "왕복 " .. p.id)
		end
		if p.kind == "land" and p.wid < 2 then
			table.insert(soft, "너무 좁음 " .. p.id)
		end
	end
	check("깜빡 2.4초+ 보임·컨베이어 느림·막대 낮고 느림·빔 폭 2 이상", #soft == 0, table.concat(soft, ", "))

	-- 용암: 밟는 윗면보다 아래, 발판으로 쓰이지 않음
	local lavaBad = {}
	local lavaCount = 0
	for _, p in data.pieces do
		if p.behavior == "lava" then
			lavaCount += 1
			local lb = Course.bounds(p)
			for _, q in data.path do
				local qb = Course.bounds(q)
				if lb.x0 < qb.x1 and lb.x1 > qb.x0 and lb.z0 < qb.z1 and lb.z1 > qb.z0 and p.top > q.top - 1 then
					table.insert(lavaBad, p.id .. "↔" .. q.id)
				end
			end
		end
	end
	check("용암 " .. lavaCount .. "개는 모두 밟는 윗면보다 1 이상 아래", #lavaBad == 0, table.concat(lavaBad, ","))
end

print("난이도 곡선")
do
	local avg = { 0, 0, 0 }
	for _, s in data.stages do
		avg[s.zone] += s.difficulty / Course.STAGES_PER_ZONE
	end
	info(string.format("구역 평균 난이도: %.2f / %.2f / %.2f", avg[1], avg[2], avg[3]))
	check("구역 평균 난이도 1 < 2 < 3", avg[1] < avg[2] and avg[2] < avg[3])
	local scored = true
	for _, s in data.stages do
		if type(s.difficulty) ~= "number" or s.difficulty <= 0 then
			scored = false
		end
	end
	check("스테이지마다 난이도 점수", scored)
	-- 리듬: 체크포인트 바로 앞 칸은 쉬는 칸(넓음)
	local rest = {}
	for i = 1, 24 do
		local l = data.links[table.find(data.path, data.checkpoints[i]) - 1]
		if math.min(l.from.len, l.from.wid) < 8 then
			table.insert(rest, tostring(i))
		end
	end
	check("체크포인트 앞은 넓은 쉬는 칸(8 이상)", #rest == 0, table.concat(rest, ","))
end

print("겹침")
do
	-- 서로 이어지지 않은 밟는 조각끼리: 위에서 볼 때 겹치면 위아래로 CLEARANCE 이상
	local solid = {}
	for _, p in data.pieces do
		if p.kind == "land" or p.kind == "checkpoint" or p.kind == "plaza" or p.kind == "truss" then
			table.insert(solid, p)
		end
	end
	local order = {}
	for i, p in data.path do
		order[p] = i
	end
	local trussOf = {}
	for _, l in data.links do
		if l.truss then
			trussOf[l.truss] = { l.from, l.to }
		end
	end
	local function near(a, b): boolean
		local ia, ib = order[a], order[b]
		if ia and ib then
			return math.abs(ia - ib) <= 1
		end
		local t = trussOf[a] or trussOf[b]
		local other = if trussOf[a] then b else a
		return t ~= nil and (t[1] == other or t[2] == other)
	end
	local bad = {}
	for i = 1, #solid do
		for j = i + 1, #solid do
			local a, b = solid[i], solid[j]
			if not near(a, b) then
				local ba, bb = Course.bounds(a), Course.bounds(b)
				if ba.x0 < bb.x1 and ba.x1 > bb.x0 and ba.z0 < bb.z1 and ba.z1 > bb.z0 then
					local gap = math.max(bb.y0 - ba.y1, ba.y0 - bb.y1)
					if gap < Course.CLEARANCE then
						table.insert(bad, string.format("%d(%s)↔%d(%s) 위아래 %.1f", a.id, a.kind, b.id, b.kind, gap))
					end
				end
			end
		end
	end
	check("멀리 떨어진 조각끼리 겹치지 않음(머리 공간 9)", #bad == 0, table.concat(bad, "; "))
end

print("Decor")
do
	local decor = Decor.build(data)
	local parts = decor.parts
	info(string.format("꾸밈 파트 %d개", #parts))
	check("꾸밈 파트 수 ≤ " .. Decor.MAX_PARTS, #parts <= Decor.MAX_PARTS, tostring(#parts))
	local collide = {}
	for _, p in parts do
		if p.collide == true then
			table.insert(collide, p.name)
		end
	end
	check("꾸밈 파트는 모두 충돌 끔", #collide == 0, table.concat(collide, ", "))
	local volumes = Decor.playVolumes(data, false)
	local plazaVolumes = Decor.playVolumes(data, true)
	local bad = {}
	for _, p in parts do
		local probe = Decor.boundsOf(p)
		local hugs = p.role == "trim" or p.name == "CheckpointGlow" -- 발판에 붙은 선·빛(아래 따로 검사)
		local list = if p.role == "plaza" or p.name == "CloudSea" then volumes else plazaVolumes
		if not hugs then
			for _, v in list do
				if Decor.overlaps(probe, v) then
					table.insert(bad, string.format("%s(%.0f,%.0f,%.0f)↔%s", p.name, p.cx, p.cy, p.cz, v.label))
					break
				end
			end
		end
	end
	check("꾸밈이 길(머리 위 공간·점프 통로·사다리 앞)을 막지 않음", #bad == 0, table.concat(bad, "; "))
	-- 테두리: 윗면보다 아래, 아주 얇고(≤0.3) 조금만 넓으며(≤0.15), 발판보다 어둡지 않다(굵은 어두운 띠 X)
	local trimBad, trims = {}, 0
	for _, p in parts do
		if p.role == "trim" then
			trims += 1
			local owner = data.pieces[p.owner]
			local color = (require("../src/shared/Theme").look(owner))
			local Theme = require("../src/shared/Theme")
			if
				p.cy + p.sy / 2 > owner.top - 0.05
				or p.sy > 0.3
				or p.sx - owner.len > 0.31
				or Theme.luminance(p.color) < Theme.luminance(color) * 0.95
			then
				table.insert(trimBad, tostring(p.owner))
			end
		elseif p.name == "CheckpointGlow" then
			local owner = nil
			for _, cp in data.checkpoints do
				if math.abs(cp.x - p.cx) < 0.01 and math.abs(cp.z - p.cz) < 0.01 then
					owner = cp
				end
			end
			if owner == nil or p.cy + p.sy / 2 > owner.top - owner.thick then
				table.insert(trimBad, "glow")
			end
		end
	end
	check(string.format("테두리 %d개: 얇고 밝게, 윗면보다 아래(밟는 높이 그대로)", trims), trims >= 100 and #trimBad == 0, table.concat(trimBad, ","))

	-- 구역마다 재질 4종 이상, 소품 있음, 등불 빛 12개 이하
	local Theme = require("../src/shared/Theme")
	local zoneMats = { {}, {}, {} }
	for _, p in data.pieces do
		local _, m = Theme.look(p)
		zoneMats[p.zone][m] = true
	end
	for _, p in parts do
		if p.zone then
			zoneMats[p.zone][p.material] = true
		end
	end
	local matInfo, matOk = {}, true
	for z = 1, 3 do
		local n = 0
		for _ in zoneMats[z] do
			n += 1
		end
		table.insert(matInfo, tostring(n))
		if n < 4 then
			matOk = false
		end
	end
	check("구역마다 재질 4종 이상(" .. table.concat(matInfo, "/") .. ")", matOk)
	local props = { 0, 0, 0 }
	local lights = 0
	for _, p in parts do
		if p.role == "prop" and p.zone then
			props[p.zone] += 1
		end
		if p.light then
			lights += 1
		end
	end
	info(string.format("구역 소품 파트: %d / %d / %d, 등불 빛 %d개", props[1], props[2], props[3], lights))
	check("구역마다 소품 30개 이상", props[1] >= 30 and props[2] >= 30 and props[3] >= 30)
	check("등불 빛(PointLight) 12개 이하(휴대폰)", lights <= 12)
	local presetsOk = true
	local clocks = {}
	for z = 1, 3 do
		local l = Theme.zone(z).lighting
		if l == nil or l.atmosphere == nil or l.bloom == nil or l.color == nil then
			presetsOk = false
		else
			clocks[l.ClockTime] = true
		end
	end
	check("구역마다 조명 프리셋(시간대 서로 다름)", presetsOk and clocks[Theme.zone(1).lighting.ClockTime] and #(function()
		local t = {}
		for k in clocks do
			table.insert(t, k)
		end
		return t
	end)() == 3 or false)

	local gates = 0
	for _, p in parts do
		if p.name == "GateBeam" then
			gates += 1
		end
	end
	check("구역 끝 3곳에 구역 문(기둥+이름판)", gates == 3, tostring(gates))

	local lane = {}
	for _, p in parts do
		if p.role == "plaza" and Decor.overlaps(p, decor.startLane) then
			table.insert(lane, p.name)
		end
	end
	check("광장 꾸밈이 출발 길 밖", #lane == 0, table.concat(lane, ", "))
	local flags = {}
	for _, p in parts do
		if p.name == "Flag" then
			table.insert(flags, p.index)
		end
	end
	local flagsOk = #flags == 24
	for i, index in flags do
		if index ~= i then
			flagsOk = false
		end
	end
	check("체크포인트 깃발 1..24 순서", flagsOk, table.concat(flags, ","))
end

print("조작감: 발 높이·떨어짐 규칙")
do
	local Body = require("../src/shared/Body")
	check("R15 기본(HipHeight 2, 뿌리 2) 발 = 뿌리 - 3", Body.rootHeight("R15", 2, 2) == 3)
	check("R6 기본(HipHeight 0, 뿌리 2) 발 = 뿌리 - 3", Body.rootHeight("R6", 0, 2) == 3)
	check("작은 R15(HipHeight 1.35) 발 = 뿌리 - 2.35", math.abs(Body.rootHeight("R15", 1.35, 2) - 2.35) < 1e-9)
	check("큰 R15(HipHeight 3, 뿌리 2.5) 발 = 뿌리 - 4.25", math.abs(Body.rootHeight("R15", 3, 2.5) - 4.25) < 1e-9)

	-- 구역 안에서 뒤로 걸어가기는 허용, 진짜 낙하만 되돌림
	local okBack = true
	for index = 0, 23 do
		local floor = Course.fallFloor(data, index)
		local zone = Course.zoneOf(math.min(index + 1, 24))
		local first = Course.zoneRange(zone)
		for _, p in data.path do
			local st = p.stage or 0
			if st > first and st <= index + 1 then
				local low = if p.shape == "wedge" then p.low else p.top
				if Course.shouldRespawn(floor, low, true) then
					okBack = false
				end
			end
		end
		if Course.shouldRespawn(floor, data.checkpoints[first].top, true) then
			okBack = false
		end
	end
	check("지금 구역의 앞 칸·구역 시작점에 서 있으면 되돌리지 않음", okBack)
	local f12 = Course.fallFloor(data, 12)
	check("다른 구역(아래 1구역 높이)에 서면 되돌림", Course.shouldRespawn(f12, data.checkpoints[3].top, true))
	check("공중에서 조금 떨어지는 중이면 아직 안 되돌림", not Course.shouldRespawn(f12, f12 - 6, false))
	check("공중이어도 구역 바닥보다 한참 아래면 되돌림", Course.shouldRespawn(f12, f12 - 20, false))
	check("광장(0)에서는 광장 높이가 기준", Course.fallFloor(data, 0) == 0)
end

print("효과음 설정")
do
	local SoundConfig = require("../src/shared/SoundConfig")
	local bad, files, n = {}, {}, 0
	for name, e in SoundConfig.EFFECTS do
		n += 1
		if not table.find(SoundConfig.KNOWN_FILES, e.file) then
			table.insert(bad, name)
		end
		if string.sub(SoundConfig.id(name) :: string, 1, 18) ~= "rbxasset://sounds/" then
			table.insert(bad, name .. " 경로")
		end
		files[e.file] = (files[e.file] or 0) + 1
	end
	check("효과음은 모두 rbxasset://sounds/ 안의 확인된 기본 파일", #bad == 0, table.concat(bad, ","))
	local distinct, maxReuse = 0, 0
	for _, count in files do
		distinct += 1
		maxReuse = math.max(maxReuse, count)
	end
	info(string.format("효과음 %d종, 서로 다른 파일 %d개", n, distinct))
	check("효과음 6종 이상, 서로 다른 파일 6개 이상", n >= 6 and distinct >= 6)
	check("같은 파일 피치만 바꿔 쓰기는 2개까지", maxReuse <= 2)
	for _, need in { "checkpoint", "clear", "fall", "lava", "jumpPad", "speedPad", "fadeWarn" } do
		if SoundConfig.EFFECTS[need] == nil then
			table.insert(bad, need)
		end
	end
	check("체크포인트·클리어·떨어짐·용암·점프 패드·속도 패드·사라지는 발판 소리", #bad == 0, table.concat(bad, ","))

	local MusicConfig = require("../src/shared/MusicConfig")
	local musicOk = #MusicConfig.zones == 3
	for _, z in MusicConfig.zones do
		if z.soundId ~= "" and string.match(z.soundId, "^rbxassetid://%d+$") == nil then
			musicOk = false
		end
	end
	check("배경음악 설정: 구역 3개, 음원 형식 맞음(비어 있어도 됨)", musicOk)
	local allEmpty = true
	for _, z in MusicConfig.zones do
		if z.soundId ~= "" then
			allEmpty = false
		end
	end
	-- 소스 어디에도 지어낸 에셋 ID(rbxassetid://숫자)가 없고, 효과음 경로는 SoundConfig 에만
	local leaks = {}
	local function scan(dir: string)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				scan(path)
			elseif string.sub(name, -5) == ".luau" then
				local text = fs.readFile(path)
				if string.find(text, "rbxassetid://%d") or string.find(text, "rbxassetid%.com") then
					table.insert(leaks, path)
				end
				if string.find(text, "rbxasset://sounds/", 1, true) and name ~= "SoundConfig.luau" then
					table.insert(leaks, path .. "(소리 경로)")
				end
			end
		end
	end
	scan("src")
	check("소스에 지어낸 에셋 ID 없음, 소리 경로는 SoundConfig 에만", #leaks == 0, table.concat(leaks, ", "))
	check("배경음악은 기본 꺼짐(음원 ID 를 지어내지 않음)", MusicConfig.enabled == false and allEmpty and MusicConfig.track(1) == nil)
end

print("기록(타이머)")
do
	local Records = require("../src/shared/Records")
	check("시간 글자 83.456 → 1:23.46", Records.format(83.456) == "1:23.46", Records.format(83.456))
	check("시간 글자 3725.2 → 1:02:05.20", Records.format(3725.2) == "1:02:05.20", Records.format(3725.2))
	check("시간 없음 → --:--", Records.format(nil) == "--:--" and Records.format(-1) == "--:--")
	-- 처음부터 끝까지 달리기: 구역 기록 3개 + 전체 기록
	local run = Records.newRun(100, 0)
	local zoneTimes, finished = {}, nil
	for i = 1, 24 do
		local e = Records.reach(run, i, 100 + i * 10)
		if e.zoneDone then
			zoneTimes[e.zoneDone] = e.zoneTime
		end
		if e.finished then
			finished = e.total
		end
	end
	check("구역 기록 80초씩 3개", zoneTimes[1] == 80 and zoneTimes[2] == 80 and zoneTimes[3] == 80)
	check("전체 기록 240초, 처음부터라 유효", finished == 240 and run.valid)
	check("완주 뒤에는 기록이 안 바뀜", Records.reach(run, 24, 999).finished == false and run.total == 240)
	-- 이어 하기(체크포인트 5부터): 전체 기록 무효, 1구역 기록 없음, 2구역부터 기록
	local resumed = Records.newRun(0, 5)
	local z = {}
	for i = 6, 24 do
		local e = Records.reach(resumed, i, i)
		if e.zoneDone then
			z[e.zoneDone] = e.zoneTime
		end
	end
	check("이어 하기: 전체 기록 무효, 이어 시작한 구역 기록 없음", not resumed.valid and z[1] == nil and z[2] == 8 and z[3] == 8)
	check("더 빠른 기록만 최고", Records.better(10, 12) and not Records.better(12, 10) and Records.better(5, 0) and not Records.better(0, 5))
	-- 저장 데이터 정리: 이상한 값은 기본값·범위 안으로
	local d = Records.sanitize({ best = 99, checkpoint = -3, bestTime = "빠름", zoneBest = { 30, -1 }, soundOn = "네" })
	check("저장 데이터 정리(범위·형식)", d.best == 24 and d.checkpoint == 0 and d.bestTime == 0 and d.zoneBest[1] == 30
		and d.zoneBest[2] == 0 and d.soundOn == true)
	check("저장 데이터가 표가 아니면 기본값", Records.sanitize(nil).best == 0 and Records.sanitize("x").version == 1)
	local m = Records.merge({ best = 20, bestTime = 100, zoneBest = { 30, 0, 50 }, clears = 3 }, { best = 5, checkpoint = 5, bestTime = 120, zoneBest = { 40, 35, 0 }, soundOn = false, clears = 1 })
	check("합치기: 더 먼 진행·더 빠른 기록", m.best == 20 and m.bestTime == 100 and m.zoneBest[1] == 30 and m.zoneBest[2] == 35
		and m.zoneBest[3] == 50 and m.checkpoint == 5 and m.soundOn == false and m.clears == 3)
end

print("저장(DataStore) — 가짜 서비스")
do
	local SaveStore = require("../src/server/SaveStore")
	local waits = {}
	local function waiter(t)
		table.insert(waits, t)
	end
	-- 가짜 DataStore: fails 번 실패한 뒤 성공, message 로 실패
	local function fakeService(opts)
		local db = opts.db or {}
		local store = {}
		local failsLeft = opts.fails or 0
		local function maybeFail()
			if opts.always or failsLeft > 0 then
				failsLeft -= 1
				error(opts.message or "502: 서버 바쁨")
			end
		end
		function store:GetAsync(k)
			maybeFail()
			return db[k]
		end
		function store:UpdateAsync(k, fn)
			maybeFail()
			db[k] = fn(db[k])
			return db[k]
		end
		return {
			GetDataStore = function(_, name)
				if opts.noStore then
					error("You must publish this place to the web to access DataStore.")
				end
				return store
			end,
		}, db
	end

	local s0 = SaveStore.new({ service = nil })
	local d0, ok0 = s0:load(1)
	check("서비스 없음: 꺼짐, 기본값으로 계속", s0.disabled and not ok0 and d0.best == 0 and s0:save(1, d0) == false)

	local s1 = SaveStore.new({ service = (fakeService({ noStore = true })) })
	check("GetDataStore 실패(게시 안 된 곳): 꺼짐, 오류 없음", s1.disabled and s1:save(1, {}) == false)

	waits = {}
	local svc2, db2 = fakeService({ fails = 2, db = { player_7 = { best = 12, checkpoint = 12, bestTime = 300 } } })
	local s2 = SaveStore.new({ service = svc2, wait = waiter })
	local d2, ok2 = s2:load(7)
	check("두 번 실패 후 불러오기 성공(재시도 1·2초)", ok2 and d2.best == 12 and #waits == 2 and waits[1] == 1 and waits[2] == 2)

	waits = {}
	local s3 = SaveStore.new({ service = (fakeService({ always = true })), wait = waiter, maxRetries = 3 })
	local _, ok3 = s3:load(1)
	check("계속 실패하면 재시도 3번 뒤 포기(호출 4번)", not ok3 and s3.calls == 4 and #waits == 3 and not s3.disabled)
	check("계속 실패해도 저장은 false 만 돌려줌", s3:save(1, { best = 3 }) == false)

	waits = {}
	local s4 = SaveStore.new({ service = (fakeService({ always = true, message = "Studio access to APIs is not allowed." })), wait = waiter })
	local _, ok4 = s4:load(1)
	check("Studio API 꺼짐: 바로 꺼짐(재시도 안 함)", not ok4 and s4.disabled and s4.calls == 1 and #waits == 0)

	local s5 = SaveStore.new({ service = svc2, wait = waiter })
	check("저장 성공", s5:save(7, { best = 5, checkpoint = 5, bestTime = 280, zoneBest = { 90, 0, 0 } }))
	local saved = db2.player_7
	check("저장은 합치기(진행 12 유지, 기록 280 으로)", saved.best == 12 and saved.bestTime == 280 and saved.checkpoint == 5 and saved.zoneBest[1] == 90)
	s5:save(7, { best = 2, checkpoint = 2 }, true)
	check("불러오기 실패 상태 저장: 이어 할 체크포인트는 더 먼 쪽", db2.player_7.checkpoint == 5)
end

print("구운 맵")
do
	local roblox = require("@lune/roblox")
	local BakeHash = require("../scripts/BakeHash")
	local ok, model = pcall(function()
		return roblox.deserializeModel(fs.readFile("map/StarRunWorld.rbxm"))
	end)
	local world = ok and model[1] or nil
	check("map/StarRunWorld.rbxm 읽힘", world ~= nil and world.Name == "StarRunWorld")
	check(
		"구운 맵이 최신(소스가 바뀌면 lune run scripts/bake.luau)",
		world ~= nil and world:GetAttribute("SourceHash") == BakeHash.compute() and world:GetAttribute("Fingerprint") == Course.fingerprint(data),
		world and tostring(world:GetAttribute("SourceHash")) .. " ≠ " .. BakeHash.compute() or nil
	)
	local project = serde.decode("json", fs.readFile("default.project.json"))
	check("프로젝트가 구운 맵을 Workspace 에 넣음", project.tree.Workspace.StarRunWorld["$path"] == "map/StarRunWorld.rbxm")
end

local top = data.checkpoints[24]
info(string.format("조각 %d개(밟는 길 %d칸), 도착 높이 %.0f, 위치 (%.0f, %.0f)", #data.pieces, #data.path, top.top, top.x, top.z))

if failures > 0 then
	print(string.format("%d개 통과, %d개 실패", passes, failures))
	process.exit(1)
end
print(string.format("모두 통과 (%d개)", passes))
