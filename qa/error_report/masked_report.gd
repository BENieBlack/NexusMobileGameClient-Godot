## マスク済みの値（client_design 3-2・5 節）。**ReportMasker だけが作る**。
##
## ReportBuilder はこの型だけを受け取る。型で「マスクを通ったものだけを組み立てに渡す」順序を守らせる（D-3）。
## 他の場所で new() しない（単体テストが grep で、new() を書いてよいのは ReportMasker だけと確かめる）。
## フィールドは ReportSnapshot と同じ名前・同じ意味で、全ての文字列に M1〜M11 を通した後の値。
## 違いは request_body だけ: ReportSnapshot は入れ子の辞書、こちらはマスク済みの JSON 文字列（空なら本文なし）。
class_name MaskedReport
extends RefCounted

var source: ReportSource.Value = ReportSource.Value.APP_ERROR
var kind: String = ""
var error_code: int = -1
var message: String = ""
var screen: String = ""
var operation: String = ""
var app_version: String = ""
var build: String = ""
var godot_version: String = ""
var os_name: String = ""
var model: String = ""
var occurred_at_utc: String = ""
var player_id: String = ""
var inconsistency_hint: String = ""
var has_request: bool = false
var http_status: int = -1
var request_registered: bool = false
var request_method: String = ""
var request_endpoint: String = ""
## {名前: 値}。値はマスク済みの文字列
var request_headers: Dictionary = {}
var request_query: Dictionary = {}
## マスク済みの JSON 文字列。本文が無ければ空
var request_body: String = ""
var stack_trace: String = ""
