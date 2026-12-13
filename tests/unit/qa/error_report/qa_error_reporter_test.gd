## QaErrorReporter（結び。client_design 4 節・8-1）の単体テスト。
## オートロードの実体ではなく、テストが作ったインスタンスを使う（headless なので _ready は何もしない）。
## 時計・今の画面は注入し、OS.add_logger と ApiClient の観測は設定しない（activate の hook_globals = false）。
## 通信は偽の transport で、実際の通信はしない。
extends GdUnitTestSuite

const REPORTER_SCRIPT := preload("res://qa/error_report/qa_error_reporter.gd")

var _now: Array[int] = [0]
var _scene: Control
var _anchor: Label
## EventBus.app_error_shown を数える（再帰しないことの確認）
var _shown_count: Array[int] = [0]
## 偽の transport が返す値
var _transport_reply: Dictionary = {"result": HTTPRequest.RESULT_SUCCESS, "status": 200}


func _clock() -> int:
	return _now[0]


func _current_scene() -> Node:
	return _scene


## 通知先ありの本番相当の判定（sender は FAKE で作り、transport を即時の偽に差し替える）
func _reporter(
	sender_kind := ReportGate.SenderKind.FAKE,
	press: Array[String] = [],
	first_only := false,
	record_state := "ok"
) -> Node:
	_now[0] = 100000
	_scene = auto_free(Control.new())
	_scene.scene_file_path = ""
	_anchor = Label.new()
	_scene.add_child(_anchor)
	add_child(_scene)
	var reporter: Node = auto_free(REPORTER_SCRIPT.new())
	reporter.clock = _clock
	reporter.scene_getter = _current_scene
	add_child(reporter)
	var decision := ReportGate.Decision.new()
	decision.dialog_enabled = true
	decision.sender_kind = sender_kind
	decision.button_enabled = sender_kind != ReportGate.SenderKind.NONE
	var args := QaReportArgs.new()
	args.record_state = record_state
	args.press = press
	args.press_dwell_sec = 0.0
	args.press_first_only = first_only
	reporter.activate(decision, "", args, false)
	if reporter._sender != null:
		reporter._sender.transport = _instant_transport
	return reporter


func _instant_transport(_u: String, _h: PackedStringArray, _b: String, _t: float) -> Dictionary:
	return _transport_reply


func _error(kind: AppError.Kind, code: int = -1) -> AppError:
	var error := AppError.new(kind, "m")
	error.error_code = code
	return error


func _emit(error: AppError, anchor: Variant = null) -> void:
	EventBus.app_error_shown.emit(error, _anchor if anchor == null else anchor)


## 前提: 想定外（SERVER_ERROR）を画面の中のラベルから出す。期待: ダイアログが開き、本文に種別が出る。
func test_unexpected_error_opens_dialog() -> void:
	var reporter := _reporter()
	_emit(_error(AppError.Kind.SERVER_ERROR))
	assert_bool(reporter._host.is_open()).is_true()
	assert_str(reporter._dialog.body_text().text).contains("kind: SERVER_ERROR")
	assert_bool(reporter._dialog.notify_button().visible).is_true()


## 前提: 想定外でない種別（待てば直る・業務・セッション切れなど）。期待: 何も起きない（5-1 の対象外）。
func test_expected_kinds_do_nothing() -> void:
	var reporter := _reporter()
	for kind in [
		AppError.Kind.NETWORK,
		AppError.Kind.MAINTENANCE,
		AppError.Kind.SERVER_BUSY,
		AppError.Kind.RATE_LIMITED,
		AppError.Kind.CONFLICT,
		AppError.Kind.BUSINESS,
		AppError.Kind.SESSION_EXPIRED,
		AppError.Kind.SIGNATURE,
		AppError.Kind.LOCAL,
	]:
		_emit(_error(kind))
		assert_bool(reporter._host.is_open()).is_false()


## 前提: 起点が今の画面の外（別の木・解放前）にある。期待: 開かない（遷移の途中・取りこぼしの保険。2-2）。
func test_anchor_outside_current_scene_does_not_open() -> void:
	var reporter := _reporter()
	var stray: Label = auto_free(Label.new())
	add_child(stray)
	_emit(_error(AppError.Kind.SERVER_ERROR), stray)
	assert_bool(reporter._host.is_open()).is_false()
	# 今の画面が無い（遷移の途中）ときも開かない
	reporter.scene_getter = func() -> Node: return null
	_emit(_error(AppError.Kind.PARSE), _anchor)
	assert_bool(reporter._host.is_open()).is_false()


## 前提: ダイアログが開いている間に別のエラーが来る。期待: 重ねない（本文は最初のまま）。
## 閉じたあと、同じ指紋は 10 秒は出ず、指紋の違うものは出る。10 秒たてば同じ指紋も出る。
func test_open_dialog_is_not_stacked_and_fingerprints_are_suppressed() -> void:
	var reporter := _reporter()
	_emit(_error(AppError.Kind.SERVER_ERROR, 1))
	_emit(_error(AppError.Kind.PARSE, 2))
	assert_str(reporter._dialog.body_text().text).contains("kind: SERVER_ERROR")
	reporter._host.close()
	# 開いている間に来た PARSE も指紋は記録済み: 閉じた直後の同じものは出ない
	_emit(_error(AppError.Kind.PARSE, 2))
	assert_bool(reporter._host.is_open()).is_false()
	# 同じ指紋（SERVER_ERROR・コード 1）も出ない
	_emit(_error(AppError.Kind.SERVER_ERROR, 1))
	assert_bool(reporter._host.is_open()).is_false()
	# 指紋の違うもの（VALIDATION）は出る
	_emit(_error(AppError.Kind.VALIDATION, 3))
	assert_bool(reporter._host.is_open()).is_true()
	reporter._host.close()
	# 抑制の秒数がたてば、同じ指紋もまた出る
	_now[0] += ReportLimits.FINGERPRINT_SUPPRESS_SEC * 1000
	_emit(_error(AppError.Kind.SERVER_ERROR, 1))
	assert_bool(reporter._host.is_open()).is_true()


## 前提: 同じ AppError の参照が続けて来る（ErrorView が弾かない再表示）。期待: 2 回目は無視（指紋の期限が切れていても）。
func test_same_error_reference_is_ignored() -> void:
	var reporter := _reporter()
	var error := _error(AppError.Kind.SERVER_ERROR, 7)
	_emit(error)
	reporter._host.close()
	_now[0] += ReportLimits.FINGERPRINT_SUPPRESS_SEC * 1000
	_emit(error)
	assert_bool(reporter._host.is_open()).is_false()
	# 別の参照になれば（同じ内容でも）出る
	_emit(_error(AppError.Kind.SERVER_ERROR, 7))
	assert_bool(reporter._host.is_open()).is_true()


## 前提: 「通知」を押して投稿中（偽 transport が 1 フレーム待つ）に SESSION_EXPIRED が来る。
## 期待: ゲートを見ずに閉じ、transport が返したあとも結果は表示されない（捨てる）。頻度制限だけは進む。
func test_session_expired_closes_even_while_posting() -> void:
	var reporter := _reporter()
	reporter._sender.transport = func(
		_u: String, _h: PackedStringArray, _b: String, _t: float
	) -> Dictionary:
		await get_tree().process_frame
		return {"result": HTTPRequest.RESULT_SUCCESS, "status": 200}
	_emit(_error(AppError.Kind.SERVER_ERROR))
	reporter._dialog.notify_button().pressed.emit()
	assert_int(reporter._dialog.state()).is_equal(ReportDialog.State.POSTING)
	assert_bool(reporter._dialog.can_close()).is_false()
	EventBus.session_expired.emit()
	assert_bool(reporter._host.is_open()).is_false()
	await await_millis(100)
	# 結果は表示されない（ダイアログは POSTING のまま。DONE にならない）
	assert_int(reporter._dialog.state()).is_equal(ReportDialog.State.POSTING)
	assert_bool(reporter._throttle.is_blocked()).is_true()


## 前提: 開いたあと、current_scene が別のものに替わる。期待: _process がダイアログを閉じる。
func test_scene_change_closes_dialog() -> void:
	var reporter := _reporter()
	_emit(_error(AppError.Kind.SERVER_ERROR))
	assert_bool(reporter._host.is_open()).is_true()
	var other: Control = auto_free(Control.new())
	add_child(other)
	reporter.scene_getter = func() -> Node: return other
	reporter._process(0.0)
	assert_bool(reporter._host.is_open()).is_false()


## 前提: Logger のキューに push_error 由来の 1 件が積まれる。期待: _process が取り出し、
## ダイアログに source: push_error が出る。同じ指紋は出ない。
func test_log_queue_opens_dialog() -> void:
	var reporter := _reporter()
	var logger: ScriptErrorLogger = reporter._logger
	logger._log_error("f", "res://core/x.gd", 5, "壊れた", "", false, Logger.ERROR_TYPE_ERROR, [])
	reporter._process(0.0)
	assert_bool(reporter._host.is_open()).is_true()
	assert_str(reporter._dialog.body_text().text).contains("source: push_error")
	reporter._host.close()
	logger._log_error("f", "res://core/x.gd", 5, "壊れた", "", false, Logger.ERROR_TYPE_ERROR, [])
	reporter._process(0.0)
	assert_bool(reporter._host.is_open()).is_false()


## 前提: 処理中（_begin〜_end）に Logger へログが積まれる。期待: 捨てる。処理が終われば受け付ける
## （処理中に出た自己由来のログが、また通知を呼ぶ再帰を防ぐ。4-2 ②）。
func test_logs_during_processing_are_dropped() -> void:
	var reporter := _reporter()
	var logger: ScriptErrorLogger = reporter._logger
	reporter._begin()
	logger._log_error("f", "res://core/x.gd", 1, "自己由来", "", false, Logger.ERROR_TYPE_ERROR, [])
	assert_int(logger.size()).is_equal(0)
	reporter._end()
	logger._log_error("f", "res://core/x.gd", 1, "通常", "", false, Logger.ERROR_TYPE_ERROR, [])
	assert_int(logger.size()).is_equal(1)


## 前提: 「通知」を押し、投稿が失敗（HTTP 500）する。期待: 理由はダイアログに出るだけで、
## EventBus.app_error_shown・session_expired を出さない（再帰しない）。頻度制限が始まり、押し直せない。
func test_post_failure_does_not_emit_events_and_starts_throttle() -> void:
	var reporter := _reporter()
	_transport_reply = {"result": HTTPRequest.RESULT_SUCCESS, "status": 500}
	_shown_count[0] = 0
	var counter := func(_e: AppError, _a: Variant) -> void: _shown_count[0] += 1
	EventBus.app_error_shown.connect(counter)
	_emit(_error(AppError.Kind.SERVER_ERROR))  # 1 回目（カウンターもこれを数える）
	assert_int(_shown_count[0]).is_equal(1)
	reporter._dialog.notify_button().pressed.emit()
	await await_idle_frame()
	assert_int(reporter._dialog.state()).is_equal(ReportDialog.State.FAILED)
	assert_str(reporter._dialog.status_label().text).contains(QaReportText.POST_REJECTED % 500)
	# 投稿の失敗で、app_error_shown は増えていない
	assert_int(_shown_count[0]).is_equal(1)
	EventBus.app_error_shown.disconnect(counter)
	assert_bool(reporter._throttle.is_blocked()).is_true()
	# 制限中は押しても送らない
	reporter._dialog.notify_button().pressed.emit()
	await await_idle_frame()
	assert_int(reporter._dialog.state()).is_equal(ReportDialog.State.FAILED)


## 前提: 投稿が成功する。期待: 「通知しました」。頻度制限をまたいだ次のダイアログでも制限が効いている（グローバル）。
func test_post_success_and_global_throttle() -> void:
	var reporter := _reporter()
	_transport_reply = {"result": HTTPRequest.RESULT_SUCCESS, "status": 200}
	_emit(_error(AppError.Kind.SERVER_ERROR, 1))
	reporter._dialog.notify_button().pressed.emit()
	await await_idle_frame()
	assert_int(reporter._dialog.state()).is_equal(ReportDialog.State.DONE)
	reporter._host.close()
	_emit(_error(AppError.Kind.VALIDATION, 2))
	assert_int(reporter._dialog.state()).is_equal(ReportDialog.State.THROTTLED)
	assert_bool(reporter._dialog.notify_button().disabled).is_true()


## 前提: 通知先なし（sender_kind = NONE）。期待: ダイアログは開くが「通知」は出ない（H-1・H-18）。
func test_no_sender_opens_dialog_without_notify_button() -> void:
	var reporter := _reporter(ReportGate.SenderKind.NONE)
	_emit(_error(AppError.Kind.SERVER_ERROR))
	assert_bool(reporter._host.is_open()).is_true()
	assert_bool(reporter._dialog.notify_button().visible).is_false()
	assert_str(reporter._dialog.status_label().text).is_equal(QaReportText.STATUS_NO_WEBHOOK)


## 前提: ダイアログを開いて、戻る操作（Android）を送る。期待: 投稿中でなければ閉じる。投稿中は無視する（案 A）。
func test_back_request_closes_unless_posting() -> void:
	var reporter := _reporter()
	_emit(_error(AppError.Kind.SERVER_ERROR))
	reporter._dialog.show_posting()
	reporter._host.handle_back_request()
	assert_bool(reporter._host.is_open()).is_true()
	reporter._dialog.setup("s", "b", true, 0)
	reporter._host.handle_back_request()
	assert_bool(reporter._host.is_open()).is_false()


## 前提: ダイアログの CanvasLayer。期待: Toast（100）より上の 101 以上（H-17）。
func test_dialog_layer_is_above_toast() -> void:
	var reporter := _reporter()
	var layer := reporter._host.get_parent() as CanvasLayer
	assert_int(layer.layer).is_greater(100)


## 前提: 判別が無効（ヘッドレスの通常の起動 = テストの実行）。期待: _ready は何もしない
## （ホスト・Logger・EventBus の購読を作らない。製品と同じ挙動。8-1）。
func test_disabled_reporter_does_nothing() -> void:
	var reporter: Node = auto_free(REPORTER_SCRIPT.new())
	add_child(reporter)
	assert_object(reporter._host).is_null()
	for connection in EventBus.app_error_shown.get_connections():
		assert_bool(connection["callable"].get_object() == reporter).is_false()


## 前提: --qa-report-press=notify,close（dwell 0）・record あり・偽の送信が成功する。
## 期待: ダイアログが開くと _process が「通知」を押し、投稿の完了を待って（投稿中は「閉じる」が無効）閉じる。
func test_press_sequence_notifies_then_closes() -> void:
	var reporter := _reporter(ReportGate.SenderKind.FAKE, ["notify", "close"])
	_emit(_error(AppError.Kind.SERVER_ERROR))
	assert_bool(reporter._host.is_open()).is_true()
	for i in range(10):
		reporter._process(0.1)
		await await_idle_frame()
	assert_bool(reporter._host.is_open()).is_false()
	assert_bool(reporter._throttle.is_blocked()).is_true()


## 前提: 「通知」が非表示（通知先なし）。期待: 押さずに待ち続け、開いたまま（disabled・非表示のボタンは押さない）。
func test_press_waits_when_notify_is_not_available() -> void:
	var reporter := _reporter(ReportGate.SenderKind.NONE, ["notify", "close"])
	_emit(_error(AppError.Kind.SERVER_ERROR))
	for i in range(10):
		reporter._process(0.1)
		await await_idle_frame()
	assert_bool(reporter._host.is_open()).is_true()
	assert_int(reporter._dialog.state()).is_equal(ReportDialog.State.NO_SENDER)


## 前提: --qa-report-press-first-only。期待: 1 つ目のダイアログは操作されて閉じ、2 つ目は何も押されずに開いたまま。
func test_press_first_only_leaves_second_dialog_alone() -> void:
	var reporter := _reporter(ReportGate.SenderKind.FAKE, ["close"], true)
	_emit(_error(AppError.Kind.SERVER_ERROR, 1))
	reporter._process(0.1)
	assert_bool(reporter._host.is_open()).is_false()
	_emit(_error(AppError.Kind.VALIDATION, 2))
	for i in range(5):
		reporter._process(0.1)
	assert_bool(reporter._host.is_open()).is_true()


## 前提: record の指定が無い（press だけ）。期待: 自動操作は有効にならない（実際の送信を自動で押させない）。
func test_press_requires_record_state() -> void:
	var reporter := _reporter(ReportGate.SenderKind.FAKE, ["close"], false, "")
	_emit(_error(AppError.Kind.SERVER_ERROR))
	for i in range(5):
		reporter._process(0.1)
	assert_bool(reporter._host.is_open()).is_true()


## 前提: ゲートが無効（ヘッドレスの通常起動）で press の引数がある。期待: _ready は何も作らず、_process も何もしない。
func test_press_does_nothing_when_gate_is_disabled() -> void:
	var reporter: Node = auto_free(REPORTER_SCRIPT.new())
	add_child(reporter)
	reporter._process(1.0)
	assert_object(reporter._host).is_null()
	assert_object(reporter._press).is_null()
