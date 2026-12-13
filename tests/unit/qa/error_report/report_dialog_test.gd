## ReportDialog（client_design 2-3 の状態表）の単体テスト。シーンを開いて、ボタンの有効・無効と文言を確かめる。
extends GdUnitTestSuite

const SCENE := preload("res://qa/error_report/report_dialog.tscn")


func _dialog() -> ReportDialog:
	var dialog: ReportDialog = auto_free(SCENE.instantiate())
	add_child(dialog)
	return dialog


## 前提: 通知先あり・制限なし。期待: 投稿前（READY）。3 ボタンとも有効・状態ラベルは空・本文と概要が出る。
func test_ready_state() -> void:
	var dialog := _dialog()
	dialog.setup("概要の文", "投稿する全文", true, 0)
	assert_int(dialog.state()).is_equal(ReportDialog.State.READY)
	assert_bool(dialog.notify_button().visible).is_true()
	assert_bool(dialog.notify_button().disabled).is_false()
	assert_bool(dialog.copy_button().disabled).is_false()
	assert_bool(dialog.close_button().disabled).is_false()
	assert_str(dialog.status_label().text).is_equal("")
	assert_str(dialog.summary_label().text).is_equal("概要の文")
	assert_str(dialog.body_text().text).is_equal("投稿する全文")
	assert_bool(dialog.can_close()).is_true()


## 前提: 頻度制限の残り 2 秒。期待: THROTTLED で「通知」だけ無効・「あと 2 秒」。タイマーが 0 にすると READY に戻る。
func test_throttled_counts_down_to_ready() -> void:
	var dialog := _dialog()
	dialog.setup("s", "b", true, 2)
	assert_int(dialog.state()).is_equal(ReportDialog.State.THROTTLED)
	assert_bool(dialog.notify_button().disabled).is_true()
	assert_bool(dialog.copy_button().disabled).is_false()
	assert_bool(dialog.close_button().disabled).is_false()
	assert_str(dialog.status_label().text).is_equal(QaReportText.STATUS_THROTTLE % 2)
	# タイマーの 1 刻みを直接進める（待たずに回数で確かめる）
	dialog._on_tick()
	assert_str(dialog.status_label().text).is_equal(QaReportText.STATUS_THROTTLE % 1)
	dialog._on_tick()
	assert_int(dialog.state()).is_equal(ReportDialog.State.READY)
	assert_bool(dialog.notify_button().disabled).is_false()
	assert_str(dialog.status_label().text).is_equal("")


## 前提: 投稿中。期待: 「通知」「閉じる」とも無効・「コピー」は有効・閉じてはいけない（can_close が偽）。
func test_posting_state_blocks_close() -> void:
	var dialog := _dialog()
	dialog.setup("s", "b", true, 0)
	dialog.show_posting()
	assert_int(dialog.state()).is_equal(ReportDialog.State.POSTING)
	assert_bool(dialog.notify_button().disabled).is_true()
	assert_bool(dialog.close_button().disabled).is_true()
	assert_bool(dialog.copy_button().disabled).is_false()
	assert_bool(dialog.can_close()).is_false()
	assert_str(dialog.status_label().text).is_equal(QaReportText.STATUS_POSTING)


## 前提: 成功。期待: 「通知しました」・「通知」無効（重複投稿を避ける）・「閉じる」有効。自動では閉じない。
func test_done_state() -> void:
	var dialog := _dialog()
	dialog.setup("s", "b", true, 0)
	dialog.show_posting()
	dialog.show_result(PostOutcome.Value.OK, 200, 30)
	assert_int(dialog.state()).is_equal(ReportDialog.State.DONE)
	assert_str(dialog.status_label().text).is_equal(QaReportText.POST_OK)
	assert_bool(dialog.notify_button().disabled).is_true()
	assert_bool(dialog.close_button().disabled).is_false()


## 前提: 失敗（拒否 HTTP 500）。期待: 理由の文（番号入り）が出る。制限中は「通知」無効で「あと N 秒」が続き、
## 制限が終われば「通知」が再び有効（自動では再送しない）。
func test_failed_state_reenables_after_throttle() -> void:
	var dialog := _dialog()
	dialog.setup("s", "b", true, 0)
	dialog.show_posting()
	dialog.show_result(PostOutcome.Value.REJECTED, 500, 1)
	assert_int(dialog.state()).is_equal(ReportDialog.State.FAILED)
	assert_str(dialog.status_label().text).contains(QaReportText.POST_REJECTED % 500)
	assert_str(dialog.status_label().text).contains(QaReportText.STATUS_THROTTLE % 1)
	assert_bool(dialog.notify_button().disabled).is_true()
	assert_bool(dialog.close_button().disabled).is_false()
	dialog._on_tick()
	assert_bool(dialog.notify_button().disabled).is_false()
	assert_str(dialog.status_label().text).is_equal(QaReportText.POST_REJECTED % 500)


## 前提: 失敗の 5 種類。期待: それぞれ設計 2-3 の文言（PostOutcome.message_of）が状態ラベルに出る。
func test_failure_messages() -> void:
	var dialog := _dialog()
	for outcome in [
		PostOutcome.Value.UNREACHABLE,
		PostOutcome.Value.TIMEOUT,
		PostOutcome.Value.RATE_LIMITED,
		PostOutcome.Value.REDIRECTED,
		PostOutcome.Value.INVALID_CONFIG,
	]:
		dialog.setup("s", "b", true, 0)
		dialog.show_result(outcome, 0, 0)
		assert_str(dialog.status_label().text).is_equal(PostOutcome.message_of(outcome, 0))


## 前提: 通知先なし（H-18）。期待: 「通知」を出さない・状態ラベル「通知先が設定されていません」・コピーと閉じるは出る。
func test_no_sender_hides_notify_button() -> void:
	var dialog := _dialog()
	dialog.setup("s", "b", false, 0)
	assert_int(dialog.state()).is_equal(ReportDialog.State.NO_SENDER)
	assert_bool(dialog.notify_button().visible).is_false()
	assert_bool(dialog.copy_button().visible).is_true()
	assert_bool(dialog.close_button().visible).is_true()
	assert_str(dialog.status_label().text).is_equal(QaReportText.STATUS_NO_WEBHOOK)


## 前提: 開き直す（setup をもう一度）。期待: 前回の状態（投稿中・失敗の文）を引き継がない。
func test_setup_resets_previous_state() -> void:
	var dialog := _dialog()
	dialog.setup("s", "b", true, 0)
	dialog.show_result(PostOutcome.Value.TIMEOUT, 0, 0)
	dialog.setup("s2", "b2", true, 0)
	assert_int(dialog.state()).is_equal(ReportDialog.State.READY)
	assert_str(dialog.status_label().text).is_equal("")


## 前提: 3 つのボタン。期待: 押すと、通知は notify_requested・閉じるは close_requested が出る。
func test_buttons_emit_signals() -> void:
	var dialog := _dialog()
	dialog.setup("s", "b", true, 0)
	var counts := {"notify": 0, "close": 0}
	dialog.notify_requested.connect(func() -> void: counts["notify"] += 1)
	dialog.close_requested.connect(func() -> void: counts["close"] += 1)
	dialog.notify_button().pressed.emit()
	dialog.close_button().pressed.emit()
	assert_int(counts["notify"]).is_equal(1)
	assert_int(counts["close"]).is_equal(1)


## 前提: 長い本文を入れて、全面の大きさで表示する。期待: ラベル・本文・ボタンの幅が 0 に潰れていない（size.x > 0）。
## review-checklists の S5 の観点（autowrap のラベルが親の幅を得られず 1 文字幅になる不具合）。
func test_labels_do_not_collapse() -> void:
	var dialog := _dialog()
	dialog.setup("概要の文はとても長い" + "あ".repeat(60), "本文\n".repeat(80), true, 0)
	dialog.show_result(PostOutcome.Value.REJECTED, 500, 0)
	await await_idle_frame()
	await await_idle_frame()
	for control: Control in [
		dialog.summary_label(),
		dialog.status_label(),
		dialog.body_text(),
		dialog.notify_button(),
		dialog.copy_button(),
		dialog.close_button(),
	]:
		assert_float(control.size.x).is_greater(100.0)
	# 全面を覆う（画面の幅の大半）
	assert_float(dialog.size.x).is_greater(500.0)
