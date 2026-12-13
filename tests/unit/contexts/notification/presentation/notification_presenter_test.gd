# gdlint: disable=max-public-methods
## NotificationPresenter（通知画面。client_design.md 1-4・4-2・4-3・8-1）の単体テスト。
## 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの（画面のケースが多い）。
## UseCase は本物、API は偽（応答を止められる）、メモリは本物。通信の途中の状態は hold で作る。
## 翻訳移行（client-localization client_design.md 6 節 PR5・2-9 節）: ここでの日本語の直接比較は、
## before_test で ja ロケールに固定しているため成り立つ（mailbox_presenter_suite.gd と同じ考え方）。
extends GdUnitTestSuite

const SCENE := "res://contexts/notification/presentation/notification/notification.tscn"
const ROW_LIST := "Margin/Root/ListArea/ListScroll/RowList"
const LIST_SCROLL := "Margin/Root/ListArea/ListScroll"
const STATUS_BOX := "Margin/Root/ListArea/StatusBox"
const STATUS := "Margin/Root/ListArea/StatusBox/StatusLabel"
const RETRY := "Margin/Root/ListArea/StatusBox/RetryButton"
const EMPTY_BOX := "Margin/Root/ListArea/EmptyBox"
const EMPTY_LABEL := "Margin/Root/ListArea/EmptyBox/EmptyLabel"
const BANNER := "Margin/Root/Banner"
const BANNER_LABEL := "Margin/Root/Banner/BannerRow/BannerLabel"
const BANNER_RETRY := "Margin/Root/Banner/BannerRow/BannerRetryButton"
const UNREAD := "Margin/Root/SubHeader/UnreadLabel"
const REFRESH := "Margin/Root/SubHeader/RefreshLabel"
const BACK := "Margin/Root/Header/HeaderRow/BackButton"
const READ_ALL := "Margin/Root/Header/HeaderRow/ReadAllButton"

var _api: FakeNotificationRepositories.FakeApi
var _memory: LocalNotificationUnreadRepository
var _router: ScreenTestDoubles.FakeRouter
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_api = FakeNotificationRepositories.FakeApi.new()
	_memory = LocalNotificationUnreadRepository.new()
	_router = ScreenTestDoubles.FakeRouter.new()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _error(kind: AppError.Kind) -> AppError:
	return AppError.new(kind)


## 一覧の応答を決めてから画面を出す。router が null なら遷移なし。
func _show(
	items: Array[NotificationItem] = [], unread: int = 0, with_router: bool = true
) -> NotificationPresenter:
	_api.list_result = FetchNotificationListResult.new(null, items, unread)
	var screen: NotificationPresenter = load(SCENE).instantiate()
	screen.setup(
		FetchNotificationListUseCase.new(_api, _memory),
		ReadNotificationUseCase.new(_api, _memory),
		ReadAllNotificationsUseCase.new(_api, _memory),
		_router if with_router else null
	)
	screen.session_notice_sec = 0.0
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


func _node(screen: Node, path: String) -> Node:
	return screen.get_node(path)


func _rows(screen: Node) -> Array[Node]:
	return _node(screen, ROW_LIST).get_children().filter(
		func(n: Node) -> bool: return not n.is_queued_for_deletion()
	)


func _text(screen: Node, path: String) -> String:
	return (_node(screen, path) as Label).text


func _visible(screen: Node, path: String) -> bool:
	return (_node(screen, path) as Control).visible


func _read_all_disabled(screen: Node) -> bool:
	return (_node(screen, READ_ALL) as Button).disabled


func _two_items() -> Array[NotificationItem]:
	return [FakeNotificationRepositories.item(2, false), FakeNotificationRepositories.item(1, true)]


# --- 開いた直後・一覧 ---


## 前提: 取得の応答が止まっている。期待: 中央に「読み込み中…」・「更新中…」・「すべて既読」は無効・戻るは有効。
func test_loading_state() -> void:
	_api.hold = true
	var screen := await _show()
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.LOADING)
	assert_bool(_visible(screen, STATUS_BOX)).is_true()
	assert_str(_text(screen, STATUS)).is_equal("読み込み中…")
	assert_bool(_visible(screen, RETRY)).is_false()
	assert_str(_text(screen, REFRESH)).is_equal("更新中…")
	assert_str(_text(screen, UNREAD)).is_empty()
	assert_bool(_read_all_disabled(screen)).is_true()
	assert_bool((_node(screen, BACK) as Button).disabled).is_false()
	assert_array(_api.list_calls).is_equal([false])
	_api.release()
	await get_tree().process_frame


## 前提: 2 件（未読 1）。期待: 行が出て、「未読 1 件」・「更新中…」なし・「すべて既読」は有効。メモリも更新される。
func test_list_shows_rows_and_unread_label() -> void:
	var screen := await _show(_two_items(), 1)
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.LIST)
	assert_int(_rows(screen).size()).is_equal(2)
	assert_array(screen.displayed_titles()).is_equal(["t2", "t1"])
	assert_bool(_visible(screen, LIST_SCROLL)).is_true()
	assert_bool(_visible(screen, STATUS_BOX)).is_false()
	assert_str(_text(screen, UNREAD)).is_equal("未読 1 件")
	assert_str(_text(screen, REFRESH)).is_empty()
	assert_bool(_read_all_disabled(screen)).is_false()
	assert_int(_memory.unread_count()).is_equal(1)
	assert_bool(_memory.has_fetched()).is_true()


## 前提: 一覧あり・未読 0。期待: 「未読はありません」・「すべて既読」は無効。
func test_list_with_zero_unread() -> void:
	var screen := await _show([FakeNotificationRepositories.item(1, true)], 0)
	assert_str(_text(screen, UNREAD)).is_equal("未読はありません")
	assert_bool(_read_all_disabled(screen)).is_true()


## 前提: 0 件。期待: 「通知はありません」・「未読はありません」・「すべて既読」は無効。
func test_empty_state() -> void:
	var screen := await _show([], 0)
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.EMPTY)
	assert_bool(_visible(screen, EMPTY_BOX)).is_true()
	assert_str(_text(screen, EMPTY_LABEL)).is_equal("通知はありません")
	assert_str(_text(screen, UNREAD)).is_equal("未読はありません")
	assert_bool(_read_all_disabled(screen)).is_true()


## 前提: 未読が 105。期待: 画面は「未読 100 件」（切り捨て）。メモリは応答の値 105 のまま。
func test_unread_label_is_capped_but_memory_is_not() -> void:
	var screen := await _show(_two_items(), 105)
	assert_str(_text(screen, UNREAD)).is_equal("未読 100 件")
	assert_int(_memory.unread_count()).is_equal(105)


## 前提: 一覧は未読の行が無いが unread_count > 0（一覧に出ていない古い未読）。期待: 「すべて既読」は有効。
func test_read_all_enabled_for_unread_beyond_list() -> void:
	var screen := await _show([FakeNotificationRepositories.item(1, true)], 3)
	assert_bool(_read_all_disabled(screen)).is_false()


## 前提: unread_count が分からない（-1）。期待: 件数は空・メモリは触らない。未読の行があれば「すべて既読」は有効。
func test_unknown_unread_count() -> void:
	var screen := await _show(_two_items(), -1)
	assert_str(_text(screen, UNREAD)).is_empty()
	assert_int(_memory.unread_count()).is_equal(-1)
	assert_bool(_read_all_disabled(screen)).is_false()


## 前提: 取得が通信断。期待: 中央に ErrorMessages の文＋再試行。空の文は出ない。「すべて既読」は無効。
## 再試行で成功すると一覧が出る。
func test_fetch_failure_shows_center_error_and_retry_recovers() -> void:
	_api.list_result = FetchNotificationListResult.new(_error(AppError.Kind.NETWORK))
	var screen: NotificationPresenter = load(SCENE).instantiate()
	screen.setup(
		FetchNotificationListUseCase.new(_api, _memory),
		ReadNotificationUseCase.new(_api, _memory),
		ReadAllNotificationsUseCase.new(_api, _memory),
		_router
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.ERROR)
	assert_str(_text(screen, STATUS)).is_equal("通信できませんでした。\n電波の良い場所でお試しください")
	assert_bool(_visible(screen, RETRY)).is_true()
	assert_bool(_visible(screen, EMPTY_BOX)).is_false()
	assert_bool(_read_all_disabled(screen)).is_true()

	_api.list_result = FetchNotificationListResult.new(null, _two_items(), 1)
	(_node(screen, RETRY) as Button).pressed.emit()
	await get_tree().process_frame
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.LIST)
	assert_int(_rows(screen).size()).is_equal(2)
	assert_array(_api.list_calls).is_equal([false, false])


## 前提: 取得の通信中に再試行相当の操作を何度も。期待: 通信は 1 本。
func test_fetch_is_single_flight() -> void:
	_api.hold = true
	var screen := await _show()
	(_node(screen, RETRY) as Button).pressed.emit()
	(_node(screen, RETRY) as Button).pressed.emit()
	assert_array(_api.list_calls).is_equal([false])
	_api.release()
	await get_tree().process_frame


# --- 1 件既読 ---


## 前提: 未読の行を押す。期待: ID とキーで read が 1 回。応答後にその行だけ既読の見た目、件数は応答の値、画面は動かない。
func test_read_row_marks_only_that_row() -> void:
	var screen := await _show(_two_items(), 1)
	_api.read_result = ReadNotificationResult.new(null, 0)
	var row := _rows(screen)[0] as NotificationRow
	row.pressed.emit(row.item.id)
	await get_tree().process_frame

	assert_int(_api.read_calls.size()).is_equal(1)
	assert_int(_api.read_calls[0][0]).is_equal(2)
	assert_str(_api.read_calls[0][1]).is_not_empty()
	assert_bool(row.is_read).is_true()
	assert_str(_text(screen, UNREAD)).is_equal("未読はありません")
	assert_int(_memory.unread_count()).is_equal(0)
	assert_bool(_read_all_disabled(screen)).is_true()
	assert_array(_router.calls).is_empty()


## 前提: 既読の行を押す。期待: 通信しない。
func test_read_row_does_not_call_api() -> void:
	var screen := await _show(_two_items(), 1)
	var row := _rows(screen)[1] as NotificationRow
	row.pressed.emit(row.item.id)
	await get_tree().process_frame
	assert_array(_api.read_calls).is_empty()


## 前提: 既読の通信中。期待: 行の押下・すべて既読の押下は捨てる（通信は 1 本）。「更新中…」が出る。応答前は見た目が変わらない。
func test_busy_drops_presses_and_defers_look() -> void:
	var items: Array[NotificationItem] = [
		FakeNotificationRepositories.item(1, false), FakeNotificationRepositories.item(2, false)
	]
	var screen := await _show(items, 2)
	_api.hold = true
	_api.read_result = ReadNotificationResult.new(null, 1)
	var first := _rows(screen)[0] as NotificationRow
	var second := _rows(screen)[1] as NotificationRow
	first.pressed.emit(first.item.id)
	assert_str(_text(screen, REFRESH)).is_equal("更新中…")
	assert_bool(first.is_read).is_false()
	second.pressed.emit(second.item.id)
	(_node(screen, READ_ALL) as Button).pressed.emit()
	assert_int(_api.read_calls.size()).is_equal(1)
	assert_array(_api.read_all_calls).is_empty()
	_api.release()
	await get_tree().process_frame
	assert_bool(first.is_read).is_true()
	assert_bool(second.is_read).is_false()
	assert_str(_text(screen, REFRESH)).is_empty()


## 前提: 既読が通信断。期待: 一覧は残り行は未読のまま、帯に文＋再試行。
func test_read_failure_shows_banner_and_keeps_row_unread() -> void:
	var screen := await _show(_two_items(), 1)
	_api.read_result = ReadNotificationResult.new(_error(AppError.Kind.NETWORK))
	var row := _rows(screen)[0] as NotificationRow
	row.pressed.emit(row.item.id)
	await get_tree().process_frame

	assert_bool(_visible(screen, BANNER)).is_true()
	assert_str(_text(screen, BANNER_LABEL)).is_equal("通信できませんでした。電波の良い場所でお試しください")
	assert_bool(_visible(screen, BANNER_RETRY)).is_true()
	assert_bool(row.is_read).is_false()
	assert_int(_rows(screen).size()).is_equal(2)
	assert_int(_memory.unread_count()).is_equal(1)


## 前提: 既読が失敗し、帯の再試行を押す。期待: 同じキーで同じ行を送り直し、成功で帯が消えて既読になる。
func test_retry_reuses_same_key() -> void:
	var screen := await _show(_two_items(), 1)
	_api.read_result = ReadNotificationResult.new(_error(AppError.Kind.NETWORK))
	var row := _rows(screen)[0] as NotificationRow
	row.pressed.emit(row.item.id)
	await get_tree().process_frame
	_api.read_result = ReadNotificationResult.new(null, 0)
	(_node(screen, BANNER_RETRY) as Button).pressed.emit()
	await get_tree().process_frame

	assert_int(_api.read_calls.size()).is_equal(2)
	assert_int(_api.read_calls[1][0]).is_equal(2)
	assert_bool(_api.read_calls[0][1] == _api.read_calls[1][1]).is_true()
	assert_bool(_visible(screen, BANNER)).is_false()
	assert_bool(row.is_read).is_true()


## 前提: 帯が出ている間に別の行を押す。期待: 帯が消え、新しいキーで別の操作として送る。
func test_other_operation_while_banner_uses_new_key() -> void:
	var items: Array[NotificationItem] = [
		FakeNotificationRepositories.item(1, false), FakeNotificationRepositories.item(2, false)
	]
	var screen := await _show(items, 2)
	_api.read_result = ReadNotificationResult.new(_error(AppError.Kind.NETWORK))
	var first := _rows(screen)[0] as NotificationRow
	var second := _rows(screen)[1] as NotificationRow
	first.pressed.emit(first.item.id)
	await get_tree().process_frame
	assert_bool(_visible(screen, BANNER)).is_true()
	_api.read_result = ReadNotificationResult.new(null, 1)
	second.pressed.emit(second.item.id)
	await get_tree().process_frame

	assert_int(_api.read_calls.size()).is_equal(2)
	assert_int(_api.read_calls[1][0]).is_equal(2)
	assert_bool(_api.read_calls[0][1] != _api.read_calls[1][1]).is_true()
	assert_bool(_visible(screen, BANNER)).is_false()
	assert_bool(first.is_read).is_false()
	assert_bool(second.is_read).is_true()


# --- すべて既読 ---


## 前提: すべて既読が成功し、応答の unread_count が 0 でない（処理中に届いた通知）。期待: 表示中の全行が既読になり、件数は応答の値。
func test_read_all_marks_all_rows() -> void:
	var items: Array[NotificationItem] = [
		FakeNotificationRepositories.item(1, false), FakeNotificationRepositories.item(2, false)
	]
	var screen := await _show(items, 2)
	_api.read_all_result = ReadAllNotificationsResult.new(null, 1)
	(_node(screen, READ_ALL) as Button).pressed.emit()
	await get_tree().process_frame

	assert_int(_api.read_all_calls.size()).is_equal(1)
	assert_str(_api.read_all_calls[0]).is_not_empty()
	for row in _rows(screen):
		assert_bool((row as NotificationRow).is_read).is_true()
	assert_str(_text(screen, UNREAD)).is_equal("未読 1 件")
	assert_int(_memory.unread_count()).is_equal(1)


## 前提: すべて既読が失敗し、再試行。期待: 行は未読のまま帯が出て、再試行は同じキーで成功すると全行が既読になる。
func test_read_all_failure_and_retry_with_same_key() -> void:
	var screen := await _show(_two_items(), 1)
	_api.read_all_result = ReadAllNotificationsResult.new(_error(AppError.Kind.SERVER_ERROR))
	(_node(screen, READ_ALL) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(_visible(screen, BANNER)).is_true()
	assert_bool((_rows(screen)[0] as NotificationRow).is_read).is_false()

	_api.read_all_result = ReadAllNotificationsResult.new(null, 0)
	(_node(screen, BANNER_RETRY) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(_api.read_all_calls[0] == _api.read_all_calls[1]).is_true()
	assert_bool((_rows(screen)[0] as NotificationRow).is_read).is_true()
	assert_bool(_visible(screen, BANNER)).is_false()


# --- 戻る・セッション切れ・破棄 ---


## 前提: 戻るを連打。期待: goto_home は 1 回。通信中も押せる。
func test_back_goes_home_once() -> void:
	_api.hold = true
	var screen := await _show()
	(_node(screen, BACK) as Button).pressed.emit()
	(_node(screen, BACK) as Button).pressed.emit()
	assert_array(_router.calls).is_equal(["home"])
	_api.release()
	await get_tree().process_frame


## 前提: ルーターなし。期待: 戻るを押しても落ちない。
func test_back_without_router_does_not_crash() -> void:
	var screen := await _show([], 0, false)
	(_node(screen, BACK) as Button).pressed.emit()
	assert_array(_router.calls).is_empty()


## 前提: 取得が SESSION_EXPIRED。期待: 文を出し、待ったあとタイトルへ。待つ間は操作を受けない（戻る・再試行）。
func test_session_expired_on_fetch_goes_to_title() -> void:
	_api.list_result = FetchNotificationListResult.new(_error(AppError.Kind.SESSION_EXPIRED))
	var screen: NotificationPresenter = load(SCENE).instantiate()
	screen.setup(
		FetchNotificationListUseCase.new(_api, _memory),
		ReadNotificationUseCase.new(_api, _memory),
		ReadAllNotificationsUseCase.new(_api, _memory),
		_router
	)
	screen.session_notice_sec = 0.0
	add_child(auto_free(screen))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(_visible(screen, STATUS_BOX)).is_true()
	assert_bool(_visible(screen, RETRY)).is_false()
	# 中央の失敗の整形（「。」のあとの改行）が SESSION_EXPIRED の文にも通る
	assert_str(_text(screen, STATUS)).is_equal("ログイン情報が無効になりました。\n最初からやり直します")
	(_node(screen, BACK) as Button).pressed.emit()
	assert_array(_router.calls).is_equal(["title"])


## 前提: 既読が SESSION_EXPIRED。期待: 文（帯）を出し、タイトルへ。
func test_session_expired_on_read_goes_to_title() -> void:
	var screen := await _show(_two_items(), 1)
	_api.read_result = ReadNotificationResult.new(_error(AppError.Kind.SESSION_EXPIRED))
	var row := _rows(screen)[0] as NotificationRow
	row.pressed.emit(row.item.id)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_array(_router.calls).is_equal(["title"])
	assert_bool(row.is_read).is_false()


## 前提: 画面を解放したあとに取得の応答が来る。期待: 落ちない（何も触らない）。
func test_response_after_screen_freed_is_safe() -> void:
	_api.hold = true
	var screen := await _show()
	screen.queue_free()
	await get_tree().process_frame
	_api.release()
	await get_tree().process_frame
	assert_array(_api.list_calls).is_equal([false])


## 前提: 長い本文を含む行。期待: 本文が全部出る（行数の上限なし）。
func test_long_body_is_fully_shown() -> void:
	var body := "長い本文。".repeat(80)
	var item := NotificationItem.new(1, "guild_level_up", "t", body, false, "2026-12-05 21:30:00")
	var screen := await _show([item], 1)
	var row := _rows(screen)[0] as NotificationRow
	assert_str((row.get_node("Margin/HBox/VBox/BodyLabel") as Label).text).is_equal(body)


# --- 取得失敗後の再試行・429・ラベルの幅 ---


## _api.list_result を変えずに画面を出す（失敗の応答で開くため）。
func _show_with_current_result() -> NotificationPresenter:
	var screen: NotificationPresenter = load(SCENE).instantiate()
	screen.setup(
		FetchNotificationListUseCase.new(_api, _memory),
		ReadNotificationUseCase.new(_api, _memory),
		ReadAllNotificationsUseCase.new(_api, _memory),
		_router
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


## 前提: 取得失敗の後、再試行の応答が止まっている。期待: 失敗の表示を捨てて「読み込み中…」に戻る
## （ERROR のまま「更新中…」にならない・空の文も出ない・再試行ボタンは隠れる）。応答で一覧が出る。
func test_retry_after_failure_returns_to_loading() -> void:
	_api.list_result = FetchNotificationListResult.new(_error(AppError.Kind.NETWORK))
	var screen := await _show_with_current_result()
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.ERROR)
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, _two_items(), 1)
	(_node(screen, RETRY) as Button).pressed.emit()
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.LOADING)
	assert_str(_text(screen, STATUS)).is_equal("読み込み中…")
	assert_str(_text(screen, REFRESH)).is_equal("更新中…")
	assert_bool(_visible(screen, RETRY)).is_false()
	assert_bool(_visible(screen, EMPTY_BOX)).is_false()
	_api.release()
	await get_tree().process_frame
	assert_int(screen.current_view()).is_equal(NotificationPresenter.View.LIST)
	assert_str(_text(screen, REFRESH)).is_empty()


## 前提: 取得が 429（待ち 5 秒）で失敗し、再試行も 429。期待: 失敗のたびに再試行ボタンが無効で出る
## （再試行の開始で隠して有効に戻し、次の失敗でもう一度無効にする。ロックが掛かりっぱなし・解けっぱなしにならない）。
func test_retry_after_rate_limit_locks_button_each_failure() -> void:
	var limited := _error(AppError.Kind.RATE_LIMITED)
	limited.retry_after = 5
	_api.list_result = FetchNotificationListResult.new(limited)
	var screen := await _show_with_current_result()
	var button := _node(screen, RETRY) as Button
	assert_bool(button.visible).is_true()
	assert_bool(button.disabled).is_true()
	_api.hold = true
	button.pressed.emit()
	assert_bool(button.visible).is_false()
	assert_bool(button.disabled).is_false()
	_api.release()
	await get_tree().process_frame
	assert_bool(button.visible).is_true()
	assert_bool(button.disabled).is_true()


## 前提: 取得が 429（待ち 2 秒。実時間の 1 秒刻みで待つ）。期待: 中央の文は「。」のあとの改行を保ったまま毎秒書き換わり、
## 0 で「もう一度」の文になって再試行が有効になる（改行が二重にならない）。
func test_rate_limit_countdown_keeps_line_break() -> void:
	var limited := _error(AppError.Kind.RATE_LIMITED)
	limited.retry_after = 2
	_api.list_result = FetchNotificationListResult.new(limited)
	var screen := await _show_with_current_result()
	var label := _node(screen, STATUS) as Label
	assert_str(label.text).contains("。\nあと約 2 秒後")
	# 1 秒の刻みの中間（境界を避ける）
	await await_millis(1300)
	assert_str(label.text).contains("。\nあと約 1 秒後")
	# 累計 2.5 秒（境界 2.0・3.0 の中間）
	await await_millis(1200)
	assert_str(label.text).is_equal("アクセスが集中しています。\nもう一度お試しください")
	assert_bool((_node(screen, RETRY) as Button).disabled).is_false()


## 前提: 1080x1920 の画面に 1 件を出す。期待: 件数ラベル・行のタイトル・本文・メタが幅 0 に潰れていない
## （ラベルが幅 0 に潰れると文字が縦に 1 文字ずつ並ぶ・見えなくなる）。
func test_labels_do_not_collapse_to_zero_width() -> void:
	var host := SubViewport.new()
	host.size = Vector2i(1080, 1920)
	add_child(auto_free(host))
	_api.list_result = FetchNotificationListResult.new(null, _two_items(), 1)
	var screen: NotificationPresenter = load(SCENE).instantiate()
	screen.setup(
		FetchNotificationListUseCase.new(_api, _memory),
		ReadNotificationUseCase.new(_api, _memory),
		ReadAllNotificationsUseCase.new(_api, _memory),
		_router
	)
	host.add_child(screen)
	screen.size = Vector2(1080, 1920)
	for i in range(3):
		await get_tree().process_frame
	assert_float((_node(screen, UNREAD) as Label).size.x).is_greater(0.0)
	var row := _rows(screen)[0] as NotificationRow
	for path in [
		"Margin/HBox/VBox/TitleRow/TitleLabel",
		"Margin/HBox/VBox/BodyLabel",
		"Margin/HBox/VBox/MetaLabel"
	]:
		var label := row.get_node(path) as Label
		assert_float(label.size.x).is_greater(0.0)
		assert_float(label.size.y).is_greater(0.0)
