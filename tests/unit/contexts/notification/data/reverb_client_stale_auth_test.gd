## ReverbClient の「旧い認証の応答」のテスト（stop()・再接続・脱退のあとに届く応答）。
##
## 目的: 認証の POST の応答が、stop() や接続のやり直しのあとに届いても、_ws が null のまま送って落ちない・
##       旧い接続の auth を新しい接続へ送らない・脱退したチャンネルを購読し直さないことを固定する。
## 再現の方法: auth_post_sender で送信先の HTTPRequest を捕まえ、request_completed を直接 emit する
##            （queue_free は次のフレームまで Node を残すので、同じフレームに応答が届く状況と同じ）。
## 偽物・補助は ReverbResumeSuite。
extends ReverbResumeSuite

const GUILD_CHANNEL := "presence-guild.7"
const OK_BODY := '{"auth": "key:sig"}'

var _https: Array[HTTPRequest] = []


func _capture_https() -> void:
	_https = []
	_client.auth_post_sender = func(
		http: HTTPRequest, _url: String, _headers: PackedStringArray, _body: String
	) -> int:
		_https.append(http)
		return OK


func _complete(http: HTTPRequest, code: int = 200, body: String = OK_BODY) -> void:
	http.request_completed.emit(
		HTTPRequest.RESULT_SUCCESS, code, PackedStringArray(), body.to_utf8_buffer()
	)


func _subscribes(socket: FakeReverbSocket) -> Array:
	return socket.sent.filter(func(m: String) -> bool: return m.contains("pusher:subscribe"))


## 切断して再接続の待機を終え、新しい接続を確立する（個人の認証 POST が 1 つ増える）
func _reconnect_and_establish() -> void:
	_sockets.back().state = WebSocketPeer.STATE_CLOSED
	_client._process(0.1)
	_client._process(ReverbClient.RECONNECT_DELAY_SEC)
	_establish()


# --- 正常系（捨てすぎていないこと） ---


## 前提: 接続中で応答が届く。期待: 個人もギルドも購読が送られる。
func test_current_auth_responses_subscribe() -> void:
	_capture_https()
	_start()
	_establish()
	_client.subscribe_guild(7)
	_complete(_https[0])
	_complete(_https[1])
	assert_int(_subscribes(_sockets[0]).size()).is_equal(2)
	assert_int(_client._auth.guild_https.size()).is_equal(0)  # 応答後は空に戻る


## 前提: 同じチャンネルで subscribe_guild を 2 回。期待: 古い HTTPRequest は解放され、古い応答は捨てられる。
func test_resubscribe_same_channel_replaces_pending() -> void:
	_capture_https()
	_start()
	_establish()
	_client.subscribe_guild(7)
	_client.subscribe_guild(7)
	assert_bool(_https[1].is_queued_for_deletion()).is_true()
	assert_bool(_https[2].is_queued_for_deletion()).is_false()
	assert_int(_client._auth.guild_https.size()).is_equal(1)
	_complete(_https[1])
	assert_int(_subscribes(_sockets[0]).size()).is_equal(0)
	_complete(_https[2])
	assert_int(_subscribes(_sockets[0]).size()).is_equal(1)


# --- stop() のあと ---


## 前提: ギルド認証の応答待ちで stop()。操作: 応答（成功）が届く。期待: 落ちず、何も送らない。
func test_guild_response_after_stop_is_dropped() -> void:
	_capture_https()
	_start()
	_establish()
	_client.subscribe_guild(7)
	_client.stop()
	assert_bool(_https[1].is_queued_for_deletion()).is_true()
	assert_bool(_https[0].is_queued_for_deletion()).is_true()
	assert_int(_client._auth.guild_https.size()).is_equal(0)
	_complete(_https[1])
	assert_int(_subscribes(_sockets[0]).size()).is_equal(0)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)


## 前提: 個人の認証の応答待ちで stop()。操作: 応答（成功）が届く。期待: 落ちず、何も送らない。
func test_personal_response_after_stop_is_dropped() -> void:
	_capture_https()
	_start()
	_establish()
	_client.stop()
	_complete(_https[0])
	assert_int(_subscribes(_sockets[0]).size()).is_equal(0)


## 前提: stop() のあと start() し直す。操作: 旧セッションの応答が届く。期待: 新しい接続へ購読を送らない。
func test_response_of_old_session_after_restart_is_dropped() -> void:
	_capture_https()
	_start()
	_establish()
	_client.stop()
	_start()
	_establish()
	_complete(_https[0])
	assert_int(_subscribes(_sockets[1]).size()).is_equal(0)
	assert_object(_client._auth.personal_http).is_same(_https[1])
	_complete(_https[1])
	assert_int(_subscribes(_sockets[1]).size()).is_equal(1)


# --- 切断・再接続のあと ---


## 前提: 切断されて再接続の待機中（_ws が null）。操作: ギルド認証の応答が届く。期待: 落ちず、何も送らない。
func test_guild_response_while_reconnecting_is_dropped() -> void:
	_capture_https()
	_start()
	_establish()
	_client.subscribe_guild(7)
	_sockets[0].state = WebSocketPeer.STATE_CLOSED
	_client._process(0.1)
	_complete(_https[1])
	assert_int(_subscribes(_sockets[0]).size()).is_equal(0)


## 前提: 再接続して _ws が差し替わった。操作: 旧い接続の個人・ギルドの応答が届く。
## 期待: 新しい接続へ旧い auth を送らず、新しい接続の _auth.personal_http も捨てない。
func test_responses_of_old_connection_after_reconnect_are_dropped() -> void:
	_capture_https()
	_start()
	_establish()
	_client.subscribe_guild(7)
	_reconnect_and_establish()
	assert_int(_sockets.size()).is_equal(2)
	_complete(_https[0])
	_complete(_https[1])
	assert_int(_subscribes(_sockets[1]).size()).is_equal(0)
	assert_object(_client._auth.personal_http).is_same(_https[2])
	_complete(_https[2])
	assert_int(_subscribes(_sockets[1]).size()).is_equal(1)


# --- 脱退のあと ---


## 前提: ギルド認証の応答待ちで unsubscribe_guild。操作: 応答が届く。期待: 購読し直さない。
func test_guild_response_after_unsubscribe_is_dropped() -> void:
	_capture_https()
	_start()
	_establish()
	_client.subscribe_guild(7)
	_client.unsubscribe_guild(7)
	assert_bool(_https[1].is_queued_for_deletion()).is_true()
	assert_int(_client._auth.guild_https.size()).is_equal(0)
	_complete(_https[1])
	assert_int(_subscribes(_sockets[0]).size()).is_equal(0)


# --- 受信の処理の中の stop() ---


## 防御の固定（実際にこの経路があるかは未確認）。前提: 通知のシグナルの受け手が stop() を呼ぶと仮定し、
## 受信キューに続きがある。期待: 落ちない（_ws が null になったあとはパケットを読まない）。
func test_defense_stop_inside_notification_handler_does_not_crash() -> void:
	_start()
	_establish()
	_client.notification_arrived.connect(
		func(_t: String, _b: String, _ty: String) -> void: _client.stop()
	)
	var event := JSON.stringify(
		{"event": "notification.created", "data": JSON.stringify({"title": "t"})}
	)
	_sockets[0].inbox.append(event)
	_sockets[0].inbox.append(event)
	_client._process(0.1)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)
