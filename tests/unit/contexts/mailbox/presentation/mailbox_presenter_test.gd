# gdlint: disable=max-public-methods
## MailboxPresenter（メール画面。client_design.md 1-4・4-2・5・8-1）の単体テスト。
## 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの（画面のケースが多い）。
## UseCase は本物、Repository は偽（呼び出しの順・引数・冪等キーを記録）。通信の途中の状態は、偽の Repository が
## 応答を止める（hold）ことで作る。冪等キーは値を出さず「同じか・別か」だけを比べる。
extends GdUnitTestSuite

const SCENE := "res://contexts/mailbox/presentation/mailbox/mailbox.tscn"
const ROW_LIST := "Margin/Root/ListArea/ListScroll/RowList"
const STATUS := "Margin/Root/ListArea/StatusBox/StatusLabel"
const RETRY := "Margin/Root/ListArea/StatusBox/RetryButton"
const EMPTY_BOX := "Margin/Root/ListArea/EmptyBox"
const EMPTY_LABEL := "Margin/Root/ListArea/EmptyBox/EmptyLabel"
const CLEAR := "Margin/Root/ListArea/EmptyBox/ClearFilterButton"
const UNREAD := "Margin/Root/Header/HeaderRow/UnreadLabel"
const TABS := "Margin/Root/CategoryScroll/CategoryTabs"
const PRIORITY := "Margin/Root/FilterRow/PriorityButton"
const UNREAD_ONLY := "Margin/Root/FilterRow/UnreadOnlyButton"
const LOCKED_ONLY := "Margin/Root/FilterRow/LockedOnlyButton"
const RECEIVE_ALL := "Margin/Root/BottomBar/ReceiveAllButton"
const BACK := "Margin/Root/Header/HeaderRow/BackButton"
const OVERLAY := "Overlay"
const DETAIL := "Overlay/Center/MailDetail"
const RESULT := "Overlay/Center/ReceiveResult"
const CONFIRM := "Overlay/Center/ConfirmDialog"

var _api: GatedMailbox
var _items: FakeMailboxRepositories.FakeItems
var _player: LocalPlayerRepository
var _router: ScreenTestDoubles.FakeRouter


## 応答を止められる偽の Repository（hold が真の間、応答を返さずに待つ。release で再開する）。
class GatedMailbox:
	extends FakeMailboxRepositories.FakeMailbox
	signal released
	var hold: bool = false

	func release() -> void:
		hold = false
		released.emit()

	func fetch_list(filter: MailFilter) -> FetchMailListResult:
		var result := super.fetch_list(filter)
		if hold:
			await released
		return result

	func open(id: int, key: String) -> Result:
		var result := super.open(id, key)
		if hold:
			await released
		return result

	func receive(id: int, key: String) -> ReceiveMailResult:
		var result := super.receive(id, key)
		if hold:
			await released
		return result

	func receive_all(category: String, key: String) -> ReceiveAllMailResult:
		var result := super.receive_all(category, key)
		if hold:
			await released
		return result

	func lock(id: int, is_locked: bool, key: String) -> Result:
		var result := super.lock(id, is_locked, key)
		if hold:
			await released
		return result


func before_test() -> void:
	_api = GatedMailbox.new()
	_items = FakeMailboxRepositories.FakeItems.new()
	_items.names["gold"] = "ゴールド"
	_player = LocalPlayerRepository.new()
	_router = ScreenTestDoubles.FakeRouter.new()


func _business(code: int) -> AppError:
	var error := AppError.new(AppError.Kind.BUSINESS)
	error.error_code = code
	return error


func _mail(
	id: int, name: String, is_unread: bool = false, contents: Array[MailContent] = []
) -> MailItem:
	var item := FakeMailboxRepositories.mail(id, is_unread, contents)
	item.mst_mailbox_id = "rec_mail_" + name
	item.title = "メール " + name
	item.category = "system"
	item.category_label = "システム"
	return item


func _gold(amount: int = 100) -> Array[MailContent]:
	var contents: Array[MailContent] = [
		FakeMailboxRepositories.content("gold", "gold", amount, "ゴールド")
	]
	return contents


func _set_list(mails: Array[MailItem], counts: Dictionary = {}, total: int = 0) -> void:
	_api.list_result = FetchMailListResult.new(null, MailList.new(mails, counts, total))


func _show() -> MailboxPresenter:
	var apply := ApplyUpdatedResourcesUseCase.new(_player)
	var builder := MailContentViewBuilder.new(_items)
	var open_mail := OpenMailUseCase.new(_api)
	var screen: MailboxPresenter = load(SCENE).instantiate()
	screen.setup(
		FetchMailListUseCase.new(_api),
		open_mail,
		ReceiveMailUseCase.new(_api, open_mail, apply, builder),
		ReceiveAllMailUseCase.new(_api, apply, builder),
		LockMailUseCase.new(_api),
		builder,
		_router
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


func _tap_row(screen: Node, index: int) -> void:
	(_rows(screen)[index] as MailRow).pressed.emit()
	await get_tree().process_frame


func _press(screen: Node, path: String) -> void:
	(_node(screen, path) as Button).pressed.emit()
	await get_tree().process_frame


# ---------------------------------------------------------------- 一覧の状態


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
	await get_tree().create_timer(0.1).timeout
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


# ---------------------------------------------------------------- 詳細・既読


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
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	(_node(screen, "Overlay/Dim") as Control).gui_input.emit(tap)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	_api.release()
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)
	(_node(screen, "Overlay/Dim") as Control).gui_input.emit(tap)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)


# ---------------------------------------------------------------- 受け取り（単体）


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
		_api = GatedMailbox.new()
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


# ---------------------------------------------------------------- ロック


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


# ---------------------------------------------------------------- 一括受け取り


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
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	(_node(screen, "Overlay/Dim") as Control).gui_input.emit(tap)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	_api.release()
	await get_tree().process_frame


# ---------------------------------------------------------------- 画面を離れたあと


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
