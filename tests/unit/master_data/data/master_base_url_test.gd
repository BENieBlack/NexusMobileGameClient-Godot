## MasterBaseUrl（master.base_url の検査）の単体テスト（client_design.md 4 節・7 節）。
##
## サーバーの PublicBaseUrl と規則を揃えているので、サーバーのテストと同じ正常・不正の値を並べて
## 食い違いを検知する。特に「末尾の改行」は、Godot の RegEx の $ が改行の手前に一致する落とし穴の回帰テスト。
extends GdUnitTestSuite


func _check(raw: Variant, allow_insecure: bool = false) -> Dictionary:
	return MasterBaseUrl.validate(raw, allow_insecure)


func _assert_ok(raw: String, allow_insecure: bool = false) -> void:
	var result := _check(raw, allow_insecure)
	assert_str(result["value"]).is_equal(raw)
	assert_str(result["reason"]).is_empty()


func _assert_invalid(raw: Variant, reason: String, allow_insecure: bool = true) -> void:
	var result := _check(raw, allow_insecure)
	assert_str(result["value"]).is_empty()
	assert_str(result["reason"]).is_equal(reason)


## 前提: 正しい形。操作: validate。期待: 値がそのまま通り、reason は空。
## ホストの大文字は小文字に直さずそのまま使う（サーバーの正規表現も大文字を許す）。
func test_valid_values() -> void:
	_assert_ok("https://cdn.example.com")
	_assert_ok("https://cdn.example.com:8443")
	_assert_ok("https://my-cdn.example.com")
	_assert_ok("https://CDN.Example.com")
	_assert_ok("https://localhost")
	_assert_ok("http://localhost:8091", true)


## 前提: ポートの境界。操作: validate。
## 期待: 1・65535・先頭ゼロの 00080 は可、0・00000・65536・6 桁は不可（範囲外は invalid_port、6 桁は形の不正）。
func test_port_boundaries() -> void:
	_assert_ok("https://cdn.example.com:1")
	_assert_ok("https://cdn.example.com:65535")
	_assert_ok("https://cdn.example.com:00080")
	_assert_invalid("https://cdn.example.com:0", MasterBaseUrl.REASON_INVALID_PORT)
	_assert_invalid("https://cdn.example.com:00000", MasterBaseUrl.REASON_INVALID_PORT)
	_assert_invalid("https://cdn.example.com:65536", MasterBaseUrl.REASON_INVALID_PORT)
	_assert_invalid("https://cdn.example.com:123456", MasterBaseUrl.REASON_INVALID_FORMAT)


## 前提: 未設定（null・空文字）。操作: validate。期待: 値も理由も空（警告の対象にしない）。
func test_unset_has_no_reason() -> void:
	_assert_invalid(null, "")
	_assert_invalid("", "")


## 前提: 文字列でない値。操作: validate。期待: not_a_string。
func test_not_a_string() -> void:
	_assert_invalid(123, MasterBaseUrl.REASON_NOT_A_STRING)
	_assert_invalid(["https://cdn.example.com"], MasterBaseUrl.REASON_NOT_A_STRING)
	_assert_invalid({"a": 1}, MasterBaseUrl.REASON_NOT_A_STRING)
	_assert_invalid(true, MasterBaseUrl.REASON_NOT_A_STRING)


## 前提: 形が不正な値。操作: validate。期待: invalid_format。
func test_invalid_format() -> void:
	for raw in [
		"cdn.example.com",
		"ftp://cdn.example.com",
		"HTTPS://cdn.example.com",
		"Https://cdn.example.com",
		"https://cdn.example.com/",
		"https://cdn.example.com/path",
		"https://cdn.example.com?x=1",
		"https://cdn.example.com#frag",
		"https://user@cdn.example.com",
		"https://user:pass@cdn.example.com",
		"https://cdn example.com",
		"https://[::1]",
		"https://[::1]:8443",
		"https://-cdn.example.com",
		"https://cdn-.example.com",
		"https://cdn.example.com-",
		"https://cdn_x.example.com",
		"https://",
		"https://cdn..example.com",
		"https://cdn.example.com:",
	]:
		_assert_invalid(raw, MasterBaseUrl.REASON_INVALID_FORMAT)


## 前提: 空白類を、先頭・途中・末尾に付けた値。操作: validate。
## 期待: すべて invalid_format（前後の空白も除かない）。末尾の \n・\r\n・\r は $ の落とし穴の回帰テスト。
func test_whitespace_and_newlines_are_invalid() -> void:
	var base := "https://cdn.example.com"
	for ws in ["\n", "\r\n", "\r", "\t", " ", "　"]:
		_assert_invalid(base + ws, MasterBaseUrl.REASON_INVALID_FORMAT)
		_assert_invalid(ws + base, MasterBaseUrl.REASON_INVALID_FORMAT)
		_assert_invalid("https://cdn" + ws + ".example.com", MasterBaseUrl.REASON_INVALID_FORMAT)
	_assert_invalid(base + ":8443\n", MasterBaseUrl.REASON_INVALID_FORMAT)


## 前提: http の基準 URL。操作: allow_insecure を偽 / 真にして validate。
## 期待: 偽なら https_required、真なら可。https はどちらでも可。
func test_http_requires_allow_insecure() -> void:
	_assert_invalid("http://localhost:8091", MasterBaseUrl.REASON_HTTPS_REQUIRED, false)
	_assert_ok("http://localhost:8091", true)
	_assert_ok("https://cdn.example.com", false)
	_assert_ok("https://cdn.example.com", true)


## 前提: 形もポートも不正な http。操作: allow_insecure を偽にして validate。
## 期待: 形・ポートの理由が https_required より先に出る（サーバーの検査順と同じ）。
func test_reason_order_matches_server() -> void:
	_assert_invalid("http://localhost:99999", MasterBaseUrl.REASON_INVALID_PORT, false)
	_assert_invalid("http://localhost/x", MasterBaseUrl.REASON_INVALID_FORMAT, false)
