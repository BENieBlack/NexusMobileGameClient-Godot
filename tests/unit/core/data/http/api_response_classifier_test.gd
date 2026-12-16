## ApiResponseClassifier の単体テスト（client_design.md 3-5）。状態なしの純関数なので、
## 応答の辞書を渡して ApiResult を見るだけ（ApiClient・通信は使わない）。
extends GdUnitTestSuite


func _response(status: int, body: Variant = {}) -> Dictionary:
	return FakeApiClient.response(status, body)


## 前提: 2xx の JSON 辞書。期待: 成功で data とヘッダーを持つ。
func test_success() -> void:
	var headers := PackedStringArray(["X-A: 1"])
	var result := ApiResponseClassifier.classify(
		FakeApiClient.response(200, {"a": 1}, headers), true
	)
	assert_bool(result.ok).is_true()
	assert_float(result.data["a"]).is_equal(1.0)
	assert_array(result.headers).contains(["X-A: 1"])


## 前提: 通信失敗（接続不可）。期待: NETWORK。
func test_network_failure() -> void:
	var result := ApiResponseClassifier.classify(FakeApiClient.network_error(), true)
	assert_int(result.kind).is_equal(AppError.Kind.NETWORK)


## 前提: 送信前の検査で止めた応答。期待: LOCAL（文言は TransportPolicy）。
func test_transport_rejected() -> void:
	var response := FakeApiClient.network_error()
	response[ApiResponseClassifier.KEY_TRANSPORT_REJECTED] = true
	var result := ApiResponseClassifier.classify(response, true)
	assert_int(result.kind).is_equal(AppError.Kind.LOCAL)
	assert_int(result.http_status).is_equal(0)
	assert_str(result.message).is_equal(TranslationServer.translate("error.insecure_transport"))


## 前提: 401。期待: 認証付きは SESSION_EXPIRED、認証なしは SIGNATURE で error_name を持つ。
func test_401_by_auth() -> void:
	var with_auth := ApiResponseClassifier.classify(_response(401, {"message": "m"}), true)
	assert_int(with_auth.kind).is_equal(AppError.Kind.SESSION_EXPIRED)
	var without := ApiResponseClassifier.classify(_response(401, {"error": "bad_sig"}), false)
	assert_int(without.kind).is_equal(AppError.Kind.SIGNATURE)
	assert_str(without.error_name).is_equal("bad_sig")
	# 認証ありの 401 には error_name を入れない
	var with_name := ApiResponseClassifier.classify(_response(401, {"error": "bad_sig"}), true)
	assert_str(with_name.error_name).is_equal("")


## 前提: 429 と retry_after。期待: RATE_LIMITED で retry_after を持つ。
func test_429() -> void:
	var result := ApiResponseClassifier.classify(_response(429, {"retry_after": 30}), true)
	assert_int(result.kind).is_equal(AppError.Kind.RATE_LIMITED)
	assert_int(result.retry_after).is_equal(30)


## 前提: 503。期待: error_code 50300 は SERVER_BUSY、それ以外はメンテナンス情報つきの MAINTENANCE。
func test_503() -> void:
	var busy := ApiResponseClassifier.classify(_response(503, {"error_code": 50300}), true)
	assert_int(busy.kind).is_equal(AppError.Kind.SERVER_BUSY)
	assert_int(busy.error_code).is_equal(ApiResponseClassifier.ERROR_CODE_SERVER_BUSY)
	var body := {"title": "t", "message": "m", "start_at": "s", "end_at": "e"}
	var maintenance := ApiResponseClassifier.classify(_response(503, body), true)
	assert_int(maintenance.kind).is_equal(AppError.Kind.MAINTENANCE)
	assert_str(maintenance.maintenance["title"]).is_equal("t")
	assert_str(maintenance.maintenance["end_at"]).is_equal("e")
	var other := ApiResponseClassifier.classify(_response(503, {"error_code": 1}), true)
	assert_int(other.kind).is_equal(AppError.Kind.MAINTENANCE)


## 前提: 409 / 422 / 500。期待: CONFLICT / VALIDATION / SERVER_ERROR（error_code があれば保持）。
func test_409_422_and_other_non_2xx() -> void:
	assert_int(ApiResponseClassifier.classify(_response(409), true).kind).is_equal(
		AppError.Kind.CONFLICT
	)
	assert_int(ApiResponseClassifier.classify(_response(422), true).kind).is_equal(
		AppError.Kind.VALIDATION
	)
	var server := ApiResponseClassifier.classify(_response(500, {"error_code": 7}), true)
	assert_int(server.kind).is_equal(AppError.Kind.SERVER_ERROR)
	assert_int(server.error_code).is_equal(7)
	var no_code := ApiResponseClassifier.classify(_response(404), true)
	assert_int(no_code.kind).is_equal(AppError.Kind.SERVER_ERROR)
	assert_int(no_code.http_status).is_equal(404)


## 前提: 299。期待: 辞書なら BUSINESS で error_code を持つ（99003 も同じ分類）。JSON でなければ PARSE。
func test_299_business() -> void:
	var business := ApiResponseClassifier.classify(
		_response(299, {"error_code": 10002, "message": "m"}), true
	)
	assert_int(business.kind).is_equal(AppError.Kind.BUSINESS)
	assert_int(business.error_code).is_equal(10002)
	assert_str(business.message).is_equal("m")
	var platform := ApiResponseClassifier.classify(_response(299, {"error_code": 99003}), true)
	assert_int(platform.kind).is_equal(AppError.Kind.BUSINESS)
	assert_int(platform.error_code).is_equal(99003)
	var broken := ApiResponseClassifier.classify(_response(299, "not json"), true)
	assert_int(broken.kind).is_equal(AppError.Kind.PARSE)


## 前提: 2xx で本文が JSON の辞書でない。期待: PARSE。
func test_2xx_unparsable_is_parse() -> void:
	assert_int(ApiResponseClassifier.classify(_response(200, "<html>"), true).kind).is_equal(
		AppError.Kind.PARSE
	)
	assert_int(ApiResponseClassifier.classify(_response(200, "[]"), true).kind).is_equal(
		AppError.Kind.PARSE
	)


## 前提: allow_empty_body。期待: 2xx の空本文・空配列だけ成功、要素のある配列と 299 の空配列は PARSE。
func test_allow_empty_body() -> void:
	var empty_array := ApiResponseClassifier.classify(_response(200, "[]"), true, true)
	assert_bool(empty_array.ok).is_true()
	assert_dict(empty_array.data).is_empty()
	assert_bool(ApiResponseClassifier.classify(_response(204, ""), true, true).ok).is_true()
	assert_int(ApiResponseClassifier.classify(_response(200, "[1]"), true, true).kind).is_equal(
		AppError.Kind.PARSE
	)
	assert_int(ApiResponseClassifier.classify(_response(299, "[]"), true, true).kind).is_equal(
		AppError.Kind.PARSE
	)


## 前提: allow_empty_body の許可の有無と、2xx の範囲・不正な JSON の境界。
## 期待: 既定（許可なし）では空本文・空配列とも PARSE（プロキシの空の 200 を成功と誤認しない）。
## 許可ありでも 2xx の外（199・300・500）の空本文と、不正な JSON・空白だけでない文字列は成功にしない。
func test_allow_empty_body_boundaries() -> void:
	assert_int(ApiResponseClassifier.classify(_response(200, ""), true).kind).is_equal(
		AppError.Kind.PARSE
	)
	assert_int(ApiResponseClassifier.classify(_response(200, "[]"), true, false).kind).is_equal(
		AppError.Kind.PARSE
	)
	assert_bool(ApiResponseClassifier.classify(_response(200, "  \n"), true, true).ok).is_true()
	assert_bool(ApiResponseClassifier.classify(_response(298, ""), true, true).ok).is_true()
	assert_int(ApiResponseClassifier.classify(_response(299, ""), true, true).kind).is_equal(
		AppError.Kind.PARSE
	)
	assert_int(ApiResponseClassifier.classify(_response(200, "<html>"), true, true).kind).is_equal(
		AppError.Kind.PARSE
	)
	for status in [199, 300, 500]:
		var result := ApiResponseClassifier.classify(_response(status, ""), true, true)
		assert_bool(result.ok).is_false()
		assert_int(result.kind).is_not_equal(AppError.Kind.PARSE)


## 前提: 4xx の失敗。期待: 本文の data とヘッダーが結果に付く。
func test_failure_carries_data_and_headers() -> void:
	var headers := PackedStringArray(["X-B: 2"])
	var result := ApiResponseClassifier.classify(
		FakeApiClient.response(422, {"message": "bad", "x": 1}, headers), true
	)
	assert_float(result.data["x"]).is_equal(1.0)
	assert_array(result.headers).contains(["X-B: 2"])
