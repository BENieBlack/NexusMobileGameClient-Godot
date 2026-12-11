## ReverbClient の接続・再接続・打ち切りのテスト（WebSocket と認証 POST を偽物に差し替える）。
##
## 目的: 接続まわりは WebSocketPeer・HTTPRequest が直接使われ、単体テストで通らなかった（2026-12-07 の
##       クライアント評価）。socket_factory・auth_post_sender（reverb_client.gd 冒頭）で偽物を渡し、
##       「今の挙動」を固定する。挙動を変える PR で、どの観点が変わったかが分かるようにするため。
## 時間は _process(delta) を呼んで進める（実時間を待たない）。実サーバー・実ネットワークには接続しない。
## ログが出ることは検証しない（coding-standards のログの節）。URL がログに出ないことはコードレビューで見る。
extends GdUnitTestSuite

const WS_URL := "ws://reverb.test:6001/app/k"
const AUTH_URL := "http://api.test/broadcasting/auth"

var _client: ReverbClient
## socket_factory が作った偽物（作った順）
var _sockets: Array[FakeReverbSocket] = []
## auth_post_sender の呼び出し記録。要素は {url, headers, body}
var _auth_posts: Array[Dictionary] = []
var _personal: Array = []
var _guild: Array = []
## 次に作る偽物の connect_to_url の結果（OK 以外で接続の失敗を再現する）
var _next_connect_result: int = OK


func before_test() -> void:
	_sockets = []
	_auth_posts = []
	_personal = []
	_guild = []
	_next_connect_result = OK
	_client = auto_free(ReverbClient.new())
	add_child(_client)
	# http / ws の接続先を使うので、debug 相当（許可）にしておく。製品相当の拒否は transport_test が見る
	_client.allow_insecure = true
	_client.socket_factory = func() -> ReverbSocket:
		var socket := FakeReverbSocket.new()
		socket.connect_result = _next_connect_result
		_sockets.append(socket)
		return socket
	_client.auth_post_sender = func(
		_http: HTTPRequest, url: String, headers: PackedStringArray, body: String
	) -> int:
		_auth_posts.append({"url": url, "headers": headers, "body": body})
		return OK
	_client.notification_arrived.connect(
		func(title: String, body: String, type: String) -> void:
			_personal.append([title, body, type])
	)
	_client.guild_notification_arrived.connect(
		func(title: String, body: String, type: String) -> void: _guild.append([title, body, type])
	)


func _start() -> void:
	_client.start("p1", "tok", ReverbEndpoint.new(WS_URL, AUTH_URL))


## 直近の偽物を「接続済み」にして、メッセージを 1 件受信させる
func _receive(message: Dictionary) -> void:
	var socket: FakeReverbSocket = _sockets.back()
	socket.state = WebSocketPeer.STATE_OPEN
	socket.inbox.append(JSON.stringify(message))
	_client._process(0.1)


func _established_message(socket_id: String = "1.2") -> Dictionary:
	return {
		"event": "pusher:connection_established", "data": JSON.stringify({"socket_id": socket_id})
	}


## 前提: 接続先を渡す。操作: start。期待: 偽の WebSocket が 1 つ作られ、connect_to_url が渡した URL で
## 1 回だけ呼ばれる。
func test_start_connects_once_to_endpoint_url() -> void:
	_start()
	assert_int(_sockets.size()).is_equal(1)
	assert_array(_sockets[0].connected_urls).is_equal([WS_URL])


## 前提: 接続中の偽物へ pusher:connection_established（socket_id 1.2）が届く。操作: _process。
## 期待: socket_id を保持し、private-notification.<ID> のチャンネル認証を、Bearer・socket_id つきで 1 回送る。
func test_connection_established_starts_channel_auth() -> void:
	_start()
	_receive(_established_message("1.2"))
	assert_str(_client._socket_id).is_equal("1.2")
	assert_int(_auth_posts.size()).is_equal(1)
	assert_str(_auth_posts[0]["url"]).is_equal(AUTH_URL)
	assert_array(Array(_auth_posts[0]["headers"])).contains(["Authorization: Bearer tok"])
	var body: Dictionary = JSON.parse_string(_auth_posts[0]["body"])
	assert_str(body["socket_id"]).is_equal("1.2")
	assert_str(body["channel_name"]).is_equal("private-notification.p1")


## 前提: 認証の応答が成功（auth あり）。操作: _on_auth_completed。
## 期待: 偽の WebSocket へ pusher:subscribe（チャンネル名と auth）が 1 回送られる。
func test_auth_success_sends_subscribe_to_socket() -> void:
	_start()
	_receive(_established_message())
	var body := JSON.stringify({"auth": "key:sig"}).to_utf8_buffer()
	_client._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 200, body, "private-notification.p1")
	assert_int(_sockets[0].sent.size()).is_equal(1)
	var sent: Dictionary = JSON.parse_string(_sockets[0].sent[0])
	assert_str(sent["event"]).is_equal("pusher:subscribe")
	assert_str(sent["data"]["channel"]).is_equal("private-notification.p1")
	assert_str(sent["data"]["auth"]).is_equal("key:sig")


## 前提: 接続が確立した後、サーバーに切られる（STATE_CLOSED）。操作: _process。
## 期待: 試行 1 回目の再接続待ちに入り（_ws・socket_id は空）、3 秒経つまで繋ぎ直さない。3 秒を超えると
## 新しい WebSocket を作って接続する。
func test_disconnect_waits_3_seconds_then_reconnects() -> void:
	_start()
	_receive(_established_message())
	_sockets[0].state = WebSocketPeer.STATE_CLOSED
	_client._process(0.1)
	assert_bool(_client._reconnect.waiting).is_true()
	assert_int(_client._reconnect.attempts).is_equal(1)
	assert_object(_client._ws).is_null()
	assert_str(_client._socket_id).is_empty()
	_client._process(2.8)  # 合計 2.9 秒。まだ待つ
	assert_int(_sockets.size()).is_equal(1)
	_client._process(0.3)  # 3.1 秒（残り 0.2 秒を超える）。繋ぎ直す
	assert_int(_sockets.size()).is_equal(2)
	assert_bool(_client._reconnect.waiting).is_false()
	assert_array(_sockets[1].connected_urls).is_equal([WS_URL])


## 前提: 接続が毎回失敗する（connect_to_url が OK 以外）。操作: start のあと、3 秒ずつ _process を進める。
## 期待: 最初の失敗を 1 回目として 5 回目まで待って再接続し、6 回目の失敗（start の 1 回 + 再接続 5 回の
## 接続）で停止する。接続の試行はちょうど 6 回で、停止後は時間が経っても接続しない。
func test_all_retries_fail_then_stops_after_max_attempts() -> void:
	_next_connect_result = ERR_CANT_CONNECT
	_start()
	for i in range(ReverbClient.MAX_RECONNECT_ATTEMPTS):
		assert_int(_client._reconnect.attempts).is_equal(i + 1)
		assert_bool(_client._reconnect.waiting).is_true()
		_client._process(ReverbClient.RECONNECT_DELAY_SEC)
	assert_int(_sockets.size()).is_equal(ReverbClient.MAX_RECONNECT_ATTEMPTS + 1)
	assert_bool(_client._reconnect.waiting).is_false()
	assert_object(_client._ws).is_null()
	_client._process(100.0)
	assert_int(_sockets.size()).is_equal(ReverbClient.MAX_RECONNECT_ATTEMPTS + 1)


## 前提: 2 回失敗して 3 回目の再接続で成功する。操作: 接続確立のメッセージを受ける。
## 期待: 試行回数が 0 に戻る。その後また切れると、回数は 1 から数え直す（5 回の枠が戻っている）。
func test_successful_connection_resets_attempts() -> void:
	_next_connect_result = ERR_CANT_CONNECT
	_start()  # 失敗 1
	_client._process(3.0)  # 再接続も失敗 2
	assert_int(_client._reconnect.attempts).is_equal(2)
	_next_connect_result = OK
	_client._process(3.0)  # 3 回目は成功
	_receive(_established_message())
	assert_int(_client._reconnect.attempts).is_equal(0)
	_sockets.back().state = WebSocketPeer.STATE_CLOSED
	_client._process(0.1)
	assert_int(_client._reconnect.attempts).is_equal(1)


## 前提: 切断で再接続待ち。操作: stop のあと時間を進める。期待: 再接続しない（WebSocket を作らない）。
func test_stop_during_reconnect_wait_prevents_reconnect() -> void:
	_start()
	_sockets[0].state = WebSocketPeer.STATE_CLOSED
	_client._process(0.1)
	assert_bool(_client._reconnect.waiting).is_true()
	_client.stop()
	_client._process(100.0)
	assert_int(_sockets.size()).is_equal(1)


## 前提: 接続中。操作: stop。期待: 偽の WebSocket を close し、その後に状態が変わっても再接続しない。
func test_stop_closes_socket_and_does_not_reconnect() -> void:
	_start()
	_receive(_established_message())
	var socket: FakeReverbSocket = _sockets[0]
	_client.stop()
	assert_bool(socket.closed).is_true()
	socket.state = WebSocketPeer.STATE_CLOSED
	_client._process(100.0)
	assert_int(_sockets.size()).is_equal(1)
	assert_bool(_client._reconnect.waiting).is_false()


## 前提: 接続中。操作: notification.created と guild.notification を受信する。
## 期待: それぞれ個人宛・ギルド宛のシグナルが title・body・type つきで 1 回ずつ出る（互いに混ざらない）。
func test_received_notifications_emit_signals() -> void:
	_start()
	_receive(
		{
			"event": "notification.created",
			"data": JSON.stringify({"title": "t1", "body": "b1", "type": "x"})
		}
	)
	_receive(
		{
			"event": "guild.notification",
			"data": JSON.stringify({"title": "t2", "body": "b2", "type": "y"})
		}
	)
	assert_array(_personal).is_equal([["t1", "b1", "x"]])
	assert_array(_guild).is_equal([["t2", "b2", "y"]])


## 前提: 同じフレームに、JSON でないメッセージのあと通知が届く。操作: _process。
## 期待: パース失敗は読み飛ばし、続く通知は処理する（接続は切らない）。
func test_unparsable_message_is_skipped_and_processing_continues() -> void:
	_start()
	var socket: FakeReverbSocket = _sockets[0]
	socket.state = WebSocketPeer.STATE_OPEN
	socket.inbox.append("not json")
	socket.inbox.append(
		JSON.stringify(
			{
				"event": "notification.created",
				"data": JSON.stringify({"title": "t", "body": "b", "type": "x"})
			}
		)
	)
	_client._process(0.1)
	assert_array(_personal).is_equal([["t", "b", "x"]])
	assert_bool(_client._reconnect.waiting).is_false()
	assert_object(_client._ws).is_not_null()


## 前提: 接続中で ping が来ない。操作: _process で 35 秒に満たない間は進め、その後 35 秒に達する。
## 期待: 満たない間は繋いだまま。達したら切断として扱い、再接続待ち（試行 1 回目）に入る。
func test_ping_timeout_triggers_reconnect() -> void:
	_start()
	_sockets[0].state = WebSocketPeer.STATE_OPEN
	_client._process(ReverbClient.PING_TIMEOUT_SEC - 1.0)
	assert_bool(_client._reconnect.waiting).is_false()
	_client._process(1.0)
	assert_bool(_client._reconnect.waiting).is_true()
	assert_int(_client._reconnect.attempts).is_equal(1)
	assert_object(_client._ws).is_null()


## 前提: 接続確立済み（socket_id・トークンあり）。操作: subscribe_guild。
## 期待: 認証の POST が auth_post_sender を通り、presence-guild.<ID> のチャンネル名で 1 回送られる
## （実ネットワークへは出ない）。
func test_subscribe_guild_posts_through_auth_post_sender() -> void:
	_start()
	_receive(_established_message("1.2"))
	_auth_posts.clear()  # 接続確立時の private チャンネル認証は除く
	_client.subscribe_guild(7)
	assert_int(_auth_posts.size()).is_equal(1)
	assert_str(_auth_posts[0]["url"]).is_equal(AUTH_URL)
	var body: Dictionary = JSON.parse_string(_auth_posts[0]["body"])
	assert_str(body["channel_name"]).is_equal("presence-guild.7")


## 前提: 製品相当（allow_insecure が偽）で、接続先が ws://。操作: start のあと時間を進める。
## 期待: WebSocket を作らず（socket_factory が呼ばれない）、再接続の待機にも入らず、後から進めても接続しない。
## （reverb_client_transport_test.gd は _ws が null かだけを見る。ここは偽物の生成回数で直接確かめる）
func test_release_ws_endpoint_never_creates_socket() -> void:
	_client.allow_insecure = false
	_start()
	assert_int(_sockets.size()).is_equal(0)
	assert_bool(_client._reconnect.waiting).is_false()
	_client._process(100.0)
	assert_int(_sockets.size()).is_equal(0)


## 前提: 接続中。操作: pusher:ping を受信する。期待: pusher:pong を send_text で 1 回返す。
func test_ping_is_answered_with_pong() -> void:
	_start()
	_receive({"event": "pusher:ping", "data": {}})
	assert_int(_sockets[0].sent.size()).is_equal(1)
	var sent: Dictionary = JSON.parse_string(_sockets[0].sent[0])
	assert_str(sent["event"]).is_equal("pusher:pong")
