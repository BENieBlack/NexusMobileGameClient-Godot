## ReportThrottle（頻度制限。client_design 8-2）の単体テスト。
## 時刻は偽の時計（配列の先頭を読む Callable）を注入する。通信はしない。
extends GdUnitTestSuite

var _now: Array[int] = [0]


func _clock() -> int:
	return _now[0]


func _make() -> ReportThrottle:
	_now[0] = 0
	return ReportThrottle.new(_clock)


## 前提: まだ投稿の試行が終わっていない。期待: 制限なし（押せる・残り 0）。
func test_not_blocked_before_any_attempt() -> void:
	var throttle := _make()
	assert_bool(throttle.is_blocked()).is_false()
	assert_int(throttle.remaining_seconds()).is_equal(0)


## 前提: 試行が終わった直後・29 秒後・30 秒後（既定の間隔 30 秒）。
## 期待: 直後は無効（残り 30）、29 秒でも無効（残り 1）、30 秒で有効に戻る。
func test_blocked_until_the_interval_passes() -> void:
	var throttle := _make()
	_now[0] = 5000
	throttle.mark_finished()
	assert_bool(throttle.is_blocked()).is_true()
	assert_int(throttle.remaining_seconds()).is_equal(ReportLimits.THROTTLE_SEC)
	_now[0] = 5000 + (ReportLimits.THROTTLE_SEC - 1) * 1000
	assert_bool(throttle.is_blocked()).is_true()
	assert_int(throttle.remaining_seconds()).is_equal(1)
	_now[0] = 5000 + ReportLimits.THROTTLE_SEC * 1000
	assert_bool(throttle.is_blocked()).is_false()
	assert_int(throttle.remaining_seconds()).is_equal(0)


## 前提: 制限中に 1 ミリ秒だけ経過。期待: 残り秒数は切り上げ（30 秒のまま。0 に見えて押せない状態を作らない）。
func test_remaining_seconds_rounds_up() -> void:
	var throttle := _make()
	throttle.mark_finished()
	_now[0] = 1
	assert_int(throttle.remaining_seconds()).is_equal(ReportLimits.THROTTLE_SEC)


## 前提: 制限が切れた後に再び試行が終わる。期待: そこから数え直す（毎回 30 秒）。
func test_each_finished_attempt_restarts_the_count() -> void:
	var throttle := _make()
	throttle.mark_finished()
	_now[0] = ReportLimits.THROTTLE_SEC * 1000 + 100
	assert_bool(throttle.is_blocked()).is_false()
	throttle.mark_finished()
	assert_bool(throttle.is_blocked()).is_true()


## 前提: 間隔を 2 秒にしたインスタンス。期待: 間隔の引数が効く。
func test_interval_is_configurable() -> void:
	_now[0] = 0
	var throttle := ReportThrottle.new(_clock, 2)
	throttle.mark_finished()
	_now[0] = 1999
	assert_bool(throttle.is_blocked()).is_true()
	_now[0] = 2000
	assert_bool(throttle.is_blocked()).is_false()


## 前提: 時計を渡さない（既定）。期待: Time.get_ticks_msec が使われ、作った直後は制限なし。
func test_default_clock_works() -> void:
	var throttle := ReportThrottle.new()
	assert_bool(throttle.is_blocked()).is_false()
	throttle.mark_finished()
	assert_bool(throttle.is_blocked()).is_true()
