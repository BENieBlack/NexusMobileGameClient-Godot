## ReverbClient の再開のテスト（reverb_client_resume_test.gd・reverb_client_subscribe_failed_test.gd）の共通部品。
##
## 偽の WebSocket・認証 POST を差し込んだ ReverbClient と、復帰・接続確立・再試行切れの再現の補助。
## （GdUnit4 の 1 ファイルの public メソッド数の上限に収めるため、テストを 2 ファイルに分けて共有する）
class_name ReverbResumeSuite
extends GdUnitTestSuite

const WS_URL := "ws://reverb.test:6001/app/k"
const AUTH_URL := "http://api.test/broadcasting/auth"
const CHANNEL := "private-notification.p1"

var _client: ReverbClient
var _sockets: Array[FakeReverbSocket] = []
var _auth_posts: Array[Dictionary] = []
var _resumed_count: int = 0
var _next_connect_result: int = OK


func before_test() -> void:
	_sockets = []
	_auth_posts = []
	_resumed_count = 0
	_next_connect_result = OK
	_client = auto_free(ReverbClient.new())
	add_child(_client)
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
	_client.resumed.connect(func() -> void: _resumed_count += 1)


func _start() -> void:
	_client.start("p1", "tok", ReverbEndpoint.new(WS_URL, AUTH_URL))


func _resume() -> void:
	_client._notification(Node.NOTIFICATION_APPLICATION_RESUMED)


## 直近の偽物を接続済みにして pusher:connection_established を受け、チャンネル認証を送らせる
func _establish() -> void:
	var socket: FakeReverbSocket = _sockets.back()
	socket.state = WebSocketPeer.STATE_OPEN
	socket.inbox.append(
		JSON.stringify(
			{"event": "pusher:connection_established", "data": JSON.stringify({"socket_id": "1.2"})}
		)
	)
	_client._process(0.1)


## 接続が毎回失敗する状態で start し、再試行 5 回を使い切って RETRY_EXHAUSTED にする
func _exhaust() -> void:
	_next_connect_result = ERR_CANT_CONNECT
	_start()
	for i in range(ReverbClient.MAX_RECONNECT_ATTEMPTS):
		_client._process(ReverbClient.RECONNECT_DELAY_SEC)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.RETRY_EXHAUSTED)


## 接続して、チャンネル認証が失敗した状態（SUBSCRIBE_FAILED。WebSocket は OPEN のまま）にする
func _make_subscribe_failed(code: int = 401) -> void:
	_start()
	_establish()
	_client._on_auth_completed(HTTPRequest.RESULT_SUCCESS, code, "{}".to_utf8_buffer(), CHANNEL)
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.SUBSCRIBE_FAILED)
