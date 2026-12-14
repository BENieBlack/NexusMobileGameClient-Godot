## ReverbChannelSubscription のギルド側（購読・解除・認証応答の解釈・ギルド通知）の単体テスト。
##
## 目的: reverb_client_*_test.gd は host（ReverbClient）経由で通しているだけなので、部品そのものの分岐
##       （送らない条件・応答待ちの破棄・失敗の種類ごとの扱い・通知の取り出し）を専用に固定する。
## 前提・偽物は ReverbSubscriptionSuite（host は _subscribe_channel を記録に置き換えた物。認証の POST も記録）。
## 個人チャンネル側は reverb_channel_subscription_auth_test.gd。
extends ReverbSubscriptionSuite

const GUILD_CHANNEL := "presence-guild.7"

var _arrived: Array = []

# --- subscribe_guild ---


func before_test() -> void:
	super.before_test()
	_arrived = []
	_client.guild_notification_arrived.connect(
		func(title: String, body: String, type: String) -> void:
			_arrived.append([title, body, type])
	)


## 前提: _socket_id が空（接続前）。期待: 認証を送らず、応答待ちも作らない（push_warning で続ける）。
func test_subscribe_guild_without_socket_id_sends_nothing() -> void:
	_client._socket_id = ""
	_sub.subscribe_guild(7)
	assert_array(_posts).is_empty()
	assert_dict(_client._auth.guild_https).is_empty()


## 前提: _access_token が空（stop() で消えた）。期待: 認証を送らず、応答待ちも作らない。
func test_subscribe_guild_without_token_sends_nothing() -> void:
	_client._access_token = ""
	_sub.subscribe_guild(7)
	assert_array(_posts).is_empty()
	assert_dict(_client._auth.guild_https).is_empty()


## 前提: 製品相当で認証 URL が http。期待: build_auth_request が空になり、送らず、応答待ちも作らない。
func test_subscribe_guild_with_insecure_url_sends_nothing() -> void:
	_client.allow_insecure = false
	_client._endpoint = ReverbEndpoint.new(WS_URL, "http://api.test/broadcasting/auth")
	_sub.subscribe_guild(7)
	assert_array(_posts).is_empty()
	assert_dict(_client._auth.guild_https).is_empty()


## 前提: 送れる状態。期待: ギルドチャンネル名とともに _auth.send_guild へ渡り（応答待ちが guild_https に入り）、
## 認証の POST の本文にギルドチャンネル名が入る。
func test_subscribe_guild_sends_guild_request() -> void:
	_sub.subscribe_guild(7)
	assert_int(_posts.size()).is_equal(1)
	assert_str(_posts[0]["url"]).is_equal(AUTH_URL)
	var body: Dictionary = JSON.parse_string(_posts[0]["body"])
	assert_str(body["channel_name"]).is_equal(GUILD_CHANNEL)
	assert_bool(_client._auth.guild_https.has(GUILD_CHANNEL)).is_true()


# --- unsubscribe_guild ---


## 前提: 応答待ちのギルド購読があり、WebSocket は無い。期待: 応答待ちは捨てられ（脱退後に届いて購読し直さない）、
## 解除は送れず落ちない。
func test_unsubscribe_guild_discards_pending_even_without_socket() -> void:
	_sub.subscribe_guild(7)
	var http: HTTPRequest = _client._auth.guild_https[GUILD_CHANNEL]
	_sub.unsubscribe_guild(7)
	assert_dict(_client._auth.guild_https).is_empty()
	assert_bool(http.is_queued_for_deletion()).is_true()


## 前提: _ws が null。期待: 何も送らない（push_warning で続ける）。
func test_unsubscribe_guild_without_socket_sends_nothing() -> void:
	var subscribed_before: bool = _client._is_subscribed
	# _ws == null のガードを外すと、ここで null 参照のランタイムエラーになる（呼び出しが無事に戻ることの固定）
	_sub.unsubscribe_guild(7)
	# 戻り値は無いので、呼び出し前後で状態が変わらないことを見る
	assert_object(_client._ws).is_null()
	assert_bool(_client._is_subscribed).is_equal(subscribed_before)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)


## 前提: WebSocket はあるが OPEN でない（接続中・切断済み）。期待: 解除は送らない。
func test_unsubscribe_guild_with_not_open_socket_sends_nothing() -> void:
	for state: int in [WebSocketPeer.STATE_CONNECTING, WebSocketPeer.STATE_CLOSED]:
		var socket := _attach_socket(state)
		_sub.unsubscribe_guild(7)
		assert_array(socket.sent).is_empty()


## 前提: WebSocket が OPEN。期待: ReverbProtocol.unsubscribe_message の本文が 1 通だけ送られる。
func test_unsubscribe_guild_sends_unsubscribe_message() -> void:
	var socket := _attach_socket()
	_sub.unsubscribe_guild(7)
	assert_array(socket.sent).is_equal([ReverbProtocol.unsubscribe_message(GUILD_CHANNEL)])


# --- on_guild_auth_completed ---


## 前提: 成功・失敗のどちらの応答でも。期待: 受け取った auth_http が削除予約になる（解放は部品の責務）。
func test_on_guild_auth_completed_frees_auth_http() -> void:
	for code: int in [200, 401]:
		var http := HTTPRequest.new()
		_client.add_child(http)
		_sub.on_guild_auth_completed(
			HTTPRequest.RESULT_SUCCESS, code, OK_BODY.to_utf8_buffer(), GUILD_CHANNEL, http
		)
		assert_bool(http.is_queued_for_deletion()).is_true()


## 前提: 失敗（通信失敗・非 200〔本文が有効でも〕・JSON 不正・auth が空）。期待: 購読へ進まない。
## 個人宛と違い、再接続の状態（SUBSCRIBE_FAILED）も変えない。
func test_on_guild_auth_completed_failure_does_not_subscribe() -> void:
	_attach_socket()
	for case: Array in _failure_cases():
		var http := HTTPRequest.new()
		_client.add_child(http)
		_sub.on_guild_auth_completed(
			case[0], case[1], case[2].to_utf8_buffer(), GUILD_CHANNEL, http
		)
	assert_array(_client.subscribed).is_empty()
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.NONE)


## 前提: 成功の応答。期待: _subscribe_channel がギルドチャンネル名と auth で 1 回呼ばれる。
func test_on_guild_auth_completed_success_subscribes() -> void:
	var http := HTTPRequest.new()
	_client.add_child(http)
	_sub.on_guild_auth_completed(
		HTTPRequest.RESULT_SUCCESS, 200, OK_BODY.to_utf8_buffer(), GUILD_CHANNEL, http
	)
	assert_array(_client.subscribed).is_equal([[GUILD_CHANNEL, "key:sig"]])


# --- handle_guild_notification ---


## 前提: title・body・type のあるギルド通知。期待: guild_notification_arrived がその 3 つで 1 回 emit される。
func test_handle_guild_notification_emits_fields() -> void:
	var data := JSON.stringify({"title": "t", "body": "b", "type": "guild_level_up"})
	_sub.handle_guild_notification({"event": "guild.notification", "data": data})
	assert_array(_arrived).is_equal([["t", "b", "guild_level_up"]])


## 前提: title の無いギルド通知。期待: 翻訳された既定タイトル（notification.realtime.default_guild_title）が使われる。
## 訳の文字列はロケールで変わるので、同じキーの translate の結果と比べる。
func test_handle_guild_notification_uses_default_title() -> void:
	_sub.handle_guild_notification({"event": "guild.notification", "data": "{}"})
	var title := TranslationServer.translate("notification.realtime.default_guild_title")
	assert_array(_arrived).is_equal([[title, "", ""]])
