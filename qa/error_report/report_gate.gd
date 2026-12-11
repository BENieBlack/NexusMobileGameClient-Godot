## 有効化の判別（client_design 8-1。要件 F1・Q13）。**1 か所**。純粋関数。
##
## QaErrorReporter はこの結果だけを見て動く。入力は値（6 つ）で、環境から取る処理は呼び出し側にある。
## 式:
##   visible_ok       = build_kind == "qa" または is_debug_build   （QA の複製、または開発の実行）
##   suppressed       = (e2e_args または headless) かつ record_state が空
##   dialog_enabled   = visible_ok かつ not suppressed
##   sender_kind      = dialog_enabled が偽なら NONE
##                      record_state が空でないなら FAKE（webhook_valid を要求しない。偽の送信だけにつなぐ）
##                      それ以外は webhook_valid かつ not e2e_args かつ not headless なら REAL、でなければ NONE
##   button_enabled   = sender_kind != NONE
## webhook が無くてもダイアログは出す（人の決定 H-1。2026-12-11）。ボタンは出さない（仮置き H-18）。
## 判別の途中で値が取れない（null・不正な入力）ときは、無効側（何も出さない）に倒す。
class_name ReportGate
extends RefCounted

enum SenderKind {
	NONE,
	## 実際の Slack へ送る
	REAL,
	## 偽の送信（録画用。通信しない）
	FAKE,
}

## --qa-report-record=<状態> に書ける値（8-3）。これ以外は不正な入力として無効側に倒す
const RECORD_STATES: Array[String] = ["ok", "rejected", "timeout", "rate_limited", "unreachable"]

const BUILD_KIND_QA := "qa"


## 判別の入力（6 つ）。既定は全て「満たさない」側。
class Inputs:
	extends RefCounted
	## QaBuildInfo.KIND（QA の複製では "qa"、git の版・開発の実行では ""）
	var build_kind: String = ""
	## OS.is_debug_build()
	var is_debug_build: bool = false
	## ReportWebhookSource.resolve の結果が WebhookUrl の検査を通ったか
	var webhook_valid: bool = false
	## コマンドライン引数に --e2e で始まるものがあるか
	var e2e_args: bool = false
	## DisplayServer.get_name() == "headless"
	var headless: bool = false
	## --qa-report-record=<状態> の値。無ければ ""
	var record_state: String = ""

	func _init(
		p_build_kind: String = "",
		p_is_debug_build: bool = false,
		p_webhook_valid: bool = false,
		p_e2e_args: bool = false,
		p_headless: bool = false,
		p_record_state: String = ""
	) -> void:
		build_kind = p_build_kind
		is_debug_build = p_is_debug_build
		webhook_valid = p_webhook_valid
		e2e_args = p_e2e_args
		headless = p_headless
		record_state = p_record_state


## 判別の結果（Decision。Result は共通の型の名前と衝突するので使わない）。既定は無効側（何も出さない）。
class Decision:
	extends RefCounted
	var dialog_enabled: bool = false
	var sender_kind: SenderKind = SenderKind.NONE
	var button_enabled: bool = false


## 入力から結果を決める。null・不正な record_state は無効側（既定の Decision）を返す。
static func evaluate(inputs: Inputs) -> Decision:
	var result := Decision.new()
	if inputs == null:
		return result
	if inputs.record_state != "" and not (inputs.record_state in RECORD_STATES):
		return result
	var recording := inputs.record_state != ""
	var visible_ok := inputs.build_kind == BUILD_KIND_QA or inputs.is_debug_build
	var suppressed := (inputs.e2e_args or inputs.headless) and not recording
	result.dialog_enabled = visible_ok and not suppressed
	if not result.dialog_enabled:
		return result
	if recording:
		result.sender_kind = SenderKind.FAKE
	elif inputs.webhook_valid and not inputs.e2e_args and not inputs.headless:
		result.sender_kind = SenderKind.REAL
	result.button_enabled = result.sender_kind != SenderKind.NONE
	return result
