## GachaError（error_code の分類）の単体テスト。19001〜19010・1700・1901・1902 と、知らない値・BUSINESS 以外。
extends GdUnitTestSuite


## 前提: 各 error_code。操作: classify_code。期待: api.md 2.4・設計 4-4 の分類になる。
func test_classifies_every_known_code() -> void:
	var expected := {
		19001: GachaError.Category.GACHA_UNAVAILABLE,
		19002: GachaError.Category.GACHA_UNAVAILABLE,
		19003: GachaError.Category.OUT_OF_PERIOD,
		19004: GachaError.Category.DAILY_LIMIT,
		19005: GachaError.Category.COST_NOT_FOUND,
		19006: GachaError.Category.DRAW_NOT_POSSIBLE,
		19007: GachaError.Category.CANDIDATE_INVALID,
		19008: GachaError.Category.CANDIDATE_REQUIRED,
		19009: GachaError.Category.DRAW_NOT_POSSIBLE,
		19010: GachaError.Category.DRAW_NOT_POSSIBLE,
		1901: GachaError.Category.ITEM_SHORT,
		1902: GachaError.Category.DIAMOND_SHORT,
		1700: GachaError.Category.DAY_CHANGED,
	}
	for code: int in expected:
		assert_int(GachaError.classify_code(code)).is_equal(expected[code])


## 前提: 知らない error_code（19999・-1・0）。期待: OTHER（汎用の扱い）。
func test_unknown_code_is_other() -> void:
	for code in [19999, -1, 0, 40900]:
		assert_int(GachaError.classify_code(code)).is_equal(GachaError.Category.OTHER)


## 前提: BUSINESS の AppError・BUSINESS でない AppError（error_code が同じでも）・null。
## 操作: classify。期待: BUSINESS だけ error_code で分け、ほかは OTHER。
func test_classify_uses_code_only_for_business() -> void:
	var business := AppError.new(AppError.Kind.BUSINESS)
	business.error_code = 19004
	assert_int(GachaError.classify(business)).is_equal(GachaError.Category.DAILY_LIMIT)
	var network := AppError.new(AppError.Kind.NETWORK)
	network.error_code = 19004
	assert_int(GachaError.classify(network)).is_equal(GachaError.Category.OTHER)
	assert_int(GachaError.classify(null)).is_equal(GachaError.Category.OTHER)


## 前提: 各分類。操作: removes_from_list。期待: 19001〜19003 の分類だけ真（保持の一覧から外す。G-U2）。
func test_removes_from_list_only_for_unavailable_and_period() -> void:
	assert_bool(GachaError.removes_from_list(GachaError.Category.GACHA_UNAVAILABLE)).is_true()
	assert_bool(GachaError.removes_from_list(GachaError.Category.OUT_OF_PERIOD)).is_true()
	assert_bool(GachaError.removes_from_list(GachaError.Category.DAILY_LIMIT)).is_false()
	assert_bool(GachaError.removes_from_list(GachaError.Category.OTHER)).is_false()
