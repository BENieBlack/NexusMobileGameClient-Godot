## ReverbChannelSubscription の個人チャンネル側（認証の組み立て・応答の解釈・subscribe の送信・購読成功）の単体テスト。
##
## 目的: reverb_client_*_test.gd は host（ReverbClient）経由で通しているだけなので、部品そのものの分岐
##       （送らない条件・失敗の種類ごとの扱い・_ws の有無で変わる引数）を専用に固定する。
## 前提・偽物は ReverbSubscriptionSuite（host は _subscribe_channel を記録に置き換えた物。認証の POST も記録）。
## ギルド側は reverb_channel_subscription_guild_test.gd。
extends ReverbSubscriptionSuite

# --- authenticate_channel ---


## 前提: _user_id が空（呼び出し側のバグ）。期待: 認証を送らず、応答待ちも作らない（push_error で続ける）。
func test_authenticate_channel_without_user_id_sends_nothing() -> void:
	_client._user_id = ""
	_sub.authenticate_channel()
	assert_array(_posts).is_empty()
	assert_object(_client._auth.personal_http).is_null()


## 前提: _socket_id が空（接続確立前のタイミング）。期待: 認証を送らず、応答待ちも作らない（push_warning で続ける）。
func test_authenticate_channel_without_socket_id_sends_nothing() -> void:
	_client._socket_id = ""
	_sub.authenticate_channel()
	assert_array(_posts).is_empty()
	assert_object(_client._auth.personal_http).is_null()


## 前提: 認証 URL が http で、製品相当（allow_insecure = false）。期待: build_auth_request が空になり、送らない。
func test_authenticate_channel_with_insecure_url_sends_nothing() -> void:
	_client.allow_insecure = false
	_client._endpoint = ReverbEndpoint.new(WS_URL, "http://api.test/broadcasting/auth")
	_sub.authenticate_channel()
	assert_array(_posts).is_empty()
	assert_object(_client._auth.personal_http).is_null()


## 前提: 送れる状態。期待: 個人チャンネル名・認証 URL・Bearer のヘッダー・socket_id とチャンネル名の本文で
## _auth.send_personal へ渡り、応答待ち（personal_http）が作られる。
func test_authenticate_channel_sends_personal_request() -> void:
	_sub.authenticate_channel()
	assert_int(_posts.size()).is_equal(1)
	assert_str(_posts[0]["url"]).is_equal(AUTH_URL)
	assert_array(_posts[0]["headers"]).contains(["Authorization: Bearer tok"])
	var body: Dictionary = JSON.parse_string(_posts[0]["body"])
	assert_str(body["socket_id"]).is_equal("1.2")
	assert_str(body["channel_name"]).is_equal("private-notification.p1")
	assert_object(_client._auth.personal_http).is_not_null()


# --- build_auth_request ---


## 前提: 製品相当（allow_insecure = false）で認証 URL が http。期待: 空の辞書（2 つの送信点が送らない）。
func test_build_auth_request_is_empty_when_policy_rejects() -> void:
	_client.allow_insecure = false
	_client._endpoint = ReverbEndpoint.new(WS_URL, "http://api.test/broadcasting/auth")
	assert_dict(_sub.build_auth_request("private-notification.p1")).is_empty()


## 前提: 認証 URL が https。期待: url・headers（Bearer）・body（socket_id とチャンネル名）が入る。
func test_build_auth_request_returns_url_headers_body() -> void:
	var request := _sub.build_auth_request("private-notification.p1")
	assert_str(request["url"]).is_equal(AUTH_URL)
	assert_array(request["headers"]).is_equal(ReverbProtocol.auth_headers("tok"))
	assert_str(request["body"]).is_equal(ReverbProtocol.auth_body("1.2", "private-notification.p1"))


# --- on_auth_completed ---


## 前提: 個人宛の応答待ちがある。操作: 成功・失敗のどちらの応答でも。期待: 応答待ちが解放される
## （personal_http が空になり、HTTPRequest は削除予約）。
func test_on_auth_completed_releases_personal_http() -> void:
	for ok: bool in [true, false]:
		var http := HTTPRequest.new()
		_client.add_child(http)
		_client._auth.personal_http = http
		var code := 200 if ok else 401
		_sub.on_auth_completed(HTTPRequest.RESULT_SUCCESS, code, OK_BODY.to_utf8_buffer(), "c")
		assert_object(_client._auth.personal_http).is_null()
		assert_bool(http.is_queued_for_deletion()).is_true()


## 前提: WebSocket がある（_ws != null）。操作: 失敗（通信失敗・非 200〔本文が有効でも〕・JSON 不正・auth が空）。
## 期待: どれも SUBSCRIBE_FAILED になり、購読へは進まない。
func test_on_auth_completed_failure_marks_subscribe_failed_with_socket() -> void:
	_attach_socket()
	for case: Array in _failure_cases():
		_client._reconnect.halt_reason = ReverbReconnect.HaltReason.NONE
		_sub.on_auth_completed(case[0], case[1], case[2].to_utf8_buffer(), "c")
		assert_int(_client._reconnect.halt_reason).is_equal(
			ReverbReconnect.HaltReason.SUBSCRIBE_FAILED
		)
	assert_array(_client.subscribed).is_empty()


## 前提: WebSocket が無い（stop()・切断のあとに遅れて届いた応答）。操作: 失敗の各種。
## 期待: 状態は変わらず（mark_subscribe_failed に false が渡る）、購読へも進まない。
func test_on_auth_completed_failure_keeps_state_without_socket() -> void:
	for case: Array in _failure_cases():
		_sub.on_auth_completed(case[0], case[1], case[2].to_utf8_buffer(), "c")
		assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
	assert_array(_client.subscribed).is_empty()


## 前提: 成功の応答（200 で auth あり）。期待: _subscribe_channel がチャンネル名と auth で 1 回呼ばれ、
## SUBSCRIBE_FAILED にはならない。
func test_on_auth_completed_success_subscribes() -> void:
	_attach_socket()
	_sub.on_auth_completed(HTTPRequest.RESULT_SUCCESS, 200, OK_BODY.to_utf8_buffer(), "c")
	assert_array(_client.subscribed).is_equal([["c", "key:sig"]])
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)


# --- subscribe_channel ---


## 前提: _ws が null（切断・stop() との競合）。期待: 何も送らず、落ちない（push_warning で続ける）。
## 呼び出しは SpyClient を介さず、部品の subscribe_channel を直接呼ぶ。
func test_subscribe_channel_without_socket_does_nothing() -> void:
	var subscribed_before: bool = _client._is_subscribed
	# _ws == null のガードを外すと、ここで null 参照のランタイムエラーになる（呼び出しが無事に戻ることの固定）
	_sub.subscribe_channel("c", "key:sig")
	# 戻り値は無いので、呼び出し前後で状態が変わらないことを見る
	assert_object(_client._ws).is_null()
	assert_bool(_client._is_subscribed).is_equal(subscribed_before)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)


## 前提: _ws がある。期待: ReverbProtocol.subscribe_message の本文が 1 通だけ送られる。
func test_subscribe_channel_sends_subscribe_message() -> void:
	var socket := _attach_socket()
	_sub.subscribe_channel("c", "key:sig")
	assert_array(socket.sent).is_equal([ReverbProtocol.subscribe_message("c", "key:sig")])


# --- on_subscription_succeeded ---


## 前提: 購読前で、SUBSCRIBE_FAILED の状態。期待: _is_subscribed が真になり、SUBSCRIBE_FAILED が解ける（NONE に戻る）。
func test_on_subscription_succeeded_marks_subscribed() -> void:
	_client._reconnect.halt_reason = ReverbReconnect.HaltReason.SUBSCRIBE_FAILED
	assert_bool(_client._is_subscribed).is_false()
	_sub.on_subscription_succeeded({})
	assert_bool(_client._is_subscribed).is_true()
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)
