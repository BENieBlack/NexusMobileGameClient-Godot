## ReverbClient の再接続・チャンネル認証の応答・ギルド購読のテスト（reverb_client_test.gd の続き）。
##
## WebSocket・HTTP の送信は行わない。送信の手前までの分岐（回数・待機・解放・購読へ進むか）を確かめる。
## 接続・再接続の実動作は単体テストでは確かめられない（docs/DEVICE_CHECKS.md の C8・N2 で確認する）。
extends GdUnitTestSuite

var _client: ReverbClient


## _subscribe_channel（WebSocket への送信）を記録に置き換える物。チャンネル認証の分岐だけを見る。
class SpyClient:
	extends ReverbClient
	var subscribed: Array = []

	func _subscribe_channel(channel_name: String, auth_str: String) -> void:
		subscribed.append([channel_name, auth_str])


func before_test() -> void:
	_client = auto_free(ReverbClient.new())
	add_child(_client)


## 前提: 切断が続く。操作: _handle_disconnect を繰り返す。
## 期待: 試行回数が 1 ずつ進み、3 秒の待機に入る（_reconnect.waiting）。5 回目まで再接続し、
## 6 回目は「最大再接続回数」で止まる（回数・待機は変わらない）。
func test_handle_disconnect_retries_up_to_max_then_stops() -> void:
	for i in range(ReverbClient.MAX_RECONNECT_ATTEMPTS):
		_client._reconnect.waiting = false
		_client._handle_disconnect()
		assert_int(_client._reconnect.attempts).is_equal(i + 1)
		assert_bool(_client._reconnect.waiting).is_true()
		assert_float(_client._reconnect.timer).is_equal(ReverbClient.RECONNECT_DELAY_SEC)
	_client._reconnect.waiting = false
	_client._reconnect.timer = 0.0
	_client._handle_disconnect()
	assert_int(_client._reconnect.attempts).is_equal(ReverbClient.MAX_RECONNECT_ATTEMPTS)
	assert_bool(_client._reconnect.waiting).is_false()
	assert_object(_client._ws).is_null()


## 前提: 切断で _ws・socket_id・購読済みが残っている。期待: _handle_disconnect が空に戻す。
func test_handle_disconnect_clears_connection_state() -> void:
	_client._ws = ReverbSocket.new()
	_client._socket_id = "1.2"
	_client._is_subscribed = true
	_client._handle_disconnect()
	assert_object(_client._ws).is_null()
	assert_str(_client._socket_id).is_empty()
	assert_bool(_client._is_subscribed).is_false()


## 前提: 再接続待機中。操作: _process で待機秒数を進める。
## 期待: 待機が残る間は再接続せず、0 になったら待機を終える（_do_connect は endpoint が無いのでここでは
## 呼ばせない: 残り秒が正のときだけ確かめる）。
func test_process_waits_while_reconnect_timer_remains() -> void:
	_client._reconnect.waiting = true
	_client._reconnect.timer = 3.0
	_client._process(1.0)
	assert_bool(_client._reconnect.waiting).is_true()
	assert_float(_client._reconnect.timer).is_equal(2.0)


func _with_auth_http() -> HTTPRequest:
	var http := HTTPRequest.new()
	_client.add_child(http)
	_client._auth.personal_http = http
	return http


## 前提: 認証の応答が code 200 以外・通信失敗。期待: subscribe に進まず、一時 HTTPRequest を解放する。
func test_auth_completed_failure_does_not_subscribe_and_frees_http() -> void:
	var spy: SpyClient = auto_free(SpyClient.new())
	add_child(spy)
	var http := HTTPRequest.new()
	spy.add_child(http)
	spy._auth.personal_http = http
	spy._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 403, "{}".to_utf8_buffer(), "c")
	assert_array(spy.subscribed).is_empty()
	assert_object(spy._auth.personal_http).is_null()
	assert_bool(http.is_queued_for_deletion()).is_true()
	spy._on_auth_completed(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray(), "c")
	assert_array(spy.subscribed).is_empty()


## 前提: 応答が JSON として不正・auth が空文字。期待: どちらも subscribe に進まない。
func test_auth_completed_invalid_json_or_empty_auth_does_not_subscribe() -> void:
	var spy: SpyClient = auto_free(SpyClient.new())
	add_child(spy)
	spy._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 200, "not json".to_utf8_buffer(), "c")
	spy._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 200, '{"auth": ""}'.to_utf8_buffer(), "c")
	spy._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 200, "{}".to_utf8_buffer(), "c")
	assert_array(spy.subscribed).is_empty()


## 前提: code 200 で auth を含む応答。期待: そのチャンネル名と auth で subscribe に進み、一時 HTTPRequest を解放する。
func test_auth_completed_success_subscribes_and_frees_http() -> void:
	var spy: SpyClient = auto_free(SpyClient.new())
	add_child(spy)
	var http := HTTPRequest.new()
	spy.add_child(http)
	spy._auth.personal_http = http
	var body := JSON.stringify({"auth": "key:sig"}).to_utf8_buffer()
	spy._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 200, body, "private-notification.p1")
	assert_array(spy.subscribed).is_equal([["private-notification.p1", "key:sig"]])
	assert_object(spy._auth.personal_http).is_null()
	assert_bool(http.is_queued_for_deletion()).is_true()


## 前提: socket_id かトークンが無い・WebSocket が未接続。操作: subscribe_guild・unsubscribe_guild。
## 期待: どちらも何もしない（HTTPRequest を作らない・送信しない。エラーにもならない）。
func test_guild_subscribe_and_unsubscribe_do_nothing_when_not_ready() -> void:
	var children_before := _client.get_child_count()
	_client.subscribe_guild(1)
	_client._socket_id = "1.2"
	_client.subscribe_guild(1)  # トークンが無い
	_client.unsubscribe_guild(1)  # _ws が無い
	_client._ws = ReverbSocket.new()
	_client.unsubscribe_guild(1)  # 接続前（STATE_OPEN でない）
	assert_int(_client.get_child_count()).is_equal(children_before)


## 前提: ギルドの認証の応答（code が 200 以外・JSON 不正・auth が空）。期待: 購読に進まず、一時 HTTPRequest を解放する。
func test_guild_auth_failures_free_http_without_subscribing() -> void:
	var spy: SpyClient = auto_free(SpyClient.new())
	add_child(spy)
	for case: Array in [
		[HTTPRequest.RESULT_SUCCESS, 500, "{}"],
		[HTTPRequest.RESULT_SUCCESS, 200, "not json"],
		[HTTPRequest.RESULT_SUCCESS, 200, '{"auth": ""}'],
	]:
		var http := HTTPRequest.new()
		spy.add_child(http)
		spy._on_guild_auth_completed(case[0], case[1], case[2].to_utf8_buffer(), "g", http)
		assert_bool(http.is_queued_for_deletion()).is_true()
	assert_array(spy.subscribed).is_empty()


## 前提: 認証の応答の auth が null（{"auth": null}）。期待: 元（型なし var）と同じく「空文字ではない」と
## 見なして subscribe の呼び出しまで進む（auth_str を String 型にすると、ここで型エラーになってしまう）。
## 元と同じ動きの確認なので、subscribe の側は型を見ずに記録する物に置き換える。
func test_auth_completed_null_auth_proceeds_like_original() -> void:
	var spy: NullTolerantSpy = auto_free(NullTolerantSpy.new())
	add_child(spy)
	spy._on_auth_completed(HTTPRequest.RESULT_SUCCESS, 200, '{"auth": null}'.to_utf8_buffer(), "c")
	assert_int(spy.calls).is_equal(1)


## subscribe の呼び出し回数だけ数える物（引数の型は見ない。null の auth が届いても止まらない）。
class NullTolerantSpy:
	extends ReverbClient
	var calls: int = 0

	@warning_ignore("native_method_override")
	func _subscribe_channel(_channel_name, _auth_str) -> void:
		calls += 1
