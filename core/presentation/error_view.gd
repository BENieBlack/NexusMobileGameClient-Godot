## エラーを画面に出す共通部品（メッセージのラベルと「再試行」ボタンの制御）。
##
## 目的: タイトルと規約画面などが同じ手順（文言を出す → 再試行ボタンを出す → 429 の間は無効にして
##       残り秒数を毎秒減らす）でエラーを見せるための、presenter 共通の部品。文言は ErrorMessages に置く。
## 使い方: ErrorView.show_error(status_label, retry_button, error, format, tick_seconds)
##                                                    失敗を表示する（format・tick_seconds は任意）
##         ErrorView.hide_retry(retry_button)                       進行中に戻すとき（ボタンを隠す）
##         ErrorView.invalidate(retry_button)                       label を直接書く側が、書く前に呼ぶ
##         ErrorView.announce(error, anchor)                        ErrorView を通らず文を書く側が、書いた後に呼ぶ
##                                                    （EventBus.app_error_shown を出すだけ。文字は書かない）
## 注意: 再試行は押した結果をそのまま再表示するだけで、自動では繰り返さない（client_design.md 1-3）。
##       429 のカウントダウンは「最新のエラー表示」だけが更新する
##       （予約・エラーの参照・状態をボタンの meta に持つ）。予約は RefCounted の参照で、同一性で最新かを見る。
class_name ErrorView
extends RefCounted

## カウントダウンの状態。動作中・終了済みの同じ AppError の再表示は何もしない（3 状態）
enum LockState { NONE, RUNNING, FINISHED }

## ボタンに付ける、無効化の予約（RefCounted の参照）のメタ名（最新の予約だけが更新・解除できる）
const LOCK_TOKEN_META := "retry_lock_token"
## ボタンに付ける、最後に表示した AppError の参照のメタ名
const LOCK_ERROR_META := "retry_lock_error"
## ボタンに付ける、カウントダウンの状態のメタ名（LockState の値）
const LOCK_STATE_META := "retry_lock_state"

## カウントダウンの 1 刻みの既定の秒数。単体テストだけが show_error の引数で短くする
const DEFAULT_TICK_SECONDS := 1.0


## 文言を出し、再試行ボタンを見せる。429 では retry_after の秒数だけボタンを無効にし、文の秒数を毎秒減らす。
## format は文字列を受けて文字列を返す Callable（空なら整形なし）。最初の文も毎秒の文も通す。
static func show_error(
	status_label: Label,
	retry_button: Button,
	error: AppError,
	format: Callable = Callable(),
	tick_seconds: float = DEFAULT_TICK_SECONDS
) -> void:
	# 同じ AppError の再表示で、動作中・終了済みなら何も触らない（巻き戻し・数え直し・無効化の延長をしない）
	if _is_same_error_shown(retry_button, error):
		return
	# ここまで来たら新しい表示（再表示で弾かれたものは通知しない）。受け手が無ければ何も起きない
	_notify_shown(error, status_label)
	var token: RefCounted = _renew(retry_button)
	retry_button.set_meta(LOCK_ERROR_META, error)
	retry_button.visible = true
	var lock := ErrorMessages.retry_lock_seconds(error)
	if lock <= 0:
		status_label.text = _formatted(ErrorMessages.text(error), format)
		retry_button.disabled = false
		return
	status_label.text = _formatted(ErrorMessages.rate_limited_countdown_text(lock), format)
	retry_button.disabled = true
	retry_button.set_meta(LOCK_STATE_META, LockState.RUNNING)
	await _count_down(status_label, retry_button, lock, token, format, tick_seconds)


## ErrorView を通らずに文を書いた側が、書いた後に呼ぶ。通知を出すだけで、文字・ボタンには触れない。
static func announce(error: AppError, anchor: Node) -> void:
	_notify_shown(error, anchor)


## エラーを出したことを EventBus に伝える（出し口はここ 1 つ。show_error と announce が通る）。
## error が null のときは伝えない（受け手が AppError として扱うため）。
static func _notify_shown(error: AppError, anchor: Node) -> void:
	if error == null:
		return
	EventBus.app_error_shown.emit(error, anchor)


## 再試行ボタンを隠して押せる状態に戻す（次のエラー表示のため）。進行中はボタンを見せない。
## 動いているカウントダウンは、予約番号が変わるので止まる。
static func hide_retry(retry_button: Button) -> void:
	_renew(retry_button)
	retry_button.visible = false
	retry_button.disabled = false


## 進行中のカウントダウンを止める（文・ボタンの状態には触らない）。
## ErrorView を通らずに label を書き換える側が、書く前に呼ぶ。
static func invalidate(retry_button: Button) -> void:
	_renew(retry_button)


## 予約を新しくし（新しい RefCounted の参照）、状態を「なし」にする。新しい予約を返す。
static func _renew(retry_button: Button) -> RefCounted:
	var token := RefCounted.new()
	retry_button.set_meta(LOCK_TOKEN_META, token)
	retry_button.set_meta(LOCK_STATE_META, LockState.NONE)
	retry_button.remove_meta(LOCK_ERROR_META)
	return token


## 同じ AppError を、動作中か終了済みのまま再表示しようとしているか。
static func _is_same_error_shown(retry_button: Button, error: AppError) -> bool:
	if error == null or not retry_button.has_meta(LOCK_ERROR_META):
		return false
	if retry_button.get_meta(LOCK_ERROR_META) != error:
		return false
	return retry_button.get_meta(LOCK_STATE_META, LockState.NONE) != LockState.NONE


static func _formatted(text: String, format: Callable) -> String:
	if format.is_valid():
		return str(format.call(text))
	return text


## 残り秒数を 1 刻みずつ減らして文を書き換える。0 でボタンを有効にして文を替える。
## 回数で数える（時計の差ではない。端末の時刻の変更に影響されない）。
## await のあと毎回、止める条件（破棄・隠れた・予約の置き換え）を確かめる。止まったら何にも触らない。
## status_label・retry_button を Label・Button の型にしないのは、待つ間に解放された参照を型付きで扱うと
## 実行時エラーになるため（毎回 _is_alive で is_instance_valid を見てから Label・Button として使う）。
static func _count_down(
	status_label: Variant,
	retry_button: Variant,
	seconds: int,
	token: RefCounted,
	format: Callable,
	tick_seconds: float
) -> void:
	var remaining := seconds
	# 最初の待ちの前に 1 回だけ確かめる（木に入っていないボタンで get_tree しない）。以降は待ったあとの確認が兼ねる
	if not _is_alive(status_label, retry_button, token):
		return
	while remaining > 0:
		await (retry_button as Button).get_tree().create_timer(tick_seconds).timeout
		if not _is_alive(status_label, retry_button, token):
			return
		remaining -= 1
		(status_label as Label).text = _formatted(
			ErrorMessages.rate_limited_countdown_text(remaining), format
		)
	(retry_button as Button).disabled = false
	(retry_button as Button).set_meta(LOCK_STATE_META, LockState.FINISHED)


## 更新を続けてよいか。① 破棄・遷移していない ② ボタンが見えている（visible。親は見ない）
## ③ 予約が自分のもの（参照が同じ）、のすべてを満たすとき真。
static func _is_alive(status_label: Variant, retry_button: Variant, token: RefCounted) -> bool:
	if not is_instance_valid(retry_button) or not is_instance_valid(status_label):
		return false
	var button := retry_button as Button
	if not button.is_inside_tree() or not (status_label as Label).is_inside_tree():
		return false
	if not button.visible:
		return false
	return is_same(button.get_meta(LOCK_TOKEN_META, null), token)
