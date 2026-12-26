## GachaPresenter（gacha client_design.md 1-4・1-7・1-8・4-2・4-3）の単体テスト: 引く・通信中・結果・候補の選択・冪等キー。
## 共通の準備・補助は GachaPresenterSuite。
extends GachaPresenterSuite

const RESULT_ROWS := RESULT + "/VBox/RowList"
const RESULT_NEXT := RESULT + "/VBox/NextStepLabel"
const RESULT_CLOSE := RESULT + "/VBox/CloseButton"
const CAND_DECIDE := CANDIDATE + "/VBox/ButtonRow/DecideButton"
const CAND_CANCEL := CANDIDATE + "/VBox/ButtonRow/CancelButton"
const CAND_NOTICE := CANDIDATE + "/VBox/NoticeLabel"


func _network_error() -> AppError:
	return AppError.new(AppError.Kind.NETWORK)


## 前提: 所持 2000・上限なし。draw を止めておく。操作: 「1 回」。
## 期待: 通信中は引くボタン・一覧の行・排出率・「一覧へ」・「戻る」がすべて無効で、ボタンの文言は「通信中…」。
## 戻る操作を受けても何も起きない（ホームへ行かない）。応答が来たら元に戻り、結果が開く。
func test_busy_disables_every_control_until_response() -> void:
	_set_diamond(2000)
	_api.results = [_success(1850, TrxGacha.new("g1", 1, 1, 1))]
	_api.hold = true
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	assert_bool(screen.is_busy()).is_true()
	for path in [DRAW1, DRAW10, RATES_BUTTON, TO_LIST, BACK]:
		assert_bool(_is_disabled(screen, path)).is_true()
	assert_str((_node(screen, DRAW1) as Button).text).is_equal("通信中…")
	assert_str((_node(screen, DRAW10) as Button).text).is_equal("通信中…")
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	screen._on_row_pressed("g1")
	assert_array(_router.calls).is_empty()
	assert_int(_api.calls.size()).is_equal(1)
	_api.release()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(screen.is_busy()).is_false()
	assert_bool(_is_disabled(screen, TO_LIST)).is_false()
	assert_bool(_is_disabled(screen, BACK)).is_false()
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.RESULT)


## 前提: 所持 2000。応答の景品は potion・unit(u1)・potion の順（確定の印つきは 2 件目）、次のステップあり。操作: 「1 回」。
## 期待: 引数（ガチャ・回数・候補なし・キー）が API へ渡り、結果は prize_list の順に並ぶ（名前が引けない unit は
## 「ユニット (ID:u1)」）。確定の印・次のステップの文が出る。閉じても詳細は作り直さず所持ダイヤ・日次の表示が更新済み。
func test_result_in_prize_order_with_marks_and_updated_values() -> void:
	_set_diamond(2000)
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 10)]
	var prizes: Array[GachaPrize] = [
		GachaPrize.new("item", "potion", 2, 3),
		GachaPrize.new("unit", "u1", 1, 5, true),
		GachaPrize.new("item", "potion", 1, 1),
	]
	_api.results = [_success(1850, TrxGacha.new("g1", 2, 1, 1), prizes, GachaNextStep.new(2, 10))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(1)
	assert_str(_api.calls[0]["id"]).is_equal("g1")
	assert_int(_api.calls[0]["count"]).is_equal(1)
	assert_str(_api.calls[0]["candidate"]).is_empty()
	assert_str(_api.calls[0]["key"]).is_not_empty()
	var rows := _node(screen, RESULT_ROWS).get_children()
	assert_int(rows.size()).is_equal(3)
	assert_str((rows[0].get_node("Row/NameLabel") as Label).text).is_equal("ポーション")
	assert_str((rows[1].get_node("Row/NameLabel") as Label).text).is_equal("ユニット (ID:u1)")
	assert_str((rows[0].get_node("Row/AmountLabel") as Label).text).is_equal("×2")
	assert_bool((rows[0].get_node("Row/GuaranteedLabel") as Label).visible).is_false()
	assert_bool((rows[1].get_node("Row/GuaranteedLabel") as Label).visible).is_true()
	assert_str((rows[1].get_node("Row/RarityLabel") as Label).text).is_equal("★★★★★")
	assert_str(_text(screen, RESULT_NEXT)).is_equal("次はステップ 2（10 回）")
	assert_str(_text(screen, DIAMOND)).is_equal("ダイヤ 1850")
	assert_str(_text(screen, DAILY)).is_equal("本日 1 / 10 回")
	await _press(screen, RESULT_CLOSE)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.DETAIL)
	assert_str(_text(screen, DIAMOND)).is_equal("ダイヤ 1850")


## 前提: 結果の next_step が無い（has_next_step が偽）。期待: 「次はステップ」の文は出ない。
func test_result_hides_next_step_when_absent() -> void:
	_set_diamond(2000)
	_api.results = [_success(1850, TrxGacha.new("g1", 1, 1, 1))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_bool((_node(screen, RESULT_NEXT) as Label).visible).is_false()


## 前提: ステップ式で、現在のステップの確定枠が choice（候補 2 件）。操作: 「1 回」→ 候補を選ばずに「キャンセル」→ 「1 回」→
## 候補 b を選ぶ → 「決定」。期待: 押した時点では draw を送らず候補の選択が開く（「決定」は選ぶまで無効）。
## キャンセルでは何も送らない。決定で候補の id が draw に渡り、選択は閉じる。
func test_candidate_selection_is_required_before_draw() -> void:
	_set_diamond(2000)
	_make_step_gacha_with_choice()
	_api.results = [_success(1850, TrxGacha.new("g1", 2, 0, 1))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.CANDIDATE)
	assert_array(_api.calls).is_empty()
	assert_bool(_is_disabled(screen, CAND_DECIDE)).is_true()
	await _press(screen, CAND_CANCEL)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)
	assert_array(_api.calls).is_empty()
	await _press(screen, DRAW1)
	var part: GachaCandidate = _node(screen, CANDIDATE)
	assert_int(part.rows().size()).is_equal(2)
	part.rows()[1].button_pressed = true
	assert_bool(_is_disabled(screen, CAND_DECIDE)).is_false()
	await _press(screen, CAND_DECIDE)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(1)
	assert_str(_api.calls[0]["candidate"]).is_equal("cand_b")
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.RESULT)


## 前提: ステップ式でないガチャ（候補の確定枠なし）。期待: 「1 回」で候補の選択を挟まず、すぐ draw を送る。
func test_no_candidate_selection_when_not_required() -> void:
	_set_diamond(2000)
	_api.results = [_success(1850, TrxGacha.new("g1", 1, 1, 1))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(1)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.RESULT)


## 前提: choice の確定枠はあるが、候補が 0 件（全件無効）。操作: 「1 回」。
## 期待: 選択を開かず、draw も送らず、「候補を表示できません」を出す（選択なしで送ると 19008 になりうるため）。
func test_empty_candidates_blocks_draw_with_notice() -> void:
	_set_diamond(2000)
	_make_step_gacha_with_choice()
	_detail.content_result = GachaMasterRowsResult.of_bonus_contents([])
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)
	assert_array(_api.calls).is_empty()
	assert_str(_text(screen, MESSAGE)).is_equal("候補を表示できません")


## 前提: 通信断（NETWORK）で 1 回目が失敗し、2 回目は成功。操作: 「1 回」→「再試行」。
## 期待: 失敗の文と「再試行」が出て自動では再送しない。再試行は同じ冪等キー（二重に消費しない）。成功したあとの
## 次の「1 回」は別のキー。
func test_retry_after_network_error_reuses_the_same_key() -> void:
	_set_diamond(2000)
	_api.results = [_failure(_network_error()), _success(1850, TrxGacha.new("g1", 1, 1, 1))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(1)
	assert_bool((_node(screen, RETRY) as Button).visible).is_true()
	assert_bool(screen.is_busy()).is_false()
	assert_bool(_is_disabled(screen, DRAW1)).is_false()
	await _press(screen, RETRY)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(2)
	assert_str(_api.calls[1]["key"]).is_equal(_api.calls[0]["key"])
	await _press(screen, RESULT_CLOSE)
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(3)
	assert_str(_api.calls[2]["key"]).is_not_equal(_api.calls[0]["key"])


## 前提: 汎用の BUSINESS（19004 などガチャ固有でない、例 99999）で失敗。操作: 「1 回」→「再試行」。
## 期待: BUSINESS は保存された同じ失敗が返り続けるので、再試行は新しい冪等キー。
func test_retry_after_generic_business_error_uses_a_new_key() -> void:
	_set_diamond(2000)
	_api.results = [_failure(_business(99999)), _success(1850, TrxGacha.new("g1", 1, 1, 1))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_bool((_node(screen, RETRY) as Button).visible).is_true()
	await _press(screen, RETRY)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(2)
	assert_str(_api.calls[1]["key"]).is_not_equal(_api.calls[0]["key"])


## 前提: 結果が開いている最中に通信中になった（_busy）。操作: 「閉じる」・Android の戻る操作。
## 期待: 通信中は閉じない（結果の取りこぼしを防ぐ）。通信が終われば閉じられる。
func test_result_does_not_close_while_busy() -> void:
	_set_diamond(2000)
	_api.results = [_success(1850, TrxGacha.new("g1", 1, 1, 1))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	screen._set_busy(true)
	await _press(screen, RESULT_CLOSE)
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.RESULT)
	assert_array(_router.calls).is_empty()
	screen._set_busy(false)
	await _press(screen, RESULT_CLOSE)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)


## 前提: 引いた結果の景品が 0 件（消費と保持の反映は済んでいる）。期待: 引くボタンは無効のまま（二重消費の防止）、
## 「結果を表示できませんでした」を出す。引き直しの draw は送られない（API は 1 回のまま）。
func test_empty_prize_after_apply_locks_draw_and_does_not_send_again() -> void:
	_set_diamond(2000)
	var applied := DrawGachaResult.new(AppError.new(AppError.Kind.PARSE, "empty prize_list"))
	applied.applied = true
	_api.results = [applied]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(1)
	assert_bool(_is_disabled(screen, DRAW1)).is_true()
	assert_bool(_is_disabled(screen, DRAW10)).is_true()
	assert_str(_text(screen, MESSAGE)).is_equal("結果を表示できませんでした。画面を開き直してください")
