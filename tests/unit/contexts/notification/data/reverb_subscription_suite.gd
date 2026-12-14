## ReverbChannelSubscription の単体テスト（reverb_channel_subscription_auth_test.gd・
## reverb_channel_subscription_guild_test.gd）の共通部品。
##
## host は SpyClient（ReverbClient を継承し、_subscribe_channel だけを記録に置き換えた物）。
## ReverbChannelSubscription は _subscribe_channel を host 経由で呼ぶので、置き換えが効き、
## 「購読へ進んだか」を WebSocket なしで見られる。認証の POST は auth_post_sender で記録するだけで、
## 実ネットワークへは出ない。subscription は host が持つ実物（_client._subscription）を使う。
## （GdUnit4 の 1 ファイルの public メソッド数の上限に収めるため、テストを 2 ファイルに分けて共有する）
class_name ReverbSubscriptionSuite
extends GdUnitTestSuite

const WS_URL := "wss://reverb.test/app/k"
const AUTH_URL := "https://api.test/broadcasting/auth"
const OK_BODY := '{"auth": "key:sig"}'

var _client: SpyClient
var _sub: ReverbChannelSubscription
var _posts: Array[Dictionary] = []


## _subscribe_channel（WebSocket への送信）を記録に置き換える物
class SpyClient:
	extends ReverbClient
	var subscribed: Array = []

	func _subscribe_channel(channel_name: String, auth_str: String) -> void:
		subscribed.append([channel_name, auth_str])


## 前提: 送れる状態（user_id・socket_id・トークン・https の認証 URL）の host。WebSocket は無い（_ws は null）。
## 個々のテストが、必要な項目だけ空にして分岐へ入る。
func before_test() -> void:
	_posts = []
	_client = auto_free(SpyClient.new())
	add_child(_client)
	_client._user_id = "p1"
	_client._socket_id = "1.2"
	_client._access_token = "tok"
	_client._endpoint = ReverbEndpoint.new(WS_URL, AUTH_URL)
	_client.auth_post_sender = func(
		_http: HTTPRequest, url: String, headers: PackedStringArray, body: String
	) -> int:
		_posts.append({"url": url, "headers": headers, "body": body})
		return OK
	_client._reconnect.halt_reason = ReverbReconnect.HaltReason.NONE
	_sub = _client._subscription


## 偽の WebSocket を host に差す（OPEN 済み）
func _attach_socket(state: int = WebSocketPeer.STATE_OPEN) -> FakeReverbSocket:
	var socket := FakeReverbSocket.new()
	socket.state = state
	_client._ws = socket
	return socket


## 認証の失敗の種類。[result, code, body] の配列。通信失敗・非 200 は、本文が有効な auth でも失敗にすること
## （本文の検査に頼らず、result・code の時点で止めること）も固定するため、auth ありの本文の組も含める
func _failure_cases() -> Array:
	return [
		[HTTPRequest.RESULT_CANT_CONNECT, 0, ""],
		[HTTPRequest.RESULT_CANT_CONNECT, 0, OK_BODY],
		# result だけが失敗で code は 200（本体の条件が code の確認だけになっても見逃さない）
		[HTTPRequest.RESULT_CANT_CONNECT, 200, OK_BODY],
		[HTTPRequest.RESULT_SUCCESS, 401, "{}"],
		[HTTPRequest.RESULT_SUCCESS, 401, OK_BODY],
		[HTTPRequest.RESULT_SUCCESS, 200, "not json"],
		[HTTPRequest.RESULT_SUCCESS, 200, '{"auth": ""}'],
	]
