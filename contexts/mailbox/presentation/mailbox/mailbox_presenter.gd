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
## 冪等キー（4-2）: MailboxActions が操作ごとに持つ（通信断・409・503・429・500 は同じキーで再送、BUSINESS は作り直す。
##   list は付けない。キーの値は出力しない）。
## エラー: メール固有の 5 つは MailboxText が error_code で分類した文（20001・20002・20004・20005 は再試行なし）。
##   それ以外は ErrorMessages。SESSION_EXPIRED は、重ねた部品を先に閉じてから一覧の領域に文を見せ、2 秒後にタイトルへ。
## 画面の破棄: await から戻ったとき、ツリーの外なら何も触らない（1-4）。
## 分割: 一覧の領域は MailboxListView、絞り込みは MailboxFilterBar、重ねる部品と書き込みの流れ（_busy・_dirty を含む）は
##   MailboxOverlayFlow、UseCase 呼び出しと冪等キーは MailboxActions、録画用の出力は MailboxRecording。
##   presenter は、それらを結ぶ配線と、一覧の取得・遷移・公開の口を持つ。
## 安全領域: SafeAreaMargins で Margin の余白に足す（モバイルのみ。基本の余白は上下 48。1-7）。
class_name MailboxPresenter
extends Control

## enum の別名は PascalCase の定数になり constant-name に合わないので ignore する（他に同じ流儀は無い。enum を presenter に
## 置き直さず、テスト・ドライバーの MailboxPresenter.View / Overlay を変えないための例外）。
## 一覧の領域の状態（1-4）。実体は MailboxListView.View（シーン・テスト・録画ドライバーは従来どおりここから参照する）
const View := MailboxListView.View  # gdlint:ignore = constant-name
## 重ねている部品。実体は MailboxOverlayFlow.Overlay（同上）
const Overlay := MailboxOverlayFlow.Overlay  # gdlint:ignore = constant-name

const BASE_MARGIN_SIDE := 48
const BASE_MARGIN_VERTICAL := 48
## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数の既定（agreement・login_bonus と同じ）
const SESSION_NOTICE_SEC := 2.0

## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数（テストで短くできるよう変数にしてある）
var session_notice_sec: float = SESSION_NOTICE_SEC
## 最後の書き込み操作の結果（録画ドライバーの出力用。{kind, ok, error_code, received}。まだ無ければ空）
var last_action: Dictionary:
	get:
		return _actions.last_action
	set(value):
		_actions.last_action = value

var _fetch_list: FetchMailListUseCase
var _view_builder: MailContentViewBuilder
var _router: Object
var _is_configured: bool = false
var _actions: MailboxActions = MailboxActions.new()
var _filter_bar: MailboxFilterBar = MailboxFilterBar.new()
var _list: MailboxListView = MailboxListView.new()
var _flow: MailboxOverlayFlow = MailboxOverlayFlow.new()
var _mail_list: MailList = MailList.new()

@onready var _margin: MarginContainer = $Margin
@onready var _back_button: Button = $Margin/Root/Header/HeaderRow/BackButton
@onready var _receive_all_button: Button = $Margin/Root/BottomBar/ReceiveAllButton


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
	_actions.setup(open_mail, receive_mail, receive_all, lock_mail)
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
	_filter_bar.setup(self, _is_input_blocked)
	_filter_bar.changed.connect(_on_filter_changed)
	_list.setup(self, _views_of)
	_list.row_pressed.connect(_on_row_pressed)
	_list.retry_pressed.connect(_on_list_retry_pressed)
	_list.clear_filter_pressed.connect(_on_clear_filter_pressed)
	_flow.setup(self, _actions, _list, _views_of, _mails_now, _load_list, _expire_to_title)
	_flow.busy_changed.connect(_on_busy_changed)
	_back_button.pressed.connect(_on_back_pressed)
	_receive_all_button.pressed.connect(_on_receive_all_pressed)
	_apply_safe_area()
	_list.show_view(View.LOADING)
	await _load_list(false)


## Android の戻る操作: 重ねる部品があれば閉じ、無ければ「戻る」と同じ（仮置き。実機は未確認。1-1）。
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or BackRequest.is_consumed(self):
		return
	if not _flow.handle_back_request():
		_on_back_pressed()


# --- 一覧の取得・描画 ---


## list を今の条件で取り直して描く。keep_scroll が真なら、一覧のスクロール位置を保つ（書き込みの後の取り直し）。
## 取り直している間は今の行を残して半透明にする（_list.refreshing）。
func _load_list(keep_scroll: bool) -> void:
	_flow.set_busy(true, MailDetail.Busy.NONE)
	var had_list := _list.view == View.LIST or _list.view == View.EMPTY
	if had_list:
		_list.refreshing = true
	else:
		_list.show_view(View.LOADING)
	_list.refresh_header(_mail_list)
	var scroll_before := _list.scroll_position()
	var result := await _fetch_list.handle(_filter_bar.filter)
	if not is_inside_tree():
		return
	_list.refreshing = false
	_flow.set_busy(false, MailDetail.Busy.NONE)
	if not result.ok:
		_show_list_error(result.error)
		return
	_mail_list = result.mail_list
	_list.render(_mail_list, _filter_bar.filter)
	_filter_bar.update_tabs(_mail_list)
	if keep_scroll:
		_list.restore_scroll(scroll_before)


## 一覧の取得の失敗（文＋再試行。SESSION_EXPIRED は文を見せてタイトルへ）。
## 部品が開いていないことを前提とし、flow の閉じる手順（_expire_session）は通らない。
func _show_list_error(error: AppError) -> void:
	if error.kind == AppError.Kind.SESSION_EXPIRED:
		await _expire_to_title(error)
		return
	_list.show_error(error, _mail_list)


# --- 絞り込み・一覧の操作 ---


## タブ・優先度・トグルのどれかが変わった（通信中の操作は MailboxFilterBar が受けない）。
func _on_filter_changed() -> void:
	await _load_list(false)


func _on_clear_filter_pressed() -> void:
	if _is_input_blocked():
		return
	_filter_bar.reset()
	await _load_list(false)


func _on_list_retry_pressed() -> void:
	if _is_input_blocked():
		return
	await _load_list(false)


func _on_row_pressed(mail_id: int) -> void:
	if _is_input_blocked() or _flow.overlay_kind != Overlay.NONE:
		return
	var mail := _find_mail(mail_id)
	if mail != null:
		await _flow.open_detail(mail)


func _on_receive_all_pressed() -> void:
	_flow.show_receive_all_confirm(_filter_bar.filter)


func _on_back_pressed() -> void:
	if _flow.is_leaving or _router == null:
		return
	_flow.is_leaving = true
	_router.goto_home()


# --- 状態・小さな部品 ---


## 通信中の切り替え。タブ・絞り込み・一括受け取りを無効にする（詳細のボタンは MailboxOverlayFlow が合わせる）。
func _on_busy_changed(busy: bool) -> void:
	_filter_bar.set_disabled(busy)
	_receive_all_button.disabled = busy


## 操作を受けない状態か（通信中・タイトルへ戻る途中）。
func _is_input_blocked() -> bool:
	return _flow.is_input_blocked()


func _find_mail(mail_id: int) -> MailItem:
	for mail in _mail_list.mails:
		if mail.trx_mailbox_id == mail_id:
			return mail
	return null


## 今の一覧のメール（一括受け取りが、添付の名前・絵の引きに使う）。
func _mails_now() -> Array[MailItem]:
	return _mail_list.mails


## 添付の表示用の値（名前・絵）。ラベルは受け取り直前の一覧（そのメール）から引く。
func _views_of(mail: MailItem) -> Array[MailContentView]:
	var mails: Array[MailItem] = [mail]
	return _view_builder.build_views(mail.contents, MailContentViewBuilder.label_table_of(mails))


## SESSION_EXPIRED の共通の終わり方（1-4）: 一覧の領域に文（一覧の取得失敗と同じ ErrorView。再試行なし）を出し、
## session_notice_sec 秒後にタイトルへ。重ねた部品を閉じるのは呼び出し側（MailboxOverlayFlow）で、ここへ来る前に済んでいる。
## is_leaving は文を出す前に立てる（その間は操作を受けない。立てたあとはホストが部品を閉じないので、閉じるのは必ずその前）。
## 再入は防ぐ（遷移中に別の応答も SESSION_EXPIRED になると、タイマーが二重になり goto_title が 2 回呼ばれるため）。
func _expire_to_title(error: AppError) -> void:
	if _flow.is_leaving:
		return
	_flow.is_leaving = true
	_list.show_error(error, _mail_list)
	await get_tree().create_timer(session_notice_sec).timeout
	if not is_inside_tree():
		return
	_router.goto_title()


## 録画ドライバー・テスト用: 一覧の領域の状態。
func current_view() -> View:
	return _list.view


## 録画ドライバー・テスト用: 通信中か。
func is_busy() -> bool:
	return _flow.busy


## 録画ドライバー・テスト用: いま重ねている部品。
func current_overlay() -> Overlay:
	return _flow.overlay_kind


## 録画ドライバー用: 表示順の mst_mailbox_id（rec_mail_ の後ろの名前にして並べる）。
func displayed_mail_names() -> Array[String]:
	return MailboxRecording.displayed_mail_names(_mail_list)


## 録画ドライバー用: 名前（rec_mail_ の後ろ）のメール。無ければ null。
func mail_of(mail_name: String) -> MailItem:
	return MailboxRecording.mail_of(_mail_list, mail_name)


## 録画ドライバー用: 名前（rec_mail_ の後ろ）の行。無ければ null。
func row_of(mail_name: String) -> MailRow:
	var mail := mail_of(mail_name)
	return null if mail == null else _list.row_of_mail(mail.trx_mailbox_id)


## 録画ドライバー用: 未読数の出力（「カテゴリ:数,...」。0 のカテゴリは出さない）と合計・件数。
func summary_line() -> String:
	return MailboxRecording.summary_line(_mail_list)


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
