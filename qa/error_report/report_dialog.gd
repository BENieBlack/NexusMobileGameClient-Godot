## エラーのダイアログ（client_design 2-3）。全面に重ねる部品で、OverlayHost（FULLSCREEN）に載せて使う。
##
## 目的: 想定外のエラーの内容（マスク・切り詰め済みの、投稿する全文）を見せ、「Slack に通知」「全文をコピー」
##       「閉じる」を出す。**状態の表示とボタンだけを持ち、通信・判断はしない**（押したことをシグナルで
##       QaErrorReporter に伝える）。
## 状態（State）と表示（2-3 の表）:
##   READY      ボタン有効。状態ラベルは空
##   THROTTLED  頻度制限中。「あと N 秒で通知できます」を毎秒更新（回数で数える。端末時計に依らない）。「通知」は無効
##   POSTING    「通知しています…」。「通知」「閉じる」とも無効（投稿中は閉じない。規則 5）
##   DONE       「通知しました」。ダイアログは自動で閉じない。「通知」は無効（重複投稿を避ける）
##   FAILED     失敗の理由の文。頻度制限が終われば「通知」が再び有効（押したときだけやり直す。自動再送なし）
##   NO_SENDER  通知先なし。「通知」を出さない（H-18 の仮置き）。「コピー」「閉じる」は出す
## 使い方: シーンを作って tree に入れ、setup() → host.open()。閉じたら on_closed()（タイマーを止める）。
## 注意: 装飾のラベルは mouse_filter = IGNORE（.tscn）。パネルは不透明（背面が透けない）。
##       安全領域の余白は SafeAreaMargins を使う（モバイルだけ）。
class_name ReportDialog
extends PanelContainer

## 「Slack に通知」が押された（送信は QaErrorReporter が行う）
signal notify_requested
## 「閉じる」が押された（閉じるのは QaErrorReporter が host.close() で行う）
signal close_requested

enum State { READY, THROTTLED, POSTING, DONE, FAILED, NO_SENDER }

## 余白の基準（ビューポート座標。安全領域の分はこれに足す）
const BASE_MARGIN := 32

var _state: State = State.READY
var _has_sender: bool = false
## あと何秒で通知できるか（回数で数える。毎秒 1 減る）
var _throttle_left: int = 0
## FAILED のときに出す理由の文
var _failure_text: String = ""
var _timer: Timer

@onready var _margin: MarginContainer = %Margin
@onready var _title_label: Label = %TitleLabel
@onready var _summary_label: Label = %SummaryLabel
@onready var _body_text: TextEdit = %BodyText
@onready var _status_label: Label = %StatusLabel
@onready var _notify_button: Button = %NotifyButton
@onready var _copy_button: Button = %CopyButton
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	_title_label.text = QaReportText.DIALOG_TITLE
	_notify_button.text = QaReportText.BUTTON_NOTIFY
	_copy_button.text = QaReportText.BUTTON_COPY
	_close_button.text = QaReportText.BUTTON_CLOSE
	_notify_button.pressed.connect(func() -> void: notify_requested.emit())
	_copy_button.pressed.connect(copy_body)
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.one_shot = false
	_timer.timeout.connect(_on_tick)
	add_child(_timer)
	_apply_safe_area()
	_refresh()


## 内容と初期の状態を決める。開くたびに呼ぶ（前回の状態は捨てる）。
## summary: 概要の文（マスク済み）。body: 投稿する全文（マスク・切り詰め済み。投稿と同じ文字列）。
## has_sender: 通知先（送信部品）があるか。無ければ NO_SENDER。
## throttle_left: あと何秒で通知できるか（0 なら今すぐ押せる）。
func setup(summary: String, body: String, has_sender: bool, throttle_left: int) -> void:
	_timer.stop()
	_summary_label.text = summary
	_body_text.text = body
	_has_sender = has_sender
	_failure_text = ""
	_throttle_left = maxi(0, throttle_left)
	if not has_sender:
		_state = State.NO_SENDER
	elif _throttle_left > 0:
		_state = State.THROTTLED
		_timer.start()
	else:
		_state = State.READY
	_refresh()


## 投稿を始めた
func show_posting() -> void:
	_timer.stop()
	_state = State.POSTING
	_refresh()


## 投稿が終わった。OK なら DONE、それ以外は理由を出す FAILED。
## throttle_left は終わった時点から数える頻度制限の残り（秒）。
func show_result(outcome: PostOutcome.Value, status: int, throttle_left: int) -> void:
	_throttle_left = maxi(0, throttle_left)
	if outcome == PostOutcome.Value.OK:
		_state = State.DONE
		_failure_text = ""
	else:
		_state = State.FAILED
		_failure_text = PostOutcome.message_of(outcome, status)
		if _throttle_left > 0:
			_timer.start()
	_refresh()


## 閉じたあとの後始末（毎秒のタイマーを止める。規則 5）
func on_closed() -> void:
	_timer.stop()


## 開いた直後に「閉じる」へフォーカスを置く（背面のボタンにフォーカスが残るとキーで押せてしまう隙を狭める。
## デスクトップの debug 実行だけの話。H-14）
func grab_initial_focus() -> void:
	_close_button.grab_focus()


## 投稿中だけ閉じない（OverlayHost のゲート。規則 5）
func can_close() -> bool:
	return _state != State.POSTING


## 本文をそのままクリップボードへ（マスク前の値は持っていないので、出るのは表示と同じ内容）
func copy_body() -> void:
	DisplayServer.clipboard_set(_body_text.text)


func state() -> State:
	return _state


func notify_button() -> Button:
	return _notify_button


func copy_button() -> Button:
	return _copy_button


func close_button() -> Button:
	return _close_button


func status_label() -> Label:
	return _status_label


func summary_label() -> Label:
	return _summary_label


func body_text() -> TextEdit:
	return _body_text


## 1 秒ごと。残りを 1 減らし、0 になれば止める（THROTTLED なら READY へ、FAILED は「通知」が有効になる）
func _on_tick() -> void:
	_throttle_left = maxi(0, _throttle_left - 1)
	if _throttle_left <= 0:
		_timer.stop()
		if _state == State.THROTTLED:
			_state = State.READY
	_refresh()


## 状態からボタンと状態ラベルを決める（2-3 の表）
func _refresh() -> void:
	if _notify_button == null:
		return  # _ready の前
	_notify_button.visible = _has_sender
	_copy_button.disabled = false
	_close_button.disabled = _state == State.POSTING
	var can_notify := _state == State.READY or (_state == State.FAILED and _throttle_left <= 0)
	_notify_button.disabled = not can_notify
	match _state:
		State.THROTTLED:
			_status_label.text = QaReportText.STATUS_THROTTLE % _throttle_left
		State.POSTING:
			_status_label.text = QaReportText.STATUS_POSTING
		State.DONE:
			_status_label.text = QaReportText.POST_OK
		State.FAILED:
			# 失敗の理由。制限中なら、続けて「あと N 秒」を添える
			_status_label.text = _failure_text
			if _throttle_left > 0:
				_status_label.text += "\n" + QaReportText.STATUS_THROTTLE % _throttle_left
		State.NO_SENDER:
			_status_label.text = QaReportText.STATUS_NO_WEBHOOK
		_:
			_status_label.text = ""


## 余白に安全領域（ノッチ・ホームバー）を足す。モバイルだけ（デスクトップの値は画面座標で合わない）。
func _apply_safe_area() -> void:
	var left := 0.0
	var top := 0.0
	var right := 0.0
	var bottom := 0.0
	if SafeAreaMargins.is_safe_area_platform(OS.get_name()):
		var window := get_window()
		var safe := SafeAreaMargins.to_viewport(
			DisplayServer.get_display_safe_area(), Vector2i(window.size), get_viewport_rect().size
		)
		left = safe["left"]
		top = safe["top"]
		right = safe["right"]
		bottom = safe["bottom"]
	_margin.add_theme_constant_override("margin_left", BASE_MARGIN + int(left))
	_margin.add_theme_constant_override("margin_top", BASE_MARGIN + int(top))
	_margin.add_theme_constant_override("margin_right", BASE_MARGIN + int(right))
	_margin.add_theme_constant_override("margin_bottom", BASE_MARGIN + int(bottom))
