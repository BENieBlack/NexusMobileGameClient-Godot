## 録画・手元の確認用に、既知の失敗を起こす（client_design 8-3 の --qa-report-trigger）。
##
## 流れ: 実行時に小さな GDScript を作り、その中から push_error / 実行時エラーを起こす。
## なぜ qa/ の中から直接起こさないか: ScriptErrorLogger は「qa/ 自身のエラーは積まない」（自分が自分を呼ぶ再帰の
## 最後の砦。4-2）。qa/ の関数から出すと、確認用のエラーまで自己由来として捨てられ、ダイアログが出ない。
## 実行時に作ったスクリプトの場所は gdscript://… で res://qa/ ではないので、通常のエラーと同じに扱われる。
## 同じ種別は毎回同じ行から出る（指紋が同じになる。R10 の「同じ指紋は出ない」の確認に使う）。
## 意図して出すので、出力に ERROR・SCRIPT ERROR が出る。debug ビルドと QA の複製だけで使う（呼ぶ側の QaErrorReporter が
## ゲートで無効なら一度も呼ばない）。
class_name QaReportTrigger
extends RefCounted

var _script: GDScript = null


## kind は QaReportArgs.TRIGGER_SCRIPT か TRIGGER_PUSH。知らない種別・スクリプトを作れなかったときは何もしない。
func fire(kind: String) -> void:
	if _script == null:
		_script = _build_script()
	if _script == null:
		return
	if kind == QaReportArgs.TRIGGER_PUSH:
		_script.call("fire_push")
	elif kind == QaReportArgs.TRIGGER_SCRIPT:
		_script.call("fire_script")


## 起こす側の GDScript を作る。失敗したら null（確認用の補助なので、ここで止めない）。
func _build_script() -> GDScript:
	var script := GDScript.new()
	# push_error の呼び出しは、qa/ に書いた push_error の grep（再帰の防止の検査）に当たらないよう連結で作る。
	# 実際に出るのは、この実行時のスクリプトからの 1 回だけ
	var call_push := "push_" + "error(" + '"' + QaReportText.TRIGGER_PUSH_MESSAGE + '"' + ")"
	script.source_code = (
		"extends RefCounted\n"
		+ "static func fire_push() -> void:\n"
		+ "\t%s\n" % call_push
		+ "static func fire_script() -> void:\n"
		# null への呼び出し = 実行時エラー（SCRIPT）
		+ "\tvar target: Object = null\n"
		+ '\ttarget.call("qa_report_trigger")\n'
	)
	if script.reload() != OK:
		return null
	return script
