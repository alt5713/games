--!strict
--[[
	화면 문구(한국어). 서버는 키만 보내고 클라이언트가 문구로 바꾼다.
	{name} 자리에 값을 넣는다. 레퍼런스 게임·브랜드 이름은 쓰지 않는다.
]]

local Strings = {}

Strings.GAME_TITLE = "쌓아쌓아 공방"
Strings.STUDIO = "StarRoad 게임개발센터"

local texts: { [string]: string } = {
	-- 공통 알림
	["err.rate_limited"] = "조금 천천히 눌러 주세요.",
	["err.no_board"] = "먼저 레벨을 골라 주세요.",
	["err.locked"] = "아직 잠긴 레벨이에요.",
	["err.unknown_piece"] = "알 수 없는 조각이에요.",
	["err.bad_rotation"] = "회전 값이 이상해요.",
	["err.out_of_bounds"] = "작업대 밖이에요.",
	["err.overlap"] = "다른 조각과 겹쳐요.",
	["err.no_piece"] = "그 조각은 다 썼어요.",
	["err.locked_piece"] = "퍼즐에서 아직 못 얻은 조각이에요.",
	["err.too_many"] = "작업대에 놓을 수 있는 조각 수를 넘었어요.",
	["err.no_hint"] = "오늘 무료 힌트를 다 썼어요. 내일 다시 3개가 생겨요.",
	["err.hint_disabled"] = "대결·주간 도전에서는 힌트를 쓸 수 없어요.",
	["err.no_skip"] = "스킵 토큰이 없어요.",
	["err.skip_passed"] = "이미 통과한 레벨이에요.",
	["err.skip_disabled"] = "이 모드에서는 건너뛸 수 없어요.",
	["err.like_already"] = "오늘 이미 좋아요를 눌렀어요.",
	["err.like_limit"] = "오늘 좋아요를 다 눌렀어요.",
	["err.like_self"] = "내 작품에는 좋아요를 누를 수 없어요.",
	["err.empty_build"] = "빈 작품은 저장할 수 없어요.",
	["err.need_pass"] = "스킨 팩이 필요해요.",
	["err.need_invite"] = "친구를 초대하면 열리는 스킨이에요.",
	["err.busy"] = "지금은 할 수 없어요. 진행 중인 판을 먼저 끝내 주세요.",
	["err.versus_target"] = "그 친구는 지금 대결할 수 없어요.",
	["err.versus_expired"] = "대결 초대가 끝났어요.",
	["msg.saved"] = "작품을 저장했어요!",
	["msg.published"] = "쇼케이스에 전시했어요!",
	["msg.unpublished"] = "전시를 내렸어요.",
	["msg.liked"] = "{name}님 작품에 좋아요를 보냈어요!",
	["msg.reported"] = "신고했어요. 고마워요! 운영자가 확인할게요.",
	["err.report_self"] = "내 작품은 신고할 수 없어요.",
	["msg.got_like"] = "{name}님이 내 작품에 좋아요를 보냈어요!",
	["msg.skip_used"] = "레벨을 건너뛰었어요. 다음 레벨이 열렸어요.",
	["msg.purchase_thanks"] = "고마워요! 바로 적용했어요.",
	["msg.purchase_pending"] = "구매 확인이 늦어지고 있어요. 다시 들어오면 적용돼요.",
	["msg.resumed"] = "하던 판 [{name}]을 이어서 할게요!",
	["msg.daily_reward"] = "오늘의 퍼즐 완성! 연속 {streak}일, 힌트 +{hints}",
	["msg.weekly_best"] = "이번 주 최고 기록! {time}초",
	["msg.versus_invite_sent"] = "{name}님에게 대결을 신청했어요.",
	["msg.versus_declined"] = "{name}님이 대결을 거절했어요.",
	["msg.new_pieces"] = "자유 모드에 새 조각이 생겼어요!",
	["msg.hint_remove"] = "빨갛게 빛나는 조각을 빼 보세요.",
	["msg.hint_place"] = "노랗게 빛나는 자리에 조각을 놓아 보세요.",
	["msg.invite_reward"] = "초대한 친구가 들어왔어요! [우정 무지개] 스킨이 열렸어요.",
	["msg.invite_friend_joined"] = "초대한 친구가 또 들어왔어요! 고마워요.",
	["msg.invite_joined_reward"] = "친구 초대로 오셨네요! [우정 무지개] 스킨을 선물로 드려요.",
	["tut.step1"] = "튜토리얼 1/3 · 아래 조각을 하나 골라 반투명 자리에 놓아 보세요.",
	["tut.step2"] = "튜토리얼 2/3 · 반투명 자리를 모두 채워 레벨을 완성해 보세요.",
	["tut.step3"] = "튜토리얼 3/3 · R(또는 돌리기 버튼)로 조각을 돌린 뒤 놓아 보세요.",
	["tut.advanced"] = "잘했어요! 튜토리얼 {step}/{total} 완료",
	["tut.done"] = "튜토리얼 끝! 선물로 힌트 +{hints}",
	["shop.hint_unlimited.name"] = "무제한 힌트",
	["shop.hint_unlimited.desc"] = "캠페인·오늘의 퍼즐에서 힌트를 마음껏 써요. (힌트를 쓴 판은 별 최대 2개)",
	["shop.skin_pack.name"] = "색상·재질 스킨 팩",
	["shop.skin_pack.desc"] = "유리·네온·나무결 조각 스킨. 모양과 점수는 그대로예요.",
	["shop.big_plot.name"] = "쇼케이스 대형 부지",
	["shop.big_plot.desc"] = "자유 모드 작업대가 커지고 더 많은 조각을 놓을 수 있어요.",
	["shop.hint_pack_3.name"] = "힌트 3개 묶음",
	["shop.hint_pack_3.desc"] = "힌트 3개를 받아요. (힌트를 쓴 판은 별 최대 2개)",
	["shop.skip_token.name"] = "레벨 스킵 토큰",
	["shop.skip_token.desc"] = "막힌 레벨을 건너뛰고 다음 레벨을 열어요. 건너뛴 레벨은 별 0개예요.",
	["shop.example_price"] = "R$ {price} (예시 가격)",
	["shop.confirm"] = "한 번 더 누르기",
	["shop.balance"] = "힌트 토큰 {hints} · 스킵 토큰 {skips}",
	["shop.kind_convenience"] = "편의",
	["shop.kind_cosmetic"] = "외형",
	["shop.not_ready"] = "아직 준비 중인 상품이에요.",
	["shop.owned"] = "이미 가지고 있어요.",

	-- 화면
	["ui.play"] = "레벨",
	["ui.daily"] = "오늘의 퍼즐",
	["ui.weekly"] = "주간 대결",
	["ui.versus"] = "친구 대결",
	["ui.sandbox"] = "자유 모드",
	["ui.showcase"] = "쇼케이스",
	["ui.shop"] = "상점",
	["ui.skins"] = "스킨",
	["ui.hint"] = "힌트",
	["ui.undo"] = "되돌리기",
	["ui.reset"] = "처음부터",
	["ui.leave"] = "나가기",
	["ui.skip"] = "건너뛰기",
	["ui.retry"] = "다시 하기",
	["ui.next"] = "다음 레벨",
	["ui.close"] = "닫기",
	["ui.place"] = "놓기",
	["ui.remove"] = "빼기",
	["ui.rotate"] = "돌리기(R)",
	["ui.tilt"] = "눕히기(T)",
	["ui.up"] = "위층(E)",
	["ui.down"] = "아래층(Q)",
	["ui.cam_left"] = "◀ 시점(Z)",
	["ui.cam_right"] = "시점 ▶(C)",
	["ui.top_view"] = "위에서(V)",
	["ui.save"] = "저장",
	["ui.load"] = "불러오기",
	["ui.publish"] = "전시하기",
	["ui.unpublish"] = "전시 내리기",
	["ui.like"] = "좋아요",
	["ui.report"] = "신고",
	["ui.invite"] = "친구 초대",
	["ui.accept"] = "수락",
	["ui.decline"] = "거절",
	["ui.buy"] = "구매",
	["ui.confirm_buy"] = "정말 살까요? 한 번 더 누르면 결제 창이 열려요",
	["ui.owned"] = "보유 중",
	["ui.stars"] = "별 {stars}개",
	["ui.moves"] = "이동 {moves}",
	["ui.time"] = "{time}초",
	["ui.pieces_left"] = "남은 조각",
	["ui.free_hints"] = "무료 힌트 {free} · 힌트 토큰 {tokens}",
	["ui.unlimited_hints"] = "힌트 무제한",
	["ui.skip_tokens"] = "스킵 토큰 {count}",
	["ui.result_title"] = "완성!",
	["ui.result_pieces"] = "조각 {used} / 기준 {par}",
	["ui.result_moves"] = "이동 {used} / 기준 {par}",
	["ui.result_time"] = "시간 {used}초 / 기준 {par}초",
	["ui.result_hint"] = "힌트를 써서 별은 최대 2개예요",
	["ui.versus_win"] = "{name}님 승리!",
	["ui.versus_draw"] = "시간 종료!",
	["ui.versus_invite"] = "{name}님이 [{level}] 대결을 신청했어요!",
	["ui.versus_wait"] = "곧 시작해요… {sec}",
	["ui.versus_opponent"] = "{name} {filled}/{total}",
	["ui.weekly_rank"] = "이번 주 빠른 기록",
	["ui.streak"] = "연속 {streak}일",
	["ui.price_note"] = "가격은 예시 데이터예요.",
	["ui.no_builds"] = "아직 전시된 작품이 없어요.",
	["ui.likes"] = "좋아요 {count}",
	["ui.stage_tutorial"] = "기초 공방",
	["ui.stage_rotation"] = "빙글빙글 공방",
	["ui.stage_trap"] = "꾀돌이 공방",
	["ui.stage_master"] = "마스터 공방",
	["ui.skin_pack_note"] = "(스킨 팩)",
	["ui.skin_invite_note"] = "(친구 초대 보너스)",
}

function Strings.get(key: string): string
	return texts[key] or key
end

function Strings.has(key: string): boolean
	return texts[key] ~= nil
end

function Strings.format(key: string, args: { [string]: any }?): string
	local text = Strings.get(key)
	if args then
		text = text:gsub("{(%w+)}", function(name)
			local value = args[name]
			return if value ~= nil then tostring(value) else "{" .. name .. "}"
		end)
	end
	return text
end

function Strings.keys(): { string }
	local list = {}
	for key in texts do
		table.insert(list, key)
	end
	table.sort(list)
	return list
end

return Strings
