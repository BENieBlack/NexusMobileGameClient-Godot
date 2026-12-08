## MailboxPresenter（メール画面。client_design.md 1-4・4-2・5・8-1）の単体テスト: 受け取り（単体）。
## 共通の準備・補助は MailboxPresenterSuite（mailbox_presenter_suite.gd）。
extends MailboxPresenterSuite


## 前提: 未読で添付のあるメール。期待: 「受け取る」で open → receive の順。結果が出て（数量どおり）、閉じると list を取り直す。
## 行は「受け取り済み」「既読」に即時反映される。
func test_receive_unread_mail_open_then_receive_then_reload() -> void:
	var mail := _mail(1, "a", true, _gold(5000))
	_set_list([mail], {"system": 1}, 1)
	var screen := await _show()
	_api.receive_result = ReceiveMailResult.new(
		null, [FakeMailboxRepositories.content("gold", "gold", 5000)]
	)
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	# 行をタップした時点で裏の open が済み（既読になる）、受け取りは receive だけ
	assert_array(_api.calls).is_equal(["list", "open", "receive"])
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)
	var rows := _node(screen, RESULT + "/VBox/RowsScroll/RowList").get_children()
	assert_int(rows.size()).is_equal(1)
	assert_str((rows[0].get_node("Row/NameLabel") as Label).text).is_equal("ゴールド")
	assert_str((rows[0].get_node("Row/AmountLabel") as Label).text).is_equal("×5,000")
	assert_str(screen.last_action["received"]).is_equal("gold:gold:5000")
	(
		assert_str((_rows(screen)[0].get_node("Margin/VBox/BottomRow/StatusLabel") as Label).text)
		. is_equal("受け取り済み")
	)
	await _press(screen, RESULT + "/VBox/CloseButton")
	assert_str(_api.calls[-1]).is_equal("list")
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)


## 前提: 受け取り済み・添付なし・custom を含むメール。期待: 受け取り済みは「受け取り済みです」で押せない。
## 添付なしは「添付はありません」でボタンなし。custom は無効にして理由を出す。
func test_unreceivable_mails_show_reason() -> void:
	var received := _mail(1, "a", false, _gold())
	received.is_received = true
	var empty := _mail(2, "b")
	var custom_contents: Array[MailContent] = [FakeMailboxRepositories.content("custom", "x", 1)]
	var custom := _mail(3, "c", false, custom_contents)
	_set_list([received, empty, custom])
	var screen := await _show()
	await _tap_row(screen, 0)
	assert_bool((_node(screen, DETAIL + "/VBox/ReceiveButton") as Button).visible).is_false()
	assert_str((_node(screen, DETAIL + "/VBox/NoticeLabel") as Label).text).is_equal("受け取り済みです")
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	await _tap_row(screen, 1)
	assert_bool((_node(screen, DETAIL + "/VBox/ReceiveButton") as Button).visible).is_false()
	assert_bool(_node(screen, DETAIL + "/VBox/AttachList").get_child(0) is Label).is_true()
	assert_str((_node(screen, DETAIL + "/VBox/AttachList").get_child(0) as Label).text).is_equal(
		"添付はありません"
	)
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	await _tap_row(screen, 2)
	var button := _node(screen, DETAIL + "/VBox/ReceiveButton") as Button
	assert_bool(button.visible).is_true()
	assert_bool(button.disabled).is_true()
	assert_str((_node(screen, DETAIL + "/VBox/NoticeLabel") as Label).text).is_equal(
		"このメールの添付はアプリでは受け取れません"
	)


## 前提: 受け取りが 20002・20005・20001（メール固有の 4 つのうち）。期待: 文を詳細の下部に出し、再試行も受け取るボタンも出さない。
## 閉じると一覧を取り直す（書き込みが失敗でも、サーバーの状態に揃える）。
func test_receive_final_errors_show_text_without_retry() -> void:
	var expected := {20002: "すでに受け取り済みです", 20005: "期限が切れています", 20001: "メールが見つかりません"}
	for code in expected:
		_api = FakeMailboxRepositories.GatedMailbox.new()
		_set_list([_mail(1, "a", false, _gold())])
		var screen := await _show()
		_api.receive_result = ReceiveMailResult.new(_business(code))
		await _tap_row(screen, 0)
		await _press(screen, DETAIL + "/VBox/ReceiveButton")
		assert_str((_node(screen, DETAIL + "/VBox/NoticeLabel") as Label).text).is_equal(
			expected[code]
		)
		assert_bool((_node(screen, DETAIL + "/VBox/RetryButton") as Button).visible).is_false()
		assert_bool((_node(screen, DETAIL + "/VBox/ReceiveButton") as Button).visible).is_false()
		await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
		assert_str(_api.calls[-1]).is_equal("list")
		screen.queue_free()
		await get_tree().process_frame


## 前提: 受け取りが通信断 → 再試行。期待: 再試行を出し、同じ冪等キーで再送する（二重付与しない）。成功のあと別のメールを
## 受け取るときは別のキー。キーの値は比べるだけで出さない。
func test_receive_retry_reuses_key_after_network_error() -> void:
	_set_list([_mail(1, "a", false, _gold()), _mail(2, "b", false, _gold())])
	var screen := await _show()
	_api.receive_result = ReceiveMailResult.new(AppError.new(AppError.Kind.NETWORK))
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	assert_bool((_node(screen, DETAIL + "/VBox/RetryButton") as Button).visible).is_true()
	assert_str((_node(screen, DETAIL + "/VBox/NoticeLabel") as Label).text).is_equal(
		"通信できませんでした。電波の良い場所でお試しください"
	)
	_api.receive_result = ReceiveMailResult.new(null, _gold())
	await _press(screen, DETAIL + "/VBox/RetryButton")
	assert_int(_api.keys.size()).is_equal(2)
	assert_bool(_api.keys[0] == _api.keys[1]).is_true()
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)
	await _press(screen, RESULT + "/VBox/CloseButton")
	await _tap_row(screen, 1)
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	assert_int(_api.keys.size()).is_equal(3)
	assert_bool(_api.keys[2] != _api.keys[1]).is_true()


## 前提: 受け取りが BUSINESS（メール固有でない 29999）→ 再試行。期待: 再試行を出し、キーは作り直す（同じキーでは保存済みの
## エラーが返り続けるため）。
func test_receive_retry_renews_key_after_business_error() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	_api.receive_result = ReceiveMailResult.new(_business(29999))
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	assert_bool((_node(screen, DETAIL + "/VBox/RetryButton") as Button).visible).is_true()
	await _press(screen, DETAIL + "/VBox/RetryButton")
	assert_int(_api.keys.size()).is_equal(2)
	assert_bool(_api.keys[0] != _api.keys[1]).is_true()


## 前提: 未読のメールで、詳細を開いた直後の open は通信断、「受け取る」の open は成功し、receive が通信断。
## 期待: 再試行で open と receive を送り直す。open は同じキー（保存済みの成功が返るだけ）、receive も同じキー。
func test_receive_failure_after_open_resends_open_with_same_key() -> void:
	_set_list([_mail(1, "a", true, _gold())])
	var screen := await _show()
	_api.open_result = Result.failure(AppError.new(AppError.Kind.NETWORK))
	await _tap_row(screen, 0)
	_api.open_result = Result.success()
	_api.receive_result = ReceiveMailResult.new(AppError.new(AppError.Kind.NETWORK))
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	_api.receive_result = ReceiveMailResult.new(null, _gold())
	await _press(screen, DETAIL + "/VBox/RetryButton")
	# keys: open（詳細の裏・失敗）, open, receive（失敗）, open, receive（成功）
	assert_int(_api.keys.size()).is_equal(5)
	assert_bool(_api.keys[0] == _api.keys[1] and _api.keys[1] == _api.keys[3]).is_true()
	assert_bool(_api.keys[2] == _api.keys[4]).is_true()
	assert_bool(_api.keys[0] != _api.keys[2]).is_true()


## 前提: 未読のメールで、受け取りの前の open が失敗。期待: receive に進まない。文を出して再試行を出す。
func test_receive_open_failure_does_not_call_receive() -> void:
	_set_list([_mail(1, "a", true, _gold())])
	var screen := await _show()
	_api.open_result = Result.failure(AppError.new(AppError.Kind.NETWORK))
	await _tap_row(screen, 0)
	_api.calls.clear()
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	assert_array(_api.calls).is_equal(["open"])
	assert_bool((_node(screen, DETAIL + "/VBox/RetryButton") as Button).visible).is_true()
