## ReverbClient の「画面復帰での再開」のテスト（client_design.md 5-5 (v)・8-1。購読の失敗とトークン）。
##
## 目的: チャンネル認証の失敗で SUBSCRIBE_FAILED になり、次の復帰で WebSocket を閉じて繋ぎ直すこと、
##       再開で渡された最新のトークンが認証に使われることを固定する。偽物・補助は ReverbResumeSuite。
extends ReverbResumeSuite

# --- SUBSCRIBE_FAILED ---


## 前提: チャンネル認証が失敗（非 200・JSON 不正・auth が空・通信失敗）。期待: どれも SUBSCRIBE_FAILED になる。
func test_auth_failures_mark_subscribe_failed() -> void:
	var cases: Array = [
		[HTTPRequest.RESULT_SUCCESS, 401, "{}"],
		[HTTPRequest.RESULT_SUCCESS, 200, "not json"],
		[HTTPRequest.RESULT_SUCCESS, 200, '{"auth": ""}'],
		[HTTPRequest.RESULT_CANT_CONNECT, 0, ""],
	]
	for case: Array in cases:
		_client.stop()
		_start()
		_establish()
		_client._on_auth_completed(case[0], case[1], case[2].to_utf8_buffer(), CHANNEL)
		assert_int(_client._reconnect.halt_reason).is_equal(
			ReverbReconnect.HaltReason.SUBSCRIBE_FAILED
		)


## 前提: 認証が失敗して SUBSCRIBE_FAILED（WebSocket は OPEN のまま）。操作: 復帰。
## 期待: 既存の WebSocket を閉じて新しく繋ぎ直し（試行回数 0）、resumed が 1 回出る。
func test_resume_after_subscribe_failed_closes_and_reconnects() -> void:
	_make_subscribe_failed()
	_resume()
	assert_bool(_sockets[0].closed).is_true()
	assert_int(_sockets.size()).is_equal(2)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	assert_int(_client._reconnect.attempts).is_equal(0)
	assert_int(_resumed_count).is_equal(1)
	# 繋ぎ直した接続中は、さらに復帰しても無視する
	_resume()
	assert_int(_sockets.size()).is_equal(2)
	assert_int(_resumed_count).is_equal(1)


## 前提: SUBSCRIBE_FAILED の状態（WebSocket は OPEN のまま）で、購読の成功が届く。
## 期待: NONE に戻り、以後の復帰は無視される。
func test_subscription_succeeded_clears_subscribe_failed() -> void:
	_make_subscribe_failed()
	_client._on_subscription_succeeded({})
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	_resume()
	assert_int(_resumed_count).is_equal(0)


## 前提: SUBSCRIBE_FAILED で、サーバーに切られる。期待: 通常の再接続の流れ（NONE・試行 1）に入り、復帰は無視する。
func test_disconnect_clears_subscribe_failed() -> void:
	_make_subscribe_failed()
	_sockets[0].state = WebSocketPeer.STATE_CLOSED
	_client._process(0.1)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	assert_int(_client._reconnect.attempts).is_equal(1)
	_resume()
	assert_int(_resumed_count).is_equal(0)


## 前提: SUBSCRIBE_FAILED で stop()。期待: STOPPED になり、復帰は無視する。
func test_stop_clears_subscribe_failed() -> void:
	_make_subscribe_failed()
	_client.stop()
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)
	_resume()
	assert_int(_resumed_count).is_equal(0)


## 前提: stop() のあとに、遅れて認証の失敗の応答が届く。期待: STOPPED のまま（SUBSCRIBE_FAILED にしない）。
func test_late_auth_failure_after_stop_keeps_stopped() -> void:
	_start()
	_establish()
	_client.stop()
	_client._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 401, "{}".to_utf8_buffer(), CHANNEL)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)


# --- トークン ---


## 前提: resumed の受け手が最新のトークンを渡す（AppContext の動き）。操作: 復帰のあと接続確立。
## 期待: チャンネル認証の Bearer が、start のときの古いトークンでなく新しいトークンになる。
func test_resume_uses_token_given_in_resumed_handler() -> void:
	_client.resumed.connect(func() -> void: _client.set_access_token("new-token"))
	_make_subscribe_failed()
	var posts_before := _auth_posts.size()
	var sockets_in_handler: Array[int] = []
	_client.resumed.connect(func() -> void: sockets_in_handler.append(_sockets.size()))
	_resume()
	# resumed の中では、まだ新しい接続を作っていない（_do_connect は resumed のあと。トークンが間に合う）
	assert_array(sockets_in_handler).is_equal([1])
	assert_int(_sockets.size()).is_equal(2)
	_establish()
	assert_int(_auth_posts.size()).is_equal(posts_before + 1)
	var headers: PackedStringArray = _auth_posts.back()["headers"]
	assert_bool(headers.has("Authorization: Bearer new-token")).is_true()
	assert_bool(headers.has("Authorization: Bearer tok")).is_false()


## 前提: set_access_token に空文字。期待: 無視する（既存のトークンを消さない）。
func test_set_access_token_ignores_empty() -> void:
	_start()
	_client.set_access_token("")
	assert_str(_client._access_token).is_equal("tok")
	_client.set_access_token("t2")
	assert_str(_client._access_token).is_equal("t2")


## 前提: 契約の実装 NotificationRealtimeApiRepository。操作: update_access_token。
## 期待: ReverbClient.set_access_token に渡り、認証に使うトークンが差し替わる。
func test_repository_update_access_token_reaches_client() -> void:
	var repository := NotificationRealtimeApiRepository.new(
		_client, ReverbEndpoint.new(WS_URL, AUTH_URL)
	)
	repository.update_access_token("repo-token")
	assert_str(_client._access_token).is_equal("repo-token")


## 前提: 認証の応答を待つ間に stop() し、start() し直して新しい接続が認証の応答待ちになる。
## 期待: stop() が旧 HTTPRequest を解放する（旧セッションの応答が届かない）。新しい接続は別の HTTPRequest で、
## 状態は NONE のまま（旧セッションの遅れた失敗で SUBSCRIBE_FAILED にならない）。
func test_stop_frees_pending_auth_so_old_response_cannot_affect_new_session() -> void:
	_start()
	_establish()
	var old_http: HTTPRequest = _client._auth.personal_http
	assert_object(old_http).is_not_null()
	_client.stop()
	assert_object(_client._auth.personal_http).is_null()
	assert_bool(old_http.is_queued_for_deletion()).is_true()
	_start()
	_establish()
	assert_object(_client._auth.personal_http).is_not_null()
	assert_bool(_client._auth.personal_http == old_http).is_false()
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
