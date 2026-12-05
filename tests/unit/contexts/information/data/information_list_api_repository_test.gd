## InformationListApiRepository の単体テスト。偽の通信で、URL・本文・冪等キーが無いこと・失敗の AppError 化を確かめる。
extends GdUnitTestSuite

const KEY_HEADER := "X-Unique-Request-Identifier"

var _client: FakeApiClient
var _repository: InformationListApiRepository


func before_test() -> void:
	_client = auto_free(FakeApiClient.new())
	_client.configure(FakeApiClient.FakeAuth.new("tok", "ref"), null)
	_repository = InformationListApiRepository.new(_client)


## 前提: 200 の応答（1 件）。期待: POST /information/list・本文 {}・冪等キーのヘッダー無し・Authorization あり。
func test_list_request_has_empty_body_and_no_idempotency_key() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(
			200, {"information_list": [{"sys_information_id": 1, "title": "a"}]}
		)
	var result := await _repository.fetch_list()

	assert_bool(result.ok).is_true()
	assert_int(result.items.size()).is_equal(1)
	var call: Dictionary = _client.calls[0]
	assert_str(call["method"]).is_equal("POST")
	assert_str(call["url"]).ends_with("/information/list")
	assert_dict(JSON.parse_string(call["body"])).is_empty()
	assert_str(FakeApiClient.header_value(call["headers"], KEY_HEADER)).is_empty()
	assert_str(FakeApiClient.header_value(call["headers"], "Authorization")).is_equal("Bearer tok")


## 前提: 通信失敗・503・500。期待: 失敗の結果で、AppError の kind が保たれる。items は空。
func test_failures_become_app_errors() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.network_error()
	var network := await _repository.fetch_list()
	assert_bool(network.ok).is_false()
	assert_int(network.error.kind).is_equal(AppError.Kind.NETWORK)
	assert_array(network.items).is_empty()

	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(500, {})
	var server := await _repository.fetch_list()
	assert_bool(server.ok).is_false()
	assert_int(server.error.kind).is_equal(AppError.Kind.SERVER_ERROR)


## 前提: 200 だが information_list が配列でない。期待: 取り直しとしては成功で、空。
func test_non_array_list_is_success_with_empty_items() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(200, {"information_list": "oops"})
	var result := await _repository.fetch_list()
	assert_bool(result.ok).is_true()
	assert_array(result.items).is_empty()
