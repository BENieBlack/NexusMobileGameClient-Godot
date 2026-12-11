## ReportMasker のすり抜けの回帰テスト（レビュー指摘。単一引用符・エスケープ・パスの直前の文字・
## 長いプレイヤー ID・ドット入りホストのユーザー情報）。規則ごとの基本は report_masker_test.gd。
extends GdUnitTestSuite

const EMAIL := "user@example.test"  # private-info:allow


func _mask(text: String, secrets: Array[String] = [], player_id: String = "") -> String:
	return ReportMasker.mask_text(text, PackedStringArray(secrets), player_id)


## 前提: 値が単一引用符（空白入りを含む）・値に \" を含む JSON。期待: 値が丸ごと伏せられ、後半が残らない。
func test_m5_single_quoted_and_escaped_values() -> void:
	assert_str(_mask("token='abc'")).is_equal("token=***")
	assert_str(_mask("token = 'ab c' tail")).is_equal("token = *** tail")
	var out := _mask('{"token": "ab\\"cdXYZ", "a": 1}')
	assert_bool(out.contains("XYZ") or out.contains("cd")).is_false()
	assert_str(out).is_equal('{"token": "***", "a": 1}')
	assert_str(_mask('password="p\\"q r"')).is_equal("password=***")


## 前提: `:` や `/` の直後に現れる絶対パス（err:/Users/…・data:/Users/…・file:///Users/…）。
## 期待: ユーザー名が伏せられる。res://・user:// の同名の区間は変わらない。
func test_m9_paths_after_colon_or_scheme() -> void:
	assert_str(_mask("err:/Users/alice/x")).is_equal("err:/Users/***/x")  # private-info:allow
	assert_str(_mask("data:/Users/bob")).is_equal("data:/Users/***")  # private-info:allow
	assert_str(_mask("file:///Users/alice/x")).is_equal("file:///Users/***/x")
	assert_str(_mask("file:///home/carol/x")).is_equal("file:///home/***/x")
	var kept := "res://Users/a/x.gd res://home/b user://Users/c user://home/d"
	assert_str(_mask(kept)).is_equal(kept)


## 前提: 長い ID が英数字・_ に挟まれている。期待: 境界に関係なく伏せる。
## 短い ID は従来どおり（前後が英数字なら別物として残し、単独なら ***）。
func test_m2_long_id_is_masked_without_boundary_check() -> void:
	var id := "12345678901234"
	assert_str(_mask("user_" + id, [], id)).is_equal("user_12***34")
	assert_str(_mask("id" + id + "x", [], id)).is_equal("id12***34x")
	assert_str(_mask("a" + id + "b", [], id)).is_equal("a12***34b")
	assert_str(_mask("status 500 id 5 x5", [], "5")).is_equal("status 500 id *** x5")
	assert_str(_mask("code 123456789 x", [], "123456789")).is_equal("code *** x")


## 前提: ホストにドットのあるユーザー情報つき URL。期待: user も pw も残らず、メールにもならない。
func test_m8_userinfo_with_dotted_host() -> void:
	var dotted := "https://user:pw@host.example.test/x"  # private-info:allow
	assert_str(_mask(dotted)).is_equal("https://host.example.test/x")
	var short := "see https://user@host.example.test/a/12?q=1"  # private-info:allow
	assert_str(_mask(short)).is_equal("see https://host.example.test/a/:id?***")
	# 通常のメールは従来どおり [email]
	assert_str(_mask("mail " + EMAIL)).is_equal("mail [email]")
