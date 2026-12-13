## MailboxPresenter（メール画面）の単体テスト（mailbox_presenter_*_test.gd）の共通部品。
##
## 画面のシーンのパス・ノードのパス、偽の Repository（GatedMailbox など）の準備、画面の組み立て・操作の補助。
## （GdUnit4 の 1 ファイルの public メソッド数の上限に収めるため、テストを複数ファイルに分けて共有する）
## UseCase は本物、Repository は偽（呼び出しの順・引数・冪等キーを記録）。通信の途中の状態は、偽の Repository が
## 応答を止める（hold）ことで作る。冪等キーは値を出さず「同じか・別か」だけを比べる。
## 翻訳移行（client-localization client_design.md 6 節 PR4）: ロケールはテスト間で共有されるエンジンの状態なので、
## before_test で ja に固定し、after_test で元に戻す（error_messages_test.gd・2-9 節と同じ考え方）。
class_name MailboxPresenterSuite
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


## 暗幕のタップは、ホスト（Overlay）の gui_input に送る（Overlay/Dim は無い。OverlayHost のテストと同じ形）。
func _tap_dim(screen: Node, event: InputEvent) -> void:
	(_node(screen, OVERLAY) as Control).gui_input.emit(event)


func _mouse_tap() -> InputEventMouseButton:
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	return tap
