## メール画面の presenter（client_design.md 1・4-2・5）。
##
## 目的: 一覧（カテゴリのタブ・絞り込み）・詳細・受け取り・一括受け取り・ロックを、UseCase を呼んで描く。
##       業務の判断はしない（受け取れるかの規則は MailItem、手順は UseCase、文言は MailboxText）。
## 流れ:
##   1. 開いたとき（_ready）: 「読み込み中…」→ FetchMailListUseCase（冪等キーなし。開くたびに取り直す）→ 一覧・空・失敗
##   2. 絞り込み（タブ・優先度・未読のみ・ロック中のみ）を変えるたびに、今の条件で list を取り直す。
##      取り直している間は今の行を残して半透明にし、ヘッダーに「更新中…」を出す
##   3. 行のタップ → 詳細（重ねる部品）。未読なら裏で OpenMailUseCase（詳細はすぐ出す。失敗しても開いたまま）
##   4. 「受け取る」→ ReceiveMailUseCase（未読なら open → receive）→ 結果。応答が返す項目（未読 → 既読・受け取り済み・
##      ロック）だけ画面の一覧の項目に即時反映し、書き込みが 1 回でも成功していたら、詳細・結果・確認を閉じるときに
##      list を取り直す（_dirty。未読数・並び・消失はサーバーの値で揃える。5-1）
##   5. 「一括受け取り」→ 確認（対象のカテゴリ・絞り込みが反映されない注意）→ ReceiveAllMailUseCase → 結果
## 同時 1 リクエスト（_busy。1-4）: サーバーが同じプレイヤーの書き込みを直列化する（ロック待ち 5 秒）ので、操作は 1 つずつ。
##   通信中はタブ・絞り込み・一括受け取り・行のタップを受けない。「戻る」だけ有効（応答が来たとき画面が無ければ何もしない）。
## 冪等キー（4-2）: presenter が操作ごとに持つ（_keys。open・receive はメールごと、lock はメールと値ごと、receive_all は
##   カテゴリごと）。成功したら捨て、失敗したら IdempotencyKey.can_reuse(error.kind) で、通信断・409・503・429・500 は
##   同じキーで再送、BUSINESS（HTTP 299）は作り直す。list は付けない。キーの値は出力しない。
## エラー: メール固有の 5 つは MailboxText が error_code で分類した文（20001・20002・20004・20005 は再試行なし）。
##   それ以外は ErrorMessages。SESSION_EXPIRED は文を見せて 2 秒後にタイトルへ。
## 画面の破棄: await から戻ったとき、ツリーの外なら何も触らない（1-4）。
## 安全領域: SafeAreaMargins で Margin の余白に足す（モバイルのみ。基本の余白は上下 48。1-7）。
class_name MailboxPresenter
extends Control

## 一覧の領域の状態（1-4）
enum View { LOADING, LIST, EMPTY, ERROR }
## 重ねている部品
enum Overlay { NONE, DETAIL, RESULT, CONFIRM }
## 詳細の「再試行」で何をやり直すか
enum DetailRetry { NONE, RECEIVE, LOCK }

const BASE_MARGIN_SIDE := 48
const BASE_MARGIN_VERTICAL := 48
## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数の既定（agreement・login_bonus と同じ）
const SESSION_NOTICE_SEC := 2.0
const TAB_MIN_WIDTH := 190
const ROW_SCENE := preload("res://contexts/mailbox/presentation/mailbox/mail_row.tscn")

## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数（テストで短くできるよう変数にしてある）
var session_notice_sec: float = SESSION_NOTICE_SEC
## 最後の書き込み操作の結果（録画ドライバーの出力用。{kind, ok, error_code, received}。まだ無ければ空）
var last_action: Dictionary = {}

var _fetch_list: FetchMailListUseCase
var _open_mail: OpenMailUseCase
var _receive_mail: ReceiveMailUseCase
var _receive_all: ReceiveAllMailUseCase
var _lock_mail: LockMailUseCase
var _view_builder: MailContentViewBuilder
var _router: Object
var _is_configured: bool = false
var _is_leaving: bool = false
var _filter: MailFilter = MailFilter.new()
var _mail_list: MailList = MailList.new()
var _view: View = View.LOADING
## 通信中か（同時 1 リクエスト）と、何の通信か（詳細のボタンの出し方と閉じてよいかに使う）
var _busy: bool = false
var _busy_op: MailDetail.Busy = MailDetail.Busy.NONE
## 一覧を取り直している間（今の行を残して半透明にする）
var _refreshing: bool = false
## 書き込みが成功した（閉じるときに list を取り直す）
var _dirty: bool = false
var _overlay_kind: Overlay = Overlay.NONE
var _detail_mail: MailItem = null
var _detail_retry: DetailRetry = DetailRetry.NONE
## 一括受け取りの確認で見せた対象のカテゴリ（空はすべて）
var _confirm_category: String = ""
## 冪等キー（スロット名 → キー）。値は出力しない
var _keys: Dictionary = {}
var _rows: Dictionary = {}
var _tab_buttons: Dictionary = {}

@onready var _margin: MarginContainer = $Margin
@onready var _back_button: Button = $Margin/Root/Header/HeaderRow/BackButton
@onready var _unread_label: Label = $Margin/Root/Header/HeaderRow/UnreadLabel
@onready var _tabs_box: HBoxContainer = $Margin/Root/CategoryScroll/CategoryTabs
@onready var _priority_button: OptionButton = $Margin/Root/FilterRow/PriorityButton
@onready var _unread_only_button: Button = $Margin/Root/FilterRow/UnreadOnlyButton
@onready var _locked_only_button: Button = $Margin/Root/FilterRow/LockedOnlyButton
@onready var _list_scroll: ScrollContainer = $Margin/Root/ListArea/ListScroll
@onready var _row_list: VBoxContainer = $Margin/Root/ListArea/ListScroll/RowList
@onready var _status_box: VBoxContainer = $Margin/Root/ListArea/StatusBox
@onready var _status_label: Label = $Margin/Root/ListArea/StatusBox/StatusLabel
@onready var _retry_button: Button = $Margin/Root/ListArea/StatusBox/RetryButton
@onready var _empty_box: VBoxContainer = $Margin/Root/ListArea/EmptyBox
@onready var _empty_label: Label = $Margin/Root/ListArea/EmptyBox/EmptyLabel
@onready var _clear_filter_button: Button = $Margin/Root/ListArea/EmptyBox/ClearFilterButton
@onready var _receive_all_button: Button = $Margin/Root/BottomBar/ReceiveAllButton
@onready var _overlay: Control = $Overlay
@onready var _dim: ColorRect = $Overlay/Dim
@onready var _detail: MailDetail = $Overlay/Center/MailDetail
@onready var _result: ReceiveResult = $Overlay/Center/ReceiveResult
@onready var _confirm: ConfirmDialog = $Overlay/Center/ConfirmDialog


## UseCase・名前の引き・遷移の相手を渡す。_ready より前に呼ぶとその値を使い、呼ばなければ _ready がオートロードから取る。
func setup(
	fetch_list: FetchMailListUseCase,
	open_mail: OpenMailUseCase,
	receive_mail: ReceiveMailUseCase,
	receive_all: ReceiveAllMailUseCase,
	lock_mail: LockMailUseCase,
	view_builder: MailContentViewBuilder,
	router: Object
) -> void:
	_fetch_list = fetch_list
	_open_mail = open_mail
	_receive_mail = receive_mail
	_receive_all = receive_all
	_lock_mail = lock_mail
	_view_builder = view_builder
	_router = router
	_is_configured = true


func _ready() -> void:
	if not _is_configured:
		setup(
			AppContext.fetch_mail_list_use_case(),
			AppContext.open_mail_use_case(),
			AppContext.receive_mail_use_case(),
			AppContext.receive_all_mail_use_case(),
			AppContext.lock_mail_use_case(),
			AppContext.mail_content_view_builder(),
			SceneRouter
		)
	_build_tabs()
	_build_priority_options()
	MailboxText.style_toggle(_unread_only_button)
	MailboxText.style_toggle(_locked_only_button)
	_back_button.pressed.connect(_on_back_pressed)
	_priority_button.item_selected.connect(_on_priority_selected)
	_unread_only_button.toggled.connect(_on_unread_only_toggled)
	_locked_only_button.toggled.connect(_on_locked_only_toggled)
	_retry_button.pressed.connect(_on_list_retry_pressed)
	_clear_filter_button.pressed.connect(_on_clear_filter_pressed)
	_receive_all_button.pressed.connect(_on_receive_all_pressed)
	_dim.gui_input.connect(_on_dim_input)
	_detail.receive_pressed.connect(_on_detail_receive_pressed)
	_detail.lock_pressed.connect(_on_detail_lock_pressed)
	_detail.close_pressed.connect(_close_overlay)
	_detail.retry_pressed.connect(_on_detail_retry_pressed)
	_result.close_pressed.connect(_close_overlay)
	_confirm.confirmed.connect(_on_confirm_pressed)
	_confirm.retry_pressed.connect(_on_confirm_pressed)
	_confirm.cancelled.connect(_close_overlay)
	_apply_safe_area()
	_sync_filter_controls()
	_show_view(View.LOADING)
	await _load_list(false)


## Android の戻る操作: 重ねる部品があれば閉じ、無ければ「戻る」と同じ（仮置き。実機は未確認。1-1）。
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if _overlay_kind != Overlay.NONE:
		_close_overlay()
	else:
		_on_back_pressed()


# --- 一覧の取得・描画 ---


## list を今の条件で取り直して描く。keep_scroll が真なら、一覧のスクロール位置を保つ（書き込みの後の取り直し）。
func _load_list(keep_scroll: bool) -> void:
	_set_busy(true, MailDetail.Busy.NONE)
	var had_list := _view == View.LIST or _view == View.EMPTY
	if had_list:
		_refreshing = true
	else:
		_show_view(View.LOADING)
	_refresh_header()
	var scroll_before := _list_scroll.scroll_vertical
	var result := await _fetch_list.handle(_filter)
	if not is_inside_tree():
		return
	_refreshing = false
	_set_busy(false, MailDetail.Busy.NONE)
	if not result.ok:
		_show_list_error(result.error)
		return
	_mail_list = result.mail_list
	_render_list()
	if keep_scroll:
		_list_scroll.set_deferred("scroll_vertical", scroll_before)


## 一覧・タブの数・ヘッダーを描く。0 件なら空の表示。
func _render_list() -> void:
	_rows.clear()
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	for mail in _mail_list.mails:
		var row: MailRow = ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(mail, _views_of(mail))
		row.pressed_mail.connect(_on_row_pressed)
		_rows[mail.trx_mailbox_id] = row
	_update_tabs()
	_refresh_header()
	if _mail_list.mails.is_empty():
		_empty_label.text = MailboxText.EMPTY_FILTERED if _filter.is_active() else MailboxText.EMPTY
		_clear_filter_button.visible = _filter.is_active()
		_show_view(View.EMPTY)
	else:
		_show_view(View.LIST)


## 一覧の領域の状態を切り替える（1-4）。
func _show_view(view: View) -> void:
	_view = view
	_list_scroll.visible = view == View.LIST
	_status_box.visible = view == View.LOADING or view == View.ERROR
	_empty_box.visible = view == View.EMPTY
	if view == View.LOADING:
		_status_label.text = MailboxText.LOADING
		ErrorView.hide_retry(_retry_button)


## 一覧の取得の失敗（文＋再試行。SESSION_EXPIRED は文を見せてタイトルへ）。
func _show_list_error(error: AppError) -> void:
	_show_view(View.ERROR)
	_refresh_header()
	MailboxText.show_error(_status_label, _retry_button, error, MailboxText.Op.LIST)
	if error.kind == AppError.Kind.SESSION_EXPIRED:
		await _go_title_after_notice()


## ヘッダー右（更新中…／未読 N。0 は非表示）と、取り直し中の一覧の半透明。
func _refresh_header() -> void:
	var text := (
		MailboxText.REFRESHING if _refreshing else MailboxText.unread_text(_mail_list.total_unread)
	)
	_unread_label.text = text
	_unread_label.visible = text != ""
	_list_scroll.modulate.a = 0.5 if _refreshing else 1.0


## タブの文字「<ラベル>（<未読数>）」を更新する。未読数は絞り込みの影響を受けない（サーバー仕様）。
func _update_tabs() -> void:
	for category in _tab_buttons:
		var button: Button = _tab_buttons[category]
		if category == "":
			button.text = MailboxText.tab_text(MailboxText.TAB_ALL, _mail_list.total_unread)
		else:
			button.text = MailboxText.tab_text(
				MailboxText.category_label(category), _mail_list.unread_count_of(category)
			)


# --- 組み立て（_ready） ---


func _build_tabs() -> void:
	var group := ButtonGroup.new()
	var categories: Array[String] = [""]
	categories.append_array(MailFilter.CATEGORIES)
	for category in categories:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(TAB_MIN_WIDTH, 80)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.add_theme_font_size_override("font_size", 32)
		button.text = (
			MailboxText.TAB_ALL if category == "" else MailboxText.category_label(category)
		)
		MailboxText.style_toggle(button)
		button.pressed.connect(_on_tab_pressed.bind(category))
		_tabs_box.add_child(button)
		_tab_buttons[category] = button


func _build_priority_options() -> void:
	_priority_button.clear()
	var priorities: Array[String] = [""]
	priorities.append_array(MailFilter.PRIORITIES)
	for priority in priorities:
		_priority_button.add_item(MailboxText.priority_option_text(priority))
		_priority_button.set_item_metadata(_priority_button.item_count - 1, priority)


## 絞り込みの部品の見た目を _filter に合わせる（解除のとき。シグナルは出さない）。
func _sync_filter_controls() -> void:
	for category in _tab_buttons:
		(_tab_buttons[category] as Button).set_pressed_no_signal(category == _filter.category)
	var priority_index := 0
	for i in range(_priority_button.item_count):
		if _priority_button.get_item_metadata(i) == _filter.priority:
			priority_index = i
	_priority_button.select(priority_index)
	_unread_only_button.set_pressed_no_signal(_filter.only_unread)
	_locked_only_button.set_pressed_no_signal(_filter.only_locked)


# --- 絞り込み・一覧の操作 ---


func _on_tab_pressed(category: String) -> void:
	if _is_input_blocked() or category == _filter.category:
		_sync_filter_controls()
		return
	_filter.category = category
	await _load_list(false)


func _on_priority_selected(index: int) -> void:
	if _is_input_blocked():
		_sync_filter_controls()
		return
	_filter.priority = str(_priority_button.get_item_metadata(index))
	await _load_list(false)


func _on_unread_only_toggled(pressed: bool) -> void:
	if _is_input_blocked():
		_sync_filter_controls()
		return
	_filter.only_unread = pressed
	await _load_list(false)


func _on_locked_only_toggled(pressed: bool) -> void:
	if _is_input_blocked():
		_sync_filter_controls()
		return
	_filter.only_locked = pressed
	await _load_list(false)


func _on_clear_filter_pressed() -> void:
	if _is_input_blocked():
		return
	_filter = MailFilter.new()
	_sync_filter_controls()
	await _load_list(false)


func _on_list_retry_pressed() -> void:
	if _is_input_blocked():
		return
	await _load_list(false)


func _on_back_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_home()


# --- 詳細・既読 ---


func _on_row_pressed(mail_id: int) -> void:
	if _is_input_blocked() or _overlay_kind != Overlay.NONE:
		return
	var mail := _find_mail(mail_id)
	if mail == null:
		return
	_detail_mail = mail
	_detail_retry = DetailRetry.NONE
	_detail.show_mail(mail, _views_of(mail))
	_show_overlay(Overlay.DETAIL)
	# 未読なら裏で既読にする（詳細はすぐ出す。本文・添付は一覧で返っている）
	if mail.is_unread:
		await _open_in_background(mail)


## 詳細を開いた直後の open（5-2）。失敗しても詳細は開いたまま、「既読を記録できませんでした」を出す。
func _open_in_background(mail: MailItem) -> void:
	var slot := "open:%d" % mail.trx_mailbox_id
	_set_busy(true, MailDetail.Busy.OPEN)
	var result := await _open_mail.handle(mail.trx_mailbox_id, _key(slot))
	if not is_inside_tree():
		return
	_set_busy(false, MailDetail.Busy.NONE)
	_settle_key(slot, result)
	last_action = _action("open", result)
	if result.ok:
		mail.is_unread = false
		_dirty = true
		_refresh_row(mail)
	elif result.error.kind == AppError.Kind.SESSION_EXPIRED:
		await _expire_session(result.error)
		return
	elif _overlay_kind == Overlay.DETAIL and _detail_mail == mail:
		_detail.show_notice(MailboxText.OPEN_FAILED)
	_update_detail_buttons()
	# 既読の記録の間に詳細が閉じられていたら、ここで取り直す
	if _overlay_kind == Overlay.NONE:
		await _reload_if_dirty()


# --- 受け取り（単体） ---


func _on_detail_receive_pressed() -> void:
	if _is_input_blocked() or _detail_mail == null or not _detail_mail.is_receivable():
		return
	var mail := _detail_mail
	var open_slot := "open:%d" % mail.trx_mailbox_id
	var receive_slot := "receive:%d" % mail.trx_mailbox_id
	_detail_retry = DetailRetry.RECEIVE
	_detail.clear_message()
	_set_busy(true, MailDetail.Busy.RECEIVE)
	var result := await _receive_mail.handle(mail, _key(open_slot), _key(receive_slot))
	if not is_inside_tree():
		return
	_set_busy(false, MailDetail.Busy.NONE)
	last_action = _action("receive", result)
	if result.ok:
		last_action["received"] = _received_text(result.views)
		_keys.erase(open_slot)
		_keys.erase(receive_slot)
		# 応答が確かに返す項目だけ反映（受け取り済み。受け取り前の open で既読にもなる）
		mail.is_unread = false
		mail.is_received = true
		_dirty = true
		_refresh_row(mail)
		_show_result("", result.views)
		return
	if result.failed_step == ReceiveMailResult.FailedStep.OPEN:
		_settle_key(open_slot, result)
	else:
		_settle_key(receive_slot, result)
		# 受け取りの前の open は成功している（サーバー側は既読）。閉じるとき取り直して揃える
		if mail.is_unread:
			_dirty = true
	await _show_detail_error(result.error, MailboxText.Op.RECEIVE)


# --- ロック ---


func _on_detail_lock_pressed() -> void:
	if _is_input_blocked() or _detail_mail == null:
		return
	var mail := _detail_mail
	var value := not mail.is_protected
	var slot := "lock:%d:%s" % [mail.trx_mailbox_id, str(value)]
	_detail_retry = DetailRetry.LOCK
	_detail.clear_message()
	_set_busy(true, MailDetail.Busy.LOCK)
	var result := await _lock_mail.handle(mail.trx_mailbox_id, value, _key(slot))
	if not is_inside_tree():
		return
	_set_busy(false, MailDetail.Busy.NONE)
	_settle_key(slot, result)
	last_action = _action("lock", result)
	if result.ok:
		mail.is_protected = value
		_dirty = true
		_refresh_row(mail)
		_update_detail_buttons()
		return
	await _show_detail_error(result.error, MailboxText.Op.LOCK)


func _on_detail_retry_pressed() -> void:
	match _detail_retry:
		DetailRetry.RECEIVE:
			await _on_detail_receive_pressed()
		DetailRetry.LOCK:
			await _on_detail_lock_pressed()


## 詳細の中の操作の失敗を出す（一覧はそのまま）。メール固有の 4 つは閉じたとき一覧を取り直す。
func _show_detail_error(error: AppError, op: MailboxText.Op) -> void:
	if MailboxError.is_final(error):
		_dirty = true
	_update_detail_buttons()
	_detail.show_error(error, op)
	if error.kind == AppError.Kind.SESSION_EXPIRED:
		await _go_title_after_notice()


# --- 一括受け取り ---


func _on_receive_all_pressed() -> void:
	if _is_input_blocked() or _overlay_kind != Overlay.NONE:
		return
	# 確認で見せた対象と、送るカテゴリを同じにする（確認の間にタブは変えられない）
	_confirm_category = _filter.category
	_confirm.show_confirm(
		MailboxText.bulk_confirm_text(_confirm_category), MailboxText.bulk_confirm_note(_filter)
	)
	_show_overlay(Overlay.CONFIRM)


## 確認の「受け取る」と、失敗後の「再試行」。確認は失敗しても閉じない。
func _on_confirm_pressed() -> void:
	if _is_input_blocked():
		return
	var slot := "receive_all:%s" % _confirm_category
	_confirm.clear_error()
	_confirm.set_busy(true)
	_set_busy(true, MailDetail.Busy.NONE)
	var result := await _receive_all.handle(_confirm_category, _key(slot), _mail_list.mails)
	if not is_inside_tree():
		return
	_set_busy(false, MailDetail.Busy.NONE)
	_confirm.set_busy(false)
	last_action = _action("receive_all", result)
	if result.ok:
		last_action["received"] = _received_text(result.views)
		_keys.erase(slot)
		_dirty = true
		_show_result(
			MailboxText.receive_all_count_text(result.total_count),
			MailboxText.merge_views(result.views)
		)
		return
	_settle_key(slot, result)
	if MailboxError.is_final(result.error):
		_dirty = true
	_confirm.show_error(result.error, MailboxText.Op.RECEIVE_ALL)
	if result.error.kind == AppError.Kind.SESSION_EXPIRED:
		await _go_title_after_notice()


# --- 重ねる部品 ---


func _show_result(sub_text: String, views: Array[MailContentView]) -> void:
	_result.show_result(sub_text, views)
	_show_overlay(Overlay.RESULT)


func _show_overlay(kind: Overlay) -> void:
	_overlay_kind = kind
	_overlay.visible = kind != Overlay.NONE
	_detail.visible = kind == Overlay.DETAIL
	_result.visible = kind == Overlay.RESULT
	_confirm.visible = kind == Overlay.CONFIRM


## 重ねる部品を閉じて、書き込みが成功していたら list を取り直す（5-1）。通信中は閉じない。
func _close_overlay() -> void:
	if _overlay_kind == Overlay.NONE or not _can_close_overlay():
		return
	_detail_mail = null
	_show_overlay(Overlay.NONE)
	await _reload_if_dirty()


## 閉じてよいか。詳細は既読の記録（裏の open）の間だけ閉じられる。結果・確認は通信中でなければ閉じられる。
func _can_close_overlay() -> bool:
	if _is_leaving:
		return false
	if _overlay_kind == Overlay.DETAIL:
		return not _busy or _busy_op == MailDetail.Busy.OPEN
	return not _busy


## 暗幕のタップ（マウス左・タッチ）で閉じる。通信中は閉じない（結果を取りこぼさない）。
func _on_dim_input(event: InputEvent) -> void:
	var is_tap := (
		(
			event is InputEventMouseButton
			and (event as InputEventMouseButton).pressed
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
		)
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	)
	if is_tap:
		await _close_overlay()


func _reload_if_dirty() -> void:
	if not _dirty:
		return
	_dirty = false
	await _load_list(true)


# --- 状態・小さな部品 ---


## 通信中の切り替え（同時 1 リクエスト）。タブ・絞り込み・一括受け取りを無効にし、詳細のボタンも合わせる。
func _set_busy(busy: bool, op: MailDetail.Busy) -> void:
	_busy = busy
	_busy_op = op if busy else MailDetail.Busy.NONE
	for category in _tab_buttons:
		(_tab_buttons[category] as Button).disabled = busy
	_priority_button.disabled = busy
	_unread_only_button.disabled = busy
	_locked_only_button.disabled = busy
	_receive_all_button.disabled = busy
	_update_detail_buttons()


func _update_detail_buttons() -> void:
	if _detail_mail != null and _overlay_kind == Overlay.DETAIL:
		_detail.update_buttons(_detail_mail, _busy_op if _busy else MailDetail.Busy.NONE)


## 操作を受けない状態か（通信中・タイトルへ戻る途中）。
func _is_input_blocked() -> bool:
	return _busy or _is_leaving


func _find_mail(mail_id: int) -> MailItem:
	for mail in _mail_list.mails:
		if mail.trx_mailbox_id == mail_id:
			return mail
	return null


## 添付の表示用の値（名前・絵）。ラベルは受け取り直前の一覧（そのメール）から引く。
func _views_of(mail: MailItem) -> Array[MailContentView]:
	var mails: Array[MailItem] = [mail]
	return _view_builder.build_views(mail.contents, MailContentViewBuilder.label_table_of(mails))


## 書き込みの応答の確かな項目を反映した mail で、行を描き直す（位置は保つ）。
func _refresh_row(mail: MailItem) -> void:
	var row: MailRow = _rows.get(mail.trx_mailbox_id, null)
	if row != null and is_instance_valid(row):
		row.setup(mail, _views_of(mail))


## 冪等キー: スロットのキーを返す（無ければ作る）。
func _key(slot: String) -> String:
	if not _keys.has(slot):
		_keys[slot] = IdempotencyKey.generate()
	return _keys[slot]


## 通信のあとのキーの扱い: 成功したら捨てる。失敗は can_reuse が偽（BUSINESS）のときだけ作り直す
## （通信断・409・503・429・500 は同じキーのまま、再送で二重処理にならない）。
func _settle_key(slot: String, result: Result) -> void:
	if result.ok or not IdempotencyKey.can_reuse(result.error.kind):
		_keys.erase(slot)


## 録画ドライバー用の記録（鍵・キーの値は入れない）。
func _action(kind: String, result: Result) -> Dictionary:
	return {
		"kind": kind,
		"ok": result.ok,
		"error_code": -1 if result.ok else result.error.error_code,
		"received": "",
	}


## 「type:id:amount,...」（受け取った添付。録画の出力用）。
func _received_text(views: Array[MailContentView]) -> String:
	var parts: Array[String] = []
	for view in views:
		parts.append("%s:%s:%d" % [view.type, view.id, view.amount])
	return ",".join(parts)


## SESSION_EXPIRED（既読の失敗）。詳細に文を出して 2 秒後にタイトルへ。
func _expire_session(error: AppError) -> void:
	if _overlay_kind == Overlay.DETAIL:
		_detail.show_error(error, MailboxText.Op.OPEN)
	await _go_title_after_notice()


## SESSION_EXPIRED の共通の終わり方（agreement・login_bonus と同じ）: 文を見せ、session_notice_sec 秒後にタイトルへ。
## 待つ前に _is_leaving を立てるので、その間は操作を受けない。
func _go_title_after_notice() -> void:
	_is_leaving = true
	await get_tree().create_timer(session_notice_sec).timeout
	if not is_inside_tree():
		return
	_router.goto_title()


## 録画ドライバー・テスト用: 一覧の領域の状態。
func current_view() -> View:
	return _view


## 録画ドライバー・テスト用: 通信中か。
func is_busy() -> bool:
	return _busy


## 録画ドライバー・テスト用: いま重ねている部品。
func current_overlay() -> Overlay:
	return _overlay_kind


## 録画ドライバー用: 表示順の mst_mailbox_id（rec_mail_ の後ろの名前にして並べる）。
func displayed_mail_names() -> Array[String]:
	var names: Array[String] = []
	for mail in _mail_list.mails:
		names.append(mail.mst_mailbox_id.trim_prefix("rec_mail_"))
	return names


## 録画ドライバー用: 名前（rec_mail_ の後ろ）のメール。無ければ null。
func mail_of(mail_name: String) -> MailItem:
	for mail in _mail_list.mails:
		if mail.mst_mailbox_id.trim_prefix("rec_mail_") == mail_name:
			return mail
	return null


## 録画ドライバー用: 名前（rec_mail_ の後ろ）の行。無ければ null。
func row_of(mail_name: String) -> MailRow:
	for mail in _mail_list.mails:
		if mail.mst_mailbox_id.trim_prefix("rec_mail_") == mail_name:
			return _rows.get(mail.trx_mailbox_id, null)
	return null


## 録画ドライバー用: 未読数の出力（「カテゴリ:数,...」。0 のカテゴリは出さない）と合計・件数。
func summary_line() -> String:
	var counts: Array[String] = []
	for category in MailFilter.CATEGORIES:
		var count := _mail_list.unread_count_of(category)
		if count > 0:
			counts.append("%s:%d" % [category, count])
	return (
		"mailbox rows=%d total_unread=%d order=%s unread_counts=%s"
		% [
			_mail_list.mails.size(),
			_mail_list.total_unread,
			",".join(displayed_mail_names()),
			",".join(counts),
		]
	)


## 端末の安全領域を Margin の余白に足す（モバイルのみ。デスクトップは基本の余白だけ）。
func _apply_safe_area() -> void:
	var margins := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if SafeAreaMargins.is_safe_area_platform(OS.get_name()):
		margins = SafeAreaMargins.to_viewport(
			DisplayServer.get_display_safe_area(),
			DisplayServer.window_get_size(),
			get_viewport().get_visible_rect().size
		)
	apply_safe_margins(margins)


## 安全領域の余白（SafeAreaMargins.to_viewport の戻り値の形）を、基本の余白に足して Margin へ反映する。
func apply_safe_margins(margins: Dictionary) -> void:
	_margin.add_theme_constant_override("margin_left", BASE_MARGIN_SIDE + int(margins["left"]))
	_margin.add_theme_constant_override("margin_right", BASE_MARGIN_SIDE + int(margins["right"]))
	_margin.add_theme_constant_override("margin_top", BASE_MARGIN_VERTICAL + int(margins["top"]))
	_margin.add_theme_constant_override(
		"margin_bottom", BASE_MARGIN_VERTICAL + int(margins["bottom"])
	)
