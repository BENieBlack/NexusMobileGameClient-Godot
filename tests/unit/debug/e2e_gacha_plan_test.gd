## E2eGachaPlan（ガチャ画面の e2e 引数の解釈・偽の失敗の数え方・出力の書式。client_design.md 7-2）の単体テスト。
extends GdUnitTestSuite


func _parse(args: Dictionary) -> Dictionary:
	return E2eGachaPlan.parse(args)


## 前提: ガチャ系の引数が無い。期待: 何もしない（active でも偽の失敗でもない・エラーなし）。
func test_no_gacha_args_is_inactive() -> void:
	var plan := _parse({"e2e-case": "x", "e2e-dwell": "2"})
	assert_str(plan["error"]).is_empty()
	assert_bool(plan["active"]).is_false()
	assert_array(plan["steps"]).is_empty()
	assert_str(plan["fail_target"]).is_empty()


## 前提: --e2e-open-gacha（値なし・button・direct・不正）。期待: 値なしは button。不正な値はエラー。
func test_open_mode() -> void:
	assert_str(_parse({"e2e-open-gacha": true})["open_mode"]).is_equal("button")
	var direct := _parse({"e2e-open-gacha": "direct"})
	assert_bool(direct["active"]).is_true()
	assert_str(direct["open_mode"]).is_equal("direct")
	assert_str(_parse({"e2e-open-gacha": "tap"})["error"]).is_equal("bad-open-mode tap")


## 前提: 他の画面の入口と併用。期待: エラー（入口が 2 つになるのを防ぐ）。
func test_open_conflicts() -> void:
	var plan := _parse({"e2e-open-gacha": true, "e2e-open-mailbox": true})
	assert_str(plan["error"]).is_equal("open-gacha-conflicts-with-open-mailbox")


## 前提: --e2e-open-gacha と設定画面の入口（--e2e-open-settings）を同時に指定。期待: 併用できないのでエラー。
func test_open_conflicts_with_settings() -> void:
	var plan := _parse({"e2e-open-gacha": true, "e2e-open-settings": true})
	assert_str(plan["error"]).is_equal("open-gacha-conflicts-with-open-settings")


## 前提: 操作の引数だけで --e2e-open-gacha が無い。期待: エラー。偽の失敗だけは単独で指定できる。
func test_args_need_open_gacha() -> void:
	assert_str(_parse({"e2e-gacha-draw": "1"})["error"]).is_equal("needs-open-gacha")
	assert_str(_parse({"e2e-gacha-fail": "503@draw"})["error"]).is_empty()


## 前提: select・rates・draw・candidate・day-changed を全部指定。期待: steps は rates → draw の順。値が入る。
func test_steps_and_values() -> void:
	var plan := _parse(
		{
			"e2e-open-gacha": true,
			"e2e-gacha-select": "mst_gacha_1",
			"e2e-gacha-draw": "10",
			"e2e-gacha-rates": true,
			"e2e-gacha-candidate": "cand_2",
			"e2e-gacha-day-changed": true,
		}
	)
	assert_str(plan["error"]).is_empty()
	assert_str(plan["select"]).is_equal("mst_gacha_1")
	assert_str(plan["candidate"]).is_equal("cand_2")
	assert_bool(plan["day_changed"]).is_true()
	assert_array(plan["steps"]).has_size(2)
	assert_str(plan["steps"][0]["op"]).is_equal("rates")
	assert_str(plan["steps"][1]["op"]).is_equal("draw")
	assert_int(plan["steps"][1]["count"]).is_equal(10)


## 前提: 不正な値・足りない前提。期待: それぞれ理由つきのエラー。
func test_bad_values() -> void:
	var open := {"e2e-open-gacha": true}
	assert_str(_parse(_merge(open, {"e2e-gacha-select": true}))["error"]).is_equal(
		"bad-gacha-select"
	)
	assert_str(_parse(_merge(open, {"e2e-gacha-draw": "1"}))["error"]).is_equal("draw-needs-select")
	var select := _merge(open, {"e2e-gacha-select": "g1"})
	assert_str(_parse(_merge(select, {"e2e-gacha-draw": "5"}))["error"]).is_equal(
		"bad-gacha-draw 5"
	)
	assert_str(_parse(_merge(select, {"e2e-gacha-candidate": "c"}))["error"]).is_equal(
		"candidate-needs-draw"
	)
	assert_str(_parse(_merge(select, {"e2e-gacha-day-changed": true}))["error"]).is_equal(
		"day-changed-needs-draw"
	)
	assert_str(_parse(_merge(select, {"e2e-gacha-rates": true}))["error"]).is_empty()


## 前提: --e2e-gacha-fail の値（正常・@なし・不明な種別・不明な対象）。期待: 正常は draw が対象。不正はエラー。
func test_fail_parse() -> void:
	var ok := _parse({"e2e-gacha-fail": "network@draw"})
	assert_str(ok["fail_kind"]).is_equal("network")
	assert_str(ok["fail_target"]).is_equal("draw")
	assert_str(_parse({"e2e-gacha-fail": "503"})["error"]).is_equal("gacha-fail-needs-target 503")
	assert_str(_parse({"e2e-gacha-fail": "429@draw"})["error"]).is_equal("bad-gacha-fail-kind 429")
	assert_str(_parse({"e2e-gacha-fail": "503@list"})["error"]).is_equal(
		"bad-gacha-fail-target list"
	)
	assert_str(_parse({"e2e-gacha-fail": "503@draw", "e2e-fail-count": "x"})["error"]).is_equal(
		"bad-fail-count x"
	)


## 前提: fail_skip 1・fail_count 2。期待: draw の最初の 1 回は通し、次の 2 回が失敗、以降は通す。他の endpoint は数えない。
func test_take_fault_counts() -> void:
	var plan := _parse({"e2e-gacha-fail": "409@draw", "e2e-fail-skip": "1", "e2e-fail-count": "2"})
	var state := {"seen": 0, "remaining": plan["fail_count"]}
	assert_str(E2eGachaPlan.take_fault(plan, state, "/mailbox/list")).is_empty()
	assert_str(E2eGachaPlan.take_fault(plan, state, "/gacha/draw")).is_empty()
	assert_str(E2eGachaPlan.take_fault(plan, state, "/gacha/draw")).is_equal("409")
	assert_str(E2eGachaPlan.take_fault(plan, state, "/gacha/draw")).is_equal("409")
	assert_str(E2eGachaPlan.take_fault(plan, state, "/gacha/draw")).is_empty()


## 前提: --e2e-gacha-day-changed。期待: 最初の draw だけ 1700。2 回目は通す（押し直しは成功する）。
func test_take_fault_day_changed_once() -> void:
	var plan := _parse(
		{
			"e2e-open-gacha": true,
			"e2e-gacha-select": "g1",
			"e2e-gacha-draw": "1",
			"e2e-gacha-day-changed": true,
		}
	)
	var state := {"seen": 0, "remaining": plan["fail_count"], "day_done": false}
	assert_str(E2eGachaPlan.take_fault(plan, state, "/gacha/draw")).is_equal("1700")
	assert_str(E2eGachaPlan.take_fault(plan, state, "/gacha/draw")).is_empty()


## 前提: 偽の 1700 の ApiResult。期待: BUSINESS で error_code が 1700（GachaError が日跨ぎに分類する）。
func test_fake_day_changed_is_classified() -> void:
	var error := E2eFakeFailure.make("1700").to_app_error()
	assert_int(GachaError.classify(error)).is_equal(GachaError.Category.DAY_CHANGED)


## 前提: 最後の draw の結果。期待: E2E_RESULT の末尾の形（成功・失敗・無し）。
func test_format_suffix() -> void:
	assert_str(E2eGachaPlan.format_suffix({})).is_empty()
	var ok := {"ok": true, "error": "", "prizes": "item:a:1,item:b:3", "daily": 1, "step": 2}
	assert_str(E2eGachaPlan.format_suffix(ok)).is_equal(
		" gacha_action=draw result=ok prizes=item:a:1,item:b:3 daily=1 step=2"
	)
	var failed := {"ok": false, "error": "19004", "prizes": "", "daily": 10, "step": 1}
	assert_str(E2eGachaPlan.format_suffix(failed)).is_equal(
		" gacha_action=draw result=error:19004 prizes= daily=10 step=1"
	)


## 前提: 一覧の id。期待: 件数と表示順。
func test_format_rows() -> void:
	assert_str(E2eGachaPlan.format_rows(["b", "a"])).is_equal("gacha rows=2 ids=b,a")
	assert_str(E2eGachaPlan.format_rows([])).is_equal("gacha rows=0 ids=")


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var merged := a.duplicate()
	merged.merge(b, true)
	return merged
