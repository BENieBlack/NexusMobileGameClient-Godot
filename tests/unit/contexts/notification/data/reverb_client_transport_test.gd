## ReverbClient の通信の安全（TransportPolicy。release-transport-security 設計 2-1・3-3）のテスト。
##
## 出口 3 点: WebSocket の接続前（_do_connect）、チャンネル認証の 2 送信点（_authenticate_channel と
## subscribe_guild。_build_auth_request に検査を寄せてある）。実際の WebSocket・HTTP の送信はしない
## （拒否側は「作られない」ことを、許可側は _build_auth_request の中身と判定の真偽を確かめる）。
extends GdUnitTestSuite

const WS_SECURE := "wss://reverb.test:443/app/k"
const WS_PLAIN := "ws://reverb.test:6001/app/k"
const AUTH_SECURE := "https://api.test/broadcasting/auth"
const AUTH_PLAIN := "http://api.test/broadcasting/auth"

var _client: ReverbClient


func before_test() -> void:
	_client = auto_free(ReverbClient.new())
	add_child(_client)
	_client._access_token = "tok"
	_client._user_id = "p1"
	_client._socket_id = "1.2"


func _endpoint(ws: String, auth: String) -> void:
	_client._endpoint = ReverbEndpoint.new(ws, auth)


## 前提: 製品相当で ws。操作: _do_connect。期待: WebSocket を作らず、再接続もしない。
func test_release_ws_does_not_connect() -> void:
	_client.allow_insecure = false
	_endpoint(WS_PLAIN, AUTH_SECURE)
	_client._do_connect()
	assert_object(_client._ws).is_null()
	assert_bool(_client._reconnect.waiting).is_false()
	assert_int(_client._reconnect.halt_reason).is_equal(
		ReverbReconnect.HaltReason.TRANSPORT_REFUSED
	)


## 前提: reverb_scheme が不正値（解決後は ws）。期待: 製品は接続しない。
func test_release_invalid_scheme_resolved_to_ws_does_not_connect() -> void:
	_client.allow_insecure = false
	OS.set_environment(ApiConfig.ENV_REVERB_SCHEME, "foo")
	_endpoint(ApiConfig.reverb_ws_url(), AUTH_SECURE)
	OS.unset_environment(ApiConfig.ENV_REVERB_SCHEME)
	_client._do_connect()
	assert_object(_client._ws).is_null()


## 前提: wss / https と、debug 相当の ws / http。期待: 判定が通る。
func test_secure_and_debug_pass_policy() -> void:
	_client.allow_insecure = false
	assert_bool(_client._passes_transport_policy(WS_SECURE)).is_true()
	assert_bool(_client._passes_transport_policy(AUTH_SECURE)).is_true()
	assert_bool(_client._passes_transport_policy(WS_PLAIN)).is_false()
	_client.allow_insecure = true
	assert_bool(_client._passes_transport_policy(WS_PLAIN)).is_true()
	assert_bool(_client._passes_transport_policy(AUTH_PLAIN)).is_true()


## 前提: 製品相当で認証 URL が http。期待: _build_auth_request は空（2 つの送信点とも送らない）。
func test_release_http_auth_request_is_empty() -> void:
	_client.allow_insecure = false
	_endpoint(WS_SECURE, AUTH_PLAIN)
	assert_dict(_client._build_auth_request("private-notification.p1")).is_empty()


## 前提: 製品相当で認証 URL が http。操作: 通常の認証 _authenticate_channel。
## 期待: HTTPRequest を作らない（_auth.personal_http が null・子ノードが増えない）。
func test_release_http_authenticate_channel_does_not_send() -> void:
	_client.allow_insecure = false
	_endpoint(WS_SECURE, AUTH_PLAIN)
	var children_before := _client.get_child_count()
	_client._authenticate_channel()
	assert_object(_client._auth.personal_http).is_null()
	assert_int(_client.get_child_count()).is_equal(children_before)


## 前提: 製品相当で認証 URL が http。操作: ギルドの認証 subscribe_guild。期待: HTTPRequest を作らない。
func test_release_http_subscribe_guild_does_not_send() -> void:
	_client.allow_insecure = false
	_endpoint(WS_SECURE, AUTH_PLAIN)
	var children_before := _client.get_child_count()
	_client.subscribe_guild(7)
	assert_int(_client.get_child_count()).is_equal(children_before)


## 前提: 製品相当で https の認証 URL。期待: 認証の組み立てが従来どおり（url・Bearer・本文）。
func test_release_https_auth_request_is_built() -> void:
	_client.allow_insecure = false
	_endpoint(WS_SECURE, AUTH_SECURE)
	var request: Dictionary = _client._build_auth_request("presence-guild.7")
	assert_str(request["url"]).is_equal(AUTH_SECURE)
	assert_array(Array(request["headers"])).contains(["Authorization: Bearer tok"])


## 前提: debug 相当で http の認証 URL。期待: 従来どおり組み立てる（空ではない）。
func test_debug_http_auth_request_is_built() -> void:
	_client.allow_insecure = true
	_endpoint(WS_PLAIN, AUTH_PLAIN)
	var request: Dictionary = _client._build_auth_request("presence-guild.7")
	assert_str(request["url"]).is_equal(AUTH_PLAIN)
