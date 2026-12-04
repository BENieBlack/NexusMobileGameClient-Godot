## ClientSignature の単体テスト（サーバー api.md の署名の規則）。
extends GdUnitTestSuite


## 前提: 鍵 "test-secret"、timestamp / nonce / body が既知。操作: compute_signature。
## 期待: 別実装（Python の hmac / hashlib）で求めた HMAC-SHA256 の 16 進と一致する。
## 規則（"{timestamp}:{nonce}:{body}"、鍵、16 進小文字）が実装とサーバーでずれないことを守る。
func test_signature_matches_known_vector() -> void:
	var signature := ClientSignature.compute_signature(
		"1700000000", "abcdef", '{"device_id":"d"}', "test-secret"
	)
	assert_str(signature).is_equal(
		"2a5a5e549673b4ff773edfdab583c1d51a38e465fc7ec951e12782240d7346af"
	)


## 前提: テスト用の鍵。操作: create_headers を 2 回。
## 期待: 3 種のヘッダーが付き、nonce は毎回違う（サーバーは nonce の再利用を拒む）。
## timestamp は現在時刻に近い UNIX 秒、署名は 64 桁の 16 進。署名は渡した鍵で作ったもの。
func test_create_headers_has_three_headers_and_fresh_nonce() -> void:
	var first := ClientSignature.create_headers("{}", "test-secret")
	var second := ClientSignature.create_headers("{}", "test-secret")
	assert_int(first.size()).is_equal(3)
	var nonce_1 := FakeApiClient.header_value(first, "X-Client-Nonce")
	var nonce_2 := FakeApiClient.header_value(second, "X-Client-Nonce")
	assert_str(nonce_1).has_length(32)
	assert_str(nonce_1).is_not_equal(nonce_2)
	var timestamp_text := FakeApiClient.header_value(first, "X-Client-Timestamp")
	assert_int(abs(int(timestamp_text) - int(Time.get_unix_time_from_system()))).is_less(5)
	var signature := FakeApiClient.header_value(first, "X-Client-Signature")
	assert_str(signature).has_length(64)
	assert_str(signature).is_equal(
		ClientSignature.compute_signature(timestamp_text, nonce_1, "{}", "test-secret")
	)


## 前提: 同じ timestamp・nonce・本文で、鍵だけ違う。操作: compute_signature。
## 期待: 署名が変わる（鍵の引数が署名に効いている。既定の鍵に依存しない）。
func test_signature_depends_on_secret() -> void:
	var first := ClientSignature.compute_signature("1700000000", "abcdef", "{}", "test-secret")
	var second := ClientSignature.compute_signature("1700000000", "abcdef", "{}", "other-secret")
	assert_str(first).is_not_equal(second)
