--[[
	별길 달리기 코스 데이터: 3구역 × 8스테이지 = 24스테이지. 순수 계산만 한다(Roblox API 없음) → Lune 으로 검사 가능.

	좌표
	  - 스테이지마다 "진행 방향"(heading)이 있다. 스테이지 원점 = 앞 체크포인트 중심.
	  - u = 진행 방향 거리, v = 오른쪽 거리. 발판은 진행 방향으로 돌려 놓는다(yaw).
	  - top = 발판 윗면 높이. 쐐기는 top = 높은 쪽 윗면, low = 낮은 쪽.

	조각(piece) 종류(kind)
	  plaza, checkpoint, land(밟는 발판), truss(사다리), pad(점프·속도 패드, 밟는 높이 안 바뀜),
	  hazard(용암·회전 막대), hub(회전 막대 기둥)
	발판 모양(shape): box, cyl(원기둥), beam(빔), wedge(쐐기), truss
	움직임: move(왕복), fade(사라졌다 나타남), spin(회전 막대), belt(컨베이어), boost("jump"|"speed")

	반환: Course.build() → { pieces, path, links, checkpoints[0..24], stages[1..24], zones }
]]

local Physics = require(script and script.Parent and script.Parent:FindFirstChild("Physics") or "./Physics")

local Course = {}

Course.STAGES_PER_ZONE = 8
Course.ZONE_COUNT = 3
Course.STAGE_COUNT = Course.STAGES_PER_ZONE * Course.ZONE_COUNT
Course.CLEARANCE = 9 -- 다른 발판과 위아래로 이만큼 떨어져야 한다(머리 공간)
Course.PLAZA_SIZE = 60
Course.CHECKPOINT_SIZE = 14
Course.GATE_SIZE = 18 -- 구역 끝 체크포인트
Course.FADE_WARN = 0.6 -- 사라지기 전 깜빡이는 시간

Course.ZONES = {
	{ id = 1, name = "별밭", heading = 0, sub = "반짝이는 별 사이를 폴짝폴짝" },
	{ id = 2, name = "구름다리", heading = 90, sub = "바람 타고 구름 위를 건너요" },
	{ id = 3, name = "달빛 정원", heading = 180, sub = "달빛 아래 마지막 도전" },
}

-- 걸음 표기
--   { "box"|"cyl"|"beam", 간격, 옆으로, 올라감, 길이, 폭, 옵션 }  (cyl 은 길이 = 지름, 폭 생략)
--   { "wedge", 간격, 옆으로, 올라감, 길이, 폭 }                     (낮은 쪽이 앞 발판 높이)
--   { "truss", 높이, 위 발판 길이, 위 발판 폭 }                      (사다리 + 위 발판)
-- 옵션: move = {du, dv, dy, period}, fade = {period, on, phase}, belt = {speed, dir}, pad = "jump"|"speed",
--       spin = {radius, speed}, lava = true(앞 발판과의 틈에 용암), thick
local STAGES = {
	-- 1구역 별밭: 간격 3~4, 높이 차 ≤ 1, 넓은 발판 — 처음 해도 거의 다 깬다
	{
		name = "첫걸음",
		feature = "shape.cylinder",
		turn = 0,
		steps = {
			{ "box", 3, 0, 0, 10, 10 },
			{ "cyl", 3, 2, 0, 8 },
			{ "cyl", 3, -2, 1, 8 },
			{ "box", 3, 0, 0, 12, 12 },
		},
	},
	{
		name = "언덕 오르기",
		feature = "shape.wedge",
		turn = 20,
		steps = {
			{ "box", 3, 0, 0, 10, 10 },
			{ "wedge", 0, 0, 3, 10, 8 },
			{ "box", 0, 0, 0, 8, 8 },
			{ "cyl", 3, 0, 1, 8 },
			{ "box", 3, 0, 0, 10, 10 },
		},
	},
	{
		name = "별빛 다리",
		feature = "shape.beam",
		turn = -20,
		steps = {
			{ "box", 3, 0, 0, 8, 8 },
			{ "beam", 2, 0, 0, 14, 3 },
			{ "box", 2, 0, 1, 7, 7 },
			{ "beam", 2, 0, 0, 12, 3 },
			{ "box", 2, 0, 1, 10, 10 },
		},
	},
	{
		name = "별 사다리",
		feature = "truss.short",
		turn = 15,
		steps = {
			{ "box", 3, 0, 0, 10, 10 },
			{ "truss", 10, 10, 10 },
			{ "cyl", 3, 0, 1, 8 },
			{ "box", 3, 0, 0, 10, 10 },
		},
	},
	{
		name = "통통 패드",
		feature = "pad.jump",
		turn = -15,
		steps = {
			{ "box", 3, 0, 0, 10, 10, { pad = "jump" } },
			{ "box", 4, 0, 10, 10, 10 },
			{ "cyl", 3, 0, 1, 8 },
			{ "box", 3, 0, 0, 10, 10 },
		},
	},
	{
		name = "흔들 별판",
		feature = "move.forward",
		turn = 20,
		steps = {
			{ "box", 3, 0, 0, 8, 8 },
			{ "box", 3, 0, 0, 8, 8, { move = { 10, 0, 0, 5 } } },
			{ "box", 3, 0, 1, 8, 8 },
			{ "box", 3, 0, 0, 10, 10 },
		},
	},
	{
		name = "깜빡 별",
		feature = "fade.slow",
		turn = -20,
		steps = {
			{ "box", 3, 0, 0, 8, 8 },
			{ "box", 3, 0, 0, 7, 7, { fade = { 5, 3.4, 0 } } },
			{ "box", 3, 0, 0, 7, 7, { fade = { 5, 3.4, 1.6 } } },
			{ "box", 3, 0, 1, 7, 7, { fade = { 5, 3.4, 3.2 } } },
			{ "box", 3, 0, 0, 10, 10 },
		},
	},
	{
		name = "별밭 꼭대기",
		feature = "mix.zone1",
		turn = 0,
		gate = true,
		steps = {
			{ "cyl", 3, 0, 0, 8 },
			{ "cyl", 3, 3, 1, 7 },
			{ "cyl", 3, -3, 1, 7 },
			{ "wedge", 3, 0, 3, 10, 8 },
			{ "box", 0, 0, 0, 10, 10 },
			{ "box", 3, 0, 0, 8, 8, { move = { 0, 8, 0, 6 } } },
			{ "box", 3, 0, 1, 10, 10 },
		},
	},

	-- 2구역 구름다리: 간격 4~5, 컨베이어·속도 패드·회전 막대·용암 — 가끔 떨어진다
	{
		name = "구름 흐름",
		feature = "belt.side",
		turn = 0,
		steps = {
			{ "box", 4, 0, 0, 8, 8 },
			{ "box", 4, 0, 0, 18, 6, { belt = { 6, "left" } } },
			{ "box", 4, 0, 1, 8, 8 },
			{ "box", 4, 0, 0, 16, 6, { belt = { 7, "forward" } } },
			{ "box", 4, 0, 1, 10, 10 },
		},
	},
	{
		name = "바람 길",
		feature = "pad.speed",
		turn = -20,
		steps = {
			{ "box", 4, 0, 0, 16, 8, { pad = "speed" } },
			{ "box", 11, 0, 0, 8, 8 },
			{ "box", 4, 0, 1, 7, 7 },
			{ "box", 5, 0, 1, 7, 7 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "빙글 막대",
		feature = "spin.single",
		turn = 20,
		steps = {
			{ "box", 4, 0, 0, 8, 8 },
			{ "box", 4, 0, 0, 18, 18, { spin = { 7.5, 1.1 } } },
			{ "box", 4, 0, 1, 8, 8 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "노을 웅덩이",
		feature = "lava.gaps",
		turn = -15,
		steps = {
			{ "box", 4, 0, 0, 8, 8 },
			{ "box", 5, 0, 0, 6, 6, { lava = true } },
			{ "cyl", 5, 2, 0, 6, { lava = true } },
			{ "box", 5, -2, 1, 6, 6, { lava = true } },
			{ "box", 4, 0, 0, 10, 10, { lava = true } },
		},
	},
	{
		name = "구름 엘리베이터",
		feature = "move.vertical",
		turn = 15,
		steps = {
			{ "box", 4, 0, 0, 8, 8 },
			{ "box", 4, 0, 0, 8, 8, { move = { 0, 0, 10, 6 } } },
			{ "box", 4, 0, 0, 8, 8 },
			{ "box", 5, 0, 1, 8, 8 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "좁은 구름다리",
		feature = "shape.beam_narrow",
		turn = -20,
		steps = {
			{ "box", 4, 0, 0, 8, 8 },
			{ "beam", 3, 0, 0, 16, 2 },
			{ "beam", 4, 3, 1, 14, 2 },
			{ "box", 3, 0, 0, 6, 6 },
			{ "beam", 3, -3, 1, 14, 2 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "번갈아 깜빡",
		feature = "fade.fast",
		turn = 20,
		steps = {
			{ "box", 4, 0, 0, 8, 8 },
			{ "cyl", 4, 0, 0, 6, { fade = { 4, 2.4, 0 } } },
			{ "cyl", 4, 2, 0, 6, { fade = { 4, 2.4, 2 } } },
			{ "cyl", 4, -2, 1, 6, { fade = { 4, 2.4, 0 } } },
			{ "cyl", 4, 0, 0, 6, { fade = { 4, 2.4, 2 } } },
			{ "box", 4, 0, 1, 10, 10 },
		},
	},
	{
		name = "구름 꼭대기",
		feature = "mix.zone2",
		turn = 0,
		gate = true,
		steps = {
			{ "box", 4, 0, 0, 14, 6, { belt = { 6, "back" } } },
			{ "box", 4.5, 0, 0, 8, 8, { pad = "jump" } },
			{ "box", 5, 0, 12, 8, 8 },
			{ "beam", 4, 0, 1, 12, 2.5 },
			{ "box", 4, 0, 0, 10, 10, { move = { 0, -8, 0, 5 } } },
			{ "box", 4, 0, 1, 10, 10 },
		},
	},

	-- 3구역 달빛 정원: 간격 5~6, 여러 장애물이 섞인다 — 몇 번 떨어지는 보통 난이도
	{
		name = "달빛 사다리",
		feature = "truss.tall",
		turn = 0,
		steps = {
			{ "box", 5, 0, 0, 8, 8 },
			{ "truss", 14, 8, 8 },
			{ "box", 5, 0, 0, 7, 7, { move = { 0, 8, 0, 5 } } },
			{ "box", 5, 0, 1, 8, 8 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "두 개의 막대",
		feature = "spin.double",
		turn = -20,
		steps = {
			{ "box", 5, 0, 0, 8, 8 },
			{ "box", 5, 0, 0, 16, 16, { spin = { 7, 1.5 } } },
			{ "beam", 3, 0, 0, 8, 4 },
			{ "box", 3, 0, 0, 16, 16, { spin = { 7, -1.7 } } },
			{ "box", 5, 0, 1, 8, 8 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "용암 징검다리",
		feature = "lava.floor",
		turn = 20,
		lavaFloor = true,
		steps = {
			{ "cyl", 5, 0, 0, 6 },
			{ "cyl", 5, 3, 1, 5 },
			{ "cyl", 5, -3, 0, 5 },
			{ "cyl", 5, 3, 1, 5 },
			{ "cyl", 5, -3, 0, 6 },
			{ "box", 5, 0, 1, 10, 10 },
		},
	},
	{
		name = "거꾸로 흐름",
		feature = "belt.back",
		turn = -15,
		steps = {
			{ "box", 5, 0, 0, 8, 8 },
			{ "beam", 4, 0, 0, 18, 3, { belt = { 7, "back" } } },
			{ "box", 4.5, 0, 0, 7, 7 },
			{ "beam", 4, 0, 0, 16, 3, { belt = { 6, "right" } } },
			{ "box", 5, 0, 1, 10, 10 },
		},
	},
	{
		name = "달 미끄럼틀",
		feature = "wedge.chain",
		turn = 15,
		steps = {
			{ "box", 5, 0, 0, 8, 8 },
			{ "wedge", 0, 0, 4, 12, 6 },
			{ "box", 0, 0, 0, 6, 6 },
			{ "box", 6, 0, 0, 6, 6 },
			{ "wedge", 0, 0, 4, 12, 5 },
			{ "box", 0, 0, 0, 6, 6 },
			{ "cyl", 6, 0, 0, 6 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "춤추는 발판",
		feature = "move.chain",
		turn = -20,
		steps = {
			{ "box", 5, 0, 0, 8, 8 },
			{ "box", 5, 0, 0, 7, 7, { move = { 0, 10, 0, 4 } } },
			{ "box", 5, 0, 0, 7, 7, { move = { 0, -10, 0, 4.5 } } },
			{ "box", 5, 0, 0, 7, 7, { move = { 8, 0, 3, 5 } } },
			{ "box", 5, 0, 1, 8, 8 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
	{
		name = "별똥 패드",
		feature = "pad.combo",
		turn = 20,
		steps = {
			{ "box", 5, 0, 0, 16, 8, { pad = "speed" } },
			{ "box", 13, 0, 0, 8, 8, { pad = "jump" } },
			{ "box", 5, 0, 12, 8, 8 },
			{ "beam", 4, 0, 0, 12, 2 },
			{ "box", 5, 0, 1, 10, 10 },
		},
	},
	{
		name = "달빛 정상",
		feature = "mix.zone3",
		turn = 0,
		gate = true,
		steps = {
			{ "cyl", 5, 0, 0, 6, { fade = { 4.5, 2.8, 0 } } },
			{ "box", 6, 0, 1, 7, 7, { move = { 0, 8, 0, 4.5 } } },
			{ "box", 5, 0, 0, 14, 14, { spin = { 6, 1.4 } } },
			{ "beam", 4, 0, 0, 14, 2 },
			{ "box", 5, 0, 1, 8, 8 },
			{ "box", 4, 0, 0, 10, 10 },
		},
	},
}
assert(#STAGES == Course.STAGE_COUNT, "스테이지 수가 맞지 않음")

function Course.zoneOf(stage: number): number
	if stage <= 0 then
		return 1
	end
	return math.min(Course.ZONE_COUNT, math.floor((stage - 1) / Course.STAGES_PER_ZONE) + 1)
end

function Course.stageName(stage: number): string
	local def = STAGES[stage]
	return if def then def.name else ""
end

function Course.stageFeature(stage: number): string
	local def = STAGES[stage]
	return if def then def.feature else ""
end

-- 구역의 첫 체크포인트(시작점) 번호와 마지막(구역 끝) 번호
function Course.zoneRange(zone: number): (number, number)
	return (zone - 1) * Course.STAGES_PER_ZONE, zone * Course.STAGES_PER_ZONE
end

local THICK = { box = 2, cyl = 3, beam = 1.5, wedge = 0, checkpoint = 2, plaza = 4 }
local BELT_DIR = {
	forward = { 1, 0 },
	back = { -1, 0 },
	right = { 0, 1 },
	left = { 0, -1 },
}

-- 장애물 종류 이름(검사·요약용)
function Course.obstacleType(p): string?
	if p.move then
		return "moving"
	elseif p.fade then
		return "fading"
	elseif p.belt then
		return "conveyor"
	elseif p.behavior == "spin" then
		return "spinner"
	elseif p.behavior == "lava" then
		return "lava"
	elseif p.behavior == "jumppad" then
		return "jumppad"
	elseif p.behavior == "speedpad" then
		return "speedpad"
	elseif p.kind == "truss" then
		return "truss"
	elseif p.kind == "land" and p.shape == "wedge" then
		return "wedge"
	elseif p.kind == "land" and p.shape == "beam" then
		return "beam"
	elseif p.kind == "land" and p.shape == "cyl" then
		return "cylinder"
	end
	return nil
end

-- 기능 이름 앞부분 → 그 스테이지에 있어야 하는 장애물 종류
Course.FEATURE_TYPE = {
	shape = nil, -- shape.cylinder → cylinder 등 아래에서 따로 처리
	wedge = "wedge",
	truss = "truss",
	pad = nil,
	move = "moving",
	fade = "fading",
	belt = "conveyor",
	spin = "spinner",
	lava = "lava",
}

function Course.featureType(feature: string): string?
	local head, tail = string.match(feature, "^(%w+)%.([%w_]+)$")
	if head == "shape" then
		return (string.gsub(tail :: string, "_.*$", ""))
	elseif head == "pad" then
		return if tail == "speed" then "speedpad" else "jumppad"
	elseif head == "mix" then
		return nil
	end
	return Course.FEATURE_TYPE[head :: string]
end

function Course.build()
	local pieces = {}
	local path = {} -- 밟고 지나가는 순서대로 land/checkpoint/plaza
	local links = {}
	local checkpoints = {}
	local stages = {}

	local function add(p)
		p.id = #pieces + 1
		table.insert(pieces, p)
		return p
	end

	local plaza = add({
		kind = "plaza",
		shape = "box",
		stage = 0,
		zone = 1,
		index = 0,
		x = 0,
		z = 0,
		top = 0,
		len = Course.PLAZA_SIZE,
		wid = Course.PLAZA_SIZE,
		thick = THICK.plaza,
		yaw = 0,
	})
	table.insert(path, plaza)
	checkpoints[0] = plaza

	for stageIndex, def in STAGES do
		local zone = Course.zoneOf(stageIndex)
		local theta = math.rad(Course.ZONES[zone].heading + (def.turn or 0))
		local fx, fz = math.cos(theta), math.sin(theta)
		local rx, rz = -fz, fx
		local origin = checkpoints[stageIndex - 1]
		local stageInfo = {
			index = stageIndex,
			zone = zone,
			name = def.name,
			feature = def.feature,
			heading = theta,
			pieces = {},
			obstacles = {},
		}
		stages[stageIndex] = stageInfo

		local cursor = { u = 0, v = 0, top = origin.top, len = origin.len, piece = origin }
		local function world(u: number, v: number): (number, number)
			return origin.x + fx * u + rx * v, origin.z + fz * u + rz * v
		end
		local function own(p)
			p.stage = stageIndex
			p.zone = zone
			p.yaw = theta
			add(p)
			table.insert(stageInfo.pieces, p)
			return p
		end
		local function link(a, b, kind: string, extra)
			local l = { from = a, to = b, kind = kind, stage = stageIndex }
			if extra then
				for k, v in extra do
					l[k] = v
				end
			end
			table.insert(links, l)
		end

		local stageLands = {}
		local function place(shape: string, gap: number, dv: number, rise: number, len: number, wid: number, opts)
			opts = opts or {}
			local u = cursor.u + cursor.len / 2 + gap + len / 2
			local v = cursor.v + dv
			local top = cursor.top + rise
			local x, z = world(u, v)
			local p = own({
				kind = "land",
				shape = shape,
				x = x,
				z = z,
				top = top,
				len = len,
				wid = wid,
				thick = opts.thick or THICK[shape],
				u = u,
				v = v,
			})
			if shape == "wedge" then
				p.low = cursor.top + (if gap > 0 then 0 else 0)
				p.top = p.low + rise
				p.thick = rise
			end
			local prev = cursor.piece
			-- 앞 발판과 이어지는 방법
			local kind = if gap <= 0.001 then "walk" else "jump"
			link(prev, p, kind)

			if opts.move then
				local m = opts.move
				local du, mv, dy, period = m[1], m[2], m[3], m[4]
				p.move = {
					dx = fx * du + rx * mv,
					dy = dy,
					dz = fz * du + rz * mv,
					period = period,
					phase = m[5] or 0,
				}
			end
			if opts.fade then
				local f = opts.fade
				p.fade = { period = f[1], on = f[2], warn = Course.FADE_WARN, phase = f[3] or 0 }
			end
			if opts.belt then
				local b = opts.belt
				local d = BELT_DIR[b[2]]
				p.belt = { speed = b[1], vx = (fx * d[1] + rx * d[2]) * b[1], vz = (fz * d[1] + rz * d[2]) * b[1], dir = b[2] }
			end
			if opts.pad then
				p.boost = opts.pad
				local padLen = if opts.pad == "speed" then 6 else 4
				local px, pz = world(u + (if opts.pad == "speed" then len / 2 - padLen / 2 - 1 else 0), v)
				own({
					kind = "pad",
					shape = if opts.pad == "speed" then "box" else "cyl",
					behavior = if opts.pad == "speed" then "speedpad" else "jumppad",
					owner = p.id,
					x = px,
					z = pz,
					top = top + 0.15,
					len = padLen,
					wid = 4,
					thick = 0.3,
				})
			end
			if opts.spin then
				local s = opts.spin
				p.spinner = true
				own({ kind = "hub", shape = "cyl", owner = p.id, x = x, z = z, top = top + 4, len = 2, wid = 2, thick = 4 })
				own({
					kind = "hazard",
					shape = "beam",
					behavior = "spin",
					owner = p.id,
					x = x,
					z = z,
					top = top + 2,
					len = s[1] * 2,
					wid = 1,
					thick = 1,
					radius = s[1],
					speed = s[2],
				})
			end
			if opts.lava then
				-- 앞 발판과 이 발판 사이 틈을 용암으로 채운다(윗면보다 1.5 아래)
				local nearU = u - len / 2
				local farU = cursor.u + cursor.len / 2
				local width = math.max(len, wid, cursor.len) + math.abs(dv)
				local cx, cz = world((nearU + farU) / 2, cursor.v + dv / 2)
				own({
					kind = "hazard",
					shape = "box",
					behavior = "lava",
					x = cx,
					z = cz,
					top = math.min(top, cursor.top) - 1.5,
					len = nearU - farU,
					wid = width,
					thick = 1,
				})
			end

			table.insert(path, p)
			table.insert(stageLands, p)
			-- 다음 발판은 움직이는 발판의 "먼 끝"을 기준으로 놓는다
			cursor = {
				u = u + (if opts.move then opts.move[1] else 0),
				v = v + (if opts.move then opts.move[2] else 0),
				top = p.top + (if opts.move then opts.move[3] else 0),
				len = len,
				piece = p,
			}
			return p
		end

		for _, step in def.steps do
			local op = step[1]
			if op == "box" or op == "beam" or op == "wedge" then
				place(op, step[2], step[3], step[4], step[5], step[6], step[7])
			elseif op == "cyl" then
				place("cyl", step[2], step[3], step[4], step[5], step[5], step[6])
			elseif op == "truss" then
				local h, len, wid = step[2], step[3], step[4]
				local lower = cursor.piece
				local u = cursor.u + cursor.len / 2 + 1
				local x, z = world(u, cursor.v)
				local truss = own({
					kind = "truss",
					shape = "truss",
					x = x,
					z = z,
					top = cursor.top + h,
					len = 2,
					wid = 2,
					thick = h + 2, -- 아래 발판 윗면보다 2 아래에서 시작(짝수 높이)
				})
				local uu = cursor.u + cursor.len / 2 + 2 + len / 2
				local ux, uz = world(uu, cursor.v)
				local upper = own({
					kind = "land",
					shape = "box",
					x = ux,
					z = uz,
					top = cursor.top + h,
					len = len,
					wid = wid,
					thick = THICK.box,
					u = uu,
					v = cursor.v,
				})
				link(lower, upper, "climb", { truss = truss })
				table.insert(path, upper)
				table.insert(stageLands, upper)
				cursor = { u = uu, v = cursor.v, top = upper.top, len = len, piece = upper }
			else
				error("모르는 걸음: " .. tostring(op))
			end
		end

		-- 용암 바닥: 이 스테이지 발판 아래 전체
		if def.lavaFloor then
			local minTop, u0, u1, vMax = math.huge, math.huge, -math.huge, 0
			for _, p in stageLands do
				minTop = math.min(minTop, p.top)
				u0 = math.min(u0, p.u - p.len / 2)
				u1 = math.max(u1, p.u + p.len / 2)
				vMax = math.max(vMax, math.abs(p.v) + p.wid / 2)
			end
			local lavaTop = minTop - 3
			for _, p in stageLands do
				p.thick = p.top - lavaTop + 1 -- 용암에서 솟은 돌기둥처럼
			end
			local cx, cz = world((u0 + u1) / 2, 0)
			own({
				kind = "hazard",
				shape = "box",
				behavior = "lava",
				floor = true,
				x = cx,
				z = cz,
				top = lavaTop,
				len = u1 - u0 + 2,
				wid = vMax * 2 + 6,
				thick = 1,
			})
		end

		-- 체크포인트(원형)
		local size = if def.gate then Course.GATE_SIZE else Course.CHECKPOINT_SIZE
		local cpu = cursor.u + cursor.len / 2 + (def.cpGap or 3) + size / 2
		local cpx, cpz = world(cpu, cursor.v)
		local cp = own({
			kind = "checkpoint",
			shape = "cyl",
			index = stageIndex,
			gate = def.gate == true,
			x = cpx,
			z = cpz,
			top = cursor.top + (def.cpRise or 1),
			len = size,
			wid = size,
			thick = THICK.checkpoint,
			u = cpu,
			v = cursor.v,
		})
		link(cursor.piece, cp, "jump")
		table.insert(path, cp)
		checkpoints[stageIndex] = cp

		for _, p in stageInfo.pieces do
			local t = Course.obstacleType(p)
			if t and not table.find(stageInfo.obstacles, t) then
				table.insert(stageInfo.obstacles, t)
			end
		end
	end

	local data = {
		pieces = pieces,
		path = path,
		links = links,
		checkpoints = checkpoints,
		stages = stages,
		zones = Course.ZONES,
	}
	for _, l in links do
		Course.measureLink(l)
	end
	for _, s in stages do
		s.difficulty = Course.difficulty(data, s.index)
	end
	return data
end

-- 조각 중심(움직이는 발판은 끝점 t=0 또는 1)
function Course.centerAt(p, t: number): (number, number, number)
	if p.move and t > 0 then
		return p.x + p.move.dx * t, p.top + p.move.dy * t, p.z + p.move.dz * t
	end
	return p.x, p.top, p.z
end

-- 점(x,z)에서 조각 p 의 윗면(직사각형·원)까지 수평 거리. 원은 반지름만큼 뺀다.
local function pointToPiece(px: number, pz: number, p, cx: number, cz: number): number
	if p.shape == "cyl" then
		local dx, dz = px - cx, pz - cz
		return math.max(0, math.sqrt(dx * dx + dz * dz) - p.len / 2)
	end
	local c, s = math.cos(p.yaw), math.sin(p.yaw)
	local dx, dz = px - cx, pz - cz
	local lu = dx * c + dz * s
	local lv = -dx * s + dz * c
	local ou = math.max(0, math.abs(lu) - p.len / 2)
	local ov = math.max(0, math.abs(lv) - p.wid / 2)
	return math.sqrt(ou * ou + ov * ov)
end

-- 두 조각(윗면) 가장자리 사이 수평 거리
function Course.edgeGap(a, ax: number, az: number, b, bx: number, bz: number): number
	if a.shape == "cyl" then
		return math.max(0, pointToPiece(ax, az, b, bx, bz) - a.len / 2)
	elseif b.shape == "cyl" then
		return math.max(0, pointToPiece(bx, bz, a, ax, az) - b.len / 2)
	end
	-- 둘 다 직사각형: 같은 방향이어야 한다(한 스테이지 안 / 광장→첫 발판)
	local c, s = math.cos(b.yaw), math.sin(b.yaw)
	local dx, dz = bx - ax, bz - az
	local du = dx * c + dz * s
	local dv = -dx * s + dz * c
	local ou = math.max(0, math.abs(du) - (a.len + b.len) / 2)
	local ov = math.max(0, math.abs(dv) - (a.wid + b.wid) / 2)
	return math.sqrt(ou * ou + ov * ov)
end

-- 이음 하나의 간격·높이·빠듯함(움직이는 발판은 가장 쉬운 끝점에서 뛴다고 본다 — 기다리면 된다)
function Course.measureLink(l)
	local a, b = l.from, l.to
	if l.kind == "climb" then
		l.gap, l.rise, l.tightness = 0, b.top - a.top, 0
		return l
	end
	local best = nil
	for _, ta in { 0, 1 } do
		for _, tb in { 0, 1 } do
			if (ta == 0 or a.move) and (tb == 0 or b.move) then
				local ax, ay, az = Course.centerAt(a, ta)
				local bx, by, bz = Course.centerAt(b, tb)
				local fromTop = if a.shape == "wedge" then a.top else ay
				local toTop = if b.shape == "wedge" then b.low else by
				local gap = Course.edgeGap(a, ax, az, b, bx, bz)
				local rise = toTop - fromTop
				local speed = Physics.WALK_SPEED
				local up = Physics.JUMP_POWER
				if a.boost == "speed" then
					speed = Physics.SPEED_PAD_SPEED
				elseif a.boost == "jump" then
					up = Physics.JUMP_PAD_POWER
				end
				if a.belt then
					-- 뛰는 방향과 반대로 흐르는 컨베이어는 그만큼 느리게 뛴다고 본다
					local dx, dz = bx - ax, bz - az
					local m = math.sqrt(dx * dx + dz * dz)
					if m > 0 then
						local along = (a.belt.vx * dx + a.belt.vz * dz) / m
						speed += math.min(0, along)
					end
				end
				local tight = if l.kind == "walk" and gap <= 0.001 and math.abs(rise) <= 0.001
					then 0
					else Physics.tightness(gap, rise, speed, up)
				if best == nil or tight < best.tightness then
					best = { gap = gap, rise = rise, tightness = tight, speed = speed, up = up }
				end
			end
		end
	end
	l.gap, l.rise, l.tightness, l.speed, l.up = best.gap, best.rise, best.tightness, best.speed, best.up
	return l
end

-- 스테이지 난이도 점수(0~10 정도). 가장 빠듯한 점프 + 장애물 가중치.
function Course.difficulty(data, stage: number): number
	local maxTight, sumTight, n = 0, 0, 0
	for _, l in data.links do
		if l.stage == stage and l.kind == "jump" then
			maxTight = math.max(maxTight, l.tightness)
			sumTight += l.tightness
			n += 1
		end
	end
	local score = 4 * maxTight + 3 * (if n > 0 then sumTight / n else 0)
	for _, p in data.stages[stage].pieces do
		if p.move then
			score += 1.2
		end
		if p.fade then
			score += 0.6 + (if p.fade.period < 4.5 then 0.4 else 0)
		end
		if p.belt then
			score += 0.8
		end
		if p.behavior == "spin" then
			score += 1.5 + 0.3 * math.abs(p.speed)
		end
		if p.behavior == "lava" then
			score += if p.floor then 2 else 0.5
		end
		if p.kind == "land" and p.wid < 3 then
			score += 0.8
		end
		if p.kind == "truss" and p.thick > 12 then
			score += 0.5
		end
	end
	return math.floor(score * 10 + 0.5) / 10
end

-- 월드 축 정렬 상자(움직임 범위 포함). 윗면 기준: y0 = 아래, y1 = 위.
function Course.bounds(p)
	local c, s = math.abs(math.cos(p.yaw or 0)), math.abs(math.sin(p.yaw or 0))
	local ex = c * p.len / 2 + s * p.wid / 2
	local ez = s * p.len / 2 + c * p.wid / 2
	if p.shape == "cyl" then
		ex, ez = p.len / 2, p.len / 2
	end
	if p.behavior == "spin" then
		ex, ez = p.radius, p.radius
	end
	local x0, x1, z0, z1 = p.x - ex, p.x + ex, p.z - ez, p.z + ez
	local y1 = p.top
	local y0 = p.top - p.thick
	if p.move then
		x0, x1 = math.min(x0, x0 + p.move.dx), math.max(x1, x1 + p.move.dx)
		z0, z1 = math.min(z0, z0 + p.move.dz), math.max(z1, z1 + p.move.dz)
		y0, y1 = math.min(y0, y0 + p.move.dy), math.max(y1, y1 + p.move.dy)
	end
	return { x0 = x0, x1 = x1, y0 = y0, y1 = y1, z0 = z0, z1 = z1 }
end

--[[
	떨어짐 판정 기준 높이: 지금 구역의 시작 체크포인트부터 다음 스테이지까지 밟는 윗면 중 가장 낮은 곳.
	이 구역 안에서 뒤로 걸어가거나 아래 칸으로 떨어져 서는 것은 괜찮다. 이보다 낮으면 진짜 낙하.
]]
Course.LANDED_BELOW = 4 -- 서 있는 발이 기준보다 이만큼 낮으면 되돌림(다른 구역·바닥)
Course.FALL_BELOW = 14 -- 공중이어도 발이 기준보다 이만큼 낮으면 되돌림

function Course.fallFloor(data, index: number): number
	local zone = Course.zoneOf(math.min(index + 1, Course.STAGE_COUNT))
	local first = Course.zoneRange(zone)
	local last = math.min(index + 1, Course.STAGE_COUNT)
	local floor = data.checkpoints[first].top
	for _, p in data.path do
		local stage = p.stage or 0
		if stage > first and stage <= last then
			local low = if p.shape == "wedge" then p.low else p.top
			floor = math.min(floor, low + (if p.move then math.min(0, p.move.dy) else 0))
		end
	end
	return floor
end

function Course.shouldRespawn(floor: number, feetY: number, grounded: boolean): boolean
	if grounded then
		return feetY < floor - Course.LANDED_BELOW
	end
	return feetY < floor - Course.FALL_BELOW
end

-- 빌드 결과가 바뀌었는지 알기 위한 짧은 지문(구워 둔 맵과 비교)
function Course.fingerprint(data): string
	local h = 0
	for _, p in data.pieces do
		local n = math.floor(p.x * 10) * 3 + math.floor(p.top * 10) * 7 + math.floor(p.z * 10) * 11 + math.floor(p.len * 10)
		h = (h * 31 + n) % 2147483647
	end
	return string.format("%d-%d", #data.pieces, h)
end

return Course
