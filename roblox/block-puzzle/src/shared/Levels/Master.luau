--!strict
--[[
	34~44 마스터 공방(폴리싱 때 추가). 회전도 필요하고 함정 조각도 섞여 있다.
	실루엣·이름은 StarRoad 자체 디자인. 3별 조각 수는 솔버 최소 조각 수와 같다(tests/levels.spec.luau 에서 검사).
	난이도 점수(Levels/Difficulty)가 앞 단계보다 높고, 판마다 크게 뛰지 않게 순서를 맞췄다.
	43번은 원래 34번이던 계단 피라미드(id x34_pyramid 유지), 마지막 44번은 화산섬이다.
]]

local LevelData = require(script.Parent.LevelData)

local part: LevelData.Part = {
	stage = "master",
	levels = {
		{
			id = "m34_launch_pad",
			name = "로켓 발사대",
			tip = "날개(경사)는 기둥 쪽이 높아요. 돌려서 맞춰 보세요.",
			layers = {
				{ "###", "###", "###" },
				{ ".^.", "<#>", ".v." },
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
			},
			pieces = { square4 = 2, cube = 2, bar3 = 1, bar2 = 1, wedge1 = 4, ramp2 = 2, ell4 = 1 },
			stars = { pieces = 8, moves = 12, time = 150 },
		},
		{
			id = "m35_ferris_wheel",
			name = "빙글 관람차",
			tip = "세워서 놓아야 하는 조각이 많아요.",
			layers = {
				{ "#####" },
				{ ".#.#." },
				{ "#####" },
				{ "#...#" },
				{ "#...#" },
				{ "#####" },
			},
			pieces = { bar4 = 2, bar3 = 3, bar2 = 3, cube = 2, corner3 = 2, ell4 = 2, arch5 = 1 },
			stars = { pieces = 6, moves = 9, time = 155 },
		},
		{
			id = "m36_balloon",
			name = "열기구",
			layers = {
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
				{ "###", "###", "###" },
				{ "###", "###", "###" },
				{ ".#.", "###", ".#." },
			},
			pieces = { bar2 = 1, square4 = 2, bar3 = 2, ell4 = 2, tee4 = 2, cube = 2, zig4 = 2, arch5 = 1 },
			stars = { pieces = 6, moves = 9, time = 160 },
		},
		{
			id = "m37_tree_house",
			name = "나무 위 집",
			layers = {
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
				{ "###", "###", "###" },
				{ "##.", "##.", "..." },
				{ "<>.", "<>.", "..." },
			},
			pieces = { bar3 = 2, square4 = 3, ell4 = 1, cube = 2, roof2 = 2, bar2 = 2, ramp2 = 2, tee4 = 1 },
			stars = { pieces = 7, moves = 11, time = 165 },
		},
		{
			id = "m38_submarine",
			name = "꼬마 잠수함",
			layers = {
				{ ".#####.", ".#####." },
				{ "#######", "#######" },
				{ "...##..", "......." },
				{ "...#...", "......." },
			},
			pieces = { bar4 = 2, bar3 = 2, square4 = 3, bar2 = 3, ell4 = 2, corner3 = 1, tee4 = 1, zig4 = 1 },
			stars = { pieces = 7, moves = 11, time = 170 },
		},
		{
			id = "m39_snail",
			name = "느림보 달팽이",
			layers = {
				{ "######", "######" },
				{ "###..#", "###..." },
				{ "###...", "###..." },
				{ ".#....", "......" },
			},
			pieces = {
				bar4 = 2,
				bar3 = 2,
				square4 = 3,
				tee4 = 2,
				ell4 = 2,
				corner3 = 2,
				tripod4 = 1,
				bar2 = 2,
			},
			stars = { pieces = 7, moves = 11, time = 175 },
		},
		{
			id = "m40_clock_tower",
			name = "시계탑",
			layers = {
				{ "###", "###", "###" },
				{ "#.#", "...", "#.#" },
				{ "#.#", "...", "#.#" },
				{ "###", "###", "###" },
				{ ".#.", "###", ".#." },
				{ "...", ".#.", "..." },
			},
			pieces = { bar2 = 4, square4 = 4, bar3 = 2, tee4 = 2, cube = 3, ell4 = 2, arch5 = 2, tripod4 = 2 },
			stars = { pieces = 8, moves = 12, time = 190 },
		},
		{
			id = "m41_grand_bridge",
			name = "큰 다리",
			layers = {
				{ "##...##", "##...##" },
				{ "##...##", "##...##" },
				{ "#######", "#######" },
				{ "#.....#", "#.....#" },
			},
			pieces = { bar4 = 3, bar3 = 3, square4 = 4, bar2 = 4, ell4 = 2, arch5 = 2, tee4 = 2, cube = 2 },
			stars = { pieces = 8, moves = 12, time = 195 },
		},
		{
			id = "m42_turtle",
			name = "엉금 거북이",
			layers = {
				{ "#...#", ".###.", ".###.", "#...#", "....." },
				{ "#####", "#####", "#####", "#####", "..#.." },
				{ ".....", ".###.", ".###.", ".....", "....." },
			},
			pieces = { bar2 = 4, bar3 = 4, square4 = 3, tee4 = 2, ell4 = 2, corner3 = 4, zig4 = 2, bar4 = 2 },
			stars = { pieces = 10, moves = 15, time = 210 },
		},
		{
			id = "x34_pyramid",
			name = "계단 피라미드",
			layers = {
				{ "####", "####", "####", "####" },
				{ ".^^.", "<##>", "<##>", ".vv." },
				{ "....", ".<>.", ".<>.", "...." },
			},
			pieces = { square4 = 5, ramp2 = 4, wedge1 = 8, roof2 = 2, ell4 = 2, bar4 = 4 },
			stars = { pieces = 14, moves = 20, time = 220 },
		},
		{
			id = "m44_volcano_isle",
			name = "화산섬",
			layers = {
				{ ".####.", "######", "######", "######", ".####." },
				{ "......", ".^^^^.", ".<##>.", ".vvvv.", "......" },
				{ "......", "......", "..<>..", "......", "......" },
			},
			pieces = {
				bar4 = 4,
				square4 = 4,
				bar3 = 2,
				ell4 = 2,
				wedge1 = 10,
				ramp2 = 4,
				roof2 = 2,
				bar2 = 3,
			},
			stars = { pieces = 17, moves = 24, time = 240 },
		},
	},
}

return part
