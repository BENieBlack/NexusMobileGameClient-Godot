## QaReportPress（録画用の自動操作）と、その引数の解釈の単体テスト。時間は delta を直接与える（待たない）。
extends GdUnitTestSuite


func _press(ops: Array[String], dwell: float = 2.0) -> QaReportPress:
	var press := QaReportPress.new()
	press.ops = ops
	press.dwell_sec = dwell
	press.start()
	return press


## 前提: notify,wait=3,close・dwell 2 秒。期待: 開いて 2 秒後に notify、その 2 秒後に wait=3 に入り
## （dwell 2 + 待ち 3 = 5 秒）、明けてすぐ close。列を使い切ったら何もしない。
func test_sequence_with_dwell_and_wait() -> void:
	var press := _press(["notify", "wait=3", "close"])
	assert_str(press.tick(1.9, true, true)).is_equal("")
	assert_str(press.tick(0.2, true, true)).is_equal("notify")
	# notify の 2 秒後に wait=3 に入り（何も返さない）、そこから 2 + 3 秒待つ
	assert_str(press.tick(2.0, true, true)).is_equal("")
	assert_str(press.tick(4.9, true, true)).is_equal("")
	assert_str(press.tick(0.2, true, true)).is_equal("close")
	assert_bool(press.is_finished()).is_true()
	assert_str(press.tick(10.0, true, true)).is_equal("")


## 前提: 押せないボタン（無効・非表示）。期待: 押さずに待ち、押せるようになった次の tick で押す（操作は消費しない）。
func test_waits_while_button_is_not_ready() -> void:
	var press := _press(["notify", "close"], 0.0)
	assert_str(press.tick(1.0, false, true)).is_equal("")
	assert_str(press.tick(1.0, false, true)).is_equal("")
	assert_str(press.tick(0.1, true, true)).is_equal("notify")
	# close が無効（投稿中）の間は押さない
	assert_str(press.tick(1.0, true, false)).is_equal("")
	assert_str(press.tick(0.1, true, true)).is_equal("close")


## 前提: none だけの列。期待: 何も押さない（「あと N 秒」を映すための待ち）。
func test_none_presses_nothing() -> void:
	var press := _press(["none", "none"], 1.0)
	for i in range(10):
		assert_str(press.tick(1.0, true, true)).is_equal("")
	assert_bool(press.is_finished()).is_true()


## 前提: start をもう一度（次のダイアログが開いた）。期待: 列の先頭からやり直す。
func test_start_restarts_sequence() -> void:
	var press := _press(["close"], 0.0)
	assert_str(press.tick(0.1, true, true)).is_equal("close")
	press.start()
	assert_str(press.tick(0.1, true, true)).is_equal("close")


## 前提: 操作の書き方。期待: notify・close・none・wait=<0 以上の数> だけ正しい。
func test_is_valid_op() -> void:
	for op in ["notify", "close", "none", "wait=3", "wait=0.5"]:
		assert_bool(QaReportPress.is_valid_op(op)).is_true()
	for op in ["", "push", "wait=", "wait=abc", "wait=-1", "Notify"]:
		assert_bool(QaReportPress.is_valid_op(op)).is_false()


## 前提: 3 つの引数。期待: 列（不正な操作は読み飛ばす）・dwell・first-only が取れる。不正な dwell は既定 2 秒。
func test_parse_press_arguments() -> void:
	var args := (
		QaReportArgs
		. parse(
			PackedStringArray(
				[
					"--qa-report-press=notify,boom,wait=3,close",
					"--qa-report-dwell=1.5",
					"--qa-report-press-first-only",
				]
			)
		)
	)
	assert_array(args.press).is_equal(["notify", "wait=3", "close"])
	assert_float(args.press_dwell_sec).is_equal(1.5)
	assert_bool(args.press_first_only).is_true()
	var defaults := QaReportArgs.parse(PackedStringArray(["--qa-report-dwell=abc"]))
	assert_array(defaults.press).is_empty()
	assert_float(defaults.press_dwell_sec).is_equal(2.0)
	assert_bool(defaults.press_first_only).is_false()
