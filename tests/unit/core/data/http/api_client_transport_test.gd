## ApiClient の送信前の検査（TransportPolicy。release-transport-security 設計 2-1・3-3）のテスト。
##
## FakeApiClient は _send_http ごと差し替えるので検査を通らない。ここでは _send_http の本物を通し、
## 実送信（_transmit）だけを差し替える。allow_insecure を注入して、製品相当・debug 相当を作る。
extends GdUnitTestSuite

var _client: TransmitSpyClient


## _transmit（実送信）を記録に置き換える。検査は本物の _send_http が行う。
class TransmitSpyClient:
	extends ApiClient
	var transmitted: Array[String] = []
	var next_response: Dictionary = {
		"result": HTTPRequest.RESULT_SUCCESS,
		"status": 200,
		"headers": PackedStringArray(),
		"body": "{}".to_utf8_buffer(),
	}

	func _transmit(
		_method: String, url: String, _headers: PackedStringArray, _body: String, _timeout: float
	) -> Dictionary:
		transmitted.append(url)
		return next_response


func before_test() -> void:
	OS.unset_environment(ApiConfig.ENV_API_BASE_URL)
	_client = auto_free(TransmitSpyClient.new())
	_client.configure(
		FakeApiClient.FakeAuth.new("tok", "refresh"), FakeApiClient.FakeMasterHash.new("")
	)


func after_test() -> void:
	OS.unset_environment(ApiConfig.ENV_API_BASE_URL)


## 前提: 製品相当で API のベース URL が http。期待: request は送らず Kind.LOCAL・文言つき。URL は文言に入らない。
func test_release_http_request_is_not_sent() -> void:
	_client.allow_insecure = false
	OS.set_environment(ApiConfig.ENV_API_BASE_URL, "http://api.example.com/api")
	var result := await _client.request("GET", "/x")
	assert_bool(result.ok).is_false()
	assert_int(result.kind).is_equal(AppError.Kind.LOCAL)
	var expected_message := TranslationServer.translate("error.insecure_transport")
	assert_str(result.message).is_equal(expected_message)
	assert_bool("example.com" in result.message).is_false()
	assert_array(_client.transmitted).is_empty()
	# ErrorView の経路: AppError の message がそのまま渡る
	assert_str(result.to_app_error().message).is_equal(expected_message)


## 前提: 製品相当で https。期待: 従来どおり送る。
func test_release_https_request_is_sent() -> void:
	_client.allow_insecure = false
	OS.set_environment(ApiConfig.ENV_API_BASE_URL, "https://api.example.com/api")
	var result := await _client.request("GET", "/x")
	assert_bool(result.ok).is_true()
	assert_array(_client.transmitted).contains_exactly(["https://api.example.com/api/x"])


## 前提: debug 相当（allow_insecure = true）で http。期待: 送る（従来どおり）。
func test_debug_http_request_is_sent() -> void:
	_client.allow_insecure = true
	OS.set_environment(ApiConfig.ENV_API_BASE_URL, "http://localhost:8090/api")
	var result := await _client.request("GET", "/x")
	assert_bool(result.ok).is_true()
	assert_array(_client.transmitted).contains_exactly(["http://localhost:8090/api/x"])


## 前提: 製品相当で http。操作: _refresh（再認証）。期待: 送らず LOCAL。通信していないのでセッションは破棄しない。
func test_release_http_refresh_is_not_sent_and_keeps_session() -> void:
	_client.allow_insecure = false
	OS.set_environment(ApiConfig.ENV_API_BASE_URL, "http://api.example.com/api")
	var expired := [0]
	_client.session_expired.connect(func() -> void: expired[0] += 1)
	var failure := await _client._refresh()
	assert_object(failure).is_not_null()
	assert_int(failure.kind).is_equal(AppError.Kind.LOCAL)
	assert_int(expired[0]).is_equal(0)
	assert_array(_client.transmitted).is_empty()


## 前提: 製品相当。操作: download に http / https の絶対 URL。期待: http は送らず LOCAL、https は送る。
func test_release_download_http_is_not_sent() -> void:
	_client.allow_insecure = false
	var rejected := await _client.download("http://cdn.example.com/f.sqlite")
	assert_bool(rejected.ok).is_false()
	assert_int(rejected.kind).is_equal(AppError.Kind.LOCAL)
	assert_array(_client.transmitted).is_empty()
	var sent := await _client.download("https://cdn.example.com/f.sqlite")
	assert_bool(sent.ok).is_true()
	assert_array(_client.transmitted).contains_exactly(["https://cdn.example.com/f.sqlite"])


## 前提: 製品相当。操作: DocumentUrl.resolve が返した http:// の絶対 URL（規約・お知らせ）を download。
## 期待: 拒否（LOCAL）。
func test_release_download_of_resolved_http_document_url_is_rejected() -> void:
	_client.allow_insecure = false
	var url := DocumentUrl.resolve("http://cdn.example.com/terms.html", "https://api.example.com")
	var result := await _client.download(url)
	assert_int(result.kind).is_equal(AppError.Kind.LOCAL)
	assert_array(_client.transmitted).is_empty()


## 前提: debug 相当。操作: download に http。期待: 送る。
func test_debug_download_http_is_sent() -> void:
	_client.allow_insecure = true
	var result := await _client.download("http://localhost:8091/f.sqlite")
	assert_bool(result.ok).is_true()
	assert_array(_client.transmitted).contains_exactly(["http://localhost:8091/f.sqlite"])
