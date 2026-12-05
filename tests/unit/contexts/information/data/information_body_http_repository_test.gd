## InformationBodyHttpRepository の単体テスト（偽の ApiClient.download）。
extends GdUnitTestSuite

var _client: FakeApiClient
var _repository: InformationBodyHttpRepository


func before_test() -> void:
	_client = auto_free(FakeApiClient.new())
	_repository = InformationBodyHttpRepository.new(_client)


## 前提: 相対パスの url。期待: origin に付けて GET し、本文を UTF-8 の文字列で返す。認証ヘッダーは付かない。
func test_relative_url_is_resolved_and_decoded() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, "<p>お知らせ</p>")
	var result := await _repository.fetch_body("/information/1.html")

	assert_bool(result.ok).is_true()
	assert_str(result.html).is_equal("<p>お知らせ</p>")
	var call: Dictionary = _client.calls[0]
	assert_str(call["method"]).is_equal("GET")
	assert_str(call["url"]).is_equal(ApiConfig.api_origin() + "/information/1.html")
	assert_str(FakeApiClient.header_value(call["headers"], "Authorization")).is_empty()


## 前提: 絶対 URL。期待: そのまま取得に行く。
func test_absolute_url_is_used_as_is() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, "<p>x</p>")
	await _repository.fetch_body("https://cdn.example.test/a.html")
	assert_str(_client.calls[0]["url"]).is_equal("https://cdn.example.test/a.html")


## 前提: 空・不正な url。期待: 通信せず LOCAL の失敗。
func test_invalid_url_fails_without_request() -> void:
	for bad in ["", "  ", "no-slash.html", "//evil.example/a.html", "javascript:x"]:
		var result := await _repository.fetch_body(bad)
		assert_bool(result.ok).is_false()
		assert_int(result.error.kind).is_equal(AppError.Kind.LOCAL)
	assert_int(_client.calls.size()).is_equal(0)


## 前提: 通信断・HTTP 200 以外・空白だけの本文。期待: NETWORK・SERVER_ERROR・PARSE。
func test_failures_are_classified() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.network_error()
	var network := await _repository.fetch_body("/a.html")
	assert_int(network.error.kind).is_equal(AppError.Kind.NETWORK)

	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(404, "not found")
	var missing := await _repository.fetch_body("/a.html")
	assert_int(missing.error.kind).is_equal(AppError.Kind.SERVER_ERROR)

	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, " \n ")
	var empty := await _repository.fetch_body("/a.html")
	assert_int(empty.error.kind).is_equal(AppError.Kind.PARSE)
