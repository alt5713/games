--!strict
--[[
	화면 문구 표(한국어 + 영어). 서버는 키만 보내고 클라이언트가 문구로 바꾼다.
	{name} 자리에 값을 넣는다. 레퍼런스 게임·브랜드 이름은 쓰지 않는다.

	  - 언어: 클라이언트가 Players.LocalPlayer.LocaleId 로 고른다("ko-*" → 한국어, 그 밖 → 영어).
	    메뉴의 언어 버튼으로 바꿀 수 있다. 없는 키는 한국어 → 키 이름 순서로 대신한다.
	  - 조각·스킨·작품 이름·레벨 이름·레벨 팁의 한국어 원문은 각 데이터 파일(Pieces, Skins, Sandbox, Levels)에 있고,
	    영어는 아래 en 표의 piece.* / skin.* / title.* / level.* / tip.* 키에 있다(Strings.named).
	  - tests/strings.spec.luau 가 두 언어의 키·{자리표시} 가 같은지, 영어에 한글이 없는지 검사한다.
]]

local Strings = {}

Strings.GAME_TITLE = "쌓아쌓아 공방"
Strings.GAME_TITLE_EN = "Stack Stack Workshop"
Strings.STUDIO = "StarRoad 게임개발센터"
Strings.LANGUAGES = table.freeze({ "ko", "en" })

local ko: { [string]: string } = {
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
	["err.no_skip"] = "오늘 무료 건너뛰기도, 스킵 토큰도 없어요.",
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
	["ui.best_time"] = "최고 {time}초",
	["ui.rank_row"] = "{rank}. {name}   {time}초",
	["ui.no_friends"] = "같은 서버에 친구가 없어요. 친구를 초대해 보세요!",
	["ui.go_showcase"] = "전시관으로 가기",
	["ui.select"] = "선택",
	["ui.slot"] = "칸 {n}",
	["ui.piece_count"] = "{name} ×{count}",
	["ui.finished_time"] = "✔ {time}초",
	["ui.level_label"] = "#{number} {name}",
	["ui.language"] = "English",

	["btn.hint_ready"] = "힌트 ({count})",
	["btn.hint_unlimited"] = "힌트 (∞)",
	["btn.hint_short"] = "힌트 없음",
	["btn.cooldown"] = "잠깐! {sec}초",
	["btn.skip_ready"] = "건너뛰기 ({count})",
	["btn.skip_free"] = "무료 건너뛰기",
	["btn.skip_wait"] = "건너뛰기 {sec}초 뒤",
	["btn.skip_short"] = "건너뛰기 없음",
	["btn.not_ready"] = "준비 중",
	["btn.claim"] = "받기",
	["btn.claimed"] = "받았어요",
	["btn.not_done"] = "아직이에요",
	["fx.cells"] = "+{n}칸",
	["fx.layer"] = "{n}층 완성!",
	["fx.clear"] = "완성!",
	["fx.hints"] = "힌트 +{n}",
	["fx.first_clear"] = "새 레벨 통과!",

	["onb.open_levels"] = "여기를 눌러 시작해요!",
	["onb.pick_level"] = "반짝이는 레벨을 눌러요",
	["onb.pick_piece"] = "아래에서 조각을 하나 골라요",
	["onb.place_touch"] = "반투명 자리를 누르고 [놓기]!",
	["onb.place_mouse"] = "반투명 자리를 클릭해서 놓아요",
	["onb.fill_all"] = "반투명 자리를 모두 채워요",
	["onb.rotate_touch"] = "[돌리기]로 돌린 다음 놓아요",
	["onb.rotate_key"] = "R 키로 돌린 다음 놓아요",
	["onb.next_level"] = "다음 레벨로 가요!",
	["onb.well_done"] = "정말 잘했어요!",

	["err.skip_wait"] = "무료 건너뛰기는 {sec}초 더 해 본 뒤에 쓸 수 있어요.",
	["msg.stuck_hint"] = "막혔나요? 반짝이는 [힌트]를 눌러 봐요!",
	["msg.stuck_skip"] = "너무 어려우면 오늘의 무료 [건너뛰기]를 써도 돼요.",

	["quest.place"] = "조각 {target}개 놓기",
	["quest.rotate"] = "돌린 조각 {target}개 놓기",
	["quest.clear"] = "레벨 {target}개 완성하기",
	["quest.three_star"] = "별 3개로 완성하기",
	["quest.daily"] = "오늘의 퍼즐 완성하기",
	["quest.done"] = "퀘스트 완료! [보상 받기]를 눌러요",
	["ui.rewards"] = "오늘의 보상",
	["ui.quests_title"] = "오늘의 퀘스트",
	["ui.login_title"] = "출석 달력 (받은 날 {days}일)",
	["ui.login_day"] = "{n}일",
	["ui.reward_hints"] = "힌트 +{n}",
	["ui.reward_skips"] = "건너뛰기 +{n}",
	["ui.reward_skin"] = "스킨",
	["ui.quest_reward"] = "보상: 힌트 +{n}",
	["ui.next_goal"] = "다음 목표 ▶ {goal}",
	["ui.welcome_title"] = "다시 와 줘서 반가워요!",
	["ui.welcome_body"] = "{days}일 만이에요. 하던 것부터 천천히 해 봐요.",
	["ui.welcome_go"] = "좋아요!",
	["goal.tutorial"] = "튜토리얼을 끝내 봐요",
	["goal.login"] = "오늘의 출석 보상 받기",
	["goal.quest"] = "다 한 퀘스트 보상 받기 ({count})",
	["goal.level"] = "#{number} {name} 깨기",
	["goal.daily"] = "오늘의 퍼즐 풀기",
	["goal.three_star"] = "#{number} {name} 별 3개 도전",
	["goal.sandbox"] = "자유 모드에서 멋진 작품 만들기",
	["msg.login_reward"] = "출석 {n}일째 보상을 받았어요!",
	["msg.quest_reward"] = "퀘스트 보상! 힌트 +{n}",
	["err.claim_not_done"] = "아직 다 하지 않았어요.",
	["err.claim_already"] = "이미 받았어요.",
	["err.need_login"] = "출석 7일째에 열리는 스킨이에요.",
	["ui.skin_login_note"] = "(출석 7일 보상)",

	["kick.load_failed"] = "데이터를 불러오지 못했어요. 잠시 후 다시 들어와 주세요. ({reason})",
	["kick.other_server"] = "다른 서버에서 접속해서 이 서버의 연결을 끝냈어요.",
	["kick.abuse"] = "비정상적인 요청이 너무 많아요.",
}

local en: { [string]: string } = {
	["err.rate_limited"] = "Slow down a little, please.",
	["err.no_board"] = "Pick a level first.",
	["err.locked"] = "That level is still locked.",
	["err.unknown_piece"] = "Unknown piece.",
	["err.bad_rotation"] = "That rotation looks odd.",
	["err.out_of_bounds"] = "That's outside the work table.",
	["err.overlap"] = "It overlaps another piece.",
	["err.no_piece"] = "You have used all of that piece.",
	["err.locked_piece"] = "You haven't earned that piece in the puzzles yet.",
	["err.too_many"] = "Too many pieces on the work table.",
	["err.no_hint"] = "No free hints left today. You get 3 more tomorrow.",
	["err.hint_disabled"] = "Hints are off in versus and weekly challenges.",
	["err.no_skip"] = "No free skip or skip tokens left today.",
	["err.skip_passed"] = "You already passed this level.",
	["err.skip_disabled"] = "You can't skip in this mode.",
	["err.like_already"] = "You already liked this today.",
	["err.like_limit"] = "You've used all your likes for today.",
	["err.like_self"] = "You can't like your own build.",
	["err.empty_build"] = "You can't save an empty build.",
	["err.need_pass"] = "You need the skin pack.",
	["err.need_invite"] = "Invite a friend to unlock this skin.",
	["err.busy"] = "Not right now. Finish the current board first.",
	["err.versus_target"] = "That friend can't play versus right now.",
	["err.versus_expired"] = "The versus invite has expired.",

	["msg.saved"] = "Build saved!",
	["msg.published"] = "Your build is on display in the showcase!",
	["msg.unpublished"] = "Your build was taken down.",
	["msg.liked"] = "You liked {name}'s build!",
	["msg.reported"] = "Reported. Thank you! A moderator will check it.",

	["err.report_self"] = "You can't report your own build.",

	["msg.got_like"] = "{name} liked your build!",
	["msg.skip_used"] = "Level skipped. The next level is open.",
	["msg.purchase_thanks"] = "Thank you! It's ready to use.",
	["msg.purchase_pending"] = "Your purchase is taking a while to confirm. It will apply when you rejoin.",
	["msg.resumed"] = "Picking up where you left off: [{name}]",
	["msg.daily_reward"] = "Daily puzzle done! {streak}-day streak, +{hints} hint",
	["msg.weekly_best"] = "New best this week! {time}s",
	["msg.versus_invite_sent"] = "You challenged {name}.",
	["msg.versus_declined"] = "{name} declined the challenge.",
	["msg.new_pieces"] = "New pieces are ready in Free Build!",
	["msg.hint_remove"] = "Try taking out the glowing red piece.",
	["msg.hint_place"] = "Try placing a piece on the glowing yellow spot.",
	["msg.invite_reward"] = "Your invited friend joined! The [Friendship Rainbow] skin is unlocked.",
	["msg.invite_friend_joined"] = "Another invited friend joined! Thank you.",
	["msg.invite_joined_reward"] = "You came with a friend invite! Here's the [Friendship Rainbow] skin.",

	["tut.step1"] = "Tutorial 1/3 · Pick a piece below and place it on the see-through spot.",
	["tut.step2"] = "Tutorial 2/3 · Fill every see-through spot to finish the level.",
	["tut.step3"] = "Tutorial 3/3 · Turn a piece with R (or the Rotate button), then place it.",
	["tut.advanced"] = "Nice! Tutorial {step}/{total} done",
	["tut.done"] = "Tutorial complete! Gift: +{hints} hint",

	["shop.hint_unlimited.name"] = "Unlimited Hints",
	["shop.hint_unlimited.desc"] = "Use as many hints as you like in levels and the daily puzzle. (Boards with hints give up to 2 stars)",
	["shop.skin_pack.name"] = "Color & Material Skin Pack",
	["shop.skin_pack.desc"] = "Glass, neon and wood-grain piece skins. Shapes and scores stay the same.",
	["shop.big_plot.name"] = "Big Showcase Plot",
	["shop.big_plot.desc"] = "A bigger Free Build table with room for more pieces.",
	["shop.hint_pack_3.name"] = "3-Hint Pack",
	["shop.hint_pack_3.desc"] = "Get 3 hints. (Boards with hints give up to 2 stars)",
	["shop.skip_token.name"] = "Level Skip Token",
	["shop.skip_token.desc"] = "Skip a level you're stuck on and open the next one. Skipped levels give 0 stars.",
	["shop.example_price"] = "R$ {price} (example price)",
	["shop.confirm"] = "Tap again to buy",
	["shop.balance"] = "Hint tokens {hints} · Skip tokens {skips}",
	["shop.kind_convenience"] = "Convenience",
	["shop.kind_cosmetic"] = "Cosmetic",
	["shop.not_ready"] = "This item isn't ready yet.",
	["shop.owned"] = "You already own this.",

	["ui.play"] = "Levels",
	["ui.daily"] = "Daily Puzzle",
	["ui.weekly"] = "Weekly Challenge",
	["ui.versus"] = "Friend Versus",
	["ui.sandbox"] = "Free Build",
	["ui.showcase"] = "Showcase",
	["ui.shop"] = "Shop",
	["ui.skins"] = "Skins",
	["ui.hint"] = "Hint",
	["ui.undo"] = "Undo",
	["ui.reset"] = "Start Over",
	["ui.leave"] = "Leave",
	["ui.skip"] = "Skip",
	["ui.retry"] = "Play Again",
	["ui.next"] = "Next Level",
	["ui.close"] = "Close",
	["ui.place"] = "Place",
	["ui.remove"] = "Remove",
	["ui.rotate"] = "Rotate (R)",
	["ui.tilt"] = "Tip Over (T)",
	["ui.up"] = "Up (E)",
	["ui.down"] = "Down (Q)",
	["ui.cam_left"] = "◀ View (Z)",
	["ui.cam_right"] = "View ▶ (C)",
	["ui.top_view"] = "Top (V)",
	["ui.save"] = "Save",
	["ui.load"] = "Load",
	["ui.publish"] = "Display",
	["ui.unpublish"] = "Take Down",
	["ui.like"] = "Like",
	["ui.report"] = "Report",
	["ui.invite"] = "Invite Friends",
	["ui.accept"] = "Accept",
	["ui.decline"] = "Decline",
	["ui.buy"] = "Buy",
	["ui.confirm_buy"] = "Are you sure? Tap again to open the payment window",
	["ui.owned"] = "Owned",
	["ui.stars"] = "{stars} stars",
	["ui.moves"] = "Moves {moves}",
	["ui.time"] = "{time}s",
	["ui.pieces_left"] = "Pieces left",
	["ui.free_hints"] = "Free hints {free} · Hint tokens {tokens}",
	["ui.unlimited_hints"] = "Unlimited hints",
	["ui.skip_tokens"] = "Skip tokens {count}",
	["ui.result_title"] = "Complete!",
	["ui.result_pieces"] = "Pieces {used} / Goal {par}",
	["ui.result_moves"] = "Moves {used} / Goal {par}",
	["ui.result_time"] = "Time {used}s / Goal {par}s",
	["ui.result_hint"] = "You used a hint, so this board gives up to 2 stars",
	["ui.versus_win"] = "{name} wins!",
	["ui.versus_draw"] = "Time's up!",
	["ui.versus_invite"] = "{name} challenged you to [{level}]!",
	["ui.versus_wait"] = "Starting soon… {sec}",
	["ui.versus_opponent"] = "{name} {filled}/{total}",
	["ui.weekly_rank"] = "Fastest times this week",
	["ui.streak"] = "{streak}-day streak",
	["ui.price_note"] = "Prices are example data.",
	["ui.no_builds"] = "No builds on display yet.",
	["ui.likes"] = "Likes {count}",
	["ui.stage_tutorial"] = "Basics Workshop",
	["ui.stage_rotation"] = "Twirl Workshop",
	["ui.stage_trap"] = "Trickster Workshop",
	["ui.stage_master"] = "Master Workshop",
	["ui.skin_pack_note"] = "(Skin Pack)",
	["ui.skin_invite_note"] = "(Friend invite bonus)",
	["ui.best_time"] = "Best {time}s",
	["ui.rank_row"] = "{rank}. {name}   {time}s",
	["ui.no_friends"] = "No friends in this server. Try inviting some!",
	["ui.go_showcase"] = "Go to the Showcase",
	["ui.select"] = "Select",
	["ui.slot"] = "Slot {n}",
	["ui.piece_count"] = "{name} ×{count}",
	["ui.finished_time"] = "✔ {time}s",
	["ui.level_label"] = "#{number} {name}",
	["ui.language"] = "한국어",

	["btn.hint_ready"] = "Hint ({count})",
	["btn.hint_unlimited"] = "Hint (∞)",
	["btn.hint_short"] = "No hints",
	["btn.cooldown"] = "Wait {sec}s",
	["btn.skip_ready"] = "Skip ({count})",
	["btn.skip_free"] = "Free skip",
	["btn.skip_wait"] = "Skip in {sec}s",
	["btn.skip_short"] = "No skips",
	["btn.not_ready"] = "Coming soon",
	["btn.claim"] = "Claim",
	["btn.claimed"] = "Claimed",
	["btn.not_done"] = "Not yet",
	["fx.cells"] = "+{n}",
	["fx.layer"] = "Layer {n} done!",
	["fx.clear"] = "Complete!",
	["fx.hints"] = "Hint +{n}",
	["fx.first_clear"] = "New level passed!",

	["onb.open_levels"] = "Tap here to start!",
	["onb.pick_level"] = "Tap the glowing level",
	["onb.pick_piece"] = "Pick a piece below",
	["onb.place_touch"] = "Tap a see-through spot, then [Place]!",
	["onb.place_mouse"] = "Click a see-through spot to place it",
	["onb.fill_all"] = "Fill every see-through spot",
	["onb.rotate_touch"] = "Use [Rotate], then place it",
	["onb.rotate_key"] = "Press R to rotate, then place it",
	["onb.next_level"] = "On to the next level!",
	["onb.well_done"] = "Great job!",

	["err.skip_wait"] = "You can use the free skip after {sec} more seconds.",
	["msg.stuck_hint"] = "Stuck? Tap the glowing [Hint]!",
	["msg.stuck_skip"] = "Too hard? You can use today's free [Skip].",

	["quest.place"] = "Place {target} pieces",
	["quest.rotate"] = "Place {target} rotated pieces",
	["quest.clear"] = "Clear {target} levels",
	["quest.three_star"] = "Clear a level with 3 stars",
	["quest.daily"] = "Clear the daily puzzle",
	["quest.done"] = "Quest done! Tap [Claim]",
	["ui.rewards"] = "Daily Rewards",
	["ui.quests_title"] = "Today's Quests",
	["ui.login_title"] = "Check-in Calendar ({days} days)",
	["ui.login_day"] = "Day {n}",
	["ui.reward_hints"] = "Hint +{n}",
	["ui.reward_skips"] = "Skip +{n}",
	["ui.reward_skin"] = "Skin",
	["ui.quest_reward"] = "Reward: Hint +{n}",
	["ui.next_goal"] = "Next goal ▶ {goal}",
	["ui.welcome_title"] = "Welcome back!",
	["ui.welcome_body"] = "It's been {days} days. Take it easy and pick up where you left off.",
	["ui.welcome_go"] = "Let's go!",
	["goal.tutorial"] = "Finish the tutorial",
	["goal.login"] = "Claim today's check-in reward",
	["goal.quest"] = "Claim finished quests ({count})",
	["goal.level"] = "Clear #{number} {name}",
	["goal.daily"] = "Solve the daily puzzle",
	["goal.three_star"] = "Get 3 stars on #{number} {name}",
	["goal.sandbox"] = "Build something cool in Free Build",
	["msg.login_reward"] = "Check-in day {n} reward claimed!",
	["msg.quest_reward"] = "Quest reward! Hint +{n}",
	["err.claim_not_done"] = "Not finished yet.",
	["err.claim_already"] = "Already claimed.",
	["err.need_login"] = "This skin unlocks on check-in day 7.",
	["ui.skin_login_note"] = "(Day 7 check-in)",

	["kick.load_failed"] = "We couldn't load your data. Please rejoin in a moment. ({reason})",
	["kick.other_server"] = "You joined from another server, so this one disconnected.",
	["kick.abuse"] = "Too many invalid requests.",

	["piece.cube"] = "Cube",
	["piece.bar2"] = "Short Bar",
	["piece.bar3"] = "Bar",
	["piece.bar4"] = "Long Bar",
	["piece.corner3"] = "Corner",
	["piece.ell4"] = "L Piece",
	["piece.tee4"] = "T Piece",
	["piece.zig4"] = "Zigzag",
	["piece.square4"] = "Square Plate",
	["piece.tripod4"] = "Tripod",
	["piece.arch5"] = "Arch",
	["piece.wedge1"] = "Slope",
	["piece.ramp2"] = "Ramp",
	["piece.roof2"] = "Roof Ridge",

	["skin.basic"] = "Basic",
	["skin.pastel"] = "Pastel",
	["skin.glass"] = "Glass",
	["skin.neon"] = "Neon",
	["skin.friend"] = "Friendship Rainbow",
	["skin.wood"] = "Wood Grain",
	["skin.sunset"] = "Sunset Glow",

	["title.free"] = "Free Build",
	["title.house"] = "Lovely House",
	["title.animal"] = "Animal Friend",
	["title.vehicle"] = "Ride",
	["title.space"] = "Space Trip",
	["title.nature"] = "Forest & Trees",
	["title.robot"] = "Robot",
	["title.castle"] = "Castle",

	["level.t01_first_piece"] = "First Piece",
	["level.t02_little_tower"] = "Little Tower",
	["level.t03_stepping_stones"] = "Stepping Stones",
	["level.t04_bench"] = "Park Bench",
	["level.t05_tiny_house"] = "Tiny House",
	["level.t06_slide"] = "Slide",
	["level.t07_arch_bridge"] = "Arch Bridge",
	["level.t08_duck"] = "Quack Duck",
	["level.t09_puppy"] = "Woof Puppy",
	["level.t10_round_tree"] = "Round Tree",
	["level.r11_little_rocket"] = "Little Rocket",
	["level.r12_stairs"] = "Stairs",
	["level.r13_cat"] = "Sitting Cat",
	["level.r14_fish"] = "Puffy Fish",
	["level.r15_peak_house"] = "Pointy Roof House",
	["level.r16_big_tree"] = "Big Tree",
	["level.r17_starship"] = "Starlight Ship",
	["level.r18_bunny"] = "Hoppy Bunny",
	["level.r19_tower"] = "Watchtower",
	["level.r20_car"] = "Chubby Car",
	["level.x21_lighthouse"] = "Seaside Lighthouse",
	["level.x22_windmill"] = "Pinwheel Windmill",
	["level.x23_teddy"] = "Teddy Bear",
	["level.x24_mushroom"] = "Spotted Mushroom",
	["level.x25_train"] = "Choo-Choo Train",
	["level.x26_dino"] = "Long-Tail Dino",
	["level.x27_stone_bridge"] = "Stone Bridge",
	["level.x28_robot"] = "Little Robot",
	["level.x29_sailboat"] = "Sailboat",
	["level.x30_castle"] = "Sand Castle",
	["level.x31_giraffe"] = "Long-Neck Giraffe",
	["level.x32_whale"] = "Blue Whale",
	["level.x33_space_station"] = "Space Station",
	["level.m34_launch_pad"] = "Rocket Launch Pad",
	["level.m35_ferris_wheel"] = "Twirly Ferris Wheel",
	["level.m36_balloon"] = "Hot Air Balloon",
	["level.m37_tree_house"] = "Tree House",
	["level.m38_submarine"] = "Little Submarine",
	["level.m39_snail"] = "Slowpoke Snail",
	["level.m40_clock_tower"] = "Clock Tower",
	["level.m41_grand_bridge"] = "Grand Bridge",
	["level.m42_turtle"] = "Crawly Turtle",
	["level.x34_pyramid"] = "Step Pyramid",
	["level.m44_volcano_isle"] = "Volcano Island",

	["tip.t01_first_piece"] = "Pick a piece and place it on the see-through spot.",
	["tip.t02_little_tower"] = "You can stack pieces on top of pieces.",
	["tip.t05_tiny_house"] = "Slope pieces must match the direction of the silhouette's slope.",
	["tip.r11_little_rocket"] = "Press T to stand the bar up.",
	["tip.r12_stairs"] = "Press R to change the bar's direction.",
	["tip.m34_launch_pad"] = "The fins (slopes) are high on the pillar side. Turn them to fit.",
	["tip.m35_ferris_wheel"] = "Many pieces need to stand upright.",
}

local tables: { [string]: { [string]: string } } = { ko = ko, en = en }
local current = "ko"

function Strings.languageFor(localeId: string?): string
	if type(localeId) == "string" and localeId:lower():sub(1, 2) == "ko" then
		return "ko"
	end
	return "en"
end

function Strings.setLanguage(language: string)
	if tables[language] then
		current = language
	end
end

function Strings.language(): string
	return current
end

function Strings.getIn(language: string, key: string): string
	local t = tables[language] or ko
	return t[key] or ko[key] or key
end

function Strings.get(key: string): string
	return Strings.getIn(current, key)
end

function Strings.has(key: string, language: string?): boolean
	return (tables[language or "ko"] or ko)[key] ~= nil
end

local function fill(text: string, args: { [string]: any }?): string
	if args then
		text = text:gsub("{(%w+)}", function(name)
			local value = args[name]
			return if value ~= nil then tostring(value) else "{" .. name .. "}"
		end)
	end
	return text
end

function Strings.formatIn(language: string, key: string, args: { [string]: any }?): string
	return fill(Strings.getIn(language, key), args)
end

function Strings.format(key: string, args: { [string]: any }?): string
	return fill(Strings.get(key), args)
end

-- 데이터 파일에 한국어 원문이 있는 이름(조각·스킨·작품·레벨·팁). kind = "piece" | "skin" | "title" | "level" | "tip"
function Strings.named(kind: string, id: string, koreanText: string): string
	if current == "ko" then
		return koreanText
	end
	return en[kind .. "." .. id] or koreanText
end

function Strings.gameTitle(): string
	return if current == "ko" then Strings.GAME_TITLE else Strings.GAME_TITLE_EN
end

function Strings.keys(language: string?): { string }
	local list = {}
	for key in tables[language or "ko"] or ko do
		table.insert(list, key)
	end
	table.sort(list)
	return list
end

return Strings
