## Reverb の再接続・再開の管理（notification の data 層）。
##
## 目的: ReverbClient から、「いつ再接続するか・いつ止まるか・止まったあと画面復帰で再開してよいか」の
##       判断と状態（試行回数・待機タイマー・止まった理由）を切り出した部品（設計 5-5。要件 F10・F13）。
## 持つもの: 試行回数 attempts、待機中か waiting と残り秒数 timer、再接続しない理由 halt_reason、
##       再接続の上限（MAX_ATTEMPTS = 5）と間隔（DELAY_SEC = 3 秒）
## 持たないもの: WebSocket・チャンネル認証・HTTPRequest・Node（実際の接続・切断・ソケットを閉じる処理は
##       呼び出し側 = ReverbClient が行う）。状態の遷移と、その判断に必要な戻り値だけをここで決める。
##       このため Node なしで単体テストできる
## 形: RefCounted。時間は advance(delta) で外から進める（実時間を待たない）
class_name ReverbReconnect
extends RefCounted

## 「再接続しない」理由。attempts は回数だけを数え、止まった理由はこちらで持つ
## （stop() と再試行切れを区別し、再開してよい状態を見分けるため）
enum HaltReason {
	NOT_STARTED,  ## start() 前（再開しない）
	NONE,  ## 動いている（接続中・待機中・購読済み・購読の応答待ち）
	STOPPED,  ## stop() 後（再開しない。次の start() まで）
	TRANSPORT_REFUSED,  ## 製品で wss 以外を拒否した（再開しない。同じ検査で拒否されるだけ）
	RETRY_EXHAUSTED,  ## 再試行が尽きて止まった（再開する）
	SUBSCRIBE_FAILED,  ## 接続したがチャンネル認証に失敗し購読できていない（再開する）
}

const DELAY_SEC := 3.0  # 再接続待機秒数
const MAX_ATTEMPTS := 5  # 最大再接続試行回数

## 再接続の試行回数だけ（止まった理由は halt_reason）
var attempts: int = 0
var halt_reason: HaltReason = HaltReason.NOT_STARTED
## 再接続の待機中か。残り秒数は timer
var waiting: bool = false
var timer: float = 0.0


## 接続を始める（ReverbClient.start）。試行回数を 0 に戻し、動いている状態にする
func start() -> void:
	attempts = 0
	halt_reason = HaltReason.NONE


## 停止する（ReverbClient.stop）。再接続の待機も止め、画面復帰でも再開しない状態にする
func stop() -> void:
	halt_reason = HaltReason.STOPPED
	waiting = false


## 製品で wss 以外を拒否した。再接続も再開もしない
func refuse_transport() -> void:
	halt_reason = HaltReason.TRANSPORT_REFUSED


## 接続が確立した。試行回数をリセットする
func on_connected() -> void:
	attempts = 0


## 切断を受けた。上限に達していれば止まる（RETRY_EXHAUSTED。次の画面復帰で再開できる）ので偽、
## 達していなければ待機に入って真（呼び出し側は timer 経過後に繋ぎ直す）
func on_disconnected() -> bool:
	if attempts >= MAX_ATTEMPTS:
		push_warning("[Reverb] 最大再接続回数に達しました。接続を停止します")
		halt_reason = HaltReason.RETRY_EXHAUSTED
		return false

	halt_reason = HaltReason.NONE  # 再接続の流れに入る（SUBSCRIBE_FAILED からの切断も含む）
	attempts += 1
	timer = DELAY_SEC
	waiting = true
	print("[Reverb] %d 秒後に再接続します（試行 %d/%d）" % [DELAY_SEC, attempts, MAX_ATTEMPTS])
	return true


## 待機を delta 秒進める。待ち終えたら待機を解いて真（呼び出し側が繋ぎ直す）。待機中でなければ偽
func advance(delta: float) -> bool:
	if not waiting:
		return false
	timer -= delta
	if timer > 0.0:
		return false
	waiting = false
	return true


## 画面復帰で再開してよいか。再開してよいのは RETRY_EXHAUSTED と SUBSCRIBE_FAILED だけ（設計 5-5 (i) の表）。
## 接続中・待機中（NONE）・STOPPED・NOT_STARTED・TRANSPORT_REFUSED は偽（復帰の連打もこれで抑える）
func can_resume() -> bool:
	return halt_reason == HaltReason.RETRY_EXHAUSTED or halt_reason == HaltReason.SUBSCRIBE_FAILED


## 再開に入る。試行回数を 0 に戻し、動いている状態にして待機も解く（can_resume が真のときに呼ぶ）
func resume() -> void:
	attempts = 0
	halt_reason = HaltReason.NONE
	waiting = false


## 個人チャンネルの認証が失敗した。WebSocket は OPEN のまま購読されないので、無視される「接続中」に
## 入れず SUBSCRIBE_FAILED にする（次の画面復帰で繋ぎ直す）。動いている接続（NONE かつ has_socket）のときだけ。
## stop() 後・切断後に遅れて届いた応答では、状態を変えない
func mark_subscribe_failed(has_socket: bool) -> void:
	if halt_reason == HaltReason.NONE and has_socket:
		halt_reason = HaltReason.SUBSCRIBE_FAILED


## 購読が成功した。SUBSCRIBE_FAILED だったら動いている状態に戻す
func mark_subscribed() -> void:
	if halt_reason == HaltReason.SUBSCRIBE_FAILED:
		halt_reason = HaltReason.NONE
