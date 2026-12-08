## ApiHeaders の単体テスト（状態なしの純関数）。
extends GdUnitTestSuite


## 前提: 全項目あり。期待: 固定 2 つ・Authorization・X-Master-Hash・X-Platform・言語・冪等キー・追加の順。
func test_build_all() -> void:
	var headers := ApiHeaders.build("tok", "hash", "Apple", "key", ["X-Extra: 1"])
	(
		assert_array(headers)
		. is_equal(
			PackedStringArray(
				[
					"Content-Type: application/json",
					"Accept: application/json",
					"Authorization: Bearer tok",
					"X-Master-Hash: hash",
					"X-Platform: Apple",
					"%s: %s" % [ApiHeaders.LANGUAGE_HEADER, ApiConfig.language()],
					"X-Unique-Request-Identifier: key",
					"X-Extra: 1",
				]
			)
		)
	)


## 前提: token・hash・platform・キーが空。期待: 付かない（言語は常に付く）。
func test_build_omits_empty() -> void:
	var headers := ApiHeaders.build("", "", "", "", [])
	assert_int(headers.size()).is_equal(3)
	assert_str(ApiHeaders.find_header(headers, "authorization")).is_equal("")
	assert_str(ApiHeaders.find_header(headers, "accept-language")).is_equal(ApiConfig.language())


## 前提: 大文字小文字の違うヘッダー。期待: find_header は一致、無ければ空文字。
func test_find_header() -> void:
	var headers := PackedStringArray(["Date: Mon", "broken"])
	assert_str(ApiHeaders.find_header(headers, "date")).is_equal("Mon")
	assert_str(ApiHeaders.find_header(headers, "X-None")).is_equal("")


## 前提: X-Master-Update-Required。期待: true / 1 は真、false・無しは偽。
func test_has_master_update_required() -> void:
	assert_bool(ApiHeaders.has_master_update_required(["x-master-update-required: 1"])).is_true()
	(
		assert_bool(ApiHeaders.has_master_update_required(["X-Master-Update-Required: false"]))
		. is_false()
	)
	assert_bool(ApiHeaders.has_master_update_required([])).is_false()


## 前提: 同じヘッダーが複数ある。期待: 最初の一致で打ち切る（後ろの値は見ない）。
func test_has_master_update_required_stops_at_first_match() -> void:
	var headers := PackedStringArray(
		["X-Master-Update-Required: false", "X-Master-Update-Required: true"]
	)
	assert_bool(ApiHeaders.has_master_update_required(headers)).is_false()
