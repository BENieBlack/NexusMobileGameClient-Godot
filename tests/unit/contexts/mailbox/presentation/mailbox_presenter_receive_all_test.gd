## MailboxPresenter（メール画面。client_design.md 1-4・4-2・5・8-1）の単体テスト: 一括受け取り。
## 共通の準備・補助は MailboxPresenterSuite（mailbox_presenter_suite.gd）。
extends MailboxPresenterSuite


## 前提: 通信断で失敗する一括受け取りを、カテゴリ「すべて」・「報酬」・「すべて」の順に実行。
## 期待: カテゴリごとにキーを持つ（すべて と 報酬 は別、「すべて」に戻ると最初と同じ）。
func test_receive_all_keys_are_per_category() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	_api.receive_all_result = ReceiveAllMailResult.new(AppError.new(AppError.Kind.NETWORK))
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	await _press(screen, CONFIRM + "/VBox/ButtonRow/CancelButton")
	(_node(screen, TABS).get_child(6) as Button).pressed.emit()
	await get_tree().process_frame
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	await _press(screen, CONFIRM + "/VBox/ButtonRow/CancelButton")
	(_node(screen, TABS).get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	assert_array(_api.categories).is_equal(["", "reward", ""])
	assert_bool(_api.keys[0] != _api.keys[1]).is_true()
	assert_bool(_api.keys[0] == _api.keys[2]).is_true()


func _all_result(total: int, views: Array[MailContent]) -> ReceiveAllMailResult:
	return ReceiveAllMailResult.new(null, total, views)


## 前提: カテゴリ「すべて」で一括受け取り。期待: 確認の対象は「すべてのカテゴリ」・注意文なし。受け取るで receive_all
## （category なし）→ 結果（件数・合算した添付）→ 閉じると取り直す。やめるなら通信しない。
func test_receive_all_confirm_then_result() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	await _press(screen, RECEIVE_ALL)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	assert_str((_node(screen, CONFIRM + "/VBox/MessageLabel") as Label).text).is_equal(
		"すべてのカテゴリの未受け取りのメールを、\nまとめて受け取ります。"
	)
	assert_bool((_node(screen, CONFIRM + "/VBox/NoteLabel") as Label).visible).is_false()
	await _press(screen, CONFIRM + "/VBox/ButtonRow/CancelButton")
	assert_array(_api.calls).is_equal(["list"])
	_api.receive_all_result = _all_result(
		2,
		[
			FakeMailboxRepositories.content("gold", "gold", 5000),
			FakeMailboxRepositories.content("gold", "gold", 300),
		]
	)
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	assert_array(_api.categories).is_equal([""])
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)
	assert_str((_node(screen, RESULT + "/VBox/SubLabel") as Label).text).is_equal("2 件のメールを受け取りました")
	var rows := _node(screen, RESULT + "/VBox/RowsScroll/RowList").get_children()
	assert_int(rows.size()).is_equal(1)
	assert_str((rows[0].get_node("Row/AmountLabel") as Label).text).is_equal("×5,300")
	await _press(screen, RESULT + "/VBox/CloseButton")
	assert_str(_api.calls[-1]).is_equal("list")


## 前提: タブがカテゴリ「報酬」・優先度「緊急」。期待: 確認は「カテゴリ「報酬」」と、絞り込みが反映されない注意。
## 送るのはカテゴリだけ。
func test_receive_all_confirm_with_category_and_filter_note() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	(_node(screen, TABS).get_child(6) as Button).pressed.emit()
	await get_tree().process_frame
	var priority := _node(screen, PRIORITY) as OptionButton
	priority.select(1)
	priority.item_selected.emit(1)
	await get_tree().process_frame
	await _press(screen, RECEIVE_ALL)
	assert_str((_node(screen, CONFIRM + "/VBox/MessageLabel") as Label).text).is_equal(
		"カテゴリ「報酬」の未受け取りのメールを、\nまとめて受け取ります。"
	)
	assert_str((_node(screen, CONFIRM + "/VBox/NoteLabel") as Label).text).is_equal(
		"優先度・未読・ロックの絞り込みは一括受け取りには反映されません。"
	)
	_api.receive_all_result = _all_result(1, [])
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	assert_array(_api.categories).is_equal(["reward"])
	# 添付が 1 件も無いときは「添付はありません」
	assert_str((_node(screen, RESULT + "/VBox/SubLabel") as Label).text).contains("添付はありません")


## 前提: 一括が 20001（受け取るものが無い）。期待: 「受け取るものがありません」・再試行なし・確認は閉じない（「閉じる」だけ）。
func test_receive_all_nothing_to_receive() -> void:
	_set_list([])
	var screen := await _show()
	_api.receive_all_result = ReceiveAllMailResult.new(_business(20001))
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	assert_str((_node(screen, CONFIRM + "/VBox/ErrorLabel") as Label).text).is_equal("受け取るものがありません")
	assert_bool((_node(screen, CONFIRM + "/VBox/RetryButton") as Button).visible).is_false()
	(
		assert_bool((_node(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton") as Button).visible)
		. is_false()
	)
	assert_str((_node(screen, CONFIRM + "/VBox/ButtonRow/CancelButton") as Button).text).is_equal(
		"閉じる"
	)


## 前提: 一括が通信断 → 再試行。期待: 確認は閉じず、文と再試行。再試行は同じキー。
func test_receive_all_network_error_retry_same_key() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	_api.receive_all_result = ReceiveAllMailResult.new(AppError.new(AppError.Kind.NETWORK))
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	assert_bool((_node(screen, CONFIRM + "/VBox/RetryButton") as Button).visible).is_true()
	_api.receive_all_result = _all_result(1, _gold())
	await _press(screen, CONFIRM + "/VBox/RetryButton")
	assert_int(_api.keys.size()).is_equal(2)
	assert_bool(_api.keys[0] == _api.keys[1]).is_true()
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)


## 前提: 一括の通信中。期待: 確認の暗幕をタップしても閉じない。
func test_confirm_not_closed_while_busy() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	await _press(screen, RECEIVE_ALL)
	_api.hold = true
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	_tap_dim(screen, _mouse_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	_api.release()
	await get_tree().process_frame
