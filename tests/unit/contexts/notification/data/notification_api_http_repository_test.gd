## NotificationApiHttpRepository の単体テスト。偽の通信で、URL・本文・冪等キーの有無・失敗の AppError 化を確かめる
## （client_design.md 4-1・8-1）。冪等キーの値は出力に出さず、有無と、渡した値の一致だけを比べる。
extends GdUnitTestSuite

const KEY_HEADER := "X-Unique-Request-Identifier"

var _client: FakeApiClient
var _repository: NotificationApiHttpRepository


func before_test() -> void:
	_client = auto_free(FakeApiClient.new())
	_client.configure(FakeApiClient.FakeAuth.new("tok", "ref"), null)
	_repository = NotificationApiHttpRepository.new(_client)


func _body(call: Dictionary) -> Dictionary:
	return JSON.parse_string(call["body"])


func _key(call: Dictionary) -> String:
	return FakeApiClient.header_value(call["headers"], KEY_HEADER)


## 前提: 200（1 件・未読 1）。期待: POST /notification/list・本文 {}・冪等キー無し・Authorization あり。
func test_list_request_has_empty_body_and_no_idempotency_key() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(
			200, {"notification_list": [{"trx_notification_id": 1}], "unread_count": 1}
		)
	var result := await _repository.list(false)

	assert_bool(result.ok).is_true()
	assert_int(result.items.size()).is_equal(1)
	assert_int(result.unread_count).is_equal(1)
	var call: Dictionary = _client.calls[0]
	assert_str(call["method"]).is_equal("POST")
	assert_str(call["url"]).ends_with("/notification/list")
	assert_dict(_body(call)).is_empty()
	assert_str(_key(call)).is_empty()
	assert_str(FakeApiClient.header_value(call["headers"], "Authorization")).is_equal("Bearer tok")


## 前提: only_unread が真。期待: 本文は {"only_unread": true}・冪等キー無し。
func test_list_only_unread_body() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(200, {"notification_list": [], "unread_count": 0})
	await _repository.list(true)

	var call: Dictionary = _client.calls[0]
	assert_bool(_body(call)["only_unread"]).is_true()
	assert_int(_body(call).size()).is_equal(1)
	assert_str(_key(call)).is_empty()


## 前提: 200。期待: POST /notification/read・本文は ID だけ・冪等キーは渡した値・unread_count を返す。
func test_read_request_and_response() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {"unread_count": 3})
	var result := await _repository.read(42, "key-abc")

	assert_bool(result.ok).is_true()
	assert_int(result.unread_count).is_equal(3)
	var call: Dictionary = _client.calls[0]
	assert_str(call["url"]).ends_with("/notification/read")
	assert_int(int(_body(call)["trx_notification_id"])).is_equal(42)
	assert_int(_body(call).size()).is_equal(1)
	assert_bool(_key(call) == "key-abc").is_true()


## 前提: 200。期待: POST /notification/read_all・本文 {}・冪等キーは渡した値。
func test_read_all_request_and_response() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {"unread_count": 0})
	var result := await _repository.read_all("key-xyz")

	assert_bool(result.ok).is_true()
	assert_int(result.unread_count).is_equal(0)
	var call: Dictionary = _client.calls[0]
	assert_str(call["url"]).ends_with("/notification/read_all")
	assert_dict(_body(call)).is_empty()
	assert_bool(_key(call) == "key-xyz").is_true()


## 前提: 200 だが unread_count が無い。期待: 成功のまま -1（分からない）。
func test_read_without_unread_count_is_success_with_unknown() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {})
	var result := await _repository.read(1, "k")
	assert_bool(result.ok).is_true()
	assert_int(result.unread_count).is_equal(-1)


## 前提: 通信失敗・500。期待: 3 つとも失敗の結果で、AppError の kind が保たれる。
func test_failures_become_app_errors() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.network_error()
	var list := await _repository.list(false)
	assert_bool(list.ok).is_false()
	assert_int(list.error.kind).is_equal(AppError.Kind.NETWORK)
	assert_array(list.items).is_empty()
	var read := await _repository.read(1, "k")
	assert_int(read.error.kind).is_equal(AppError.Kind.NETWORK)
	var read_all := await _repository.read_all("k")
	assert_int(read_all.error.kind).is_equal(AppError.Kind.NETWORK)

	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(500, {})
	var server := await _repository.list(false)
	assert_int(server.error.kind).is_equal(AppError.Kind.SERVER_ERROR)
