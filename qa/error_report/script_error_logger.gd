## 実行時のログ（B 系統。client_design 4-1・4-2）を拾う Logger。OS.add_logger で登録する。
##
## 役割は **キューに積むだけ**。Logger は呼び出し元のスレッドで同期的に呼ばれうるので、ここで Control や
## HTTPRequest を触る・マスクする・ダイアログを開く・push_* や print を呼ぶことは一切しない
## （スレッドの競合と、ログがさらにログを呼ぶ再帰になるため）。取り出して処理するのは QaErrorReporter の主スレッド。
## 積む条件:
##   - error_type が ERROR（push_error）か SCRIPT（実行時エラー）。WARNING・SHADER は積まない
##   - 発生元が res://qa/ のものは積まない（qa/ 自身のエラーが自分を呼ぶ再帰の最後の砦）。
##     push_error は engine の C++ の場所（file）で届くので、file に加えてバックトレースの先頭の GDScript の
##     場所も見る（push_error を qa/ の関数から呼んだ場合を弾くため）
##   - 積む受付（set_accepting）が閉じている間（QaErrorReporter が処理中）は積まない（処理中に出た自己由来のログを捨てる。4-2 ②）
##   - キューは QUEUE_MAX まで。超えた分は捨てる（毎フレーム出るエラーの保護）
## キューの 1 件の形（Dictionary）: {source: ReportSource.Value, function, file, line, message, backtrace}
##   file・line は「発生元の場所」。バックトレースがあれば先頭の GDScript の場所、無ければ Logger の file・line。
class_name ScriptErrorLogger
extends Logger

## 自己由来とみなす場所の接頭辞
const SELF_PREFIX := "res://qa/"

## 受付を閉じている間（false）は積まない（処理中の自己由来のログを捨てるため。Mutex の中で読み書きする）
var _accepting: bool = true

var _mutex := Mutex.new()
var _queue: Array[Dictionary] = []


func _log_error(
	function: String,
	file: String,
	line: int,
	code: String,
	rationale: String,
	_editor_notify: bool,
	error_type: int,
	script_backtraces: Array[ScriptBacktrace]
) -> void:
	# --- 1. 対象の種別か（WARNING・SHADER は想定外ではない） ---
	var source: ReportSource.Value
	if error_type == Logger.ERROR_TYPE_ERROR:
		source = ReportSource.Value.PUSH_ERROR
	elif error_type == Logger.ERROR_TYPE_SCRIPT:
		source = ReportSource.Value.SCRIPT_ERROR
	else:
		return
	# --- 2. 発生元の場所を決め、自己由来を弾く ---
	var origin_file := file
	var origin_line := line
	var backtrace_text := ""
	for backtrace in script_backtraces:
		backtrace_text += backtrace.format()
	if not script_backtraces.is_empty() and script_backtraces[0].get_frame_count() > 0:
		origin_file = script_backtraces[0].get_frame_file(0)
		origin_line = script_backtraces[0].get_frame_line(0)
	if file.begins_with(SELF_PREFIX) or origin_file.begins_with(SELF_PREFIX):
		return
	# --- 3. 文言（code が本文、rationale が補足。どちらも空でありうる） ---
	var message := code
	if rationale != "":
		message = rationale if code == "" else code + " " + rationale
	# --- 4. キューへ（Mutex で守る。上限を超えたら捨てる） ---
	_mutex.lock()
	if _accepting and _queue.size() < ReportLimits.QUEUE_MAX:
		(
			_queue
			. append(
				{
					"source": source,
					"function": function,
					"file": origin_file,
					"line": origin_line,
					"message": message,
					"backtrace": backtrace_text,
				}
			)
		)
	_mutex.unlock()


## 取り出す（先頭から最大 max_count 件）。主スレッドから呼ぶ。
func take(max_count: int) -> Array[Dictionary]:
	var taken: Array[Dictionary] = []
	_mutex.lock()
	while not _queue.is_empty() and taken.size() < max_count:
		taken.append(_queue.pop_front())
	_mutex.unlock()
	return taken


func size() -> int:
	_mutex.lock()
	var count := _queue.size()
	_mutex.unlock()
	return count


## 処理の最中・最後に呼ぶ。積んであるものを全部捨てる（処理中に出た自己由来のログを残さない）
func clear() -> void:
	_mutex.lock()
	_queue.clear()
	_mutex.unlock()


## 積むかどうかを切り替える（処理中は false）
func set_accepting(value: bool) -> void:
	_mutex.lock()
	_accepting = value
	_mutex.unlock()
