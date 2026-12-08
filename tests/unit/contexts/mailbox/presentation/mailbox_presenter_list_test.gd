## MailboxPresenter（メール画面。client_design.md 1-4・4-2・5・8-1）の単体テスト: 一覧の状態・絞り込み・戻る。
## 共通の準備・補助は MailboxPresenterSuite（mailbox_presenter_suite.gd）。
extends MailboxPresenterSuite


## 前提: 一覧の応答を止める。期待: 初回は「読み込み中…」だけ（行・空・再試行は隠す）、タブ・一括は無効。応答後は行が出る。
func test_initial_loading_then_list() -> void:
	_set_list([_mail(1, "a", true), _mail(2, "b")], {"system": 1}, 1)
	_api.hold = true
	var screen := await _show()
	assert_bool(screen.is_busy()).is_true()
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.LOADING)
	assert_str((_node(screen, STATUS) as Label).text).is_equal("読み込み中…")
	assert_bool((_node(screen, STATUS) as Label).is_visible_in_tree()).is_true()
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()
	assert_bool((_node(screen, RECEIVE_ALL) as Button).disabled).is_true()
	assert_bool((_node(screen, BACK) as Button).disabled).is_false()
	_api.release()
	await get_tree().process_frame
	assert_bool(screen.is_busy()).is_false()
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.LIST)
	assert_int(_rows(screen).size()).is_equal(2)
	assert_bool((_node(screen, RECEIVE_ALL) as Button).disabled).is_false()
	# 開いた最初の list は条件なし
	assert_dict(_api.filters[0].to_body()).is_empty()


## 前提: 未読 4 件（system 1・reward 2・friend 1）。期待: タブに数（0 のカテゴリは付けない）、ヘッダーに「未読 4」。
func test_tabs_show_unread_counts_and_header() -> void:
	_set_list([_mail(1, "a")], {"system": 1, "reward": 2, "friend": 1}, 4)
	var screen := await _show()
	var tabs := _node(screen, TABS).get_children()
	assert_int(tabs.size()).is_equal(8)
	assert_str((tabs[0] as Button).text).is_equal("すべて（4）")
	assert_str((tabs[1] as Button).text).is_equal("システム（1）")
	assert_str((tabs[2] as Button).text).is_equal("戦闘レポート")
	assert_str((tabs[5] as Button).text).is_equal("取引")
	assert_str((tabs[6] as Button).text).is_equal("報酬（2）")
	assert_str((_node(screen, UNREAD) as Label).text).is_equal("未読 4")
	assert_bool((_node(screen, UNREAD) as Label).visible).is_true()


## 前提: 未読 0。期待: 「未読 0」は出さず非表示（仮置き）。
func test_unread_label_hidden_when_zero() -> void:
	_set_list([_mail(1, "a")], {}, 0)
	var screen := await _show()
	assert_bool((_node(screen, UNREAD) as Label).visible).is_false()


## 前提: 0 件・絞り込みなし。期待: 「メールがありません」。解除ボタンは無い。一括受け取りは押せる。
func test_empty_without_filter() -> void:
	_set_list([])
	var screen := await _show()
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.EMPTY)
	assert_str((_node(screen, EMPTY_LABEL) as Label).text).is_equal("メールがありません")
	assert_bool((_node(screen, CLEAR) as Button).visible).is_false()
	assert_bool((_node(screen, RECEIVE_ALL) as Button).disabled).is_false()


## 前提: 絞り込みあり（未読のみ）で 0 件。期待: 「条件に合うメールがありません」と解除ボタン。解除で全部に戻り、条件なしで取り直す。
func test_empty_with_filter_and_clear() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	_set_list([])
	_node(screen, UNREAD_ONLY).emit_signal("toggled", true)
	await get_tree().process_frame
	assert_str((_node(screen, EMPTY_LABEL) as Label).text).is_equal("条件に合うメールがありません")
	assert_bool((_node(screen, CLEAR) as Button).visible).is_true()
	_set_list([_mail(1, "a")])
	await _press(screen, CLEAR)
	assert_dict(_api.filters[-1].to_body()).is_empty()
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.LIST)
	assert_bool((_node(screen, UNREAD_ONLY) as Button).button_pressed).is_false()


## 前提: 一覧の取得が通信断。期待: 行を隠して文＋再試行。再試行で同じ条件の list をやり直し、成功すれば一覧が出る。
func test_list_error_and_retry() -> void:
	_api.list_result = FetchMailListResult.new(AppError.new(AppError.Kind.NETWORK))
	var screen := await _show()
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.ERROR)
	assert_str((_node(screen, STATUS) as Label).text).is_equal("通信できませんでした。電波の良い場所でお試しください")
	assert_bool((_node(screen, RETRY) as Button).visible).is_true()
	assert_bool((_node(screen, ROW_LIST).get_parent() as Control).visible).is_false()
	_set_list([_mail(1, "a")])
	await _press(screen, RETRY)
	assert_int(_api.calls.size()).is_equal(2)
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.LIST)
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()


## 前提: 一覧の取得がセッション切れ。期待: 文を見せ（再試行なし）、待った後にタイトルへ。
func test_session_expired_on_list_goes_to_title() -> void:
	_api.list_result = FetchMailListResult.new(AppError.new(AppError.Kind.SESSION_EXPIRED))
	var screen := await _show()
	assert_str((_node(screen, STATUS) as Label).text).is_equal(
		ErrorMessages.text(AppError.new(AppError.Kind.SESSION_EXPIRED))
	)
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()
	for i in 3:
		await get_tree().process_frame
	assert_array(_router.calls).is_equal(["title"])
	# 待つ間・離れた後は操作を受けない
	await _press(screen, RECEIVE_ALL)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)


# ---------------------------------------------------------------- 絞り込み・_busy


## 前提: タブ・優先度・未読のみ・ロック中のみを操作。期待: そのたびに有効な条件だけで list を取り直す（無効はキーごと無い）。
func test_filters_reload_with_only_active_conditions() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	(_node(screen, TABS).get_child(6) as Button).pressed.emit()
	await get_tree().process_frame
	assert_dict(_api.filters[-1].to_body()).is_equal({"category": "reward"})
	var priority := _node(screen, PRIORITY) as OptionButton
	priority.select(2)
	priority.item_selected.emit(2)
	await get_tree().process_frame
	assert_dict(_api.filters[-1].to_body()).is_equal(
		{"category": "reward", "priority": "important"}
	)
	_node(screen, UNREAD_ONLY).emit_signal("toggled", true)
	await get_tree().process_frame
	_node(screen, LOCKED_ONLY).emit_signal("toggled", true)
	await get_tree().process_frame
	assert_dict(_api.filters[-1].to_body()).is_equal(
		{"category": "reward", "priority": "important", "only_unread": true, "only_locked": true}
	)
	# 「すべて」に戻すとカテゴリのキーが消える
	(_node(screen, TABS).get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(_api.filters[-1].to_body().has("category")).is_false()
	# 選択中のタブを押し直しても取り直さない
	var count := _api.calls.size()
	(_node(screen, TABS).get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	assert_int(_api.calls.size()).is_equal(count)


## 前提: 取り直し中（応答を止める）。期待: 今の行を残して半透明・ヘッダーに「更新中…」・タブ等は無効。
## この間にタブ・トグル・一括・行のタップをしても通信は増えない（同時 1 リクエスト）。
func test_refresh_keeps_rows_and_blocks_input() -> void:
	_set_list([_mail(1, "a", true)], {"system": 1}, 1)
	var screen := await _show()
	_api.hold = true
	(_node(screen, TABS).get_child(1) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(screen.is_busy()).is_true()
	assert_int(_rows(screen).size()).is_equal(1)
	assert_float((_node(screen, ROW_LIST).get_parent() as Control).modulate.a).is_equal_approx(
		0.5, 0.01
	)
	assert_str((_node(screen, UNREAD) as Label).text).is_equal("更新中…")
	assert_bool((_node(screen, RECEIVE_ALL) as Button).disabled).is_true()
	assert_bool((_node(screen, TABS).get_child(2) as Button).disabled).is_true()
	var count := _api.calls.size()
	(_node(screen, TABS).get_child(2) as Button).pressed.emit()
	_node(screen, UNREAD_ONLY).emit_signal("toggled", true)
	await _press(screen, RECEIVE_ALL)
	await _tap_row(screen, 0)
	assert_int(_api.calls.size()).is_equal(count)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	_api.release()
	await get_tree().process_frame
	assert_float((_node(screen, ROW_LIST).get_parent() as Control).modulate.a).is_equal_approx(
		1.0, 0.01
	)
	assert_bool(screen.is_busy()).is_false()


## 前提: 戻るボタン。期待: ホームへ 1 回だけ（連打しても）。通信中でも押せる。
func test_back_goes_home_once() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	_api.hold = true
	(_node(screen, TABS).get_child(1) as Button).pressed.emit()
	await _press(screen, BACK)
	await _press(screen, BACK)
	assert_array(_router.calls).is_equal(["home"])
	_api.release()
