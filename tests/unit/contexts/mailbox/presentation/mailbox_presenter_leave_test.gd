## MailboxPresenter（メール画面。client_design.md 1-4・4-2・5・8-1）の単体テスト: 画面を離れたあとの応答。
## 共通の準備・補助は MailboxPresenterSuite（mailbox_presenter_suite.gd）。
extends MailboxPresenterSuite


## 前提: 一覧の応答を待っている間に画面が解放される。期待: 応答が来ても落ちない（ツリーの外なら何も触らない）。
func test_response_after_leaving_is_safe() -> void:
	_set_list([_mail(1, "a")])
	_api.hold = true
	var screen := await _show()
	screen.queue_free()
	await get_tree().process_frame
	_api.release()
	await get_tree().process_frame
	assert_bool(is_instance_valid(screen)).is_false()


## 前提: 既読の記録（open）の応答を待っている間に画面が解放される。期待: 応答が来ても落ちない（flow は解放済みの画面を触らない）。
func test_open_response_after_free_is_safe() -> void:
	_set_list([_mail(1, "a", true)])
	var screen := await _show()
	_api.hold = true
	await _tap_row(screen, 0)
	screen.queue_free()
	await get_tree().process_frame
	_api.release()
	await get_tree().process_frame
	assert_bool(is_instance_valid(screen)).is_false()


## 前提: 受け取りの応答を待っている間に画面が解放される。期待: 応答が来ても落ちない。
func test_receive_response_after_free_is_safe() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	await _tap_row(screen, 0)
	_api.hold = true
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	screen.queue_free()
	await get_tree().process_frame
	_api.release()
	await get_tree().process_frame
	assert_bool(is_instance_valid(screen)).is_false()


## 前提: ロックの応答を待っている間に画面が解放される。期待: 応答が来ても落ちない。
func test_lock_response_after_free_is_safe() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	await _tap_row(screen, 0)
	_api.hold = true
	await _press(screen, DETAIL + "/VBox/BottomRow/LockButton")
	screen.queue_free()
	await get_tree().process_frame
	_api.release()
	await get_tree().process_frame
	assert_bool(is_instance_valid(screen)).is_false()


## 前提: 一括受け取りの応答を待っている間に画面が解放される。期待: 応答が来ても落ちない。
func test_receive_all_response_after_free_is_safe() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	await _press(screen, RECEIVE_ALL)
	_api.hold = true
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	screen.queue_free()
	await get_tree().process_frame
	_api.release()
	await get_tree().process_frame
	assert_bool(is_instance_valid(screen)).is_false()


## 前提: 受け取りの応答を待っている間に、画面がツリーから外れる（解放はされない）。
## 期待: 落ちず、画面は触られないが、last_action には結果が記録される（MailboxActions の記録は画面の有無によらない）。
func test_receive_response_after_remove_child_records_last_action() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	await _tap_row(screen, 0)
	_api.hold = true
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	remove_child(screen)
	_api.release()
	await get_tree().process_frame
	assert_str(screen.last_action["kind"]).is_equal("receive")
	assert_bool(screen.last_action["ok"]).is_true()


## 前提: 書き込みの後の last_action。期待: 録画ドライバーと同じく presenter.last_action = {} で空に戻せる。
func test_last_action_can_be_reset() -> void:
	_set_list([_mail(1, "a", true)])
	var screen := await _show()
	await _tap_row(screen, 0)
	assert_str(screen.last_action["kind"]).is_equal("open")
	screen.last_action = {}
	assert_bool(screen.last_action.is_empty()).is_true()
