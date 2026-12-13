## 一括受け取りの確認（重ねる部品。client_design.md 1-3「一括受け取りの確認」・1-4）。
##
## 目的: 対象（すべてのカテゴリ／カテゴリ「○○」）と、絞り込みが反映されない注意を見せ、「受け取る」「やめる」を出す。
## 失敗しても閉じない: 文と「再試行」をここに出す（メール固有の 4 つは再試行なし・受け取るボタンも隠し、「閉じる」だけ）。
## 通信中（busy）は受け取る・やめるを押せない。
class_name ConfirmDialog
extends PanelContainer

signal confirmed
signal cancelled
signal retry_pressed

@onready var _message_label: Label = $VBox/MessageLabel
@onready var _note_label: Label = $VBox/NoteLabel
@onready var _error_label: Label = $VBox/ErrorLabel
@onready var _retry_button: Button = $VBox/RetryButton
@onready var _confirm_button: Button = $VBox/ButtonRow/ConfirmButton
@onready var _cancel_button: Button = $VBox/ButtonRow/CancelButton


func _ready() -> void:
	_confirm_button.pressed.connect(func() -> void: confirmed.emit())
	_cancel_button.pressed.connect(func() -> void: cancelled.emit())
	_retry_button.pressed.connect(func() -> void: retry_pressed.emit())


## 確認を出す。note が空なら注意文は出さない。前回のエラーは消す。
func show_confirm(message: String, note: String) -> void:
	_message_label.text = message
	_note_label.text = note
	_note_label.visible = note != ""
	_error_label.visible = false
	_retry_button.visible = false
	_confirm_button.visible = true
	_confirm_button.text = MailboxText.receive()
	_cancel_button.text = MailboxText.cancel()
	set_busy(false)


## 通信中は受け取る・やめるを押せない。
func set_busy(busy: bool) -> void:
	_confirm_button.disabled = busy
	_cancel_button.disabled = busy
	_confirm_button.text = MailboxText.receiving() if busy else MailboxText.receive()


## 失敗を出す（閉じない）。メール固有の 4 つは受け取るボタンも隠して「閉じる」だけにする。
func show_error(error: AppError, op: MailboxText.Op) -> void:
	_error_label.visible = true
	MailboxText.show_error(_error_label, _retry_button, error, op)
	if MailboxError.is_final(error):
		_confirm_button.visible = false
		_cancel_button.text = MailboxText.close()


## エラーの文と再試行を消す（再送の通信中。古い文を残さない）。
func clear_error() -> void:
	_error_label.visible = false
	_retry_button.visible = false
