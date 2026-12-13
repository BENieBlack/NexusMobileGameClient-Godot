## メール画面の重ねる部品の OverlayHost への配線（client_design.md 1-8・8-1）の単体テスト。
## ホスト自体の挙動は overlay_host_test.gd が持つので、ここは MailboxOverlayFlow との配線（取り直しの回数・順序、
## 切り替え中の印、open が false のときの扱い、通信中のゲート、戻る操作）を確かめる。
## UseCase は本物、Repository は偽（通信の途中は hold で作る）。
## 翻訳移行（client-localization client_design.md 6 節 PR4）: ロケールはテスト間で共有されるエンジンの状態なので、
## before_test で ja に固定し、after_test で元に戻す（error_messages_test.gd・2-9 節と同じ考え方）。
extends GdUnitTestSuite

const SCENE := "res://contexts/mailbox/presentation/mailbox/mailbox.tscn"
const RECEIVE_ALL := "Margin/Root/BottomBar/ReceiveAllButton"
const ROW_LIST := "Margin/Root/ListArea/ListScroll/RowList"
const OVERLAY := "Overlay"
const DETAIL := "Overlay/Center/MailDetail"
const RESULT := "Overlay/Center/ReceiveResult"
const CONFIRM := "Overlay/Center/ConfirmDialog"

var _api: FakeMailboxRepositories.GatedMailbox
var _items: FakeMailboxRepositories.FakeItems
var _player: LocalPlayerRepository
var _router: ScreenTestDoubles.FakeRouter
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_api = FakeMailboxRepositories.GatedMailbox.new()
	_items = FakeMailboxRepositories.FakeItems.new()
	_items.names["gold"] = "ゴールド"
	_player = LocalPlayerRepository.new()
	_router = ScreenTestDoubles.FakeRouter.new()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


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


func _set_list(mails: Array[MailItem]) -> void:
	_api.list_result = FetchMailListResult.new(null, MailList.new(mails, {}, 0))


func _all_result(total: int, views: Array[MailContent]) -> ReceiveAllMailResult:
	return ReceiveAllMailResult.new(null, total, views)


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


## 暗幕のタップは、ホスト（Overlay）の gui_input に送る（Overlay/Dim は無い。OverlayHost のテストと同じ形）。
func _tap_dim(screen: Node, event: InputEvent) -> void:
	(_node(screen, OVERLAY) as Control).gui_input.emit(event)


func _mouse_tap() -> InputEventMouseButton:
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	return tap


func _touch_tap() -> InputEventScreenTouch:
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	return tap


## タッチ由来のエミュレートされたマウス（暗幕のタップにならない）
func _emulated_tap() -> InputEventMouseButton:
	var tap := _mouse_tap()
	tap.device = InputEvent.DEVICE_ID_EMULATION
	return tap


## flow の中の状態（片づけ・印の確認用。テストだけが private を読む）
func _flow_of(screen: MailboxPresenter) -> MailboxOverlayFlow:
	return screen._flow


func _list_count() -> int:
	return _api.calls.filter(func(c: String) -> bool: return c == "list").size()


# ---------------------------------------------------------------- 配線（1-8）


## 前提: 受け取れるメールの詳細・一括の確認を開く。期待: 3 部品は Overlay（ホスト）の子で、ホストが暗幕を持つ（Dim ノードは無い）。
func test_overlay_is_host_with_dim() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	var host := _node(screen, OVERLAY) as OverlayHost
	assert_object(host).is_not_null()
	assert_bool(screen.has_node("Overlay/Dim")).is_false()
	assert_bool(host.visible).is_false()
	await _tap_row(screen, 0)
	assert_bool(host.visible).is_true()
	assert_bool(host.has_dim()).is_true()


## 前提: 既読・受け取れないメールの詳細（書き込みなし）。期待: 暗幕のタップ（マウス左・タッチ）で閉じ、取り直さず、
## _detail_mail が空になる。エミュレートされたマウスは暗幕のタップにならず、閉じない。
func test_dim_tap_variants_close_detail_without_reload() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	await _tap_row(screen, 0)
	assert_object(_flow_of(screen)._detail_mail).is_not_null()
	_tap_dim(screen, _emulated_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	_tap_dim(screen, _mouse_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_object(_flow_of(screen)._detail_mail).is_null()
	await _tap_row(screen, 0)
	_tap_dim(screen, _touch_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	# 書き込みが無いので、どの閉じ方でも取り直さない
	assert_array(_api.calls).is_equal(["list"])


## 前提: 既読の記録（open）が成功した詳細（書き込みあり）。期待: 暗幕のタップ（タッチ）で閉じると取り直す（1 回）。
func test_dim_tap_closes_dirty_detail_and_reloads_once() -> void:
	_set_list([_mail(1, "a", true)])
	var screen := await _show()
	await _tap_row(screen, 0)
	assert_array(_api.calls).is_equal(["list", "open"])
	_tap_dim(screen, _touch_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_array(_api.calls).is_equal(["list", "open", "list"])


## 前提: 受け取りの通信中の詳細。期待: 「閉じる」のシグナルを送っても（host.request_close のゲートで）閉じない。
## 戻る操作も無視し、画面の「戻る」へは流さない。応答のあと（結果が出たら）は閉じられる。
func test_close_button_and_back_are_gated_while_busy() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	await _tap_row(screen, 0)
	_api.hold = true
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	assert_bool(screen.is_busy()).is_true()
	_node(screen, DETAIL).close_pressed.emit()
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	assert_array(_router.calls).is_empty()
	_api.release()
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)


## 前提: 戻る操作（Android）。期待: 重ねた部品があれば閉じる（書き込みがあれば取り直す）。無ければ画面の「戻る」（ホームへ 1 回）。
func test_back_request_closes_overlay_else_goes_home() -> void:
	_set_list([_mail(1, "a", true)])
	var screen := await _show()
	await _tap_row(screen, 0)
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_array(_router.calls).is_empty()
	assert_array(_api.calls).is_equal(["list", "open", "list"])
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	assert_array(_router.calls).is_equal(["home"])


## 前提: 一括の確認。期待: 通信中は「やめる」が無効（confirm_dialog.set_busy）で、シグナルを送っても閉じない。
## 戻る操作も無視する。応答後（結果）に閉じられる。
func test_confirm_cancel_is_disabled_and_gated_while_busy() -> void:
	_set_list([_mail(1, "a")])
	var screen := await _show()
	await _press(screen, RECEIVE_ALL)
	_api.hold = true
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	(
		assert_bool((_node(screen, CONFIRM + "/VBox/ButtonRow/CancelButton") as Button).disabled)
		. is_true()
	)
	_node(screen, CONFIRM).cancelled.emit()
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.CONFIRM)
	_api.release()
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)


## 前提: 一括の確認が 20001（final）で書き込みあり。期待: 「閉じる」（やめる）で閉じると取り直す（1 回）。
func test_confirm_cancel_after_final_error_reloads_once() -> void:
	_set_list([])
	var screen := await _show()
	_api.receive_all_result = ReceiveAllMailResult.new(_business(20001))
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	assert_int(_list_count()).is_equal(1)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/CancelButton")
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_int(_list_count()).is_equal(2)


## 前提: 詳細で受け取りに成功（詳細 → 結果の切り替え）。期待: 切り替えでは取り直さず _detail_mail も残り、
## 結果を閉じたときに 1 回だけ取り直して _detail_mail が空になる。切り替えの印は残らない。
func test_detail_to_result_reloads_once_when_result_closed() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	_api.receive_result = ReceiveMailResult.new(
		null, [FakeMailboxRepositories.content("gold", "gold", 100)]
	)
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)
	assert_array(_api.calls).is_equal(["list", "receive"])
	assert_object(_flow_of(screen)._detail_mail).is_not_null()
	assert_bool(_flow_of(screen)._switching).is_false()
	assert_bool((_node(screen, DETAIL) as Control).visible).is_false()
	assert_bool((_node(screen, RESULT) as Control).visible).is_true()
	await _press(screen, RESULT + "/VBox/CloseButton")
	assert_array(_api.calls).is_equal(["list", "receive", "list"])
	assert_object(_flow_of(screen)._detail_mail).is_null()
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)


## 前提: 一括の確認で受け取りに成功（確認 → 結果の切り替え）。期待: 切り替えでは取り直さず、結果を閉じたとき 1 回だけ取り直す。
func test_confirm_to_result_reloads_once_when_result_closed() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	_api.receive_all_result = _all_result(1, _gold())
	await _press(screen, RECEIVE_ALL)
	await _press(screen, CONFIRM + "/VBox/ButtonRow/ConfirmButton")
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.RESULT)
	assert_array(_api.calls).is_equal(["list", "receive_all"])
	assert_bool(_flow_of(screen)._switching).is_false()
	_tap_dim(screen, _mouse_tap())
	await get_tree().process_frame
	assert_array(_api.calls).is_equal(["list", "receive_all", "list"])
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)


## 前提: 既読の記録（open）の最中に詳細を閉じる（既読の記録の間は閉じられる）。期待: 閉じた時点では取り直さず
## （_dirty がまだ無い）、応答が成功したあと（完了時）に 1 回取り直す。
func test_close_during_open_reloads_once_on_completion() -> void:
	_set_list([_mail(1, "a", true)])
	var screen := await _show()
	_api.hold = true
	await _tap_row(screen, 0)
	assert_bool(screen.is_busy()).is_true()
	_node(screen, DETAIL).close_pressed.emit()
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_int(_list_count()).is_equal(1)
	_api.release()
	await get_tree().process_frame
	assert_array(_api.calls).is_equal(["list", "open", "list"])


## 前提: 遷移中（is_leaving）に結果を出そうとして host.open が false。期待: 印が残らず、何も閉じない（詳細のまま・取り直さない）。
func test_open_refused_while_leaving_leaves_no_switching_mark() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	await _tap_row(screen, 0)
	var flow := _flow_of(screen)
	flow._dirty = true
	flow.is_leaving = true
	assert_bool((_node(screen, OVERLAY) as OverlayHost).is_leaving).is_true()
	await flow._show_result("", [])
	assert_bool(flow._switching).is_false()
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)
	assert_int(_list_count()).is_equal(1)
	assert_object(flow._detail_mail).is_not_null()
	# 遷移中は閉じる操作も無視する
	_tap_dim(screen, _mouse_tap())
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.DETAIL)


## 前提: 結果の部品が解放済み（ホストの登録が無効）で、詳細が開いていて _dirty。期待: host.open(RESULT) が false だが、
## 先に詳細が閉じて overlay_kind が NONE になるので、その場で取り直し・片づけをする（印は残らない）。
func test_open_refused_with_freed_part_reloads_and_clears_in_place() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	_api.receive_result = ReceiveMailResult.new(
		null, [FakeMailboxRepositories.content("gold", "gold", 100)]
	)
	await _tap_row(screen, 0)
	var host := _node(screen, OVERLAY) as OverlayHost
	# 結果の登録を、すぐ解放する別の Control に差し替える（flow の _result は生きたまま）
	var gone := Control.new()
	host.add_child(gone)
	host.register(MailboxOverlayFlow.KIND_RESULT, gone, OverlayHost.DimType.ACTION, true)
	gone.free()
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	var flow := _flow_of(screen)
	assert_bool(flow._switching).is_false()
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_object(flow._detail_mail).is_null()
	assert_array(_api.calls).is_equal(["list", "receive", "list"])


## 前提: 受け取りの応答が SESSION_EXPIRED（詳細を出している）。期待: 詳細が先に閉じ（部品の中に文は出さず）、タイトルへ遷移する。
## 遷移中は、ホストの is_leaving へ流れているので、暗幕のタップ・戻る操作は何も起こさない（詳細は再び開かない）。
func test_session_expired_closes_overlay_and_goes_to_title() -> void:
	_set_list([_mail(1, "a", false, _gold())])
	var screen := await _show()
	_api.receive_result = ReceiveMailResult.new(AppError.new(AppError.Kind.SESSION_EXPIRED))
	await _tap_row(screen, 0)
	await _press(screen, DETAIL + "/VBox/ReceiveButton")
	# session_notice_sec = 0.0 なので、数フレームで遷移する（実時間は待たない）
	for i in 3:
		await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_bool((_node(screen, DETAIL) as Control).visible).is_false()
	assert_array(_router.calls).is_equal(["title"])
	_tap_dim(screen, _mouse_tap())
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	assert_int(screen.current_overlay()).is_equal(MailboxPresenter.Overlay.NONE)
	assert_array(_router.calls).is_equal(["title"])
