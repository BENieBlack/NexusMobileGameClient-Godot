## メールの一覧の往復スクロール（debug/e2e_probe_run.gd の scroll_speed・scroll_offset）の純粋な計算。
## 速さが無い・0 以下なら動かさず、位置は 0〜最大位置の範囲を往復する。
extends GdUnitTestSuite

const E2eProbeRun := preload("res://debug/e2e_probe_run.gd")


func test_scroll_speed_reads_the_argument() -> void:
	assert_float(E2eProbeRun.scroll_speed({"e2e-probe-scroll": "1200"})).is_equal(1200.0)


func test_scroll_speed_is_zero_when_missing_or_invalid() -> void:
	assert_float(E2eProbeRun.scroll_speed({})).is_equal(0.0)
	assert_float(E2eProbeRun.scroll_speed({"e2e-probe-scroll": "abc"})).is_equal(0.0)
	assert_float(E2eProbeRun.scroll_speed({"e2e-probe-scroll": "-5"})).is_equal(0.0)


func test_scroll_offset_is_zero_without_speed_or_range() -> void:
	assert_float(E2eProbeRun.scroll_offset(3.0, 0.0, 500.0)).is_equal(0.0)
	assert_float(E2eProbeRun.scroll_offset(3.0, 100.0, 0.0)).is_equal(0.0)


func test_scroll_offset_goes_up_then_back_within_range() -> void:
	# 速さ 100px/秒、最大 500px。0 秒 → 0、2 秒 → 200、5 秒 → 500（上端）、7 秒 → 300（戻る）、10 秒 → 0
	assert_float(E2eProbeRun.scroll_offset(0.0, 100.0, 500.0)).is_equal(0.0)
	assert_float(E2eProbeRun.scroll_offset(2.0, 100.0, 500.0)).is_equal(200.0)
	assert_float(E2eProbeRun.scroll_offset(5.0, 100.0, 500.0)).is_equal(500.0)
	assert_float(E2eProbeRun.scroll_offset(7.0, 100.0, 500.0)).is_equal(300.0)
	assert_float(E2eProbeRun.scroll_offset(10.0, 100.0, 500.0)).is_equal(0.0)
	for t in [0.1, 3.3, 6.7, 9.9, 42.0]:
		var offset := E2eProbeRun.scroll_offset(t, 100.0, 500.0)
		assert_bool(offset >= 0.0 and offset <= 500.0).is_true()
