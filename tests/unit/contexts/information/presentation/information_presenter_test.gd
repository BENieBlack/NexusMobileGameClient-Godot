# gdlint: disable=max-public-methods
## InformationPresenter（お知らせ画面。client_design.md 1-4・4-2・5・8-1）の単体テスト。
## 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの（画面のケースが多い）。
## UseCase は本物、Repository は偽（一覧・本文は応答を止められる）。通信の途中の状態は hold で作る。
extends GdUnitTestSuite

const SCENE := "res://contexts/information/presentation/information/information.tscn"
const ROW_LIST := "Margin/Root/ListArea/ListScroll/RowList"
const LIST_SCROLL := "Margin/Root/ListArea/ListScroll"
const STATUS_BOX := "Margin/Root/ListArea/StatusBox"
const STATUS := "Margin/Root/ListArea/StatusBox/StatusLabel"
const EMPTY_BOX := "Margin/Root/ListArea/EmptyBox"
const EMPTY_LABEL := "Margin/Root/ListArea/EmptyBox/EmptyLabel"
const TABS := "Margin/Root/CategoryScroll/CategoryTabs"
const BANNER := "Margin/Root/Banner"
const BANNER_LABEL := "Margin/Root/Banner/BannerRow/BannerLabel"
const BANNER_RETRY := "Margin/Root/Banner/BannerRow/BannerRetryButton"
const REFRESH := "Margin/Root/Header/HeaderRow/RefreshLabel"
const BACK := "Margin/Root/Header/HeaderRow/BackButton"
const MARGIN := "Margin"
const OVERLAY := "BodyOverlay"
const BODY := "BodyOverlay/InformationBody"
const BODY_BACK := "BodyOverlay/InformationBody/VBox/Header/HeaderRow/BackButton"
const BODY_STATUS := "BodyOverlay/InformationBody/VBox/Panel/Content/BodyArea/StatusBox/StatusLabel"
const BODY_RETRY := "BodyOverlay/InformationBody/VBox/Panel/Content/BodyArea/StatusBox/RetryButton"

var _list_api: GatedList
var _body_api: GatedBody
var _memory: LocalInformationRepository
var _read: FakeInformationRepositories.FakeRead
var _router: ScreenTestDoubles.FakeRouter


## 応答を止められる偽の一覧 API（hold が真の間、応答を返さずに待つ。release で再開する）。
class GatedList:
	extends FakeInformationRepositories.FakeList
	signal released
	var hold: bool = false

	func release() -> void:
		hold = false
		released.emit()

	func fetch_list() -> FetchInformationListResult:
		var result := super.fetch_list()
		if hold:
			await released
		return result


## 応答を止められる偽の本文取得。
class GatedBody:
	extends FakeInformationRepositories.FakeBody
	signal released
	var hold: bool = false

	func release() -> void:
		hold = false
		released.emit()

	func fetch_body(url: String) -> FetchInformationBodyResult:
		var result := super.fetch_body(url)
		if hold:
			await released
		return result


var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_list_api = GatedList.new()
	_body_api = GatedBody.new()
	_memory = LocalInformationRepository.new()
	_read = FakeInformationRepositories.FakeRead.new()
	_router = ScreenTestDoubles.FakeRouter.new()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _item(id: int, category: String = "important") -> SysInformation:
	return FakeInformationRepositories.item(id, category)


func _items(ids: Array, category: String = "important") -> Array[SysInformation]:
	var items: Array[SysInformation] = []
	for id: int in ids:
		items.append(_item(id, category))
	return items


## login の一覧（メモリ）を置いてから画面を出す。取り直しの応答は _list_api.result で決める。
func _show(
	login_items: Array[SysInformation] = [], shell_open: Callable = Callable()
) -> InformationPresenter:
	_memory.replace(login_items)
	var screen: InformationPresenter = load(SCENE).instantiate()
	screen.setup(
		GetInformationListUseCase.new(_memory, _read),
		FetchInformationListUseCase.new(_list_api, _memory, _read),
		FetchInformationBodyUseCase.new(_body_api),
		MarkInformationReadUseCase.new(_read),
		_router,
		shell_open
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


func _tab(screen: Node, code: String) -> Button:
	return _node(screen, TABS).get_child(InformationText.TAB_CODES.find(code)) as Button


func _title_of(row: Node) -> String:
	return (row as InformationRow).item.title


func _error(kind: AppError.Kind) -> AppError:
	return AppError.new(kind)


# --- 開いた直後・取り直し ---


## 前提: login の一覧が 2 件、取り直しの応答は止まっている。期待: 読み込み画面を挟まず 2 行がすぐ出て、
## ヘッダーに「更新中…」。取り直しは 1 回。応答が来ると 3 件に差し替わり、「更新中…」が消える。
func test_shows_login_list_immediately_then_replaces_on_fetch() -> void:
	_list_api.hold = true
	_list_api.result = FetchInformationListResult.new(null, _items([3, 2, 1]))
	var screen := await _show(_items([2, 1]))
	assert_int(_rows(screen).size()).is_equal(2)
	assert_bool((_node(screen, LIST_SCROLL) as Control).visible).is_true()
	assert_str((_node(screen, REFRESH) as Label).text).is_equal("更新中…")
	assert_int(_list_api.count).is_equal(1)
	assert_bool(screen.is_fetching()).is_true()
	_list_api.release()
	await get_tree().process_frame
	assert_int(_rows(screen).size()).is_equal(3)
	assert_str((_node(screen, REFRESH) as Label).text).is_equal("")
	assert_bool((_node(screen, BANNER) as Control).visible).is_false()


## 前提: login の一覧が 0 件・取り直しも 0 件。期待: 中央に「お知らせはありません」。一覧と失敗の領域は出ない。
func test_empty_shows_message() -> void:
	var screen := await _show([])
	assert_bool((_node(screen, EMPTY_BOX) as Control).visible).is_true()
	assert_str((_node(screen, EMPTY_LABEL) as Label).text).is_equal("お知らせはありません")
	assert_bool((_node(screen, STATUS_BOX) as Control).visible).is_false()
	assert_bool((_node(screen, LIST_SCROLL) as Control).visible).is_false()


## 前提: login の一覧が 0 件で、取り直しが未完了（止まっている）。期待: 空の文と「更新中…」。
func test_empty_while_refreshing_shows_refresh_label() -> void:
	_list_api.hold = true
	var screen := await _show([])
	assert_str((_node(screen, EMPTY_LABEL) as Label).text).is_equal("お知らせはありません")
	assert_str((_node(screen, REFRESH) as Label).text).is_equal("更新中…")
	_list_api.release()
	await get_tree().process_frame


## 前提: login の一覧が 2 件、取り直しが通信断。期待: 行は残り、帯（ErrorMessages の文＋再試行）が出る。
## 再試行で成功すると帯が消え、一覧が差し替わる。
func test_refresh_failure_keeps_rows_and_shows_banner() -> void:
	_list_api.result = FetchInformationListResult.new(_error(AppError.Kind.NETWORK))
	var screen := await _show(_items([2, 1]))
	assert_int(_rows(screen).size()).is_equal(2)
	assert_bool((_node(screen, BANNER) as Control).visible).is_true()
	assert_str((_node(screen, BANNER_LABEL) as Label).text).is_equal("通信できませんでした。電波の良い場所でお試しください")
	assert_bool((_node(screen, BANNER_RETRY) as Button).visible).is_true()
	assert_bool((_node(screen, STATUS_BOX) as Control).visible).is_false()
	_list_api.result = FetchInformationListResult.new(null, _items([4, 3, 2, 1]))
	(_node(screen, BANNER_RETRY) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool((_node(screen, BANNER) as Control).visible).is_false()
	assert_int(_rows(screen).size()).is_equal(4)


## 前提: login の一覧が 0 件・取り直しが失敗。期待: 空の文は出さず、中央に失敗の文＋再試行（IN-P6）。帯は出ない。
func test_refresh_failure_with_no_rows_shows_center_error() -> void:
	_list_api.result = FetchInformationListResult.new(_error(AppError.Kind.MAINTENANCE))
	var screen := await _show([])
	assert_bool((_node(screen, STATUS_BOX) as Control).visible).is_true()
	assert_bool((_node(screen, EMPTY_BOX) as Control).visible).is_false()
	assert_bool((_node(screen, BANNER) as Control).visible).is_false()
	assert_str((_node(screen, STATUS) as Label).text).is_equal("ただいまメンテナンス中です")
	assert_int(screen.current_view()).is_equal(InformationPresenter.View.ERROR)


## 前提: 取り直し中に再試行を押す（帯の再試行を何度も）。期待: 取り直しは同時に 1 本（初回＋1 回の計 2 回）。
func test_retry_while_fetching_sends_once() -> void:
	_list_api.result = FetchInformationListResult.new(_error(AppError.Kind.NETWORK))
	var screen := await _show(_items([1]))
	_list_api.hold = true
	(_node(screen, BANNER_RETRY) as Button).pressed.emit()
	(_node(screen, BANNER_RETRY) as Button).pressed.emit()
	(_node(screen, BANNER_RETRY) as Button).pressed.emit()
	assert_int(_list_api.count).is_equal(2)
	_list_api.release()
	await get_tree().process_frame


## 前提: 画面を離れた（解放した）あとに取り直しの応答が来る。期待: 落ちない・何も触らない。
func test_response_after_screen_freed_is_safe() -> void:
	_list_api.hold = true
	var screen := await _show(_items([1]))
	screen.queue_free()
	await get_tree().process_frame
	_list_api.release()
	await get_tree().process_frame
	assert_int(_list_api.count).is_equal(1)


# --- タブ ---


## 前提: important 2・event 2・未知のカテゴリ 1（サーバーの順 1〜5）。期待: 開くと既定の「重要」が選ばれて 2 行、
## event のタブは 2 行（順を保つ）。未知のカテゴリはどのタブにも出ない（「すべて」が無い）。タブは 4 つ。
## タブを押しても取り直さない（count 1）。
func test_tab_filters_without_fetching_and_keeps_order() -> void:
	var items: Array[SysInformation] = [
		_item(1, "important"),
		_item(2, "event"),
		_item(3, "zzz"),
		_item(4, "event"),
		_item(5, "important"),
	]
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	assert_int(_node(screen, TABS).get_child_count()).is_equal(4)
	assert_str(screen.current_category()).is_equal("important")
	assert_array(_rows(screen).map(_title_of)).is_equal(["t1", "t5"])
	_tab(screen, "event").pressed.emit()
	assert_array(_rows(screen).map(_title_of)).is_equal(["t2", "t4"])
	assert_str(screen.current_category()).is_equal("event")
	_tab(screen, "important").pressed.emit()
	assert_array(_rows(screen).map(_title_of)).is_equal(["t1", "t5"])
	for code in InformationText.TAB_CODES:
		_tab(screen, code).pressed.emit()
		assert_array(_rows(screen).map(_title_of)).not_contains(["t3"])
	assert_int(_list_api.count).is_equal(1)


## 前提: maintenance のお知らせが 0 件。期待: そのタブを選ぶと「このカテゴリのお知らせはありません」
## （一覧全体は 0 件ではないので「お知らせはありません」ではない）。重要のタブに戻ると一覧。
func test_empty_category_message() -> void:
	var items := _items([1, 2])
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	_tab(screen, "maintenance").pressed.emit()
	assert_bool((_node(screen, EMPTY_BOX) as Control).visible).is_true()
	assert_str((_node(screen, EMPTY_LABEL) as Label).text).is_equal("このカテゴリのお知らせはありません")
	_tab(screen, "important").pressed.emit()
	assert_bool((_node(screen, EMPTY_BOX) as Control).visible).is_false()
	assert_int(_rows(screen).size()).is_equal(2)


## 前提: important の 1 件だけ既読、event は未読。期待: 未読のあるタブ（event）に「●」、
## important（既読のみ）・maintenance（0 件）には付かない。
func test_tabs_show_unread_mark() -> void:
	var items: Array[SysInformation] = [_item(1, "important"), _item(2, "event")]
	_read.ids[1] = true
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	assert_str(_tab(screen, "event").text).is_equal("イベント ●")
	assert_str(_tab(screen, "important").text).is_equal("重要")
	assert_str(_tab(screen, "maintenance").text).is_equal("メンテナンス")


## 前提: 廃止した gacha と未知のカテゴリの行が応答に来る（サーバーは返さないが、来ても）。期待: どのタブにも
## 出ない（落とす）。どのタブの「●」にも効かず、タブは 4 つのまま。ホームのバッジは一覧全体を見る
## （HasUnreadInformationUseCase。ここでは一覧そのものを確かめる）。
func test_retired_gacha_and_unknown_rows_appear_in_no_tab() -> void:
	var items: Array[SysInformation] = [
		_item(1, "important"), _item(2, "gacha"), _item(3, "zzz"), _item(4, "")
	]
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	assert_int(_node(screen, TABS).get_child_count()).is_equal(4)
	for code in InformationText.TAB_CODES:
		_tab(screen, code).pressed.emit()
		var titles := _rows(screen).map(_title_of)
		assert_array(titles).not_contains(["t2"])
		assert_array(titles).not_contains(["t3"])
		assert_array(titles).not_contains(["t4"])
	# 重要のタブだけが未読の「●」を持つ（gacha・未知の行はどのタブの「●」にも数えない）
	assert_str(_tab(screen, "important").text).is_equal("重要 ●")
	for code in ["event", "maintenance", "bug"]:
		assert_str(_tab(screen, code).text).is_equal(InformationText.tab_label(code))


# --- 本文・既読 ---


## 前提: 未読の一覧で行を押し、本文が表示できる。期待: 本文のパネルが開き（一覧は隠れる）、表示できた時点で既読になり、
## 戻ると行・タブの「●」が消える。
func test_open_body_marks_read_and_updates_dots() -> void:
	var items: Array[SysInformation] = [_item(1, "important"), _item(2, "event")]
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(screen.is_body_open()).is_true()
	assert_bool((_node(screen, OVERLAY) as Control).visible).is_true()
	assert_bool((_node(screen, MARGIN) as Control).visible).is_false()
	assert_array(_body_api.urls).is_equal(["/information/1.html"])
	assert_bool(_read.is_read(1)).is_true()
	assert_bool(_read.is_read(2)).is_false()
	(_node(screen, BODY_BACK) as Button).pressed.emit()
	assert_bool(screen.is_body_open()).is_false()
	assert_bool((_node(screen, MARGIN) as Control).visible).is_true()
	assert_bool((_rows(screen)[0] as InformationRow).is_unread).is_false()
	assert_int(_rows(screen).size()).is_equal(1)
	assert_str(_tab(screen, "important").text).is_equal("重要")
	assert_str(_tab(screen, "event").text).is_equal("イベント ●")


## 前提: 本文の取得が失敗する。期待: 既読にならず、行の「●」・タブの「●」は残る。本文の領域に文と再試行。
## 再試行が成功すると、そこで既読になる。
func test_body_failure_does_not_mark_read_until_retry_succeeds() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	_body_api.result = FetchInformationBodyResult.new("", _error(AppError.Kind.NETWORK))
	var screen := await _show(items)
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(_read.is_read(1)).is_false()
	assert_str((_node(screen, BODY_STATUS) as Label).text).is_equal("通信できませんでした。電波の良い場所でお試しください")
	assert_bool((_node(screen, BODY_RETRY) as Button).visible).is_true()
	assert_str(_tab(screen, "important").text).is_equal("重要 ●")
	_body_api.result = FetchInformationBodyResult.new("<p>本文</p>")
	(_node(screen, BODY_RETRY) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(_read.is_read(1)).is_true()
	assert_str(_tab(screen, "important").text).is_equal("重要")


## 前提: 取得中に本文を閉じ、その後に応答が来る。期待: 既読にならない（閉じた後の応答では既読にしない）。
func test_body_closed_before_response_does_not_mark_read() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	_body_api.hold = true
	var screen := await _show(items)
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(_read.is_read(1)).is_false()
	(_node(screen, BODY_BACK) as Button).pressed.emit()
	_body_api.release()
	await get_tree().process_frame
	assert_bool(_read.is_read(1)).is_false()
	assert_bool((_rows(screen)[0] as InformationRow).is_unread).is_true()


## 前提: 取り直しがまだ終わっていない（止まっている）。期待: その間も行を押して本文を開ける。
func test_can_open_body_while_refreshing() -> void:
	_list_api.hold = true
	var screen := await _show(_items([1]))
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(screen.is_body_open()).is_true()
	assert_bool(_read.is_read(1)).is_true()
	_list_api.release()
	await get_tree().process_frame


## 前提: 本文が開いている間に取り直しが成功する。期待: 本文は閉じない。
func test_refresh_success_keeps_body_open() -> void:
	_list_api.hold = true
	_list_api.result = FetchInformationListResult.new(null, _items([2, 1]))
	var screen := await _show(_items([1]))
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	_list_api.release()
	await get_tree().process_frame
	assert_bool(screen.is_body_open()).is_true()
	assert_int(_rows(screen).size()).is_equal(2)


## 前提: 本文のリンクを押す（shell_open を差し替え）。期待: http / https だけ渡る。
func test_body_links_go_through_injected_shell_open() -> void:
	var opened: Array[String] = []
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items, func(url: String) -> void: opened.append(url))
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	var label := (
		_node(
			screen, "BodyOverlay/InformationBody/VBox/Panel/Content/BodyArea/BodyScroll/BodyLabel"
		)
		as RichTextLabel
	)
	label.meta_clicked.emit("https://example.com/")
	label.meta_clicked.emit("javascript:alert(1)")
	assert_array(opened).is_equal(["https://example.com/"])


# --- 戻る・セッション切れ ---


## 前提: 一覧の「戻る」を連打する。期待: goto_home は 1 回だけ（_is_leaving）。
func test_back_mashing_goes_home_once() -> void:
	var screen := await _show([])
	(_node(screen, BACK) as Button).pressed.emit()
	(_node(screen, BACK) as Button).pressed.emit()
	(_node(screen, BACK) as Button).pressed.emit()
	assert_array(_router.calls).is_equal(["home"])


## 前提: 本文が開いている。期待: Android の戻る操作で本文が閉じ（ホームへは行かない）、もう 1 回でホームへ。
func test_android_back_closes_body_first() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(screen.is_body_open()).is_false()
	assert_array(_router.calls).is_empty()
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_array(_router.calls).is_equal(["home"])


## 前提: 本文が無い。期待: handle_back_request は false（画面の「戻る」へ流す）。開いていれば true で閉じる。
func test_host_back_request_is_false_without_body() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	var host := _node(screen, OVERLAY) as OverlayHost
	assert_bool(host.handle_back_request()).is_false()
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(host.handle_back_request()).is_true()
	assert_bool(screen.is_body_open()).is_false()
	assert_array(_router.calls).is_empty()


## 前提: 本文が開いている。期待: 全面のタップ（マウス左・タッチ）では閉じない（FULLSCREEN。暗幕も出ない）。
func test_body_not_closed_by_fullscreen_tap() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	var host := _node(screen, OVERLAY) as OverlayHost
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	host.gui_input.emit(mouse)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	host.gui_input.emit(touch)
	assert_bool(screen.is_body_open()).is_true()
	assert_bool(host.has_dim()).is_false()


## 前提: 一覧から「戻る」を押した（遷移中）。期待: 行を押しても本文は開かない。
func test_body_not_opened_while_leaving() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	(_node(screen, BACK) as Button).pressed.emit()
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(screen.is_body_open()).is_false()
	assert_bool((_node(screen, MARGIN) as Control).visible).is_true()


## 前提: 「戻る」を押した後・セッション切れの後。期待: OverlayHost の is_leaving が真になり、close / request_close は false。
func test_leaving_syncs_to_body_host() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	var host := _node(screen, OVERLAY) as OverlayHost
	(_node(screen, BACK) as Button).pressed.emit()
	assert_bool(host.is_leaving).is_true()
	assert_bool(host.close()).is_false()
	assert_bool(host.request_close()).is_false()


func test_session_expired_syncs_leaving_to_body_host() -> void:
	_list_api.result = FetchInformationListResult.new(_error(AppError.Kind.SESSION_EXPIRED))
	var screen := await _show(_items([1]))
	var host := _node(screen, OVERLAY) as OverlayHost
	assert_bool(host.is_leaving).is_true()
	assert_bool(host.close()).is_false()
	assert_bool(host.request_close()).is_false()
	await get_tree().create_timer(0.1).timeout


## 前提: 取得中（通信中）の本文。期待: Android の戻る操作でも閉じられ、その後の応答は捨てられる（既読にならない）。
func test_back_closes_body_while_loading_and_discards_response() -> void:
	var items := _items([1])
	_list_api.result = FetchInformationListResult.new(null, items)
	_body_api.hold = true
	var screen := await _show(items)
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(screen.is_body_open()).is_true()
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(screen.is_body_open()).is_false()
	assert_array(_router.calls).is_empty()
	_body_api.release()
	await get_tree().process_frame
	assert_bool(_read.is_read(1)).is_false()
	assert_int(screen.body_state()).is_equal(InformationBody.State.IDLE)


## 前提: 取り直しが SESSION_EXPIRED。期待: セッション切れの文を出し、待ったあとタイトルへ（戻るは受けない）。
func test_session_expired_goes_to_title() -> void:
	_list_api.result = FetchInformationListResult.new(_error(AppError.Kind.SESSION_EXPIRED))
	var screen := await _show(_items([1]))
	await get_tree().create_timer(0.1).timeout
	assert_str((_node(screen, BANNER_LABEL) as Label).text).is_equal("ログイン情報が無効になりました。最初からやり直します")
	assert_bool((_node(screen, BANNER_RETRY) as Button).visible).is_false()
	assert_array(_router.calls).is_equal(["title"])
	(_node(screen, BACK) as Button).pressed.emit()
	assert_array(_router.calls).is_equal(["title"])


## 前提: 本文のパネルが開いている間に、取り直しが SESSION_EXPIRED で返る。期待: 先にパネルを閉じてから
## （一覧の領域が見える状態で）文を出し、タイトルへ。
func test_session_expired_while_body_open_closes_panel_first() -> void:
	_list_api.hold = true
	_list_api.result = FetchInformationListResult.new(_error(AppError.Kind.SESSION_EXPIRED))
	_body_api.hold = true
	var screen := await _show(_items([1]))
	(_rows(screen)[0] as InformationRow).pressed.emit()
	await get_tree().process_frame
	assert_bool(screen.is_body_open()).is_true()
	_list_api.release()
	await get_tree().create_timer(0.1).timeout
	assert_bool(screen.is_body_open()).is_false()
	assert_bool((_node(screen, OVERLAY) as Control).visible).is_false()
	assert_bool((_node(screen, MARGIN) as Control).visible).is_true()
	assert_bool((_node(screen, BANNER) as Control).visible).is_true()
	assert_array(_router.calls).is_equal(["title"])
	_body_api.release()
	await get_tree().process_frame


## 前提: 取り直しが SESSION_EXPIRED で、一覧が 0 件。期待: 中央に文を出し、再試行は出さず、タイトルへ。
func test_session_expired_with_no_rows_shows_center_text() -> void:
	_list_api.result = FetchInformationListResult.new(_error(AppError.Kind.SESSION_EXPIRED))
	var screen := await _show([])
	await get_tree().create_timer(0.1).timeout
	assert_str((_node(screen, STATUS) as Label).text).is_equal("ログイン情報が無効になりました。最初からやり直します")
	assert_array(_router.calls).is_equal(["title"])


# --- 録画ドライバー用の取得 ---


## 前提: 3 件（タイトル t1〜t3）。期待: 行を「#2」（表示順）・タイトル全文で引ける。範囲外・未知は null。
## summary_line は件数・順・未読数・タブ・帯を出す。
func test_row_lookup_and_summary_line() -> void:
	var items := _items([1, 2, 3])
	_read.ids[2] = true
	_list_api.result = FetchInformationListResult.new(null, items)
	var screen := await _show(items)
	assert_str(_title_of(screen.row_of("#2"))).is_equal("t2")
	assert_str(_title_of(screen.row_of("t3"))).is_equal("t3")
	assert_object(screen.row_of("#4")).is_null()
	assert_object(screen.row_of("#0")).is_null()
	assert_object(screen.row_of("nothing")).is_null()
	assert_str(screen.summary_line()).is_equal(
		"information rows=3 order=t1,t2,t3 unread=2 tab=important banner=off"
	)
