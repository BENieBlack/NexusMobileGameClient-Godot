## ReverbClient の「画面復帰での再開」のテスト（client_design.md 5-5・8-1。再試行切れ・何もしない状態）。
##
## 目的: 再試行が尽きて止まった状態から、NOTIFICATION_APPLICATION_RESUMED で繋ぎ直し、
##       それ以外の状態（接続中・待機中・stop() 後・ログイン前・wss 以外の拒否）では何もしないことを固定する。
## 偽物・補助は ReverbResumeSuite。復帰は _notification を直接呼んで再現する（OS のイベントは使わない）。
## 購読の失敗（SUBSCRIBE_FAILED）とトークンは reverb_client_subscribe_failed_test.gd。
extends ReverbResumeSuite

# --- RETRY_EXHAUSTED からの再開 ---


## 前提: 再試行 5 回が尽きて止まっている。操作: 復帰。
## 期待: 試行回数 0 で新しい WebSocket に接続を始め、resumed が 1 回出る。
func test_resume_after_retry_exhausted_reconnects_with_reset_attempts() -> void:
	_exhaust()
	var sockets_before := _sockets.size()
	_next_connect_result = OK
	_resume()
	assert_int(_sockets.size()).is_equal(sockets_before + 1)
	assert_array(_sockets.back().connected_urls).is_equal([WS_URL])
	assert_int(_client._reconnect.attempts).is_equal(0)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	assert_int(_resumed_count).is_equal(1)


## 前提: 再開の接続も毎回失敗する。操作: 復帰のあと 3 秒ずつ進める。
## 期待: 再び 5 回まで再試行し（回数が 0 に戻っている）、尽きて止まる。次の復帰でまた再開する。
func test_resume_exhausts_again_and_next_resume_works() -> void:
	_exhaust()
	_resume()  # 接続は失敗のまま。1 回目の失敗 = 試行 1
	assert_int(_client._reconnect.attempts).is_equal(1)
	var after_resume := _sockets.size()
	for i in range(ReverbClient.MAX_RECONNECT_ATTEMPTS):
		_client._process(ReverbClient.RECONNECT_DELAY_SEC)
	assert_int(_sockets.size()).is_equal(after_resume + ReverbClient.MAX_RECONNECT_ATTEMPTS)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.RETRY_EXHAUSTED)
	_client._process(100.0)
	assert_int(_sockets.size()).is_equal(after_resume + ReverbClient.MAX_RECONNECT_ATTEMPTS)

	_next_connect_result = OK
	_resume()
	assert_int(_sockets.size()).is_equal(after_resume + ReverbClient.MAX_RECONNECT_ATTEMPTS + 1)
	assert_int(_resumed_count).is_equal(2)


## 前提: 止まった状態で復帰が 3 回続く。期待: 1 回目で接続中になり、2 回目以降は無視（接続 1 回・resumed 1 回）。
func test_consecutive_resumes_connect_only_once() -> void:
	_exhaust()
	var sockets_before := _sockets.size()
	_next_connect_result = OK
	_resume()
	_resume()
	_resume()
	assert_int(_sockets.size()).is_equal(sockets_before + 1)
	assert_int(_resumed_count).is_equal(1)


# --- 何もしない状態 ---


## 前提: 接続中（接続確立前・購読の応答待ち）。操作: 復帰。期待: 何もしない（二重に接続しない・resumed なし）。
func test_resume_while_connecting_does_nothing() -> void:
	_start()
	_resume()
	assert_int(_sockets.size()).is_equal(1)
	_establish()  # 購読の応答待ち（認証成功して subscribe 送信まで）
	_client._on_auth_completed(
		HTTPRequest.RESULT_SUCCESS, 200, '{"auth": "k:s"}'.to_utf8_buffer(), CHANNEL
	)
	_resume()
	assert_int(_sockets.size()).is_equal(1)
	assert_bool(_sockets[0].closed).is_false()
	assert_int(_resumed_count).is_equal(0)


## 前提: 購読済みで接続している。操作: 復帰。期待: 何もしない。
func test_resume_while_subscribed_does_nothing() -> void:
	_start()
	_establish()
	_client._on_subscription_succeeded({})
	_resume()
	assert_int(_sockets.size()).is_equal(1)
	assert_int(_resumed_count).is_equal(0)


## 前提: 切断後の再接続の待機中。操作: 復帰。期待: 何もしない（待機が続き、時間が来たら 1 回だけ繋ぐ）。
func test_resume_while_waiting_to_reconnect_does_nothing() -> void:
	_start()
	_establish()
	_sockets[0].state = WebSocketPeer.STATE_CLOSED
	_client._process(0.1)
	assert_bool(_client._reconnect.waiting).is_true()
	_resume()
	assert_int(_sockets.size()).is_equal(1)
	assert_int(_client._reconnect.attempts).is_equal(1)
	assert_int(_resumed_count).is_equal(0)
	_client._process(ReverbClient.RECONNECT_DELAY_SEC)
	assert_int(_sockets.size()).is_equal(2)


## 前提: start() 前。操作: 復帰。期待: 何もしない。
func test_resume_before_start_does_nothing() -> void:
	_resume()
	assert_int(_sockets.size()).is_equal(0)
	assert_int(_resumed_count).is_equal(0)


## 前提: 接続先が null の start()。期待: 状態を変えない（NOT_STARTED のまま）。復帰も何もしない。
func test_start_without_endpoint_keeps_state() -> void:
	_client.start("p1", "tok", null)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NOT_STARTED)
	_resume()
	assert_int(_sockets.size()).is_equal(0)
	assert_int(_resumed_count).is_equal(0)


## 前提: 再試行が尽きたあと stop()（セッション切れ）。操作: 復帰。期待: 何もしない（session_expired のあとに繋がない）。
func test_resume_after_stop_does_nothing() -> void:
	_exhaust()
	_client.stop()
	var sockets_before := _sockets.size()
	_resume()
	assert_int(_sockets.size()).is_equal(sockets_before)
	assert_int(_resumed_count).is_equal(0)


## 前提: stop() のあと start()（次の login）で接続し、再び尽きる。操作: 復帰。期待: 再開する。
func test_resume_works_after_stop_then_start() -> void:
	_start()
	_client.stop()
	_exhaust()
	var sockets_before := _sockets.size()
	_next_connect_result = OK
	_resume()
	assert_int(_sockets.size()).is_equal(sockets_before + 1)
	assert_int(_resumed_count).is_equal(1)


## 前提: 製品相当（allow_insecure が偽）で ws の接続先を拒否して止まっている。操作: 復帰。
## 期待: 何もしない（再開しても同じ検査で拒否されるだけ）。
func test_resume_after_transport_refused_does_nothing() -> void:
	_client.allow_insecure = false
	_start()
	assert_int(_client._reconnect.halt_reason).is_equal(
		ReverbReconnect.HaltReason.TRANSPORT_REFUSED
	)
	_resume()
	assert_int(_sockets.size()).is_equal(0)
	assert_int(_resumed_count).is_equal(0)


## 前提: 止まっている。操作: FOCUS_IN（ウィンドウのフォーカス）。期待: 受けない（再開は画面復帰だけ）。
func test_focus_in_does_not_resume() -> void:
	_exhaust()
	var sockets_before := _sockets.size()
	_next_connect_result = OK
	_client._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_int(_sockets.size()).is_equal(sockets_before)
	assert_int(_resumed_count).is_equal(0)
