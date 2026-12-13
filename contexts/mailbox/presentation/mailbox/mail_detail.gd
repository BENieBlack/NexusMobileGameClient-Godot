## メール詳細（重ねる部品。client_design.md 1-3「メール詳細」・5-2・5-7）。
##
## 目的: 1 通の本文・添付・「受け取る」「ロック」「閉じる」と、操作のエラー（文＋再試行）を出す。
##       何を呼ぶかは決めない（ボタンのシグナルを出すだけ。呼び出しは MailboxPresenter）。
## 本文: Label（折り返し）で出す。BBCode は解釈しない（RichTextLabel を使わない。サーバーの文字列をそのまま出し、
##       タグの注入を避ける）。長いときは本文だけ縦にスクロールする（最大 BODY_MAX_HEIGHT）。
## 受け取るボタン: MailItem.is_receivable() のときだけ出す。受け取れないときはボタンの代わりに理由の文
##       （受け取り済み・custom を含む）を出す。添付なしは添付欄に「添付はありません」。
## 通信中: busy（OPEN・RECEIVE・LOCK）の間は受け取る・ロックを押せない（同時 1 リクエスト）。
class_name MailDetail
extends PanelContainer

signal receive_pressed
signal lock_pressed
signal close_pressed
signal retry_pressed

## 何の通信中か（ボタンの文字と無効化に使う）
enum Busy { NONE, OPEN, RECEIVE, LOCK }

## 本文の領域の最大の高さ（これを超えたらスクロール。仮置き）
const BODY_MAX_HEIGHT := 560

const CONTENT_ROW_SCENE := preload("res://contexts/mailbox/presentation/mailbox/content_row.tscn")

var _mail: MailItem = null

@onready var _title_label: Label = $VBox/TitleLabel
@onready var _meta_label: Label = $VBox/MetaLabel
@onready var _expire_label: Label = $VBox/ExpireLabel
@onready var _body_scroll: ScrollContainer = $VBox/BodyScroll
@onready var _body_label: Label = $VBox/BodyScroll/BodyLabel
@onready var _attach_list: VBoxContainer = $VBox/AttachList
@onready var _notice_label: Label = $VBox/NoticeLabel
@onready var _retry_button: Button = $VBox/RetryButton
@onready var _receive_button: Button = $VBox/ReceiveButton
@onready var _lock_button: Button = $VBox/BottomRow/LockButton
@onready var _close_button: Button = $VBox/BottomRow/CloseButton


func _ready() -> void:
	_receive_button.pressed.connect(func() -> void: receive_pressed.emit())
	_lock_button.pressed.connect(func() -> void: lock_pressed.emit())
	_close_button.pressed.connect(func() -> void: close_pressed.emit())
	_retry_button.pressed.connect(func() -> void: retry_pressed.emit())
	# 本文の高さが決まるたびに、領域を「本文の高さ。ただし最大まで」に合わせる
	_body_label.minimum_size_changed.connect(_fit_body)


## mail を出す。views は mail.contents に対応する表示用の値。エラー・通知は消す。
func show_mail(mail: MailItem, views: Array[MailContentView]) -> void:
	_mail = mail
	_title_label.text = mail.title
	_meta_label.text = MailboxText.meta_line(mail)
	_expire_label.text = MailboxText.expires_text(mail.expires_at)
	_body_label.text = mail.body
	_fit_body()
	_build_attachments(mail, views)
	clear_message()
	update_buttons(mail, Busy.NONE)


## 受け取る・ロックのボタンの出し方（mail の状態と通信中の種別で決める）。
func update_buttons(mail: MailItem, busy: Busy) -> void:
	_mail = mail
	var is_busy := busy != Busy.NONE
	# --- 受け取る: 受け取れるときだけ。受け取れないときは理由の文（ボタンの代わり）---
	var receivable := mail.is_receivable()
	_receive_button.visible = (
		receivable or (mail.has_unreceivable_content() and not mail.is_received)
	)
	_receive_button.disabled = is_busy or not receivable
	_receive_button.text = (
		MailboxText.receiving() if busy == Busy.RECEIVE else MailboxText.receive()
	)
	if not receivable and _notice_label.text == "":
		var reason := _unreceivable_reason(mail)
		if reason != "":
			_notice_label.text = reason
			_notice_label.visible = true
	# --- ロック ---
	_lock_button.disabled = is_busy
	if busy == Busy.LOCK:
		_lock_button.text = MailboxText.processing()
	else:
		_lock_button.text = (
			MailboxText.unlock_action() if mail.is_protected else MailboxText.lock_action()
		)
	# 通信中に閉じるのは、既読の記録（裏の open）の間だけ許す（受け取り・ロックの結果を取りこぼさないため）
	_close_button.disabled = busy == Busy.RECEIVE or busy == Busy.LOCK


## 通知・エラー（文と再試行）を消す。
func clear_message() -> void:
	_notice_label.text = ""
	_notice_label.visible = false
	_retry_button.visible = false


## 一時の通知（既読を記録できませんでした など。再試行なし）。
func show_notice(text: String) -> void:
	_notice_label.text = text
	_notice_label.visible = true
	_retry_button.visible = false


## 操作のエラー（文＋再試行。メール固有の 4 つは再試行なし）。
func show_error(error: AppError, op: MailboxText.Op) -> void:
	_notice_label.visible = true
	MailboxText.show_error(_notice_label, _retry_button, error, op)
	# 再試行しても同じ結果になるエラーでは、受け取るボタンも出さない（押しても同じ。閉じるだけ）
	if MailboxError.is_final(error):
		_receive_button.visible = false


## 受け取れない理由の文。受け取れる・添付なしは空（添付なしは添付欄に書く）。
func _unreceivable_reason(mail: MailItem) -> String:
	if mail.is_received:
		return MailboxText.already_received_notice()
	if mail.has_unreceivable_content():
		return MailboxText.unreceivable_notice()
	return ""


## 添付の行を作り直す。無ければ「添付はありません」。
func _build_attachments(mail: MailItem, views: Array[MailContentView]) -> void:
	for child in _attach_list.get_children():
		_attach_list.remove_child(child)
		child.queue_free()
	if views.is_empty():
		var empty := Label.new()
		empty.text = MailboxText.no_content_notice()
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_attach_list.add_child(empty)
		return
	for i in range(views.size()):
		var row: ContentRow = CONTENT_ROW_SCENE.instantiate()
		_attach_list.add_child(row)
		var content: MailContent = mail.contents[i] if i < mail.contents.size() else null
		if content != null:
			row.setup(views[i], content.rarity, content.is_highlight)
		else:
			row.setup(views[i])


## 本文の領域の高さを「本文の高さ。最大 BODY_MAX_HEIGHT」にする。
func _fit_body() -> void:
	var wanted := _body_label.get_minimum_size().y
	_body_scroll.custom_minimum_size.y = minf(wanted, float(BODY_MAX_HEIGHT))
