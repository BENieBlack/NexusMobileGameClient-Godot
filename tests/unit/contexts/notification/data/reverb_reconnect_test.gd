## ReverbReconnect（再接続・再開の判断と状態）の単体テスト。
##
## 目的: 再接続の上限（最大 5 回）・間隔（3 秒）・止まった理由ごとの再開の可否・購読失敗の印を、
##       Node も WebSocket も使わずに固定する（ReverbClient 経由の通し動作は reverb_client_*_test.gd が見る）。
extends GdUnitTestSuite

var _rc: ReverbReconnect


func before_test() -> void:
	_rc = ReverbReconnect.new()


## 前提: 作ったまま。期待: 開始前（NOT_STARTED）で、待機もしておらず、再開もしない。
func test_initial_state() -> void:
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.NOT_STARTED)
	assert_int(_rc.attempts).is_equal(0)
	assert_bool(_rc.waiting).is_false()
	assert_bool(_rc.can_resume()).is_false()
	assert_bool(_rc.advance(10.0)).is_false()


## 前提: 先に 3 回失敗してから start()。期待: 試行回数が 0 に戻り、動いている状態（NONE）になる。
func test_start_resets() -> void:
	_rc.attempts = 3
	_rc.start()
	assert_int(_rc.attempts).is_equal(0)
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)


## 前提: start() 後に切断を重ねる。期待: 5 回目までは待機に入って真を返し、試行回数が 1 ずつ進み、
## 待機は 3 秒。6 回目の切断は偽（RETRY_EXHAUSTED）で、待機に入らず、試行回数は 5 のまま。
func test_disconnect_retries_up_to_limit_then_exhausts() -> void:
	_rc.start()
	for i in range(ReverbReconnect.MAX_ATTEMPTS):
		assert_bool(_rc.on_disconnected()).is_true()
		assert_int(_rc.attempts).is_equal(i + 1)
		assert_bool(_rc.waiting).is_true()
		assert_float(_rc.timer).is_equal(ReverbReconnect.DELAY_SEC)
		assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
		_rc.waiting = false
	assert_bool(_rc.on_disconnected()).is_false()
	assert_int(_rc.attempts).is_equal(ReverbReconnect.MAX_ATTEMPTS)
	assert_bool(_rc.waiting).is_false()
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.RETRY_EXHAUSTED)


## 前提: 切断で待機に入った。期待: 3 秒に満たない間は偽で待機のまま（残りが減る）。
## 3 秒に達した進めで真になり、待機が解ける。解けたあとの進めは偽。
func test_advance_waits_for_delay() -> void:
	_rc.start()
	_rc.on_disconnected()
	assert_bool(_rc.advance(1.0)).is_false()
	assert_bool(_rc.waiting).is_true()
	assert_float(_rc.timer).is_equal(2.0)
	assert_bool(_rc.advance(2.0)).is_true()
	assert_bool(_rc.waiting).is_false()
	assert_bool(_rc.advance(1.0)).is_false()


## 前提: 接続が確立する。期待: 試行回数が 0 に戻る。
func test_on_connected_resets_attempts() -> void:
	_rc.start()
	_rc.on_disconnected()
	_rc.on_connected()
	assert_int(_rc.attempts).is_equal(0)


## 前提: 止まった理由ごと。期待: 再開してよいのは RETRY_EXHAUSTED と SUBSCRIBE_FAILED だけ。
func test_can_resume_only_when_exhausted_or_subscribe_failed() -> void:
	var expected := {
		ReverbReconnect.HaltReason.NOT_STARTED: false,
		ReverbReconnect.HaltReason.NONE: false,
		ReverbReconnect.HaltReason.STOPPED: false,
		ReverbReconnect.HaltReason.TRANSPORT_REFUSED: false,
		ReverbReconnect.HaltReason.RETRY_EXHAUSTED: true,
		ReverbReconnect.HaltReason.SUBSCRIBE_FAILED: true,
	}
	for reason: int in expected:
		_rc.halt_reason = reason
		assert_bool(_rc.can_resume()).is_equal(expected[reason])


## 前提: 上限で止まっている。期待: resume() で試行回数 0・NONE・待機なしになり、再び 5 回まで再接続できる。
func test_resume_restores_full_retries() -> void:
	_rc.start()
	for i in range(ReverbReconnect.MAX_ATTEMPTS + 1):
		_rc.on_disconnected()
	_rc.resume()
	assert_int(_rc.attempts).is_equal(0)
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	assert_bool(_rc.waiting).is_false()
	assert_bool(_rc.on_disconnected()).is_true()


## 前提: 待機中に stop()。期待: STOPPED で待機も解け、再開しない。
func test_stop_clears_waiting_and_blocks_resume() -> void:
	_rc.start()
	_rc.on_disconnected()
	_rc.stop()
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)
	assert_bool(_rc.waiting).is_false()
	assert_bool(_rc.can_resume()).is_false()


## 前提: 製品で wss 以外を拒否。期待: TRANSPORT_REFUSED で、再開しない。
func test_refuse_transport_blocks_resume() -> void:
	_rc.start()
	_rc.refuse_transport()
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.TRANSPORT_REFUSED)
	assert_bool(_rc.can_resume()).is_false()


## 前提: 認証失敗の印。期待: 動いている接続（NONE かつソケットあり）のときだけ SUBSCRIBE_FAILED になる。
## ソケットなし・STOPPED のときは変えない。
func test_mark_subscribe_failed_only_for_live_connection() -> void:
	_rc.start()
	_rc.mark_subscribe_failed(false)
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	_rc.mark_subscribe_failed(true)
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.SUBSCRIBE_FAILED)
	_rc.stop()
	_rc.mark_subscribe_failed(true)
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)


## 前提: 購読の成功。期待: SUBSCRIBE_FAILED なら NONE に戻る。ほかの理由（STOPPED）は変えない。
func test_mark_subscribed_clears_only_subscribe_failed() -> void:
	_rc.halt_reason = ReverbReconnect.HaltReason.SUBSCRIBE_FAILED
	_rc.mark_subscribed()
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	_rc.halt_reason = ReverbReconnect.HaltReason.STOPPED
	_rc.mark_subscribed()
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)


## 前提: SUBSCRIBE_FAILED の接続が切れる。期待: 再接続の流れ（NONE・待機）に入る。
func test_disconnect_from_subscribe_failed_enters_retry() -> void:
	_rc.start()
	_rc.halt_reason = ReverbReconnect.HaltReason.SUBSCRIBE_FAILED
	assert_bool(_rc.on_disconnected()).is_true()
	assert_int(_rc.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
