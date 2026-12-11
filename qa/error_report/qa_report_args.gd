## QA 通知の起動引数の解釈（client_design 8-3）。純粋関数で、OS の引数を直接は読まない（テストで引数を渡せる）。
##
## 引数（debug / QA の複製だけで意味を持つ。解釈は debug/ ではなく qa/ に置く。E2EDriver に足さない）:
##   --qa-report-record=ok|rejected|timeout|rate_limited|unreachable
##       偽の送信で録画する（e2e・ヘッドレスの中でもダイアログを出す。通信しない）
##   --qa-report-trigger=script,push
##       起動後に既知の失敗を順に起こす（script = 実行時エラー、push = push_error。コンマ区切り）
##   --qa-report-trigger-count=<回>
##       trigger の各種別を、1 秒おきに何回ずつ起こすか（既定 1。上限 COUNT_MAX）
##   --qa-report-press=<操作の列>   ダイアログのボタンを自動で押す（録画用。仕様は QaReportPress）。
##       notify / close / wait=<秒> / none をコンマ区切り。ダイアログが開くたびに先頭から実行する。
##       --qa-report-record があるときだけ有効（実際の送信は押さない）
##   --qa-report-dwell=<秒>  各操作の前の待ち（既定 2。動画で読めるようにする）
##   --qa-report-press-first-only  最初に開いたダイアログだけ操作する（2 つ目以降は何も押さず待つ。R5 の「あと N 秒」用）
## 不正な値の扱い: record は ReportGate が無効側に倒す（ここでは値をそのまま持つ）。
## trigger の知らない名前・count の不正（数字でない・0 以下）は読み飛ばして既定に戻す（録画の補助なので止めない）。
class_name QaReportArgs
extends RefCounted

const KEY_RECORD := "--qa-report-record="
const KEY_TRIGGER := "--qa-report-trigger="
const KEY_COUNT := "--qa-report-trigger-count="
const KEY_PRESS := "--qa-report-press="
const KEY_DWELL := "--qa-report-dwell="
const FLAG_PRESS_FIRST_ONLY := "--qa-report-press-first-only"

## trigger に書ける名前
const TRIGGER_SCRIPT := "script"
const TRIGGER_PUSH := "push"
const TRIGGER_NAMES: Array[String] = [TRIGGER_SCRIPT, TRIGGER_PUSH]

## count の上限（録画の補助なので、取り違えで延々と出し続けないための安全弁。仮置き）
const COUNT_MAX := 20

var record_state: String = ""
var triggers: Array[String] = []
var trigger_count: int = 1
## --e2e で始まる引数があるか（E2EDriver と同じ見方。ReportGate の入力）
var e2e: bool = false
## 自動操作（--qa-report-press。正しい書き方だけ。知らない操作は読み飛ばす）
var press: Array[String] = []
var press_dwell_sec: float = 2.0
var press_first_only: bool = false


static func parse(args: PackedStringArray) -> QaReportArgs:
	var parsed := QaReportArgs.new()
	for arg in args:
		if arg.begins_with("--e2e"):
			parsed.e2e = true
		elif arg.begins_with(KEY_RECORD):
			parsed.record_state = arg.substr(KEY_RECORD.length())
		elif arg.begins_with(KEY_TRIGGER):
			for name in arg.substr(KEY_TRIGGER.length()).split(",", false):
				var trimmed := name.strip_edges()
				if trimmed in TRIGGER_NAMES:
					parsed.triggers.append(trimmed)
		elif arg == FLAG_PRESS_FIRST_ONLY:
			parsed.press_first_only = true
		elif arg.begins_with(KEY_PRESS):
			for op in arg.substr(KEY_PRESS.length()).split(",", false):
				if QaReportPress.is_valid_op(op.strip_edges()):
					parsed.press.append(op.strip_edges())
		elif arg.begins_with(KEY_DWELL):
			var dwell := arg.substr(KEY_DWELL.length())
			if dwell.is_valid_float() and float(dwell) >= 0.0:
				parsed.press_dwell_sec = float(dwell)
		elif arg.begins_with(KEY_COUNT):
			var text := arg.substr(KEY_COUNT.length())
			if text.is_valid_int() and int(text) > 0:
				parsed.trigger_count = mini(int(text), COUNT_MAX)
	return parsed


## 起こす順の一覧（種別ごとに count 回ずつ、指定の順）。例 script,push・count 2 → [script, script, push, push]
func plan() -> Array[String]:
	var result: Array[String] = []
	for name in triggers:
		for _i in range(trigger_count):
			result.append(name)
	return result
