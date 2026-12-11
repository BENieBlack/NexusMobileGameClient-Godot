## 投稿の文字列の組み立てと切り詰め（client_design 5-4・5-5。要件 F14・F16・Q3・Q11）。
## MaskedReport → Slack の text。
##
## 順序の不変条件（D-3）: マスク（ReportMasker）→ 組み立て → 切り詰め。受け取るのは MaskedReport だけなので、
## マスクの前の値は渡せない。マスクが先なので、切り詰めで秘密が途中で割れて検出できなくなることが無い。
## 見出しは日本語の `*太字*`、項目名は英語で `項目名: 値`、順序は固定（Bot が取り出すので変えない）。
## ボディ・スタックトレースはコードブロック（```。M11 で本文中の ``` は ''' に直してある）。
## 切り詰める優先順（Q11）: ① リクエストのボディ ② スタックトレースの深い側（古い呼び出しの行から）。
## 概要・画面と操作・環境情報・プレイヤー ID は切り詰めない。それでも上限を超えるときは、
## さらに切り詰めず、そのまま返す（F14。投稿の失敗はダイアログに出る。仮置き H-9）。
## 上限は ReportLimits.MAX_TEXT_CHARS（String.length() = 文字数で数える）。複数行の値は 1 行にそろえる。
class_name ReportBuilder
extends RefCounted

## 見出し（日本語。固定）
const HEADING_SUMMARY := "概要"
const HEADING_WHERE := "発生した画面と操作"
const HEADING_ENVIRONMENT := "環境情報"
const HEADING_PLAYER := "プレイヤー ID"
const HEADING_HINT := "データ不整合の手がかり"
const HEADING_REQUEST := "リクエスト"
const HEADING_STACK := "スタックトレース"

## 項目名（英語。固定）。ヘッダー・クエリは `header.<名前>`・`query.<名前>` の形
const KEY_SOURCE := "source"
const KEY_KIND := "kind"
const KEY_ERROR_CODE := "error_code"
const KEY_MESSAGE := "message"
const KEY_SCREEN := "screen"
const KEY_OPERATION := "operation"
const KEY_APP_VERSION := "app_version"
const KEY_BUILD := "build"
const KEY_GODOT := "godot"
const KEY_OS := "os"
const KEY_MODEL := "model"
const KEY_OCCURRED_AT := "occurred_at_utc"
const KEY_PLAYER_ID := "player_id"
const KEY_HINT := "detail"
const KEY_HTTP_STATUS := "http_status"
const KEY_METHOD := "method"
const KEY_ENDPOINT := "endpoint"
const KEY_HEADER_PREFIX := "header."
const KEY_QUERY_PREFIX := "query."
const KEY_BODY := "body"

const _FENCE := "```"


## 投稿の文字列を作る。max_chars を超えるときは、ボディ → スタックの深い側の順に切り詰める。
static func build(report: MaskedReport, max_chars: int = ReportLimits.MAX_TEXT_CHARS) -> String:
	var stack_lines := _stack_lines(report.stack_trace)
	var body_total := report.request_body.length()
	var text := _compose(report, body_total, stack_lines, stack_lines.size())
	# --- 1. ボディを縮める（超えた分だけ削る。印の分で足りなければ繰り返す） ---
	var keep_body := body_total
	while keep_body > 0 and text.length() > max_chars:
		keep_body = maxi(0, keep_body - (text.length() - max_chars))
		text = _compose(report, keep_body, stack_lines, stack_lines.size())
	# --- 2. スタックの深い側（末尾の行）から削る ---
	var keep_lines := stack_lines.size()
	while keep_lines > 0 and text.length() > max_chars:
		keep_lines -= 1
		text = _compose(report, keep_body, stack_lines, keep_lines)
	# --- 3. まだ超えるなら、これ以上は切り詰めない（概要を守る。F14） ---
	return text


## 固定の順序で文字列を組み立てる。keep_body はボディのうち残す文字数（全部残すなら全長）、
## keep_lines はスタックのうち残す行数。
static func _compose(
	report: MaskedReport, keep_body: int, stack_lines: PackedStringArray, keep_lines: int
) -> String:
	var lines := PackedStringArray()
	lines.append(_heading(HEADING_SUMMARY))
	lines.append(_item(KEY_SOURCE, ReportSource.label(report.source)))
	lines.append(_item(KEY_KIND, report.kind))
	lines.append(_item(KEY_ERROR_CODE, str(report.error_code)))
	lines.append(_item(KEY_MESSAGE, report.message))
	lines.append(_heading(HEADING_WHERE))
	lines.append(_item(KEY_SCREEN, report.screen))
	lines.append(_item(KEY_OPERATION, report.operation))
	lines.append(_heading(HEADING_ENVIRONMENT))
	lines.append(_item(KEY_APP_VERSION, report.app_version))
	lines.append(_item(KEY_BUILD, report.build))
	lines.append(_item(KEY_GODOT, report.godot_version))
	lines.append(_item(KEY_OS, report.os_name))
	lines.append(_item(KEY_MODEL, report.model))
	lines.append(_item(KEY_OCCURRED_AT, report.occurred_at_utc))
	lines.append(_heading(HEADING_PLAYER))
	lines.append(_item(KEY_PLAYER_ID, report.player_id))
	# データ不整合の手がかりは、あるときだけ（5-6）
	if not report.inconsistency_hint.is_empty():
		lines.append(_heading(HEADING_HINT))
		lines.append(_item(KEY_HINT, report.inconsistency_hint))
	lines.append(_heading(HEADING_REQUEST))
	lines.append_array(_request_lines(report, keep_body))
	lines.append(_heading(HEADING_STACK))
	lines.append(_FENCE)
	lines.append_array(_stack_body_lines(stack_lines, keep_lines))
	lines.append(_FENCE)
	return "\n".join(lines)


static func _request_lines(report: MaskedReport, keep_body: int) -> PackedStringArray:
	var lines := PackedStringArray()
	# 失敗したリクエストと対応が付かなかった（download() の失敗など）
	if not report.has_request:
		lines.append(QaReportText.NO_REQUEST)
		return lines
	var status := "" if report.http_status < 0 else str(report.http_status)
	lines.append(_item(KEY_HTTP_STATUS, status))
	lines.append(_item(KEY_METHOD, report.request_method))
	lines.append(_item(KEY_ENDPOINT, report.request_endpoint))
	# 閉じた世界: 未登録の API は、ヘッダー・本文を出さない
	if not report.request_registered:
		lines.append(QaReportText.UNREGISTERED_API)
		return lines
	for name in report.request_headers:
		lines.append(_item(KEY_HEADER_PREFIX + str(name), str(report.request_headers[name])))
	for name in report.request_query:
		lines.append(_item(KEY_QUERY_PREFIX + str(name), str(report.request_query[name])))
	if not report.request_body.is_empty():
		var body := report.request_body.left(keep_body)
		if keep_body < report.request_body.length():
			body += QaReportText.TRUNCATED_BODY % (report.request_body.length() - keep_body)
		lines.append("%s: %s%s%s" % [KEY_BODY, _FENCE, body, _FENCE])
	return lines


## スタックトレースの行（末尾の空行は捨てる）。取れなければ空の配列
static func _stack_lines(stack_trace: String) -> PackedStringArray:
	var lines := stack_trace.strip_edges(false, true).split("\n")
	if lines.size() == 1 and lines[0].is_empty():
		return PackedStringArray()
	return lines


## コードブロックの中身: 残す行 + 省略の印。1 行も無ければ「取得できず」
static func _stack_body_lines(lines: PackedStringArray, keep: int) -> PackedStringArray:
	if lines.is_empty():
		return PackedStringArray([QaReportText.STACK_UNAVAILABLE])
	var kept := lines.slice(0, keep)
	if keep < lines.size():
		kept.append(QaReportText.TRUNCATED_STACK % (lines.size() - keep))
	return kept


static func _heading(title: String) -> String:
	return "*%s*" % title


## `項目名: 値`。値が空なら「取得できず」、改行は空白にして 1 行にそろえる（Bot が項目を取り出せるように）
static func _item(key: String, value: String) -> String:
	var one_line := value.replace("\r", "").replace("\n", " ")
	return "%s: %s" % [key, one_line if one_line != "" else QaReportText.UNAVAILABLE]
