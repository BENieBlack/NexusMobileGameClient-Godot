## MailboxError（メール固有のエラーの分類）の単体テスト（client_design.md 1-4・1-5・5-6・5-7）。
extends GdUnitTestSuite


func _error(code: int, kind: AppError.Kind = AppError.Kind.BUSINESS) -> AppError:
	var error := AppError.new(kind)
	error.error_code = code
	return error


## 前提: 20001・20002・20004・20005・99999。期待: それぞれの種別。
func test_classify_codes() -> void:
	assert_int(MailboxError.classify(_error(20001))).is_equal(MailboxError.Type.NOT_FOUND)
	assert_int(MailboxError.classify(_error(20002))).is_equal(MailboxError.Type.ALREADY_RECEIVED)
	assert_int(MailboxError.classify(_error(20004))).is_equal(MailboxError.Type.ALREADY_DELETED)
	assert_int(MailboxError.classify(_error(20005))).is_equal(MailboxError.Type.EXPIRED)
	assert_int(MailboxError.classify(_error(99999))).is_equal(MailboxError.Type.INTERNAL)


## 前提: 99999 が 500 系（SERVER_ERROR）で来る。期待: Kind を問わず INTERNAL に分類される（HTTP は未確認のため）。
func test_internal_ignores_kind() -> void:
	var error := _error(99999, AppError.Kind.SERVER_ERROR)
	assert_int(MailboxError.classify(error)).is_equal(MailboxError.Type.INTERNAL)


## 前提: 20003・他の業務エラー・通信断（コード無し）・null。期待: OTHER。
func test_other() -> void:
	assert_int(MailboxError.classify(_error(20003))).is_equal(MailboxError.Type.OTHER)
	assert_int(MailboxError.classify(_error(26001))).is_equal(MailboxError.Type.OTHER)
	assert_int(MailboxError.classify(AppError.new(AppError.Kind.NETWORK))).is_equal(
		MailboxError.Type.OTHER
	)
	assert_int(MailboxError.classify(null)).is_equal(MailboxError.Type.OTHER)


## 前提: 各コード。期待: 20001・20002・20004・20005 だけ is_final（再試行を出さない）。99999 は再試行を出す。
func test_is_final() -> void:
	for code in [20001, 20002, 20004, 20005]:
		assert_bool(MailboxError.is_final(_error(code))).is_true()
	assert_bool(MailboxError.is_final(_error(99999))).is_false()
	assert_bool(MailboxError.is_final(_error(26001))).is_false()
	assert_bool(MailboxError.is_final(AppError.new(AppError.Kind.NETWORK))).is_false()
