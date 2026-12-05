## E2eInformationPlan（お知らせ画面の e2e 引数の解釈・偽の失敗の数え方・出力の書式。client_design.md 7-2）の単体テスト。
extends GdUnitTestSuite


func _parse(args: Dictionary) -> Dictionary:
	return E2eInformationPlan.parse(args)


## 前提: お知らせ系の引数が無い。期待: 何もしない（active でも偽の失敗でもない・エラーなし）。
func test_no_information_args_is_inactive() -> void:
	var plan := _parse({"e2e-case": "x", "e2e-dwell": "2"})
	assert_str(plan["error"]).is_empty()
	assert_bool(plan["active"]).is_false()
	assert_bool(plan["reset_read"]).is_false()
	assert_bool(plan["mark_all_read"]).is_false()
	assert_array(plan["steps"]).is_empty()
	assert_str(plan["fail_target"]).is_empty()


## 前提: --e2e-open-information（値なし・button・direct・不正）。期待: 値なしは button。不正はエラー。
func test_open_mode() -> void:
	assert_str(_parse({"e2e-open-information": true})["open_mode"]).is_equal("button")
	assert_str(_parse({"e2e-open-information": "button"})["open_mode"]).is_equal("button")
	var direct := _parse({"e2e-open-information": "direct"})
	assert_bool(direct["active"]).is_true()
	assert_str(direct["open_mode"]).is_equal("direct")
	assert_str(_parse({"e2e-open-information": "tap"})["error"]).is_equal("bad-open-mode tap")


## 前提: --e2e-open-mailbox・--e2e-open-login-bonus と併用。期待: エラー（入口が 2 つになるのを防ぐ）。
func test_open_conflicts() -> void:
	assert_str(_parse({"e2e-open-information": true, "e2e-open-mailbox": true})["error"]).is_equal(
		"open-information-conflicts-with-open-mailbox"
	)
	(
		assert_str(_parse({"e2e-open-information": true, "e2e-open-login-bonus": true})["error"])
		. is_equal("open-information-conflicts-with-open-login-bonus")
	)


## 前提: 画面の操作の引数だけで --e2e-open-information が無い。期待: エラー（黙って何もしないのを防ぐ）。
## 既読の操作（reset-read・mark-all-read）と偽の失敗だけは、画面を開かなくても指定できる。
func test_steps_need_open_information() -> void:
	assert_str(_parse({"e2e-information-tab": "event"})["error"]).is_equal("needs-open-information")
	assert_str(_parse({"e2e-information-back": true})["error"]).is_equal("needs-open-information")
	assert_str(_parse({"e2e-information-wait": "40"})["error"]).is_equal("needs-open-information")
	assert_str(_parse({"e2e-information-reset-read": true})["error"]).is_empty()
	assert_str(_parse({"e2e-information-mark-all-read": true})["error"]).is_empty()
	assert_str(_parse({"e2e-information-fail": "network@list"})["error"]).is_empty()


## 前提: 全部の操作の引数。期待: steps の順は tab → open → retry → back。wait・scroll-end・reset-read は別のキー。
func test_steps_order_and_content() -> void:
	var plan := _parse(
		{
			"e2e-open-information": true,
			"e2e-information-back": true,
			"e2e-information-retry": true,
			"e2e-information-open": "#1,#2,【録画用】重要",
			"e2e-information-tab": "event",
			"e2e-information-wait": "40",
			"e2e-information-scroll-end": true,
			"e2e-information-reset-read": true,
		}
	)
	assert_str(plan["error"]).is_empty()
	var ops: Array[String] = []
	for step in plan["steps"]:
		ops.append(step["op"])
	assert_array(ops).is_equal(["tab", "open", "retry", "back"])
	assert_str(plan["steps"][0]["code"]).is_equal("event")
	assert_array(plan["steps"][1]["specs"]).is_equal(["#1", "#2", "【録画用】重要"])
	assert_float(plan["wait_sec"]).is_equal(40.0)
	assert_bool(plan["scroll_end"]).is_true()
	assert_bool(plan["retry"]).is_true()
	assert_bool(plan["reset_read"]).is_true()


## 前提: 不正なタブ・行の指定（#0・#x・空）・待ち秒。期待: 理由つきのエラー。
func test_bad_values() -> void:
	var open := {"e2e-open-information": true}
	assert_str(_parse(_with(open, "e2e-information-tab", "zzz"))["error"]).is_equal("bad-tab zzz")
	# 「すべて」のタブは無いので all はエラー。廃止した gacha も不正値。4 カテゴリのコードだけ受け付ける
	assert_str(_parse(_with(open, "e2e-information-tab", "all"))["error"]).is_equal("bad-tab all")
	assert_str(_parse(_with(open, "e2e-information-tab", "gacha"))["error"]).is_equal(
		"bad-tab gacha"
	)
	for code in ["important", "event", "maintenance", "bug"]:
		assert_str(_parse(_with(open, "e2e-information-tab", code))["error"]).is_empty()
	assert_str(_parse(_with(open, "e2e-information-open", "#0"))["error"]).is_equal(
		"bad-information-spec #0"
	)
	assert_str(_parse(_with(open, "e2e-information-open", "#x"))["error"]).is_equal(
		"bad-information-spec #x"
	)
	assert_str(_parse(_with(open, "e2e-information-open", "#1,"))["error"]).is_equal(
		"bad-information-spec "
	)
	assert_str(_parse(_with(open, "e2e-information-wait", "-1"))["error"]).is_equal("bad-wait -1")
	assert_str(_parse(_with(open, "e2e-information-wait", "x"))["error"]).is_equal("bad-wait x")


func _with(base: Dictionary, key: String, value: Variant) -> Dictionary:
	var merged := base.duplicate()
	merged[key] = value
	return merged


## 前提: --e2e-information-fail の指定（正常・@ なし・不明な種別・不明な対象）。期待: 正常は種別と対象が入り、
## 他は理由つきのエラー。対象は list だけ。
func test_fail_parse() -> void:
	var plan := _parse({"e2e-information-fail": "503@list"})
	assert_str(plan["error"]).is_empty()
	assert_str(plan["fail_kind"]).is_equal("503")
	assert_str(plan["fail_target"]).is_equal("list")
	assert_str(_parse({"e2e-information-fail": "503"})["error"]).is_equal(
		"information-fail-needs-target 503"
	)
	assert_str(_parse({"e2e-information-fail": "500@list"})["error"]).is_equal(
		"bad-information-fail-kind 500"
	)
	assert_str(_parse({"e2e-information-fail": "503@body"})["error"]).is_equal(
		"bad-information-fail-target body"
	)


## 前提: --e2e-fail-count・--e2e-fail-skip の指定。期待: 数値が入る。不正な値はエラー。
func test_fail_count_and_skip() -> void:
	var plan := _parse(
		{"e2e-information-fail": "network@list", "e2e-fail-count": "2", "e2e-fail-skip": "1"}
	)
	assert_int(plan["fail_count"]).is_equal(2)
	assert_int(plan["fail_skip"]).is_equal(1)
	(
		assert_str(_parse({"e2e-information-fail": "network@list", "e2e-fail-count": "x"})["error"])
		. is_equal("bad-fail-count x")
	)
	(
		assert_str(_parse({"e2e-information-fail": "network@list", "e2e-fail-skip": "-1"})["error"])
		. is_equal("bad-fail-skip -1")
	)


## 前提: skip 1・count 2 の偽の失敗。期待: /information/list の 1 回目は通し、2・3 回目が失敗、4 回目は通す。
## login（/auth/login）・メールなど他のエンドポイントは数えず空文字。
func test_take_fault_counts_only_list() -> void:
	var plan := _parse(
		{"e2e-information-fail": "409@list", "e2e-fail-count": "2", "e2e-fail-skip": "1"}
	)
	var state := {"seen": 0, "remaining": plan["fail_count"]}
	assert_str(E2eInformationPlan.take_fault(plan, state, "/auth/login")).is_empty()
	assert_str(E2eInformationPlan.take_fault(plan, state, "/mailbox/list")).is_empty()
	assert_str(E2eInformationPlan.take_fault(plan, state, "/information/list")).is_empty()
	assert_str(E2eInformationPlan.take_fault(plan, state, "/information/list")).is_equal("409")
	assert_str(E2eInformationPlan.take_fault(plan, state, "/information/list")).is_equal("409")
	assert_str(E2eInformationPlan.take_fault(plan, state, "/information/list")).is_empty()


## 前提: 偽の失敗の指定が無い。期待: どのエンドポイントも空文字。
func test_take_fault_without_plan_is_empty() -> void:
	var plan := _parse({})
	var state := {"seen": 0, "remaining": plan["fail_count"]}
	assert_str(E2eInformationPlan.take_fault(plan, state, "/information/list")).is_empty()


## 前提: 出力の書式。期待: バッジは ` info_badge=on|off`、本文は `information body=<タイトル> state=shown|error`。
func test_formats() -> void:
	assert_str(E2eInformationPlan.format_badge_suffix(true)).is_equal(" info_badge=on")
	assert_str(E2eInformationPlan.format_badge_suffix(false)).is_equal(" info_badge=off")
	assert_str(E2eInformationPlan.format_body_line("A", true)).is_equal(
		"information body=A state=shown"
	)
	assert_str(E2eInformationPlan.format_body_line("A", false)).is_equal(
		"information body=A state=error"
	)


## 前提: メール側の解釈。期待: --e2e-fail-skip が --e2e-information-fail と一緒なら、メールの解釈はエラーにしない
## （共有の引数）。どちらも無ければ従来どおりエラー。
func test_mailbox_plan_accepts_shared_fail_skip() -> void:
	var shared := E2eMailboxPlan.parse(
		{"e2e-information-fail": "network@list", "e2e-fail-skip": "1"}
	)
	assert_str(shared["error"]).is_empty()
	assert_str(E2eMailboxPlan.parse({"e2e-fail-skip": "1"})["error"]).is_equal(
		"fail-skip-without-mailbox-fail"
	)
