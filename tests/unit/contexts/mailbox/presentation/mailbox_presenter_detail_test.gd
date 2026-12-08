## MailboxPresenter（メール画面。client_design.md 1-4・4-2・5・8-1）の単体テスト: 詳細・既読・ロック。
## 共通の準備・補助は MailboxPresenterSuite（mailbox_presenter_suite.gd）。
extends MailboxPresenterSuite


## 前提: 既読の行をタップ。期待: 詳細が開き（本文・添付）、open は呼ばれない。
func test_tap_read_row_opens_detail_without_open() -> void:
	var mail := _mail(1, "a", false, _gold(1000))
	mail.body = "本文です"
	_set_list([mail])
	var screen := await _show()
	await _tap_row(screen, 0)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	assert_bool((_node(screen, OVERLAY) as Control).visible).is_true()
	assert_str((_node(screen, DETAIL + "/VBox/BodyScroll/BodyLabel") as Label).text).is_equal(
		"本文です"
	)
	assert_bool((_node(screen, DETAIL + "/VBox/ReceiveButton") as Button).visible).is_true()
	assert_array(_api.calls).is_equal(["list"])


## 前提: 未読の行をタップ。期待: 詳細がすぐ開き、裏で open が呼ばれ、成功で行の「●」が消える（行を描き直す）。
func test_tap_unread_row_opens_in_background() -> void:
	_set_list([_mail(1, "a", true)], {"system": 1}, 1)
	var screen := await _show()
	_api.hold = true
	await _tap_row(screen, 0)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	assert_array(_api.calls).is_equal(["list", "open"])
	# open の間は受け取る・ロックを押せない
	assert_bool((_node(screen, DETAIL + "/VBox/BottomRow/LockButton") as Button).disabled).is_true()
	_api.release()
	await get_tree().process_frame
	(
		assert_bool((_rows(screen)[0].get_node("Margin/VBox/TitleRow/UnreadDot") as Label).visible)
		. is_false()
	)
	(
		assert_bool((_node(screen, DETAIL + "/VBox/BottomRow/LockButton") as Button).disabled)
		. is_false()
	)


## 前提: open が通信断。期待: 詳細は開いたまま「既読を記録できませんでした」（再試行なし）。
func test_open_failure_keeps_detail_open() -> void:
	_set_list([_mail(1, "a", true)])
	var screen := await _show()
	_api.open_result = Result.failure(AppError.new(AppError.Kind.NETWORK))
	await _tap_row(screen, 0)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	assert_str((_node(screen, DETAIL + "/VBox/NoticeLabel") as Label).text).is_equal(
		"既読を記録できませんでした"
	)
	assert_bool((_node(screen, DETAIL + "/VBox/RetryButton") as Button).visible).is_false()


## 前提: 詳細を開いて閉じる（既読の書き込みが成功した）。期待: 閉じると list を現在の条件で取り直す。
## 何も書き込んでいないときは取り直さない。
func test_close_reloads_only_when_dirty() -> void:
	_set_list([_mail(1, "a", true), _mail(2, "b", false)])
	var screen := await _show()
	await _tap_row(screen, 1)
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	assert_array(_api.calls).is_equal(["list"])
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	assert_array(_api.calls).is_equal(["list", "open", "list"])
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)


## 前提: 暗幕のタップ。期待: 通信がなければ閉じる。受け取り中（通信中）は閉じない（結果を取りこぼさない）。
func test_dim_tap_closes_only_when_idle() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	await _tap_row(screen, 0)
	_api.hold = true
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	_tap_dim(screen, _mouse_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	_api.release()
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)
	_tap_dim(screen, _mouse_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)


## 前提: 未ロックのメールの詳細。期待: 「ロックする」で lock(true)、成功でボタンが「ロックを解除」・行に「ロック」。
## もう一度押すと lock(false)。通信中は「処理中…」で無効。
func test_lock_toggle() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	await _tap_row(screen, 0)
	var lock := _node(screen, DETAIL + "/VBox/BottomRow/LockButton") as Button
	assert_str(lock.text).is_equal("ロックする")
	_api.hold = true
	lock.pressed.emit()
	await get_tree().process_frame
	assert_str(lock.text).is_equal("処理中…")
	assert_bool(lock.disabled).is_true()
	_api.release()
	await get_tree().process_frame
	assert_array(_api.lock_values).is_equal([true])
	assert_str(lock.text).is_equal("ロックを解除")
	(
		assert_bool((_rows(screen)[0].get_node("Margin/VBox/TitleRow/LockLabel") as Label).visible)
		. is_true()
	)
	lock.pressed.emit()
	await get_tree().process_frame
	assert_array(_api.lock_values).is_equal([true, false])
	assert_str(lock.text).is_equal("ロックする")


## 前提: ロックが 20004（削除済み）。期待: 「このメールは削除されています」・再試行なし。閉じると取り直す。
func test_lock_deleted_error() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	_api.lock_result = Result.failure(_business(20004))
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/BottomRow/LockButton")
	assert_str((_node(screen, DETAIL + "/VBox/NoticeLabel") as Label).text).is_equal(
		"このメールは削除されています"
	)
	assert_bool((_node(screen, DETAIL + "/VBox/RetryButton") as Button).visible).is_false()
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	assert_str(_api.calls[-1]).is_equal("list")


## 前提: 通信断で失敗するロック。期待: 冪等キーはメールごとに別で、同じメール・同じ値のやり直しでは同じキー。
## （スロットは「メールと値ごと」。値の違いは lock(true) と lock(false) が別スロットになること。キーの値は出さず
## 同じか別かだけ比べる）
func test_lock_keys_are_per_mail_and_value() -> void:
	_set_list([_mail(1, "a"), _mail(2, "b")])
	var screen := await _show()
	_api.lock_result = Result.failure(AppError.new(AppError.Kind.NETWORK))
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/BottomRow/LockButton")
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	await _tap_row(screen, 1)
	await _press(screen, DETAIL + "/VBox/BottomRow/LockButton")
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/BottomRow/LockButton")
	assert_int(_api.keys.size()).is_equal(3)
	assert_bool(_api.keys[0] != _api.keys[1]).is_true()
	assert_bool(_api.keys[0] == _api.keys[2]).is_true()
