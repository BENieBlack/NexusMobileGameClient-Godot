## ScriptErrorLogger（client_design 4-2）の単体テスト。_log_error を偽の引数で直接呼ぶ（OS.add_logger はしない）。
extends GdUnitTestSuite

const NO_TRACES: Array[ScriptBacktrace] = []


func _log(
	logger: ScriptErrorLogger,
	error_type: int,
	file: String = "res://core/x.gd",
	line: int = 10,
	code: String = "壊れた",
	rationale: String = ""
) -> void:
	logger._log_error("fn", file, line, code, rationale, false, error_type, NO_TRACES)


## 前提: ERROR・SCRIPT・WARNING・SHADER の 4 種。期待: ERROR と SCRIPT だけが積まれ、発生元が正しく分かれる。
func test_only_error_and_script_are_queued() -> void:
	var logger := ScriptErrorLogger.new()
	_log(logger, Logger.ERROR_TYPE_ERROR)
	_log(logger, Logger.ERROR_TYPE_SCRIPT)
	_log(logger, Logger.ERROR_TYPE_WARNING)
	_log(logger, Logger.ERROR_TYPE_SHADER)
	var items := logger.take(10)
	assert_int(items.size()).is_equal(2)
	assert_int(items[0]["source"]).is_equal(ReportSource.Value.PUSH_ERROR)
	assert_int(items[1]["source"]).is_equal(ReportSource.Value.SCRIPT_ERROR)
	assert_str(items[0]["message"]).is_equal("壊れた")
	assert_int(logger.size()).is_equal(0)


## 前提: file が res://qa/ で始まる呼び出しと、それ以外。期待: qa/ のものは積まれず、他は積まれる（自己由来の除外）。
func test_qa_origin_is_not_queued() -> void:
	var logger := ScriptErrorLogger.new()
	_log(logger, Logger.ERROR_TYPE_SCRIPT, "res://qa/error_report/qa_error_reporter.gd")
	_log(logger, Logger.ERROR_TYPE_SCRIPT, "res://qa_other/x.gd")
	_log(logger, Logger.ERROR_TYPE_SCRIPT, "res://core/x.gd")
	assert_int(logger.size()).is_equal(2)


## 前提: キューの上限（QUEUE_MAX）を超えて積む。期待: 上限までで、超えた分は捨てる。
func test_queue_is_capped() -> void:
	var logger := ScriptErrorLogger.new()
	for i in range(ReportLimits.QUEUE_MAX + 5):
		_log(logger, Logger.ERROR_TYPE_ERROR, "res://core/x.gd", i)
	assert_int(logger.size()).is_equal(ReportLimits.QUEUE_MAX)
	# 取り出しは先頭から指定の件数まで
	assert_int(logger.take(3).size()).is_equal(3)
	assert_int(logger.size()).is_equal(ReportLimits.QUEUE_MAX - 3)


## 前提: 受付を閉じる（QaErrorReporter の処理中）。期待: 積まれない。開け直せば積まれる。clear で空になる。
func test_accepting_gate_and_clear() -> void:
	var logger := ScriptErrorLogger.new()
	logger.set_accepting(false)
	_log(logger, Logger.ERROR_TYPE_ERROR)
	assert_int(logger.size()).is_equal(0)
	logger.set_accepting(true)
	_log(logger, Logger.ERROR_TYPE_ERROR)
	assert_int(logger.size()).is_equal(1)
	logger.clear()
	assert_int(logger.size()).is_equal(0)


## 前提: code と rationale の組み合わせ。期待: どちらかだけならそれ、両方なら「code rationale」。
func test_message_joins_code_and_rationale() -> void:
	var logger := ScriptErrorLogger.new()
	_log(logger, Logger.ERROR_TYPE_ERROR, "res://core/x.gd", 1, "a", "")
	_log(logger, Logger.ERROR_TYPE_ERROR, "res://core/x.gd", 1, "", "b")
	_log(logger, Logger.ERROR_TYPE_ERROR, "res://core/x.gd", 1, "a", "b")
	var messages: Array = []
	for item in logger.take(10):
		messages.append(item["message"])
	assert_array(messages).is_equal(["a", "b", "a b"])
