## ReportMasker の全フィールドへの適用（client_design 5-2。10 節の「全フィールドにダミーの秘密を入れて残らない網羅」）。
## 規則ごとの入出力は report_masker_test.gd。ここは ReportSnapshot の全フィールドを反射で回し、
## マスクの通し忘れ（フィールドを足したのに写し忘れ・マスクし忘れ）を検出する。
extends GdUnitTestSuite

const SECRET := "SECRET-xyz"
const EMAIL := "user@example.test"  # private-info:allow

## 全フィールドに入れるダミー。M1（既知の秘密）と M6（メール）の両方を試す
const DUMMY_TEXT := "x SECRET-xyz y user@example.test z"  # private-info:allow


## 前提: ReportSnapshot の全フィールド（反射で列挙）にダミーの秘密を入れる。操作: mask。
## 期待: (1) MaskedReport に同名のフィールドがある（足したのに写し忘れない）
##       (2) 全ての文字列フィールド・辞書の値・本文に、ダミーの秘密もメールも残らない
##       (3) 文字列・辞書・数値・真偽・列挙以外の型が足されたら失敗する（マスクの要否を判断させる）
func test_every_snapshot_field_is_masked() -> void:
	var snapshot := ReportSnapshot.new()
	var names := PackedStringArray()
	for prop in snapshot.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var field: String = prop["name"]
		names.append(field)
		match typeof(snapshot.get(field)):
			TYPE_STRING:
				snapshot.set(field, DUMMY_TEXT)
			TYPE_DICTIONARY:
				pass  # 下で入れる
			TYPE_INT, TYPE_BOOL:
				pass
			_:
				(
					assert_bool(false)
					. override_failure_message(
						"未対応の型のフィールド: %s（マスクの要否を判断して、このテストと ReportMasker を直す）" % field
					)
					. is_true()
				)
	snapshot.request_headers = {"X-Platform": DUMMY_TEXT}
	snapshot.request_query = {"deploy_version": DUMMY_TEXT}
	snapshot.request_body = {"a": {"b": DUMMY_TEXT}}
	snapshot.player_id = DUMMY_TEXT

	var masked := ReportMasker.mask(snapshot, PackedStringArray([SECRET]))

	assert_bool(names.size() > 10).is_true()
	for field in names:
		(
			assert_bool(field in _property_names(masked))
			. override_failure_message("MaskedReport に %s が無い" % field)
			. is_true()
		)
		var value: Variant = masked.get(field)
		for dummy in [SECRET, EMAIL]:
			(
				assert_bool(str(value).contains(dummy))
				. override_failure_message("%s にダミーが残った" % field)
				. is_false()
			)
	# 辞書の値と本文が実際に伏せられていること（空のまま通っていないこと）
	assert_str(str(masked.request_headers["X-Platform"])).is_equal("x *** y [email] z")
	assert_str(str(masked.request_query["deploy_version"])).is_equal("x *** y [email] z")
	assert_bool(masked.request_body.contains("x *** y [email] z")).is_true()


## 前提: ハッシュの印がある X-Master-Hash。操作: mask。期待: 長い 16 進が残る（M10 免除）。
## 印の無いヘッダーは同じ値でも [secret] になる。
func test_hash_header_is_exempt_from_m10_only() -> void:
	var snapshot := ReportSnapshot.new()
	var hash_value := "0123456789abcdef".repeat(4)
	snapshot.request_headers = {"X-Master-Hash": hash_value, "X-Platform": hash_value}
	var masked := ReportMasker.mask(snapshot)
	assert_str(str(masked.request_headers["X-Master-Hash"])).is_equal(hash_value)
	assert_str(str(masked.request_headers["X-Platform"])).is_equal("[secret]")


## 前提: 数値・真偽・列挙のフィールド。期待: そのまま写る。
func test_non_string_fields_are_copied() -> void:
	var snapshot := ReportSnapshot.new()
	snapshot.source = ReportSource.Value.PUSH_ERROR
	snapshot.error_code = 99
	snapshot.http_status = 500
	snapshot.has_request = true
	snapshot.request_registered = true
	var masked := ReportMasker.mask(snapshot)
	assert_int(masked.source).is_equal(ReportSource.Value.PUSH_ERROR)
	assert_int(masked.error_code).is_equal(99)
	assert_int(masked.http_status).is_equal(500)
	assert_bool(masked.has_request).is_true()
	assert_bool(masked.request_registered).is_true()


## 前提: プレイヤー ID（長い）を持つ材料。期待: player_id 欄も、他の欄に混ざった同じ ID も同じ形（12***23）。
func test_player_id_is_consistent_across_fields() -> void:
	var snapshot := ReportSnapshot.new()
	snapshot.player_id = "1234567890123"
	snapshot.message = "player 1234567890123 failed"
	var masked := ReportMasker.mask(snapshot)
	assert_str(masked.player_id).is_equal("12***23")
	assert_str(masked.message).is_equal("player 12***23 failed")


func _property_names(object: Object) -> PackedStringArray:
	var names := PackedStringArray()
	for prop in object.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(prop["name"])
	return names
