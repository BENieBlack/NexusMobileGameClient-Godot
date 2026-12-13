## QaReportArgs（起動引数の解釈。client_design 8-3）と、確認用の失敗の計画・観測の保管の単体テスト。
extends GdUnitTestSuite


## 前提: 3 つの引数と --e2e 系。期待: 値が取れる。--qa-report-trigger と -trigger-count を取り違えない。
func test_parse_all_arguments() -> void:
	var args := (
		QaReportArgs
		. parse(
			PackedStringArray(
				[
					"--e2e-case=x",
					"--qa-report-record=ok",
					"--qa-report-trigger=script,push",
					"--qa-report-trigger-count=3",
				]
			)
		)
	)
	assert_bool(args.e2e).is_true()
	assert_str(args.record_state).is_equal("ok")
	assert_array(args.triggers).is_equal(["script", "push"])
	assert_int(args.trigger_count).is_equal(3)
	assert_array(args.plan()).is_equal(["script", "script", "script", "push", "push", "push"])


## 前提: 引数なし・不正な値。期待: 既定（空・回数 1・e2e なし）。知らない種別・数字でない回数は読み飛ばす。上限で丸める。
func test_parse_defaults_and_invalid_values() -> void:
	var none := QaReportArgs.parse(PackedStringArray())
	assert_bool(none.e2e).is_false()
	assert_str(none.record_state).is_equal("")
	assert_array(none.plan()).is_empty()
	var bad := QaReportArgs.parse(
		PackedStringArray(["--qa-report-trigger=boom,push", "--qa-report-trigger-count=abc"])
	)
	assert_array(bad.triggers).is_equal(["push"])
	assert_int(bad.trigger_count).is_equal(1)
	var zero := QaReportArgs.parse(PackedStringArray(["--qa-report-trigger-count=0"]))
	assert_int(zero.trigger_count).is_equal(1)
	var big := QaReportArgs.parse(PackedStringArray(["--qa-report-trigger-count=9999"]))
	assert_int(big.trigger_count).is_equal(QaReportArgs.COUNT_MAX)


## 前提: record の値が不正。期待: ここでは値をそのまま持ち、ReportGate が無効側に倒す（ダイアログを出さない）。
func test_invalid_record_state_disables_gate() -> void:
	var args := QaReportArgs.parse(PackedStringArray(["--qa-report-record=bogus"]))
	var decision := ReportGate.evaluate(
		ReportGate.Inputs.new("qa", true, false, false, false, args.record_state)
	)
	assert_bool(decision.dialog_enabled).is_false()


## 前提: 観測の保管に ReportLimits.OBSERVATION_KEEP + 2 件を記録。期待: 古いものから捨てる。
## 許可リストにかけた項目が写る（未登録の API ではヘッダー・本文が出ない）。
func test_observations_keep_recent_and_fill_snapshot() -> void:
	var observations := RequestObservations.new()
	for serial in range(1, ReportLimits.OBSERVATION_KEEP + 3):
		var body := '{"trx_mailbox_id":1}'
		observations.record("POST", "/mailbox/receive", PackedStringArray(), body, 500, serial)
	var old := ReportSnapshot.new()
	observations.fill(old, 1)
	assert_bool(old.has_request).is_false()
	var latest := ReportSnapshot.new()
	observations.fill(latest, ReportLimits.OBSERVATION_KEEP + 2)
	assert_bool(latest.has_request).is_true()
	assert_int(latest.http_status).is_equal(500)
	assert_str(latest.operation).is_equal("POST /mailbox/receive")
	# serial 0 は対応なし
	var none := ReportSnapshot.new()
	observations.fill(none, 0)
	assert_bool(none.has_request).is_false()
