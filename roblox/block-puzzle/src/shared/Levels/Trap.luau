--!strict
--[[
	21~ 꾀돌이 공방(함정 조각). 꼭 필요하지 않은 조각이 섞여 있어서, 다 쓰려고 하면 막힌다.
	3별 조각 수는 솔버가 찾은 최소 조각 수와 같다(tests/levels.spec.luau 에서 검사).
]]

return {
	stage = "trap",
	levels = {
		{
			id = "x21_lighthouse",
			name = "바닷가 등대",
			layers = {
				{ "##", "##" },
				{ "##", "##" },
				{ "##", "##" },
				{ "<>", "<>" },
			},
			pieces = { square4 = 3, roof2 = 2, bar2 = 2, ell4 = 1 },
			stars = { pieces = 5, moves = 8, time = 90 },
		},
		{
			id = "x22_windmill",
			name = "바람개비 풍차",
			layers = {
				{ ".....", "..#.." },
				{ "..#..", "..#.." },
				{ "..#..", "..#.." },
				{ "#####", "..#.." },
				{ "..#..", "....." },
				{ "..#..", "....." },
			},
			pieces = { bar4 = 1, bar2 = 4, bar3 = 2, cube = 1 },
			stars = { pieces = 5, moves = 8, time = 110 },
		},
		{
			id = "x23_teddy",
			name = "곰 인형",
			layers = {
				{ "#.#", "#.#" },
				{ "###", "###" },
				{ "###", "###" },
				{ "###", "###" },
				{ "#.#", "..." },
			},
			pieces = { arch5 = 2, bar3 = 4, cube = 2, tee4 = 2, ell4 = 2 },
			stars = { pieces = 6, moves = 9, time = 130 },
		},
		{
			id = "x24_mushroom",
			name = "점박이 버섯",
			layers = {
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
				{ "###", "###", "###" },
				{ ".^.", "<#>", ".v." },
			},
			pieces = { bar2 = 1, bar3 = 3, wedge1 = 4, cube = 2, ramp2 = 2 },
			stars = { pieces = 8, moves = 11, time = 140 },
		},
		{
			id = "x25_train",
			name = "칙칙 기차",
			layers = {
				{ "#####", "#####" },
				{ "##.#.", "##..." },
				{ "<>...", "<>..." },
			},
			pieces = { bar4 = 2, bar3 = 2, bar2 = 3, square4 = 2, roof2 = 2, cube = 2, ell4 = 1 },
			stars = { pieces = 7, moves = 10, time = 130 },
		},
		{
			id = "x26_dino",
			name = "꼬리 공룡",
			layers = {
				{ "..#..#." },
				{ "..####." },
				{ "<#####." },
				{ ".....#." },
				{ ".....##" },
			},
			pieces = { bar4 = 2, bar2 = 3, cube = 3, wedge1 = 1, tee4 = 1, ell4 = 2 },
			stars = { pieces = 5, moves = 8, time = 130 },
		},
		{
			id = "x27_stone_bridge",
			name = "돌다리",
			layers = {
				{ "#.#.#", "#.#.#" },
				{ "#####", "#####" },
				{ "<###>", "<###>" },
			},
			pieces = { arch5 = 2, corner3 = 2, wedge1 = 4, bar3 = 2, ramp2 = 2, cube = 4 },
			stars = { pieces = 10, moves = 13, time = 140 },
		},
		{
			id = "x28_robot",
			name = "꼬마 로봇",
			layers = {
				{ ".#.#.", ".#.#." },
				{ ".#.#.", ".#.#." },
				{ ".###.", ".###." },
				{ "#####", "#####" },
				{ ".###.", ".###." },
				{ "..#..", "....." },
			},
			pieces = { bar2 = 6, bar3 = 4, square4 = 2, tee4 = 2, ell4 = 2, cube = 3, bar4 = 2 },
			stars = { pieces = 8, moves = 11, time = 160 },
		},
		{
			id = "x29_sailboat",
			name = "돛단배",
			layers = {
				{ "<###>", "<###>" },
				{ "..##>", "....." },
				{ "..#>.", "....." },
				{ "..#..", "....." },
			},
			pieces = { bar3 = 2, ramp2 = 4, wedge1 = 4, cube = 2, bar2 = 2, tee4 = 1 },
			stars = { pieces = 8, moves = 11, time = 140 },
		},
		{
			id = "x30_castle",
			name = "모래 성",
			layers = {
				{ "###", "#.#", "#.#" },
				{ "###", "#.#", "###" },
				{ "#.#", "...", "#.#" },
			},
			pieces = { arch5 = 1, bar3 = 4, bar2 = 4, ell4 = 2, cube = 4, tripod4 = 2 },
			stars = { pieces = 6, moves = 9, time = 150 },
		},
		{
			id = "x31_giraffe",
			name = "목긴 기린",
			layers = {
				{ "#..#", "#..#" },
				{ "#..#", "#..#" },
				{ "####", "####" },
				{ "...#", "...." },
				{ "...#", "...." },
				{ "...#>", "....." },
			},
			pieces = { bar3 = 6, square4 = 1, wedge1 = 1, bar2 = 3, cube = 3, bar4 = 1 },
			stars = { pieces = 7, moves = 10, time = 150 },
		},
		{
			id = "x32_whale",
			name = "푸른 고래",
			layers = {
				{ ".###>", ".###>" },
				{ "#####", "#####" },
				{ "#.##.", "#.##." },
			},
			pieces = { bar4 = 2, bar3 = 3, ramp2 = 2, square4 = 2, bar2 = 4, cube = 3, tee4 = 2 },
			stars = { pieces = 8, moves = 11, time = 150 },
		},
		{
			id = "x33_space_station",
			name = "우주 정거장",
			layers = {
				{ ".#.", "###", ".#." },
				{ "###", "###", "###" },
				{ ".#.", "###", ".#." },
			},
			pieces = { tee4 = 4, cube = 3, tripod4 = 2, bar3 = 3, corner3 = 2 },
			stars = { pieces = 5, moves = 8, time = 150 },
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
			stars = { pieces = 14, moves = 18, time = 200 },
		},
	},
}
