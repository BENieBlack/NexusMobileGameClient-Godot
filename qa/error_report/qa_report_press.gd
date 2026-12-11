## 録画用の自動操作（--qa-report-press。client_design 9-1 の R2〜R5 の「ボタンを押す」を、人の手なしで撮るため）。
##
## 仕様: ダイアログが開くたびに start() し、操作の列を先頭から順に実行する。
##   notify    「Slack に通知」を押す（無効・非表示のときは押さずに有効になるまで待つ）
##   close     「閉じる」を押す（投稿中など無効のときは押さずに待つ）
##   wait=<秒> その秒数だけ待つ（動画で読めるようにする）
##   none      何もしない（待つだけ。「あと N 秒」を映したいとき）
## 各操作の前に dwell_sec（既定 2 秒。--qa-report-dwell）の待ちを置く。列を使い切ったら何もしない。
## 状態機械だけを持つ純粋な部品で、ボタンの実処理は呼び出し側（QaErrorReporter）が押下と同じ経路で呼ぶ。
class_name QaReportPress
extends RefCounted

const OP_NOTIFY := "notify"
const OP_CLOSE := "close"
const OP_NONE := "none"
const OP_WAIT_PREFIX := "wait="

var ops: Array[String] = []
var dwell_sec: float = 2.0

var _index: int = 0
var _wait_left: float = 0.0


## 操作 1 つが正しい書き方か（notify・close・none・wait=<0 以上の数>）
static func is_valid_op(op: String) -> bool:
	if op in [OP_NOTIFY, OP_CLOSE, OP_NONE]:
		return true
	return (
		op.begins_with(OP_WAIT_PREFIX)
		and op.substr(OP_WAIT_PREFIX.length()).is_valid_float()
		and float(op.substr(OP_WAIT_PREFIX.length())) >= 0.0
	)


## ダイアログが開いたとき。列の先頭に戻し、最初の操作の前にも dwell を置く
func start() -> void:
	_index = 0
	_wait_left = dwell_sec


## 列を使い切ったか
func is_finished() -> bool:
	return _index >= ops.size()


## 1 フレーム進める。今押すべきボタンの操作（OP_NOTIFY か OP_CLOSE）を返す。無ければ ""。
## notify_ready・close_ready: それぞれのボタンが今押せるか。押せなければ、押せるまで同じ操作で待つ。
func tick(delta: float, notify_ready: bool, close_ready: bool) -> String:
	if is_finished():
		return ""
	_wait_left -= delta
	if _wait_left > 0.0:
		return ""
	var op := ops[_index]
	if op == OP_NOTIFY or op == OP_CLOSE:
		if (op == OP_NOTIFY and not notify_ready) or (op == OP_CLOSE and not close_ready):
			return ""
		_index += 1
		_wait_left = dwell_sec
		return op
	# wait=<秒> は、その秒数に dwell を足して待つ。none は dwell だけ
	_index += 1
	_wait_left = dwell_sec
	if op.begins_with(OP_WAIT_PREFIX):
		_wait_left += float(op.substr(OP_WAIT_PREFIX.length()))
	return ""
