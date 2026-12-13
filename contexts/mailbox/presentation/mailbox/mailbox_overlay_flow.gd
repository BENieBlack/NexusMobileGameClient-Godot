## メール画面の重ねる部品（詳細・受け取り結果・一括の確認）と、そこから起きる書き込み操作の流れ。
##
## 目的: mailbox_presenter.gd から、詳細・結果・確認の表示の切り替えと、既読・受け取り・ロック・一括受け取りの
##       「呼ぶ → 画面の項目へ即時反映 → 閉じるとき list を取り直す」の流れを切り出した。通信中（busy）・取り直しが要る
##       （_dirty）・タイトルへ戻る途中（is_leaving）の状態もここが持つ。一覧の取得・絞り込み・遷移は presenter 側。
##       暗幕・排他の切り替え・戻る操作・通信中のゲートだけは共通部品 OverlayHost（シーンの Overlay ノード）に任せる
##       （client_design.md 1-8。案B）。状態はここに残し、ホストの opened・closed から更新する。
##       UseCase の呼び出しと冪等キーは MailboxActions（client_design.md 4-2・5-1・5-2）。
class_name MailboxOverlayFlow
extends RefCounted

## 通信中かが変わった（presenter が、タブ・絞り込み・一括受け取りの有効・無効を合わせる）
signal busy_changed(busy: bool)

## 重ねている部品
enum Overlay { NONE, DETAIL, RESULT, CONFIRM }
## 詳細の「再試行」で何をやり直すか
enum DetailRetry { NONE, RECEIVE, LOCK }

## ホストに登録する部品の種類（overlay_kind の Overlay とは、opened・closed の変換で対応させる）
const KIND_DETAIL := &"detail"
const KIND_RESULT := &"result"
const KIND_CONFIRM := &"confirm"

## タイトルへ戻る途中（その間は操作を受けない）。正はここで、ホストの is_leaving へ流す（逆は流さない。規則 8）
var is_leaving: bool = false:
	set(value):
		is_leaving = value
		if _host != null:
			_host.is_leaving = value
## 通信中か（同時 1 リクエスト）と、何の通信か（詳細のボタンの出し方と閉じてよいかに使う）
var busy: bool = false
var busy_op: MailDetail.Busy = MailDetail.Busy.NONE
var overlay_kind: Overlay = Overlay.NONE

var _root: Node
var _actions: MailboxActions
var _list: MailboxListView
var _views_of: Callable
var _mails: Callable
var _reload: Callable
var _go_title: Callable
## 書き込みが成功した（閉じるときに list を取り直す）
var _dirty: bool = false
var _detail_mail: MailItem = null
var _detail_retry: DetailRetry = DetailRetry.NONE
## 一括受け取りの確認で見せた対象のカテゴリ（空はすべて）
var _confirm_category: String = ""
var _host: OverlayHost
## 詳細・確認から結果への切り替え中の印（host.open(RESULT) の前後だけ立つ）。立っている間の closed は取り直し・片づけをしない
var _switching: bool = false
## SESSION_EXPIRED で部品を閉じている間の印（_expire_session の close() の前後だけ立つ）。立っている間の closed は取り直しをしない
var _expiring: bool = false
var _detail: MailDetail
var _result: ReceiveResult
var _confirm: ConfirmDialog


## root は画面のルート（Mailbox。ツリーに居るかの確認にも使う）。
## views_of: メール 1 件の添付の表示用の値、mails: 今の一覧のメール、reload: list の取り直し（引数 keep_scroll）、
## go_title: SESSION_EXPIRED の文（引数 AppError）を一覧の領域に見せてからタイトルへ（is_leaving を立てる。await できる）。
## 重ねた部品を先に閉じるのは flow（_expire_session）で、go_title はそのあとに呼ぶ。
func setup(
	root: Node,
	actions: MailboxActions,
	list: MailboxListView,
	views_of: Callable,
	mails: Callable,
	reload: Callable,
	go_title: Callable
) -> void:
	_root = root
	_actions = actions
	_list = list
	_views_of = views_of
	_mails = mails
	_reload = reload
	_go_title = go_title
	_detail = root.get_node("Overlay/Center/MailDetail")
	_result = root.get_node("Overlay/Center/ReceiveResult")
	_confirm = root.get_node("Overlay/Center/ConfirmDialog")
	_host = root.get_node("Overlay")
	# 3 部品とも暗幕あり（タップで閉じる）。通信中のゲートは can_close（1-8）
	_host.register(KIND_DETAIL, _detail, OverlayHost.DimType.ACTION, _can_close_detail)
	_host.register(KIND_RESULT, _result, OverlayHost.DimType.ACTION, _can_close_other)
	_host.register(KIND_CONFIRM, _confirm, OverlayHost.DimType.ACTION, _can_close_other)
	_host.opened.connect(_on_host_opened)
	_host.closed.connect(_on_host_closed)
	_host.is_leaving = is_leaving
	_detail.receive_pressed.connect(_on_detail_receive_pressed)
	_detail.lock_pressed.connect(_on_detail_lock_pressed)
	_detail.close_pressed.connect(request_close)
	_detail.retry_pressed.connect(_on_detail_retry_pressed)
	_result.close_pressed.connect(request_close)
	_confirm.confirmed.connect(_on_confirm_pressed)
	_confirm.retry_pressed.connect(_on_confirm_pressed)
	_confirm.cancelled.connect(request_close)


## 画面が解放された・ツリーの外か。flow は RefCounted で await のあとも生き残るので、解放済みの _root を触らない。
func _is_gone() -> bool:
	return not is_instance_valid(_root) or not _root.is_inside_tree()


## 操作を受けない状態か（通信中・タイトルへ戻る途中）。
func is_input_blocked() -> bool:
	return busy or is_leaving


## 通信中の切り替え（同時 1 リクエスト）。詳細のボタンも合わせる。
func set_busy(value: bool, op: MailDetail.Busy) -> void:
	busy = value
	busy_op = op if value else MailDetail.Busy.NONE
	busy_changed.emit(value)
	_update_detail_buttons()


# --- 詳細・既読 ---


## 行のタップ。詳細を重ね、未読なら裏で既読にする（詳細はすぐ出す。本文・添付は一覧で返っている）。
func open_detail(mail: MailItem) -> void:
	# 先に開く。開けなかったとき（遷移中など）は、開いている別の詳細の表示・状態を上書きしない
	if not _host.open(KIND_DETAIL):
		return
	# opened は同期で出るので、ここで overlay_kind は DETAIL（_open_in_background の判定に影響しない）
	_detail_mail = mail
	_detail_retry = DetailRetry.NONE
	_detail.show_mail(mail, _views_of.call(mail))
	if mail.is_unread:
		await _open_in_background(mail)


## 詳細を開いた直後の open（5-2）。失敗しても詳細は開いたまま、「既読を記録できませんでした」を出す。
func _open_in_background(mail: MailItem) -> void:
	set_busy(true, MailDetail.Busy.OPEN)
	var result := await _actions.open(mail)
	if _is_gone():
		return
	set_busy(false, MailDetail.Busy.NONE)
	if result.ok:
		mail.is_unread = false
		_dirty = true
		_list.refresh_row(mail)
	elif result.error.kind == AppError.Kind.SESSION_EXPIRED:
		await _expire_session(result.error)
		return
	elif overlay_kind == Overlay.DETAIL and _detail_mail == mail:
		_detail.show_notice(MailboxText.open_failed())
	_update_detail_buttons()
	# 既読の記録の間に詳細が閉じられていたら、ここで取り直す
	if overlay_kind == Overlay.NONE:
		await _reload_if_dirty()


## SESSION_EXPIRED の扱い（1-4。既読・受け取り・ロック・一括の失敗で共通）。
## 1. 詳細・確認が開いていれば先に閉じる。通信中でもゲートを見ない close() で閉じ、is_leaving を立てる前に行う
##    （立てたあとはホストが閉じない）。busy は呼び出し側が応答のあとに解いてある。
## 2. 閉じた closed の受け手は、遷移するので取り直しを省く（_expiring）。無駄な通信で、401 の再発もありうるため。
## 3. 一覧の領域に文を出して 2 秒後にタイトルへ（go_title。is_leaving もそこで立てる）。部品の中には文を出さない。
func _expire_session(error: AppError) -> void:
	if _host.is_open():
		_expiring = true
		_host.close()
		_expiring = false
	await _go_title.call(error)


# --- 受け取り（単体）・ロック ---


func _on_detail_receive_pressed() -> void:
	if is_input_blocked() or _detail_mail == null or not _detail_mail.is_receivable():
		return
	var mail := _detail_mail
	_detail_retry = DetailRetry.RECEIVE
	_detail.clear_message()
	set_busy(true, MailDetail.Busy.RECEIVE)
	var result := await _actions.receive(mail)
	if _is_gone():
		return
	set_busy(false, MailDetail.Busy.NONE)
	if result.ok:
		# 応答が確かに返す項目だけ反映（受け取り済み。受け取り前の open で既読にもなる）
		mail.is_unread = false
		mail.is_received = true
		_dirty = true
		_list.refresh_row(mail)
		await _show_result("", result.views)
		return
	# 受け取りの前の open は成功している（サーバー側は既読）。閉じるとき取り直して揃える
	if result.failed_step != ReceiveMailResult.FailedStep.OPEN and mail.is_unread:
		_dirty = true
	await _show_detail_error(result.error, MailboxText.Op.RECEIVE)


func _on_detail_lock_pressed() -> void:
	if is_input_blocked() or _detail_mail == null:
		return
	var mail := _detail_mail
	var value := not mail.is_protected
	_detail_retry = DetailRetry.LOCK
	_detail.clear_message()
	set_busy(true, MailDetail.Busy.LOCK)
	var result := await _actions.lock(mail, value)
	if _is_gone():
		return
	set_busy(false, MailDetail.Busy.NONE)
	if result.ok:
		mail.is_protected = value
		_dirty = true
		_list.refresh_row(mail)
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
	# セッション切れは部品の中に文を出さず、閉じて一覧の領域へ（閉じる詳細のボタンの更新も要らない）
	if error.kind == AppError.Kind.SESSION_EXPIRED:
		await _expire_session(error)
		return
	if MailboxError.is_final(error):
		_dirty = true
	_update_detail_buttons()
	_detail.show_error(error, op)


# --- 一括受け取り ---


## 「一括受け取り」。確認を重ねる（対象のカテゴリと、絞り込みが反映されない注意を見せる）。
func show_receive_all_confirm(filter: MailFilter) -> void:
	if is_input_blocked() or overlay_kind != Overlay.NONE:
		return
	# 確認で見せた対象と、送るカテゴリを同じにする（確認の間にタブは変えられない）
	_confirm_category = filter.category
	_confirm.show_confirm(
		MailboxText.bulk_confirm_text(_confirm_category), MailboxText.bulk_confirm_note(filter)
	)
	_host.open(KIND_CONFIRM)


## 確認の「受け取る」と、失敗後の「再試行」。確認は失敗しても閉じない。
func _on_confirm_pressed() -> void:
	if is_input_blocked():
		return
	_confirm.clear_error()
	_confirm.set_busy(true)
	set_busy(true, MailDetail.Busy.NONE)
	var mails: Array[MailItem] = _mails.call()
	var result := await _actions.receive_all(_confirm_category, mails)
	if _is_gone():
		return
	set_busy(false, MailDetail.Busy.NONE)
	_confirm.set_busy(false)
	if result.ok:
		_dirty = true
		await _show_result(
			MailboxText.receive_all_count_text(result.total_count),
			MailboxText.merge_views(result.views)
		)
		return
	# セッション切れは確認の中に文を出さず、確認を閉じて一覧の領域へ
	if result.error.kind == AppError.Kind.SESSION_EXPIRED:
		await _expire_session(result.error)
		return
	if MailboxError.is_final(result.error):
		_dirty = true
	_confirm.show_error(result.error, MailboxText.Op.RECEIVE_ALL)


# --- 重ねる部品 ---


## 結果を重ねる。詳細・確認が開いていれば、ホストがそれを closing → closed してから結果を開く（ゲートは見ない）。
## 切り替え中の印は、open の前に立て、戻り値に関係なく直後に必ず倒す（1-8）。
func _show_result(sub_text: String, views: Array[MailContentView]) -> void:
	_result.show_result(sub_text, views)
	_switching = true
	var opened := _host.open(KIND_RESULT)
	_switching = false
	# 開けなかったとき: 遷移中なら何も閉じていないので放置する。部品が解放済みで、先に詳細・確認だけ閉じたときは、
	# その closed を印で無視したので、ここで取り直しと片づけをする（まれ）
	if not opened and overlay_kind == Overlay.NONE:
		_detail_mail = null
		await _reload_if_dirty()


## ユーザーの閉じる操作（部品の「閉じる」「やめる」）。ゲートを見て閉じる。取り直しは closed の受け手が行う。
func request_close() -> void:
	_host.request_close()


## Android の戻る操作。重ねた部品があれば閉じる（通信中は無視）ので true。無ければ false（画面の「戻る」へ流す）。
func handle_back_request() -> bool:
	return _host.handle_back_request()


## 詳細が閉じてよいか。既読の記録（裏の open）の間だけ閉じられる。
func _can_close_detail() -> bool:
	return not is_leaving and (not busy or busy_op == MailDetail.Busy.OPEN)


## 結果・確認が閉じてよいか。通信中でなければ閉じられる。
func _can_close_other() -> bool:
	return not is_leaving and not busy


## 部品が開いた（切り替えで結果が開いた場合も）。overlay_kind はここだけで更新する。
func _on_host_opened(kind: StringName) -> void:
	match kind:
		KIND_DETAIL:
			overlay_kind = Overlay.DETAIL
		KIND_RESULT:
			overlay_kind = Overlay.RESULT
		KIND_CONFIRM:
			overlay_kind = Overlay.CONFIRM


## 部品が閉じた。closed の受け手はここだけ。順序は「先に overlay_kind = NONE、次に印を見て片づけ・取り直し」。
## 切り替え（詳細・確認→結果）の closed は印が立っているので何もしない（結果を閉じたときに 1 回だけ行う。5-1・5-3）。
## セッション切れで閉じたときは、片づけ（_detail_mail = null）だけ行い、取り直しは省く（1-4）。
func _on_host_closed(_kind: StringName) -> void:
	overlay_kind = Overlay.NONE
	if _switching:
		return
	_detail_mail = null
	if _expiring:
		return
	await _reload_if_dirty()


func _reload_if_dirty() -> void:
	if not _dirty:
		return
	_dirty = false
	await _reload.call(true)


func _update_detail_buttons() -> void:
	if _detail_mail != null and overlay_kind == Overlay.DETAIL:
		_detail.update_buttons(_detail_mail, busy_op if busy else MailDetail.Busy.NONE)
