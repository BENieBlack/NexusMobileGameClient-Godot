## メール画面の一覧の領域（行・読み込み中・失敗・空・ヘッダー右の未読数）の描画。
##
## 目的: mailbox_presenter.gd から、一覧の領域の状態（View）と行の生成・更新を切り出した。
##       何を取るか・いつ取り直すかは決めない。渡された MailList を描き、行のタップ・再試行・絞り込みの解除を
##       シグナルで伝えるだけ（client_design.md 1-4）。
class_name MailboxListView
extends RefCounted

signal row_pressed(mail_id: int)
signal retry_pressed
signal clear_filter_pressed

## 一覧の領域の状態（1-4）。MailboxPresenter.View は、これへの別名
enum View { LOADING, LIST, EMPTY, ERROR }

const ROW_SCENE := preload("res://contexts/mailbox/presentation/mailbox/mail_row.tscn")

## 今の状態
var view: View = View.LOADING
## 一覧を取り直している間（今の行を残して半透明にし、ヘッダーに「更新中…」を出す）
var refreshing: bool = false

var _views_of: Callable
var _rows: Dictionary = {}
var _unread_label: Label
var _list_scroll: ScrollContainer
var _row_list: VBoxContainer
var _status_box: VBoxContainer
var _status_label: Label
var _retry_button: Button
var _empty_box: VBoxContainer
var _empty_label: Label
var _clear_filter_button: Button


## root は画面のルート（Mailbox）。views_of は、メール 1 件の添付の表示用の値を返す Callable。
func setup(root: Node, views_of: Callable) -> void:
	_views_of = views_of
	_unread_label = root.get_node("Margin/Root/Header/HeaderRow/UnreadLabel")
	_list_scroll = root.get_node("Margin/Root/ListArea/ListScroll")
	_row_list = root.get_node("Margin/Root/ListArea/ListScroll/RowList")
	_status_box = root.get_node("Margin/Root/ListArea/StatusBox")
	_status_label = root.get_node("Margin/Root/ListArea/StatusBox/StatusLabel")
	_retry_button = root.get_node("Margin/Root/ListArea/StatusBox/RetryButton")
	_empty_box = root.get_node("Margin/Root/ListArea/EmptyBox")
	_empty_label = root.get_node("Margin/Root/ListArea/EmptyBox/EmptyLabel")
	_clear_filter_button = root.get_node("Margin/Root/ListArea/EmptyBox/ClearFilterButton")
	_retry_button.pressed.connect(func() -> void: retry_pressed.emit())
	_clear_filter_button.pressed.connect(func() -> void: clear_filter_pressed.emit())


## 一覧・ヘッダーを描く。0 件なら空の表示（絞り込み中は文が変わり、解除ボタンが出る）。
func render(mail_list: MailList, filter: MailFilter) -> void:
	_rows.clear()
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	for mail in mail_list.mails:
		var row: MailRow = ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(mail, _views_of.call(mail))
		row.pressed_mail.connect(func(mail_id: int) -> void: row_pressed.emit(mail_id))
		_rows[mail.trx_mailbox_id] = row
	refresh_header(mail_list)
	if mail_list.mails.is_empty():
		_empty_label.text = (
			MailboxText.empty_filtered() if filter.is_active() else MailboxText.empty()
		)
		_clear_filter_button.visible = filter.is_active()
		show_view(View.EMPTY)
	else:
		show_view(View.LIST)


## 一覧の領域の状態を切り替える（1-4）。
func show_view(next: View) -> void:
	view = next
	_list_scroll.visible = next == View.LIST
	_status_box.visible = next == View.LOADING or next == View.ERROR
	_empty_box.visible = next == View.EMPTY
	if next == View.LOADING:
		_status_label.text = MailboxText.loading()
		ErrorView.hide_retry(_retry_button)


## 一覧の取得の失敗（文＋再試行）。SESSION_EXPIRED の後のタイトルへの遷移は呼び出し側。
func show_error(error: AppError, mail_list: MailList) -> void:
	show_view(View.ERROR)
	refresh_header(mail_list)
	MailboxText.show_error(_status_label, _retry_button, error, MailboxText.Op.LIST)


## ヘッダー右（更新中…／未読 N。0 は非表示）と、取り直し中の一覧の半透明。
func refresh_header(mail_list: MailList) -> void:
	var text := (
		MailboxText.refreshing() if refreshing else MailboxText.unread_text(mail_list.total_unread)
	)
	_unread_label.text = text
	_unread_label.visible = text != ""
	_list_scroll.modulate.a = 0.5 if refreshing else 1.0


## 書き込みの応答の確かな項目を反映した mail で、行を描き直す（位置は保つ）。
func refresh_row(mail: MailItem) -> void:
	var row: MailRow = _rows.get(mail.trx_mailbox_id, null)
	if row != null and is_instance_valid(row):
		row.setup(mail, _views_of.call(mail))


## メールの行（無ければ null）。
func row_of_mail(mail_id: int) -> MailRow:
	return _rows.get(mail_id, null)


## 一覧のスクロール位置（取り直しのあとで保つ）。
func scroll_position() -> int:
	return _list_scroll.scroll_vertical


## スクロール位置を、描き終わったあとに戻す。
func restore_scroll(position: int) -> void:
	_list_scroll.set_deferred("scroll_vertical", position)
