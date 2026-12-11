## 通知の発生元の列挙（error-report-to-slack client_design 3-2・4-1）。
##
## A 系統は ErrorView が出す AppError（APP_ERROR）、B 系統は実行時のログ（Logger）で、
## 実行時エラー（SCRIPT_ERROR）と push_error（PUSH_ERROR）に分ける。
## WARNING 型（push_warning）は想定外ではないので、発生元に含めない（4-1）。
class_name ReportSource
extends RefCounted

enum Value {
	APP_ERROR,
	SCRIPT_ERROR,
	PUSH_ERROR,
}


## 投稿の `source:` 欄に書く固定の名前。Bot が取り出すので、変えない。
static func label(source: Value) -> String:
	match source:
		Value.APP_ERROR:
			return "app_error"
		Value.SCRIPT_ERROR:
			return "script_error"
		Value.PUSH_ERROR:
			return "push_error"
	# 列挙に値が足されて、ここが更新されていないとき。空にして投稿は止めない（欄が空になるだけ）
	return ""
