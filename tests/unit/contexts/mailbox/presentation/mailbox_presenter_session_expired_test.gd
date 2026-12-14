## MailboxPresenter（メール画面。client_design.md 1-4・1-8・7-3 のケース L・8-1）の単体テスト: SESSION_EXPIRED。
## 重ねた部品（詳細・一括の確認）が開いていれば先に閉じ、一覧の領域に文（再試行なし）を出し、2 秒後にタイトルへ。
## 遷移中は操作を受けない。閉じたあとの取り直しは走らない。SESSION_EXPIRED 以外の失敗は従来どおり部品の中に出す。
## 共通の準備・補助は MailboxPresenterSuite（mailbox_presenter_suite.gd）。
extends MailboxPresenterSuite

const DETAIL_NOTICE := DETAIL + "/VBox/NoticeLabel"
const CONFIRM_ERROR := CONFIRM + "/VBox/ErrorLabel"
const RECEIVE_BUTTON := DETAIL + "/VBox/ReceiveButton"
const LOCK_BUTTON := DETAIL + "/VBox/BottomRow/LockButton"
const CONFIRM_BUTTON := CONFIRM + "/VBox/ButtonRow/ConfirmButton"
## 文を見せている間（遷移の前）を観察するための待ち秒数。タイマー切れの前後を実時間で分ける
const NOTICE_SEC := 1.0

## セッション切れの文言。ロケールを固定した後（before_test）で作る（メンバ初期化では OS のロケールで翻訳されてしまう）
var _expired_text: String = ""


func before_test() -> void:
	super.before_test()
	_expired_text = ErrorMessages.text(AppError.new(AppError.Kind.SESSION_EXPIRED))


func _expired() -> AppError:
	return AppError.new(AppError.Kind.SESSION_EXPIRED)


## 文を見せる間が観察できるよう、待ち秒数を伸ばした画面を出す。
func _show_slow() -> MailboxPresenter:
	var screen := await _show()
	screen.session_notice_sec = NOTICE_SEC
	return screen


## 失敗の直後の共通の期待: 部品が閉じ、一覧の領域に文が出て、再試行が無く、まだタイトルへは行かない（待っている間）。
## 取り直し（list）は最初の 1 回だけ。
func _assert_closed_with_notice(screen: MailboxPresenter) -> void:
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	for path in [DETAIL, CONFIRM, RESULT]:
		assert_bool((_node(screen, path) as Control).visible).is_false()
	assert_bool((_node(screen, OVERLAY) as Control).visible).is_false()
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.ERROR)
	assert_str((_node(screen, STATUS) as Label).text).is_equal(_expired_text)
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()
	assert_array(_router.calls).is_empty()
	assert_int(_api.calls.count("list")).is_equal(1)


## 待った後にタイトルへ 1 回だけ遷移し、遷移中は行・一括・戻る・暗幕を受けない。
func _assert_leaves_and_blocks(screen: MailboxPresenter) -> void:
	# 待つ間も操作を受けない（is_leaving が立っている）
	await _press(screen, RECEIVE_ALL)
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	screen._on_row_pressed(1)
	_tap_dim(screen, _mouse_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_array(_router.calls).is_empty()
	await await_millis(int(NOTICE_SEC * 1000) + 300)
	assert_array(_router.calls).is_equal(["title"])
	await _press(screen, RECEIVE_ALL)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_int(_api.calls.count("list")).is_equal(1)


## 前提: 未読のメールを開き、既読の記録（open）が SESSION_EXPIRED。
## 期待: 詳細が閉じ、「既読を記録できませんでした」は出ず、一覧の領域に文。取り直しなし、2 秒後にタイトルへ。
func test_open_session_expired_closes_detail_and_shows_list_notice() -> void:
	_set_list([_mail(1, "a", true)])
	_api.open_result = Result.failure(_expired())
	var screen := await _show_slow()
	await _tap_row(screen, 0)
	await get_tree().process_frame
	_assert_closed_with_notice(screen)
	assert_str((_node(screen, DETAIL_NOTICE) as Label).text).is_not_equal(MailboxText.open_failed())
	await _assert_leaves_and_blocks(screen)


## 前提: 既読の記録の最中に詳細が閉じられ（通信中は既読の間だけ閉じられる）、そのあと応答が SESSION_EXPIRED。
## 期待: 開いている部品が無いので閉じる手順は無く、文だけ。取り直しなし、タイトルへ。
func test_open_session_expired_without_overlay_shows_notice_only() -> void:
	_set_list([_mail(1, "a", true)])
	_api.open_result = Result.failure(_expired())
	var screen := await _show_slow()
	_api.hold = true
	await _tap_row(screen, 0)
	screen._flow.request_close()
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	_api.release()
	await get_tree().process_frame
	_assert_closed_with_notice(screen)
	await _assert_leaves_and_blocks(screen)


## 前提: 受け取りが SESSION_EXPIRED（未読のメール。open は成功して _dirty になる）。
## 期待: 詳細が閉じて一覧に文。閉じたあとに取り直し（list）は走らない。詳細の片づけ（_detail_mail）は行う。
func test_receive_session_expired_closes_detail_without_reload() -> void:
	_set_list([_mail(1, "a", true, _gold())])
	_api.receive_result = ReceiveMailResult.new(_expired())
	var screen := await _show_slow()
	await _tap_row(screen, 0)
	await _press(screen, RECEIVE_BUTTON)
	await get_tree().process_frame
	_assert_closed_with_notice(screen)
	assert_object(screen._flow._detail_mail).is_null()
	await _assert_leaves_and_blocks(screen)


## 前提: ロックが SESSION_EXPIRED。期待: 詳細が閉じて一覧に文（詳細の中に文は出ない）。再試行なし・取り直しなし。
func test_lock_session_expired_closes_detail() -> void:
	_set_list([_mail(1, "a")])
	_api.lock_result = Result.failure(_expired())
	var screen := await _show_slow()
	await _tap_row(screen, 0)
	await _press(screen, LOCK_BUTTON)
	await get_tree().process_frame
	_assert_closed_with_notice(screen)
	assert_str((_node(screen, DETAIL_NOTICE) as Label).text).is_not_equal(_expired_text)
	await _assert_leaves_and_blocks(screen)


## 前提: 一括受け取りの確認を開き、受け取りが SESSION_EXPIRED。
## 期待: 確認が閉じ（確認の中に文は出ない）、一覧に文。再試行なし・取り直しなし・タイトルへ。
func test_receive_all_session_expired_closes_confirm() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	_api.receive_all_result = ReceiveAllMailResult.new(_expired())
	var screen := await _show_slow()
	await _press(screen, RECEIVE_ALL)
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	await _press(screen, CONFIRM_BUTTON)
	await get_tree().process_frame
	_assert_closed_with_notice(screen)
	assert_str((_node(screen, CONFIRM_ERROR) as Label).text).is_not_equal(_expired_text)
	await _assert_leaves_and_blocks(screen)


## 前提: SESSION_EXPIRED 以外（通信断）の失敗。期待: 従来どおり部品の中に文と再試行が出て、部品は開いたまま・タイトルへは行かない。
func test_other_errors_stay_inside_overlay() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	_api.receive_result = ReceiveMailResult.new(AppError.new(AppError.Kind.NETWORK))
	_api.receive_all_result = ReceiveAllMailResult.new(AppError.new(AppError.Kind.NETWORK))
	var screen := await _show()
	await _tap_row(screen, 0)
	await _press(screen, RECEIVE_BUTTON)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	assert_str((_node(screen, DETAIL_NOTICE) as Label).text).is_not_empty()
	await _press(screen, DETAIL + "/VBox/BottomRow/CloseButton")
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM_BUTTON)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	assert_str((_node(screen, CONFIRM_ERROR) as Label).text).is_not_empty()
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.LIST)
	await get_tree().process_frame
	assert_array(_router.calls).is_empty()


## 前提: SESSION_EXPIRED が二重に届く（遷移中にもう一度）。期待: タイマーは 1 つで、goto_title は 1 回だけ。
func test_double_session_expired_goes_to_title_once() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show_slow()
	screen._expire_to_title(_expired())
	screen._expire_to_title(_expired())
	await await_millis(int(NOTICE_SEC * 1000) + 300)
	assert_array(_router.calls).is_equal(["title"])


## 前提: 一覧の取り直し中（refreshing。部品は開いていない）に list が SESSION_EXPIRED。
## 期待: 文だけが一覧の領域に出て（再試行なし）、タイトルへ 1 回だけ遷移する。
func test_session_expired_while_refreshing_shows_notice_and_goes_to_title() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show_slow()
	_api.list_result = FetchMailListResult.new(_expired())
	_api.hold = true
	(_node(screen, TABS).get_child(6) as Button).pressed.emit()
	await get_tree().process_frame
	_api.release()
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_int(screen.current_view()).is_equal(MailboxPresenter.View.ERROR)
	assert_str((_node(screen, STATUS) as Label).text).is_equal(_expired_text)
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()
	assert_array(_router.calls).is_empty()
	await await_millis(int(NOTICE_SEC * 1000) + 300)
	assert_array(_router.calls).is_equal(["title"])
