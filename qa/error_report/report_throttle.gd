## 頻度制限（client_design 8-2。要件 F12・C-6・Q7）。
##
## 投稿の試行が終わった時点（成功・失敗とも）から THROTTLE_SEC 秒、「Slack に通知」を無効にする。
## ダイアログをまたいで効くよう、QaErrorReporter が 1 つだけ持つ（グローバル）。
## 時刻は注入する Callable（引数なしで経過ミリ秒を返す。既定は Time.get_ticks_msec。単調で、
## 端末の時計の変更に影響されない）で取るので、テストは偽の時計で秒数を進める。
## 残り秒数は整数（切り上げ）で返す。表示は回数で数える（ErrorView と同じ作り）ための値。
class_name ReportThrottle
extends RefCounted

var _now_msec: Callable
var _interval_msec: int
## 次に押せる時刻（ミリ秒）。まだ試行が終わっていなければ 0（制限なし）
var _blocked_until_msec: int = 0


## now_msec: 引数なしで経過ミリ秒を返す Callable。無効（既定）なら Time.get_ticks_msec。
func _init(now_msec: Callable = Callable(), interval_sec: int = ReportLimits.THROTTLE_SEC) -> void:
	_now_msec = now_msec if now_msec.is_valid() else Callable(Time, "get_ticks_msec")
	_interval_msec = interval_sec * 1000


## 投稿の試行が終わったとき（成功・失敗とも）に呼ぶ。ここから制限を数え直す。
func mark_finished() -> void:
	_blocked_until_msec = int(_now_msec.call()) + _interval_msec


## 今は押せない（制限中）か。
func is_blocked() -> bool:
	return int(_now_msec.call()) < _blocked_until_msec


## あと何秒で押せるか（切り上げ。制限中でなければ 0）。
func remaining_seconds() -> int:
	var left := _blocked_until_msec - int(_now_msec.call())
	if left <= 0:
		return 0
	return ceili(left / 1000.0)
