## GachaApiRepository の単体テスト。偽の通信で、冪等キーつきの送信・本文・失敗の変換を確かめる。
extends GdUnitTestSuite

const KEY_HEADER := "X-Unique-Request-Identifier"

var _client: FakeApiClient
var _repository: GachaApiRepository


func before_test() -> void:
	_client = auto_free(FakeApiClient.new())
	_client.configure(FakeApiClient.FakeAuth.new("tok", "ref"), null)
	_repository = GachaApiRepository.new(_client)


func _ok_body() -> Dictionary:
	return {
		"prize_list":
		[{"content_type": "item", "content_mst_id": "potion", "amount": 1, "rarity": 1}],
		"trx_gacha": {"mst_gacha_id": "g1", "current_step": 1},
	}


## 前提: 200 の応答。操作: draw("g1", 10, "cand-1", "key-1")。
## 期待: POST /gacha/draw に冪等キーと Authorization が付き、本文に mst_gacha_id・draw_count・
## selected_candidate_id が入り、応答が取り込まれる。
func test_sends_idempotency_key_and_body() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, _ok_body())
	var result := await _repository.draw("g1", 10, "cand-1", "key-1")

	assert_bool(result.ok).is_true()
	assert_int(result.prizes.size()).is_equal(1)
	var call: Dictionary = _client.calls[0]
	assert_str(call["method"]).is_equal("POST")
	assert_str(call["url"]).ends_with("/gacha/draw")
	assert_str(FakeApiClient.header_value(call["headers"], KEY_HEADER)).is_equal("key-1")
	assert_str(FakeApiClient.header_value(call["headers"], "Authorization")).is_equal("Bearer tok")
	var body: Dictionary = JSON.parse_string(call["body"])
	assert_str(body["mst_gacha_id"]).is_equal("g1")
	assert_int(int(body["draw_count"])).is_equal(10)
	assert_str(body["selected_candidate_id"]).is_equal("cand-1")


## 前提: 候補を選んでいない（空文字）。操作: draw。期待: 本文に selected_candidate_id のキーを入れない（null も送らない）。冪等キーは付く。
func test_omits_candidate_key_when_empty() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, _ok_body())
	await _repository.draw("g1", 1, "", "key-2")
	var call: Dictionary = _client.calls[0]
	var body: Dictionary = JSON.parse_string(call["body"])
	assert_bool(body.has("selected_candidate_id")).is_false()
	assert_int(int(body["draw_count"])).is_equal(1)
	assert_str(FakeApiClient.header_value(call["headers"], KEY_HEADER)).is_equal("key-2")


## 前提: 409・299（19004）・通信断。操作: draw。
## 期待: CONFLICT・BUSINESS（error_code 19004）・NETWORK の AppError で返る（成功にならない）。
func test_failures_are_returned_as_errors() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(409, {"error_code": 40900})
	assert_int((await _repository.draw("g", 1, "", "k")).error.kind).is_equal(
		AppError.Kind.CONFLICT
	)

	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(299, {"error_code": 19004, "message": "m"})
	var business := await _repository.draw("g", 1, "", "k")
	assert_int(business.error.kind).is_equal(AppError.Kind.BUSINESS)
	assert_int(business.error.error_code).is_equal(19004)

	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.network_error()
	var network := await _repository.draw("g", 1, "", "k")
	assert_bool(network.ok).is_false()
	assert_int(network.error.kind).is_equal(AppError.Kind.NETWORK)
