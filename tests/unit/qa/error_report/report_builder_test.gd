## ReportBuilder（投稿の組み立てと切り詰め。client_design 5-4・5-5）と ReportEnvironment の単体テスト。
## マスク済みの値（MaskedReport）を直接組み立て、見出し・項目名・順序・切り詰めを確かめる。
extends GdUnitTestSuite

const MARKER_BODY := "…（ボディを"
const MARKER_STACK := "…（スタック"


func _report() -> MaskedReport:
	var report := MaskedReport.new()
	report.source = ReportSource.Value.APP_ERROR
	report.kind = "SERVER_ERROR"
	report.error_code = -1
	report.message = "サーバーでエラーが発生しました"
	report.screen = "res://contexts/mailbox/presentation/mailbox/mailbox.tscn"
	report.operation = "POST /mailbox/receive"
	report.app_version = "取得できず"
	report.build = "qa 1a2b3c4 2026-12-11T09:00:00Z"
	report.godot_version = "4.7.2.stable"
	report.os_name = "iOS 18.2"
	report.model = "iPhone99,9"
	report.occurred_at_utc = "2026-12-11T09:12:34Z"
	report.player_id = "12***23"
	report.has_request = true
	report.http_status = 500
	report.request_registered = true
	report.request_method = "POST"
	report.request_endpoint = "/mailbox/receive"
	report.request_headers = {"X-Platform": "Apple"}
	report.request_body = '{"trx_mailbox_id":12}'
	var frames := ["[0] func a (res://x.gd:1)", "[1] func b (res://y.gd:2)"]
	frames.append("[2] func c (res://z.gd:3)")
	report.stack_trace = "\n".join(frames)
	return report


## 本文から `項目名: 値` を取り出す（コードブロックの外の行だけ。最初の出現）
func _items(text: String) -> Dictionary:
	var items := {}
	var in_fence := false
	for line in text.split("\n"):
		if line == "```":
			in_fence = not in_fence
			continue
		if in_fence or line.begins_with("*"):
			continue
		var colon := line.find(": ")
		if colon > 0 and not items.has(line.left(colon)):
			items[line.left(colon)] = line.substr(colon + 2)
	return items


func _headings(text: String) -> PackedStringArray:
	var result := PackedStringArray()
	for line in text.split("\n"):
		if line.begins_with("*") and line.ends_with("*"):
			result.append(line.trim_prefix("*").trim_suffix("*"))
	return result


## 前提: 全項目が揃ったマスク済みの値。操作: build。
## 期待: 見出しが固定の順序で並び、各項目の値を `項目名: 値` から取り出せる（F16。Bot が取り出す形）。
func test_headings_order_and_items() -> void:
	var text := ReportBuilder.build(_report())
	assert_array(_headings(text)).is_equal(
		["概要", "発生した画面と操作", "環境情報", "プレイヤー ID", "リクエスト", "スタックトレース"]
	)
	var items := _items(text)
	assert_str(items["source"]).is_equal("app_error")
	assert_str(items["kind"]).is_equal("SERVER_ERROR")
	assert_str(items["error_code"]).is_equal("-1")
	assert_str(items["message"]).is_equal("サーバーでエラーが発生しました")
	assert_str(items["screen"]).is_equal("res://contexts/mailbox/presentation/mailbox/mailbox.tscn")
	assert_str(items["operation"]).is_equal("POST /mailbox/receive")
	assert_str(items["app_version"]).is_equal("取得できず")
	assert_str(items["build"]).is_equal("qa 1a2b3c4 2026-12-11T09:00:00Z")
	assert_str(items["godot"]).is_equal("4.7.2.stable")
	assert_str(items["os"]).is_equal("iOS 18.2")
	assert_str(items["model"]).is_equal("iPhone99,9")
	assert_str(items["occurred_at_utc"]).is_equal("2026-12-11T09:12:34Z")
	assert_str(items["player_id"]).is_equal("12***23")
	assert_str(items["http_status"]).is_equal("500")
	assert_str(items["method"]).is_equal("POST")
	assert_str(items["endpoint"]).is_equal("/mailbox/receive")
	assert_str(items["header.X-Platform"]).is_equal("Apple")
	assert_str(items["body"]).is_equal('```{"trx_mailbox_id":12}```')
	assert_bool(text.contains("*スタックトレース*\n```\n[0] func a")).is_true()
	assert_bool(text.ends_with("(res://z.gd:3)\n```")).is_true()


## 前提: 空の値・複数行の値・error_code が -1。期待: 空は「取得できず」、改行は空白にして 1 行（項目が崩れない）。
func test_empty_values_and_multiline() -> void:
	var report := _report()
	report.operation = ""
	report.message = "line1\nline2\r\nline3"
	report.player_id = ""
	var items := _items(ReportBuilder.build(report))
	assert_str(items["operation"]).is_equal("取得できず")
	assert_str(items["message"]).is_equal("line1 line2 line3")
	assert_str(items["player_id"]).is_equal("取得できず")


## 前提: データ不整合の手がかりが無い／ある。期待: 無いときは節ごと出さない。あるときはプレイヤー ID とリクエストの間。
func test_inconsistency_hint_section_only_when_present() -> void:
	var report := _report()
	assert_array(_headings(ReportBuilder.build(report))).not_contains(["データ不整合の手がかり"])
	report.inconsistency_hint = "master_data/x.gd:10 ..."
	var headings := _headings(ReportBuilder.build(report))
	assert_int(headings.find("データ不整合の手がかり")).is_equal(headings.find("プレイヤー ID") + 1)


## 前提: リクエストと対応が付かない（download() の失敗など）。期待: 「対応なし」だけ。
## 未登録の API: ステータス・メソッド・パスと「未登録の API です」だけで、ヘッダー・本文は出さない。
func test_request_section_variants() -> void:
	var report := _report()
	report.has_request = false
	var text := ReportBuilder.build(report)
	assert_bool(text.contains("*リクエスト*\n対応なし\n*スタックトレース*")).is_true()
	assert_bool(text.contains("http_status")).is_false()

	report = _report()
	report.request_registered = false
	text = ReportBuilder.build(report)
	assert_bool(text.contains("未登録の API です")).is_true()
	assert_bool(text.contains("header.")).is_false()
	assert_bool(text.contains("body:")).is_false()
	assert_str(_items(text)["http_status"]).is_equal("500")


## 前提: クエリを持つ GET と、ステータスが取れない失敗。期待: query.<名前> の行が出る。ステータスは「取得できず」。
func test_query_lines_and_missing_status() -> void:
	var report := _report()
	report.request_query = {"deploy_version": "7"}
	report.request_body = ""
	report.http_status = -1
	var items := _items(ReportBuilder.build(report))
	assert_str(items["query.deploy_version"]).is_equal("7")
	assert_str(items["http_status"]).is_equal("取得できず")
	assert_bool(items.has("body")).is_false()


## 前提: スタックトレースが空。期待: コードブロックに「取得できず」の文（release テンプレートでは取れない場合がある）。
func test_empty_stack_trace_placeholder() -> void:
	var report := _report()
	report.stack_trace = ""
	assert_bool(ReportBuilder.build(report).contains(QaReportText.STACK_UNAVAILABLE)).is_true()


# --- 切り詰め ---


## 前提: ボディが大きく、上限を超える。操作: 上限を小さくして build。
## 期待: 上限以内になり、ボディが縮められて末尾に省略の印（N 文字）がつく。スタックは全行残る。概要は変わらない。
func test_body_is_truncated_first_with_marker() -> void:
	var report := _report()
	report.request_body = "x".repeat(3000)
	var full := ReportBuilder.build(report, 100000)
	var limit := full.length() - 500
	var text := ReportBuilder.build(report, limit)
	assert_bool(text.length() <= limit).is_true()
	assert_bool(text.contains(MARKER_BODY)).is_true()
	assert_bool(text.contains(MARKER_STACK)).is_false()
	assert_bool(text.contains("[2] func c")).is_true()
	# 省略した文字数が正しい（残した x の数 + 省略 = 3000）
	var kept := text.count("x", text.find("body: ```"), text.find(MARKER_BODY))
	var omitted := int(text.substr(text.find(MARKER_BODY) + MARKER_BODY.length()).split("文字")[0])
	assert_int(kept + omitted).is_equal(3000)
	assert_str(_items(text)["message"]).is_equal(report.message)


## 前提: ボディを全部削っても上限を超える。期待: 次にスタックの深い側（末尾の行）から削り、省略の行数の印がつく。
## 浅い側（先頭）の行は残る。
func test_stack_is_truncated_from_the_deep_end_after_body() -> void:
	var report := _report()
	report.request_body = '{"a":1}'
	var lines := PackedStringArray()
	for i in range(100):
		lines.append("[%d] func f%d (res://f%d.gd:%d)" % [i, i, i, i])
	report.stack_trace = "\n".join(lines)
	var full := ReportBuilder.build(report, 100000)
	var limit := full.length() - 1500
	var text := ReportBuilder.build(report, limit)
	assert_bool(text.length() <= limit).is_true()
	assert_bool(text.contains(MARKER_BODY)).is_true()
	assert_bool(text.contains(MARKER_STACK)).is_true()
	assert_bool(text.contains("[0] func f0 ")).is_true()
	assert_bool(text.contains("[99] func f99 ")).is_false()
	# 省略した行数 + 残した行数 = 100
	var omitted := int(text.substr(text.find(MARKER_STACK) + MARKER_STACK.length()).split("行")[0])
	var kept := text.count("] func f", text.find("*スタックトレース*"))
	assert_int(kept + omitted).is_equal(100)


## 前提: 上限が小さく、固定の節（概要・環境など）だけで超える。
## 期待: それ以上は切り詰めない（概要・画面と操作・環境情報・プレイヤー ID は残す。F14）。ボディとスタックは削れるだけ削る。
func test_summary_is_never_truncated() -> void:
	var report := _report()
	report.message = "m".repeat(500)
	var text := ReportBuilder.build(report, 50)
	assert_bool(text.length() > 50).is_true()
	var items := _items(text)
	assert_str(items["message"]).is_equal("m".repeat(500))
	assert_str(items["screen"]).is_equal(report.screen)
	assert_str(items["player_id"]).is_equal("12***23")
	assert_bool(text.contains(MARKER_BODY)).is_true()
	assert_bool(text.contains(MARKER_STACK)).is_true()


## 前提: 上限ちょうど・上限内。期待: 切り詰めの印が付かない（境界）。
func test_no_truncation_when_it_fits() -> void:
	var report := _report()
	var full := ReportBuilder.build(report, 100000)
	assert_str(ReportBuilder.build(report, full.length())).is_equal(full)
	assert_bool(ReportBuilder.build(report, full.length() - 1).length() < full.length()).is_true()
	assert_bool(full.contains("…")).is_false()


## 前提: 既定の上限（ReportLimits.MAX_TEXT_CHARS）を超える巨大なボディとスタック。
## 期待: 既定の上限以内に収まる（定数を参照して書く。値に依存しない）。
func test_default_limit_is_applied() -> void:
	var report := _report()
	report.request_body = "y".repeat(ReportLimits.MAX_TEXT_CHARS * 2)
	report.stack_trace = "[0] f\n".repeat(ReportLimits.MAX_TEXT_CHARS)
	assert_bool(ReportBuilder.build(report).length() <= ReportLimits.MAX_TEXT_CHARS).is_true()


## 前提: 秘密のダミーを、上限の境目をまたぐ位置に置いてマスクしてから組み立てる。
## 期待: 切り詰めの前にマスク済みなので、秘密が途中まで残る（割れて検出できなくなる）ことがない。
func test_masking_happens_before_truncation() -> void:
	var secret := "SECRET-xyz-0123456789"
	var snapshot := ReportSnapshot.new()
	snapshot.has_request = true
	snapshot.request_registered = true
	snapshot.request_body = {"trx_mailbox_id": "p".repeat(400) + secret + "q".repeat(400)}
	snapshot.stack_trace = "[0] f"
	var masked := ReportMasker.mask(snapshot, PackedStringArray([secret]))
	var full := ReportBuilder.build(masked, 100000)
	# 秘密（置換後は ***）の直前と直後で切れる上限を、全体の長さから動かして全ての境目を試す
	var boundary := full.find("***")
	for limit in range(boundary - 20, boundary + 40):
		var text := ReportBuilder.build(masked, limit)
		assert_bool(text.contains("SECRET")).is_false()
		assert_bool(text.contains("xyz-0123")).is_false()


# --- ReportEnvironment ---


## 前提: 値を overrides で差し替える（端末に依存しない）。期待: 各欄が決まった形になる。
func test_environment_collect_with_overrides() -> void:
	var env := (
		ReportEnvironment
		. collect(
			{
				"app_version": "",
				"build_kind": "qa",
				"commit": "1a2b3c4",
				"built_at": "2026-12-11T09:00:00Z",
				"godot_version": "4.7.2.stable",
				"os_name": "iOS",
				"os_version": "18.2",
				"model": "iPhone99,9",
				"datetime_utc": "2026-12-11T09:12:34",
			}
		)
	)
	assert_str(env.app_version).is_empty()
	assert_str(env.build).is_equal("qa 1a2b3c4 2026-12-11T09:00:00Z")
	assert_str(env.godot_version).is_equal("4.7.2.stable")
	assert_str(env.os_name).is_equal("iOS 18.2")
	assert_str(env.model).is_equal("iPhone99,9")
	assert_str(env.occurred_at_utc).is_equal("2026-12-11T09:12:34Z")


## 前提: build 欄の 3 つの場合。期待: 開発の実行（KIND が空）は dev、QA は「qa コミット 時刻」、
## 取れないコミット・時刻は unknown。
func test_build_label() -> void:
	assert_str(ReportEnvironment.build_label("", "", "")).is_equal("dev")
	assert_str(ReportEnvironment.build_label("qa", "", "")).is_equal("qa unknown unknown")
	assert_str(ReportEnvironment.build_label("qa", "abc1234", "t")).is_equal("qa abc1234 t")
	assert_str(ReportEnvironment.build_label("other", "x", "y")).is_equal("other")


## 前提: 実環境から集める（差し替えなし）。期待: 例外なく、Godot の版と発生時刻（UTC・Z つき）が入る。
## 機種・OS の中身は端末次第なので、値は確かめない。
func test_environment_collect_from_the_real_environment() -> void:
	var env := ReportEnvironment.collect()
	var version_form := RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+\\.\\w+$")
	assert_bool(version_form.search(env.godot_version) != null).is_true()
	var time_form := RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}Z$")
	assert_bool(time_form.search(env.occurred_at_utc) != null).is_true()
	assert_str(env.build).is_equal("dev")
