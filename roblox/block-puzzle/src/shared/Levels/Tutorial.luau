--!strict
--[[
	1~10 기초 공방(튜토리얼). 모든 레벨이 회전 없이 풀린다(tests/levels.spec.luau 에서 검사).
	실루엣·이름은 StarRoad 자체 디자인. 별점 기준 pieces 는 솔버 최소 조각 수와 같아야 한다.
]]

local LevelData = require(script.Parent.LevelData)

local part: LevelData.Part = {
	stage = "tutorial",
	levels = {
		{
			id = "t01_first_piece",
			name = "첫 조각",
			tip = "조각을 골라 반투명 자리 위에 놓아 보세요.",
			layers = { { "##" } },
			pieces = { bar2 = 1 },
			stars = { pieces = 1, moves = 2, time = 30 },
		},
		{
			id = "t02_little_tower",
			name = "꼬마 탑",
			tip = "조각 위에 조각을 쌓을 수 있어요.",
			layers = { { "#" }, { "#" } },
			pieces = { cube = 2 },
			stars = { pieces = 2, moves = 3, time = 30 },
		},
		{
			id = "t03_stepping_stones",
			name = "징검다리",
			layers = { { "###" } },
			pieces = { bar2 = 1, cube = 1 },
			stars = { pieces = 2, moves = 3, time = 30 },
		},
		{
			id = "t04_bench",
			name = "공원 벤치",
			layers = { { "#.#" }, { "###" } },
			pieces = { cube = 2, bar3 = 1 },
			stars = { pieces = 3, moves = 4, time = 40 },
		},
		{
			id = "t05_tiny_house",
			name = "작은 집",
			tip = "경사 조각은 실루엣의 비탈 방향과 맞아야 해요.",
			layers = { { "##", "##" }, { "<>", "<>" } },
			pieces = { square4 = 1, roof2 = 2 },
			stars = { pieces = 3, moves = 4, time = 45 },
		},
		{
			id = "t06_slide",
			name = "미끄럼틀",
			layers = { { "###>" }, { "#>.." } },
			pieces = { bar2 = 1, ramp2 = 2 },
			stars = { pieces = 3, moves = 4, time = 45 },
		},
		{
			id = "t07_arch_bridge",
			name = "아치 다리",
			layers = { { "#.#>" }, { "###." } },
			pieces = { arch5 = 1, wedge1 = 1 },
			stars = { pieces = 2, moves = 3, time = 40 },
		},
		{
			id = "t08_duck",
			name = "꽥꽥 오리",
			layers = {
				{ "###.", "###." },
				{ "..#>", "..#." },
			},
			pieces = { bar3 = 2, ramp2 = 1, cube = 1 },
			stars = { pieces = 4, moves = 6, time = 60 },
		},
		{
			id = "t09_puppy",
			name = "멍멍 강아지",
			layers = {
				{ "#.#.", "#.#." },
				{ "###.", "###." },
				{ "..#>", "..#." },
			},
			pieces = { arch5 = 2, ramp2 = 1, cube = 1 },
			stars = { pieces = 4, moves = 6, time = 60 },
		},
		{
			id = "t10_round_tree",
			name = "동글 나무",
			layers = {
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
				{ "###", "###", "###" },
				{ "...", ".#.", "..." },
			},
			pieces = { cube = 3, bar3 = 3 },
			stars = { pieces = 6, moves = 8, time = 90 },
		},
	},
}

return part
