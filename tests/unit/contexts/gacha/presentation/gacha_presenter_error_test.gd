## GachaPresenter（gacha client_design.md 4-4・4-5・1-1）の単体テスト: エラーの分類・一覧からの除外・所持の表示し直し・
## 候補の選択の開き直し・1700 の再ログイン・セッション切れ。共通の準備・補助は GachaPresenterSuite。
extends GachaPresenterSuite

const CAND_NOTICE := CANDIDATE + "/VBox/NoticeLabel"
## セッション切れの文を見せる間（タイトルへ行く前）を観察するための秒数
const NOTICE_SEC := 1.0


## 前提: g1・g2 を保持。draw が 19003（開催期間外）。操作: g1 の「1 回」。
## 期待: 文「このガチャは開催期間外です」。g1 は保持から外れて一覧に出ない（g2 は残る）。login はしない。
## 再試行は出ない。19001・19002 も同じ。
func test_out_of_period_removes_gacha_from_list() -> void:
	for code in [19001, 19002, 19003]:
		_mst.rows = [FakeGachaRepositories.mst_gacha("g1"), FakeGachaRepositories.mst_gacha("g2")]
		_state.replace_all([TrxGacha.new("g1"), TrxGacha.new("g2")], "")
		_set_diamond(2000)
		_api.results = [_failure(_business(code))]
		var screen := await _show()
		_rows(screen)[0].pressed.emit()
		await get_tree().process_frame
		await _press(screen, DRAW1)
		await get_tree().process_frame
		assert_object(_state.find("g1")).is_null()
		assert_object(_state.find("g2")).is_not_null()
		assert_int(screen.current_view()).is_equal(GachaPresenter.View.LIST)
		assert_int(_rows(screen).size()).is_equal(1)
		assert_str((_rows(screen)[0] as GachaRow).mst_gacha_id).is_equal("g2")
		assert_bool((_node(screen, RETRY) as Button).visible).is_false()
		assert_array(_login.keys).is_empty()
		assert_bool(screen.is_busy()).is_false()
		assert_str(_text(screen, MESSAGE)).is_not_empty()


## 前提: draw が 19003。期待: 文は「このガチャは開催期間外です」で、再試行は出ない。
func test_out_of_period_message_text() -> void:
	_set_diamond(2000)
	_api.results = [_failure(_business(19003))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_str(_text(screen, MESSAGE)).is_equal("このガチャは開催期間外です")


## 前提: 上限なしで所持 2000（引ける）と思っているが、サーバーは 19004（日次の上限）。操作: 「1 回」。
## 期待: 文「本日の上限に達しています」。再試行は出ない。画面は操作できる状態に戻り（通信中でない）、詳細に留まる。
func test_daily_limit_error_keeps_detail_without_retry() -> void:
	_set_diamond(2000)
	_api.results = [_failure(_business(19004))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_str(_text(screen, MESSAGE)).is_equal("本日の上限に達しています")
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()
	assert_bool(screen.is_busy()).is_false()
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.DETAIL)
	assert_bool(_is_disabled(screen, DRAW1)).is_false()


## 前提: 保持の所持ダイヤは 2000。draw が 1902（ダイヤ不足）・1901（アイテム不足）。
## 期待: 文はそれぞれ「ダイヤが足りません」「アイテムが足りません」。所持の表示は保持のまま（取り直さない）。再試行なし。
func test_shortage_errors_redraw_with_held_values() -> void:
	for pair in [[1902, "ダイヤが足りません"], [1901, "アイテムが足りません"]]:
		_set_diamond(2000)
		_api.results = [_failure(_business(pair[0]))]
		var screen := await _show_detail()
		await _press(screen, DRAW1)
		await get_tree().process_frame
		assert_str(_text(screen, MESSAGE)).is_equal(pair[1])
		assert_str(_text(screen, DIAMOND)).is_equal("ダイヤ 2000")
		assert_bool((_node(screen, RETRY) as Button).visible).is_false()
		assert_bool(screen.is_busy()).is_false()


## 前提: ステップ式で choice の確定枠。サーバーが 19008（候補が必要）。ここでは、選択なしで送れる状態を作るため
## 候補の判定を一度「要らない」にして draw し、19008 が来る。期待: 候補の選択が開く（候補はマスターから）。
## 候補が 0 件なら選択は開かず「候補を表示できません」。
func test_candidate_required_error_opens_selection() -> void:
	_set_diamond(2000)
	_make_step_gacha_with_choice()
	_api.results = [_failure(_business(19008))]
	var screen := await _show_detail()
	screen._begin_draw("")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(1)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.CANDIDATE)
	assert_bool(screen.is_busy()).is_false()
	_detail.content_result = GachaMasterRowsResult.of_bonus_contents([])
	await _press(screen, CANDIDATE + "/VBox/ButtonRow/CancelButton")
	screen._begin_draw("")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)
	assert_str(_text(screen, MESSAGE)).is_equal("候補を表示できません")


## 前提: 選択の行が無いガチャ（ローカルで選択を組み立てられない）で、サーバーが 19008 を返す。
## 期待: 選択を促さず、「候補を表示できません」を出す。選択の部品は開かない（1-7）。
func test_candidate_required_without_local_choice_shows_unavailable_not_selection() -> void:
	_set_diamond(2000)
	_make_step_gacha_with_choice()
	_detail.bonus_result = GachaMasterRowsResult.of_step_bonuses([])
	_api.results = [_failure(_business(19008))]
	var screen := await _show_detail()
	screen._begin_draw("")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)
	assert_bool(screen.is_busy()).is_false()
	assert_str(_text(screen, MESSAGE)).is_equal("候補を表示できません")


## 前提: 候補を選んで draw したら 19007（無効な候補）。期待: 候補の選択が開き直り（選択は空・「決定」無効）、
## 選び直しを求める文が見出しの下に出る。次に決定したときの draw は別の冪等キー（BUSINESS の後）。
func test_invalid_candidate_reopens_selection_with_notice() -> void:
	_set_diamond(2000)
	_make_step_gacha_with_choice()
	_api.results = [_failure(_business(19007)), _success(1850, TrxGacha.new("g1", 2, 0, 1))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	var part: GachaCandidate = _node(screen, CANDIDATE)
	part.rows()[0].button_pressed = true
	await _press(screen, CANDIDATE + "/VBox/ButtonRow/DecideButton")
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.CANDIDATE)
	assert_str(_text(screen, CAND_NOTICE)).contains("選び直してください")
	assert_str(part.selected_id()).is_empty()
	assert_bool(_is_disabled(screen, CANDIDATE + "/VBox/ButtonRow/DecideButton")).is_true()
	part.rows()[1].button_pressed = true
	await _press(screen, CANDIDATE + "/VBox/ButtonRow/DecideButton")
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(2)
	assert_str(_api.calls[1]["candidate"]).is_equal("cand_b")
	assert_str(_api.calls[1]["key"]).is_not_equal(_api.calls[0]["key"])


## 前提: 日次 9 / 10 で保持。draw が 1700（日跨ぎ）。login は成功し、保持の置き換え（日次 0・g2 が増える）を模す。操作: 「1 回」。
## 期待: login を 1 回だけ（draw と別の冪等キー）呼び、画面は一覧に戻らず詳細のまま「本日 0 / 10 回」に更新される。
## 引き直しは自動でしない（draw は 1 回のまま）。タイトルへは戻らない。続けて「1 回」を押し直すと新しいキーで成功する。
func test_day_changed_relogs_in_on_same_screen_without_auto_redraw() -> void:
	_set_diamond(2000)
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 10)]
	_state.replace_all([TrxGacha.new("g1", 1, 9)], "")
	_api.results = [_failure(_business(1700)), _success(1850, TrxGacha.new("g1", 1, 1, 1))]
	_login.on_success = func() -> void: _state.replace_all([TrxGacha.new("g1", 1, 0)], "")
	var screen := await _show_detail()
	assert_str(_text(screen, DAILY)).is_equal("本日 9 / 10 回")
	await _press(screen, DRAW1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_login.keys.size()).is_equal(1)
	assert_str(_login.keys[0]).is_not_equal(_api.calls[0]["key"])
	assert_int(_api.calls.size()).is_equal(1)
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.DETAIL)
	assert_str(_text(screen, DAILY)).is_equal("本日 0 / 10 回")
	assert_bool(_is_disabled(screen, DRAW1)).is_false()
	assert_array(_router.calls).is_empty()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(2)
	assert_str(_api.calls[1]["key"]).is_not_equal(_api.calls[0]["key"])


## 前提: 再ログインを止める。操作: 1700 の draw。期待: 再ログインの通信中は全操作が無効（「通信中…」）で、日付が変わった旨の文が出る。
func test_day_changed_relogin_is_busy_with_notice() -> void:
	_set_diamond(2000)
	_api.results = [_failure(_business(1700))]
	_login.hold = true
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_bool(screen.is_busy()).is_true()
	assert_bool(_is_disabled(screen, DRAW1)).is_true()
	assert_bool(_is_disabled(screen, BACK)).is_true()
	assert_str(_text(screen, MESSAGE)).is_equal("日付が変わりました。情報を更新しています")
	_login.release()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(screen.is_busy()).is_false()


## 前提: 再ログインの直後の draw がもう一度 1700。期待: 再ログインを重ねず（login は 1 回のまま）、
## 「しばらくしてからもう一度お試しください」を出す。
func test_second_day_changed_after_relogin_does_not_loop() -> void:
	_set_diamond(2000)
	_api.results = [_failure(_business(1700))]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_login.keys.size()).is_equal(1)
	await _press(screen, DRAW1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_login.keys.size()).is_equal(1)
	assert_str(_text(screen, MESSAGE)).is_equal("しばらくしてからもう一度お試しください")


## 前提: 1700 → 再ログインが成功 → 再ログイン後の draw が通信断で失敗 → もう一度 1700。
## 期待: 印は draw の成功まで残るので、再ログインを重ねず（login は 1 回のまま）案内だけ出す。
func test_relogin_flag_survives_failed_draw_until_a_draw_succeeds() -> void:
	_set_diamond(2000)
	_api.results = [
		_failure(_business(1700)), _failure(_network_error()), _failure(_business(1700))
	]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_login.keys.size()).is_equal(1)
	await _press(screen, DRAW1)
	await get_tree().process_frame
	await get_tree().process_frame
	await _press(screen, DRAW1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_login.keys.size()).is_equal(1)
	assert_str(_text(screen, MESSAGE)).is_equal("しばらくしてからもう一度お試しください")


## 前提: 再ログインが通信断で失敗し、次に BUSINESS 失敗。操作: 1700 の draw →「再試行」→「再試行」。
## 期待: 通信断の後の再試行は同じ login のキー、BUSINESS の後の再試行は新しいキー（can_reuse）。draw は再送しない。
func test_relogin_failure_retry_follows_key_reuse_rule() -> void:
	_set_diamond(2000)
	_api.results = [_failure(_business(1700))]
	_login.results = [
		Result.failure(_network_error()), Result.failure(_business(99999)), Result.success()
	]
	var screen := await _show_detail()
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_bool((_node(screen, RETRY) as Button).visible).is_true()
	await _press(screen, RETRY)
	await get_tree().process_frame
	assert_str(_login.keys[1]).is_equal(_login.keys[0])
	await _press(screen, RETRY)
	await get_tree().process_frame
	assert_str(_login.keys[2]).is_not_equal(_login.keys[1])
	assert_int(_api.calls.size()).is_equal(1)


func _network_error() -> AppError:
	return AppError.new(AppError.Kind.NETWORK)


## 前提: 結果が開いている。操作: セッション切れ（draw が SESSION_EXPIRED）。
## 期待: 文を見せる間はタイトルへ行かず、操作を受けない。待ったあとにタイトルへ 1 回だけ遷移する。
func test_session_expired_shows_notice_then_goes_to_title_once() -> void:
	_set_diamond(2000)
	_api.results = [_failure(AppError.new(AppError.Kind.SESSION_EXPIRED))]
	var screen := await _show_detail()
	screen.session_notice_sec = NOTICE_SEC
	await _press(screen, DRAW1)
	await get_tree().process_frame
	assert_str(_text(screen, STATUS)).is_equal(
		ErrorMessages.text(AppError.new(AppError.Kind.SESSION_EXPIRED))
	)
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()
	assert_array(_router.calls).is_empty()
	await _press(screen, BACK)
	await await_millis(int(NOTICE_SEC * 1000) + 300)
	assert_array(_router.calls).is_equal(["title"])


## 前提: 排出率の部品が開いている。操作: セッション切れの処理（_expire_to_title）。
## 期待: 重ねた部品を先に閉じてから文を出す（部品が見えたまま遷移しない）。
func test_session_expired_closes_overlay_first() -> void:
	var screen := await _show_detail()
	await _press(screen, RATES_BUTTON)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.RATES)
	await screen._expire_to_title(AppError.new(AppError.Kind.SESSION_EXPIRED))
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)
	assert_bool((_node(screen, OVERLAY) as Control).visible).is_false()
	assert_bool((_node(screen, STATUS) as Label).is_visible_in_tree()).is_true()
	assert_array(_router.calls).is_equal(["title"])
