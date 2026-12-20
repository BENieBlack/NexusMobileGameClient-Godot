## 通知画面の presenter（client_design.md 1・4-2・4-3）。
##
## 目的: 通知の一覧・「すべて既読」・既読の失敗の帯を、UseCase を呼んで描く。業務の判断はしない
##       （手順は UseCase、文言・色は NotificationText、1 行の描画は NotificationRow）。
## 流れ:
##   1. 開いたとき（_ready）: FetchNotificationListUseCase（POST /notification/list。本文 {}・冪等キーなし）を
##      1 回呼ぶ。取れるまで「読み込み中…」。自動では繰り返さず、一覧の再取得もしない（NC-P6）
##   2. 成功: 行を作り、「未読 N 件」（N は 100 で切り捨て）を出す。0 件なら「通知はありません」。
##      失敗: 中央に ErrorView の文＋「再試行」（0 件と「取れていない」を区別するため空の文は出さない）
##   3. 行を押す: 未読の行だけ ReadNotificationUseCase。応答を待ってから既読の見た目にする（NC-P9）。
##      画面は動かない（遷移・詳細なし）。既読の行は通信しない（NC-P4）
##   4. 「すべて既読」: ReadAllNotificationsUseCase。成功で表示中の全行を既読にする（確認ダイアログなし）
##   5. 既読の失敗: 一覧は残し、行は未読のまま、帯に文＋「再試行」。再試行は同じ操作を、再利用できる失敗なら
##      同じ冪等キーで送り直す。別の行・「すべて既読」を押すと帯を消して新しい操作（新しいキー）になる
## 同時実行: list・read・read_all を合わせて 1 本だけ（_busy）。通信中の行・すべて既読の押下は捨てる。
## 戻る: 通信中も押せる。連打しても goto_home は 1 回（_is_leaving）。Android の戻る操作は「戻る」と同じ（仮置き）。
## セッション切れ: SESSION_EXPIRED は文を見せ、2 秒後にタイトルへ（待つ間は操作を受けない）。
## 画面の破棄: await から戻ったとき、ツリーの外なら何も触らない。
## 部品: 行の一覧は NotificationListView、既読の操作（キーの保持と UseCase の呼び分け）は NotificationOperation。
## 安全領域: SafeAreaMargins で Margin に足す（モバイルのみ。基本の余白は上下左右 48）。
class_name NotificationPresenter
extends Control

## 一覧の領域の状態（1-4）
enum View { LOADING, LIST, EMPTY, ERROR }

const BASE_MARGIN_SIDE := 48
const BASE_MARGIN_VERTICAL := 48
## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数の既定（お知らせ・メールと同じ）
const SESSION_NOTICE_SEC := 2.0

## 帯に出す操作の種類（NotificationOperation と同じ）
const OP_READ := NotificationOperation.OP_READ
const OP_READ_ALL := NotificationOperation.OP_READ_ALL

## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数（テストで短くできるよう変数にしてある）
var session_notice_sec: float = SESSION_NOTICE_SEC

var _fetch_list: FetchNotificationListUseCase
var _operation: NotificationOperation
var _list_view: NotificationListView
var _router: Object
var _is_configured: bool = false
var _is_leaving: bool = false
## 通信中か（list・read・read_all を合わせて同時に 1 本）
var _busy: bool = false
## 一覧の取得が一度でも終わったか（成功・失敗を問わない。録画ドライバーが落ち着きを待つ判定に使う）
var _has_fetched: bool = false
## 直近の一覧の取得の失敗（再試行の開始・成功で null に戻す）
var _list_error: AppError = null
## 一覧の取得に一度でも成功したか（失敗後の再試行中に「通知はありません」を出さず、読み込み中に戻すための印）
var _list_loaded: bool = false
## 直近の既読の失敗（帯。次の操作の開始・成功で null に戻す）
var _banner_error: AppError = null
## 応答の unread_count（-1 = 分からない）。表示用。メモリの値とは別に、この画面の表示だけに使う
var _unread_count: int = -1
var _view: View = View.LOADING

@onready var _margin: MarginContainer = $Margin
@onready var _header: PanelContainer = $Margin/Root/Header
@onready var _back_button: Button = $Margin/Root/Header/HeaderRow/BackButton
@onready var _read_all_button: Button = $Margin/Root/Header/HeaderRow/ReadAllButton
@onready var _unread_label: Label = $Margin/Root/SubHeader/UnreadLabel
@onready var _refresh_label: Label = $Margin/Root/SubHeader/RefreshLabel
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


## UseCase と遷移の相手を渡す。_ready より前に呼ぶとその値を使い、呼ばなければ _ready がオートロードから取る。
func setup(
	fetch_list: FetchNotificationListUseCase,
	read: ReadNotificationUseCase,
	read_all: ReadAllNotificationsUseCase,
	router: Object
) -> void:
	_fetch_list = fetch_list
	_operation = NotificationOperation.new(read, read_all)
	_router = router
	_is_configured = true


func _ready() -> void:
	if not _is_configured:
		setup(
			AppContext.fetch_notification_list_use_case(),
			AppContext.read_notification_use_case(),
			AppContext.read_all_notifications_use_case(),
			SceneRouter
		)
	_header.add_theme_stylebox_override("panel", NotificationText.panel_style())
	_banner.add_theme_stylebox_override("panel", NotificationText.panel_style())
	_back_button.pressed.connect(_on_back_pressed)
	_read_all_button.pressed.connect(_on_read_all_pressed)
	_list_view = NotificationListView.new(_row_list)
	_list_view.row_pressed.connect(_on_row_pressed)
	_banner_retry_button.pressed.connect(_on_banner_retry_pressed)
	_retry_button.pressed.connect(_on_list_retry_pressed)
	_apply_safe_area()
	_render()
	await _fetch()


## Android の戻る操作: 「戻る」と同じ（仮置き。実機は未確認。1-1）。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not BackRequest.is_consumed(self):
		_on_back_pressed()


# --- 一覧の取得 ---


## POST /notification/list で取って描く。通信中は 2 本目を送らない。
func _fetch() -> void:
	if _busy:
		return
	_busy = true
	# 再試行の開始: 失敗の表示を捨てて「読み込み中…」に戻す（ERROR のまま「更新中…」にしない）
	_list_error = null
	_render()
	var result := await _fetch_list.handle()
	if not is_inside_tree():
		return
	_busy = false
	_has_fetched = true
	if not result.ok:
		_list_error = result.error
		if result.error.kind == AppError.Kind.SESSION_EXPIRED:
			await _expire_session()
			return
		_render()
		return
	_list_error = null
	_list_loaded = true
	_unread_count = result.unread_count
	_list_view.set_items(result.items)
	_render()


func _on_list_retry_pressed() -> void:
	if _is_leaving or _busy:
		return
	await _fetch()


# --- 既読 ---


## 行の押下。未読の行だけ。通信中・離脱中は捨てる。帯が出ていれば消して新しい操作として始める。
func _on_row_pressed(trx_notification_id: int) -> void:
	if _is_leaving or _busy:
		return
	if not _list_view.is_unread_row(trx_notification_id):
		return
	await _start_operation(OP_READ, trx_notification_id)


func _on_read_all_pressed() -> void:
	if _is_leaving or _busy or _read_all_button.disabled:
		return
	await _start_operation(OP_READ_ALL, 0)


## 新しい既読の操作を始める（前の失敗の帯と冪等キーは捨てる）。
func _start_operation(kind: String, id: int) -> void:
	_banner_error = null
	_operation.begin(kind, id)
	await _run_pending()


## 帯の「再試行」。再利用できる失敗なら同じキー、そうでなければ新しいキーで同じ操作を送り直す。
func _on_banner_retry_pressed() -> void:
	if _is_leaving or _busy or not _operation.has_pending() or _banner_error == null:
		return
	_operation.prepare_retry(_banner_error.kind)
	_banner_error = null
	await _run_pending()


## 保持している操作を送り、結果を描く。
func _run_pending() -> void:
	_busy = true
	_render()
	var kind := _operation.kind()
	var id := _operation.id()
	var outcome := await _operation.execute()
	var error: AppError = outcome["error"]
	var unread_count: int = outcome["unread_count"]
	if not is_inside_tree():
		return
	_busy = false
	if error != null:
		if error.kind == AppError.Kind.SESSION_EXPIRED:
			_banner_error = error
			await _expire_session()
			return
		# 失敗: 一覧は残し、行は未読のまま。帯に文と再試行を出す
		_banner_error = error
		_render()
		return
	# 成功: 行を既読にし、件数を応答の値にする（読めなければ件数は触らない）
	_operation.clear()
	_banner_error = null
	if unread_count >= 0:
		_unread_count = unread_count
	if kind == OP_READ:
		_list_view.mark_read(id)
	else:
		# 応答の unread_count が 0 でなくても、表示中の全行を既読にする
		_list_view.mark_all_read()
	_render()


# --- 描画 ---


## 状態（1-4）に合わせて、領域・サブヘッダー・帯・「すべて既読」を決める。
func _render() -> void:
	if _list_error != null:
		_view = View.ERROR
	elif not _list_loaded:
		_view = View.LOADING
	elif _list_view.is_empty():
		_view = View.EMPTY
	else:
		_view = View.LIST
	_list_scroll.visible = _view == View.LIST
	_status_box.visible = _view == View.LOADING or _view == View.ERROR
	_empty_box.visible = _view == View.EMPTY
	if _view == View.EMPTY:
		# .tscn の既定値は翻訳キーのまま（エンジンの自動翻訳は描画時だけに効き、text プロパティ自体は
		# 読み直しても元の値のまま変わらない）。空の文言だけはテストで内容を確かめたいので明示的に設定する
		# （client-localization client_design.md 8 節 未解決点 2 の代替案。loading()・refreshing() と同じ形）
		_empty_label.text = NotificationText.empty()
	match _view:
		View.LOADING:
			_status_label.text = NotificationText.loading()
			ErrorView.hide_retry(_retry_button)
		View.ERROR:
			# 「…ください」の 1 文字だけが 2 行目に落ちないよう、「。」のあとで改行して 2 行にする（人の指示。共通の文言は変えない）。
			# 整形は ErrorView に渡し、カウントダウンの毎秒の書き換えにも効かせる（中央の失敗だけ。帯には渡さない）
			_show_error_text(_status_label, _retry_button, _list_error, _break_after_period)
	var banner_on := _banner_error != null and (_view == View.LIST or _view == View.EMPTY)
	_banner.visible = banner_on
	if banner_on:
		_show_error_text(_banner_label, _banner_retry_button, _banner_error)
	_unread_label.text = NotificationText.unread_text(_unread_count)
	_refresh_label.text = NotificationText.refreshing() if _busy else ""
	_read_all_button.disabled = not _can_read_all()


## 「すべて既読」を押せるか（1-3）。取得できていない・0 件・未読 0・通信中・離脱中は押せない。
## 応答の unread_count が分からない（-1）ときは、未読の行があれば押せる。
## 一覧に出ていない古い未読があっても（unread_count > 0）押せる（サーバーは一覧外の未読も既読にする）。
func _can_read_all() -> bool:
	if _is_leaving or _busy or _view != View.LIST:
		return false
	if _unread_count >= 0:
		return _unread_count > 0
	return _list_view.has_unread_item()


## エラー文を label に出し、再試行ボタンを決める。セッション切れは文だけ（2 秒後にタイトルへ戻るので再試行なし）。
## format は文の整形（空なら整形なし）。SESSION_EXPIRED の文にも ErrorView.show_error にも同じものを渡す。
## ErrorView.show_error は 429 の待ちで await するが、ここでは待たない（呼び出し側を止めない）。
func _show_error_text(
	label: Label, retry_button: Button, error: AppError, format: Callable = Callable()
) -> void:
	if error.kind == AppError.Kind.SESSION_EXPIRED:
		# 先に hide_retry して、動いている 429 のカウントダウンを止めてから文を書く
		ErrorView.hide_retry(retry_button)
		var text := ErrorMessages.text(error)
		label.text = format.call(text) if format.is_valid() else text
		return
	ErrorView.show_error(label, retry_button, error, format)


## 「。」のあとに改行を入れる（中央の失敗の文の整形）。
func _break_after_period(text: String) -> String:
	return text.replace("。", "。\n")


# --- 戻る・セッション切れ ---


func _on_back_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_home()


## SESSION_EXPIRED: 文を出し、session_notice_sec 秒後にタイトルへ。待つ前に _is_leaving を立てるので、
## その間は操作を受けない。
func _expire_session() -> void:
	_is_leaving = true
	_render()
	await get_tree().create_timer(session_notice_sec).timeout
	if not is_inside_tree() or _router == null:
		return
	_router.goto_title()


# --- 録画ドライバー・テスト用 ---


## 一覧の領域の状態。
func current_view() -> View:
	return _view


## 通信中か（list・read・read_all のどれでも）。
func is_busy() -> bool:
	return _busy


## 一覧の取得が一度でも終わったか（成功・失敗を問わない）。
func has_fetched() -> bool:
	return _has_fetched


## 行の指定（"#<n>"＝表示順の 1 始まりか、タイトル全文）の行。無ければ null。
func row_of(spec: String) -> NotificationRow:
	return _list_view.row_of(spec)


## 表示順のタイトル。
func displayed_titles() -> Array[String]:
	return _list_view.displayed_titles()


## 表示している行のうち未読の件数。
func displayed_unread_count() -> int:
	return _list_view.displayed_unread_count()


# --- 安全領域 ---


## 端末の安全領域を Margin に足す（モバイルのみ。デスクトップは基本の余白だけ）。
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
	_margin.add_theme_constant_override("margin_left", BASE_MARGIN_SIDE + int(margins["left"]))
	_margin.add_theme_constant_override("margin_right", BASE_MARGIN_SIDE + int(margins["right"]))
	_margin.add_theme_constant_override("margin_top", BASE_MARGIN_VERTICAL + int(margins["top"]))
	_margin.add_theme_constant_override(
		"margin_bottom", BASE_MARGIN_VERTICAL + int(margins["bottom"])
	)
