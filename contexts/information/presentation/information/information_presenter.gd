## お知らせ画面の presenter（client_design.md 1・4-2・5）。
##
## 目的: カテゴリのタブ・一覧・本文（重ねる全面のパネル）・取り直しの失敗の帯を、UseCase を呼んで描く。
##       業務の判断はしない（手順は UseCase、文言・色は InformationText、本文の描画は InformationBody）。
## 流れ:
##   1. 開いたとき（_ready）: GetInformationListUseCase（メモリ＝login の一覧）をすぐ出す（読み込み画面を挟まない）。
##      続けて FetchInformationListUseCase（POST /information/list。冪等キーなし）で取り直す。ヘッダー右に「更新中…」
##   2. 取り直しの成功: 一覧を差し替える（0 件でも）。失敗: 一覧は残し、1 件以上なら帯（文＋再試行）、
##      0 件なら中央の失敗（空の文を出さず、「取れていない」を「無い」に見せない。IN-P6）
##   3. タブ: 取得済みの一覧を category で絞るだけ（サーバーを呼ばない・順序はサーバーの順のまま）。
##      未読のあるタブに「●」。画面を開くたびに先頭の「重要」から（「すべて」のタブは無い）
##   4. 行のタップ → 本文（InformationBody）。表示できた時点（displayed）で MarkInformationReadUseCase を呼び、
##      行・タブの「●」を即時に更新する。取得中・失敗・閉じた後の応答では既読にしない（N5）
## 同時実行: 取り直しは 1 本だけ（_is_fetching）。本文の取得は InformationBody が独立に 1 本持つ。
## 戻る: 連打しても goto_home は 1 回（_is_leaving）。Android の戻る操作は本文が開いていれば閉じる（仮置き）。
## 本文の重ね表示: OverlayHost（BodyOverlay。FULLSCREEN＝暗幕なし。閉じるのは「戻る」と戻る操作だけ。通信中も可）。
## セッション切れ: 取り直しが SESSION_EXPIRED のとき、本文のパネルが開いていれば先に閉じてから文を出し、
##   2 秒後にタイトルへ（待つ間は操作を受けない）。
## 画面の破棄: await から戻ったとき、ツリーの外なら何も触らない。
## 安全領域: SafeAreaMargins で Margin と本文の余白に足す（モバイルのみ。基本の余白は上下 48）。
class_name InformationPresenter
extends Control

## 一覧の領域の状態（1-4）
enum View { LIST, EMPTY, ERROR }

const BASE_MARGIN_SIDE := 48
const BASE_MARGIN_VERTICAL := 48
## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数の既定（mailbox・agreement と同じ）
const SESSION_NOTICE_SEC := 2.0
const TAB_MIN_WIDTH := 190
const ROW_SCENE := preload(
	"res://contexts/information/presentation/information/information_row.tscn"
)

## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数（テストで短くできるよう変数にしてある）
var session_notice_sec: float = SESSION_NOTICE_SEC

var _get_list: GetInformationListUseCase
var _fetch_list: FetchInformationListUseCase
var _mark_read: MarkInformationReadUseCase
var _fetch_body: FetchInformationBodyUseCase
var _shell_open: Callable = Callable()
var _router: Object
var _is_configured: bool = false
var _is_leaving: bool = false:
	set(value):
		_is_leaving = value
		if _body_host != null:
			_body_host.is_leaving = value
## 取り直し中か（同時に 1 本）
var _is_fetching: bool = false
## 取り直しが一度でも終わったか（成功・失敗を問わない。録画ドライバーが落ち着きを待つ判定に使う）
var _has_fetched: bool = false
## 直近の取り直しの失敗（成功で null に戻す）
var _list_error: AppError = null
var _entries: Array[InformationEntry] = []
var _category: String = InformationText.DEFAULT_TAB
var _view: View = View.EMPTY
## 行（information_id → InformationRow）とタブ（コード → Button）
var _rows: Dictionary = {}
var _tab_buttons: Dictionary = {}

@onready var _margin: MarginContainer = $Margin
@onready var _header: PanelContainer = $Margin/Root/Header
@onready var _back_button: Button = $Margin/Root/Header/HeaderRow/BackButton
@onready var _refresh_label: Label = $Margin/Root/Header/HeaderRow/RefreshLabel
@onready var _tabs_box: HBoxContainer = $Margin/Root/CategoryScroll/CategoryTabs
@onready var _banner: PanelContainer = $Margin/Root/Banner
@onready var _banner_label: Label = $Margin/Root/Banner/BannerRow/BannerLabel
@onready var _banner_retry_button: Button = $Margin/Root/Banner/BannerRow/BannerRetryButton
@onready var _list_scroll: ScrollContainer = $Margin/Root/ListArea/ListScroll
@onready var _row_list: VBoxContainer = $Margin/Root/ListArea/ListScroll/RowList
@onready var _status_box: VBoxContainer = $Margin/Root/ListArea/StatusBox
@onready var _status_label: Label = $Margin/Root/ListArea/StatusBox/StatusLabel
@onready var _retry_button: Button = $Margin/Root/ListArea/StatusBox/RetryButton
@onready var _empty_box: VBoxContainer = $Margin/Root/ListArea/EmptyBox
@onready var _empty_label: Label = $Margin/Root/ListArea/EmptyBox/EmptyLabel
@onready var _body_host: OverlayHost = $BodyOverlay
@onready var _body: InformationBody = $BodyOverlay/InformationBody


## UseCase・遷移の相手・リンクを開く処理を渡す。_ready より前に呼ぶとその値を使い、呼ばなければ
## _ready がオートロードから取る。shell_open を渡さなければ OS.shell_open（本文のリンク）。
func setup(
	get_list: GetInformationListUseCase,
	fetch_list: FetchInformationListUseCase,
	fetch_body: FetchInformationBodyUseCase,
	mark_read: MarkInformationReadUseCase,
	router: Object,
	shell_open: Callable = Callable()
) -> void:
	_get_list = get_list
	_fetch_list = fetch_list
	_fetch_body = fetch_body
	_mark_read = mark_read
	_router = router
	_shell_open = shell_open
	_is_configured = true


func _ready() -> void:
	if not _is_configured:
		setup(
			AppContext.get_information_list_use_case(),
			AppContext.fetch_information_list_use_case(),
			AppContext.fetch_information_body_use_case(),
			AppContext.mark_information_read_use_case(),
			SceneRouter
		)
	_header.add_theme_stylebox_override("panel", InformationText.panel_style())
	_banner.add_theme_stylebox_override("panel", InformationText.panel_style())
	_build_tabs()
	_back_button.pressed.connect(_on_back_pressed)
	_banner_retry_button.pressed.connect(_on_retry_pressed)
	_retry_button.pressed.connect(_on_retry_pressed)
	_body.setup(_fetch_body, _shell_open)
	_body.displayed.connect(_on_body_displayed)
	_body.close_pressed.connect(_body_host.close)
	_body_host.register(&"body", _body, OverlayHost.DimType.FULLSCREEN, true)
	_body_host.closing.connect(_on_body_closing)
	_body_host.closed.connect(_on_body_closed)
	_apply_safe_area()
	# 開いた直後は login の一覧（メモリ）をすぐ出し、取り直しは裏で 1 本
	_entries = _get_list.handle()
	_render(false)
	await _refresh()


## Android の戻る操作: 本文が開いていれば閉じ、無ければ「戻る」と同じ（仮置き。実機は未確認。1-1）。
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if _body_host == null or not _body_host.handle_back_request():
		_on_back_pressed()


# --- 取り直し ---


## POST /information/list で取り直して描く。取り直し中は 2 本目を送らない。
func _refresh() -> void:
	if _is_fetching:
		return
	_is_fetching = true
	_update_refresh_label()
	var result := await _fetch_list.handle()
	if not is_inside_tree():
		return
	_is_fetching = false
	_has_fetched = true
	_update_refresh_label()
	if not result.ok:
		_list_error = result.error
		if result.error.kind == AppError.Kind.SESSION_EXPIRED:
			await _expire_session(result.error)
			return
		_render(true)
		return
	_list_error = null
	# 既読の状態も含めてメモリから作り直す（取り直しの間に既読にしたものを未読に戻さない）
	_entries = _get_list.handle()
	_render(true)


func _on_retry_pressed() -> void:
	if _is_leaving:
		return
	await _refresh()


func _update_refresh_label() -> void:
	_refresh_label.text = InformationText.REFRESHING if _is_fetching else ""


# --- 一覧の描画 ---


## 今のタブの一覧・タブの「●」・帯・状態を描く。keep_scroll が真なら一覧のスクロール位置を保つ。
func _render(keep_scroll: bool) -> void:
	var scroll_before := _list_scroll.scroll_vertical
	_rows.clear()
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	var shown := _filtered_entries()
	for entry in shown:
		var row: InformationRow = ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(entry)
		row.pressed_information.connect(_on_row_pressed)
		_rows[entry.item.id] = row
	_update_tabs()
	_render_state(shown.is_empty())
	if keep_scroll:
		_list_scroll.set_deferred("scroll_vertical", scroll_before)


## 一覧の領域の状態と取り直しの帯を決める（1-4）。取り直しの失敗は空の文より優先する（IN-P6）。
func _render_state(is_shown_empty: bool) -> void:
	var has_error := _list_error != null
	var no_entries := _entries.is_empty()
	var banner_on := has_error and not no_entries
	_banner.visible = banner_on
	if banner_on:
		_show_error_text(_banner_label, _banner_retry_button, _list_error)
	if has_error and no_entries:
		_view = View.ERROR
		_show_error_text(_status_label, _retry_button, _list_error)
	elif is_shown_empty:
		_view = View.EMPTY
		# 一覧全体が 0 件なら「お知らせはありません」、選んだカテゴリだけが 0 件なら「このカテゴリの…」
		_empty_label.text = (
			InformationText.EMPTY if no_entries else InformationText.EMPTY_CATEGORY
		)
	else:
		_view = View.LIST
	_list_scroll.visible = _view == View.LIST
	_status_box.visible = _view == View.ERROR
	_empty_box.visible = _view == View.EMPTY


## エラー文を label に出し、再試行ボタンを決める。セッション切れは文だけ（2 秒後にタイトルへ戻るので再試行なし）。
## ErrorView.show_error は 429 の待ちで await するが、ここでは待たない（呼び出し側を止めない）。
func _show_error_text(label: Label, retry_button: Button, error: AppError) -> void:
	if error.kind == AppError.Kind.SESSION_EXPIRED:
		label.text = ErrorMessages.text(error)
		ErrorView.hide_retry(retry_button)
		return
	ErrorView.show_error(label, retry_button, error)


## タブの文字を更新する（未読のあるタブに「●」）。
func _update_tabs() -> void:
	for code in _tab_buttons:
		var button: Button = _tab_buttons[code]
		button.text = InformationText.tab_text(
			InformationText.tab_label(code), _has_unread_in(code)
		)


## code のタブ（そのカテゴリ）に未読があるか。未知のカテゴリのお知らせはどのタブにも効かない。
func _has_unread_in(code: String) -> bool:
	for entry in _entries:
		if entry.is_unread and entry.item.category == code:
			return true
	return false


## 今のタブ（選んだカテゴリ）で見せる一覧（サーバーの順のまま絞るだけ。未知のカテゴリは出ない）。
func _filtered_entries() -> Array[InformationEntry]:
	var shown: Array[InformationEntry] = []
	for entry in _entries:
		if entry.item.category == _category:
			shown.append(entry)
	return shown


# --- 組み立て・タブ ---


func _build_tabs() -> void:
	var group := ButtonGroup.new()
	for code in InformationText.TAB_CODES:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = code == _category
		button.custom_minimum_size = Vector2(TAB_MIN_WIDTH, 68)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.add_theme_font_size_override("font_size", 28)
		button.text = InformationText.tab_label(code)
		InformationText.style_toggle(button)
		button.pressed.connect(_on_tab_pressed.bind(code))
		_tabs_box.add_child(button)
		_tab_buttons[code] = button


func _on_tab_pressed(code: String) -> void:
	if _is_leaving or code == _category:
		return
	_category = code
	_render(false)


# --- 本文・既読 ---


func _on_row_pressed(information_id: int) -> void:
	if _is_leaving or _body_host.is_open():
		return
	var entry := _find_entry(information_id)
	if entry == null:
		return
	# 背面の一覧は隠す（暗幕は使わず全面のパネルで覆う。一覧の状態・スクロール位置は保たれる）
	_margin.visible = false
	if not _body_host.open(&"body"):
		_margin.visible = true
		return
	await _body.open(entry.item)


func _on_body_closing(_kind: StringName) -> void:
	_body.close()


func _on_body_closed(_kind: StringName) -> void:
	_margin.visible = true


## 本文が表示できた（N5）。既読にして、行・タブの「●」を即時に更新する。
func _on_body_displayed(information_id: int) -> void:
	_mark_read.handle(information_id)
	var entry := _find_entry(information_id)
	if entry == null:
		return
	entry.is_unread = false
	var row: InformationRow = _rows.get(information_id, null)
	if row != null and is_instance_valid(row):
		row.setup(entry)
	_update_tabs()


func _find_entry(information_id: int) -> InformationEntry:
	for entry in _entries:
		if entry.item.id == information_id:
			return entry
	return null


# --- 戻る・セッション切れ ---


func _on_back_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_home()


## SESSION_EXPIRED: 本文のパネルが開いていれば先に閉じてから文を出し（文が出る一覧の領域はパネルの背面で
## 見えないため）、session_notice_sec 秒後にタイトルへ。待つ間は _is_leaving で操作を受けない。
func _expire_session(error: AppError) -> void:
	# 本文は先に閉じる（遷移中は OverlayHost が閉じないので、_is_leaving を立てる前に）
	_body_host.close()
	_is_leaving = true
	_list_error = error
	_render(true)
	await get_tree().create_timer(session_notice_sec).timeout
	if not is_inside_tree() or _router == null:
		return
	_router.goto_title()


# --- 録画ドライバー・テスト用 ---


## 一覧の領域の状態。
func current_view() -> View:
	return _view


## 取り直し中か。
func is_fetching() -> bool:
	return _is_fetching


## 取り直しが一度でも終わったか（成功・失敗を問わない）。
func has_fetched() -> bool:
	return _has_fetched


## 本文のパネルが開いているか。
func is_body_open() -> bool:
	return _body_host.is_open()


## 本文の状態。
func body_state() -> InformationBody.State:
	return _body.state()


## 選んでいるタブのコード。
func current_category() -> String:
	return _category


## 表示順のタイトル（タブで絞った後の行）。
func displayed_titles() -> Array[String]:
	var titles: Array[String] = []
	for entry in _filtered_entries():
		titles.append(entry.item.title)
	return titles


## 表示している行のうち未読の件数。
func displayed_unread_count() -> int:
	var count := 0
	for entry in _filtered_entries():
		if entry.is_unread:
			count += 1
	return count


## 録画ドライバー用: 行の指定（"#<n>"＝表示順の 1 始まりか、タイトル全文）の行。無ければ null。
func row_of(spec: String) -> InformationRow:
	var shown := _filtered_entries()
	if spec.begins_with("#") and spec.substr(1).is_valid_int():
		var index := spec.substr(1).to_int() - 1
		if index >= 0 and index < shown.size():
			return _rows.get(shown[index].item.id, null)
		return null
	for entry in shown:
		if entry.item.title == spec:
			return _rows.get(entry.item.id, null)
	return null


## 録画ドライバー用: `information rows=… order=… unread=… tab=… banner=on|off`（E2E: の行の本体）。
func summary_line() -> String:
	return (
		"information rows=%d order=%s unread=%d tab=%s banner=%s"
		% [
			displayed_titles().size(),
			",".join(displayed_titles()),
			displayed_unread_count(),
			_category,
			"on" if _banner.visible else "off",
		]
	)


# --- 安全領域 ---


## 端末の安全領域を Margin と本文の余白に足す（モバイルのみ。デスクトップは基本の余白だけ）。
func _apply_safe_area() -> void:
	var margins := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if SafeAreaMargins.is_safe_area_platform(OS.get_name()):
		margins = SafeAreaMargins.to_viewport(
			DisplayServer.get_display_safe_area(),
			DisplayServer.window_get_size(),
			get_viewport().get_visible_rect().size
		)
	apply_safe_margins(margins)


## 安全領域の余白（SafeAreaMargins.to_viewport の戻り値の形）を基本の余白に足して反映する。
func apply_safe_margins(margins: Dictionary) -> void:
	var left := BASE_MARGIN_SIDE + int(margins["left"])
	var right := BASE_MARGIN_SIDE + int(margins["right"])
	var top := BASE_MARGIN_VERTICAL + int(margins["top"])
	var bottom := BASE_MARGIN_VERTICAL + int(margins["bottom"])
	_margin.add_theme_constant_override("margin_left", left)
	_margin.add_theme_constant_override("margin_right", right)
	_margin.add_theme_constant_override("margin_top", top)
	_margin.add_theme_constant_override("margin_bottom", bottom)
	_body.apply_margins(left, top, right, bottom)
