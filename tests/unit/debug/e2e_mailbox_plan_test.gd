## E2eMailboxPlan（メール画面の e2e 引数の解釈・偽の失敗の数え方・結果の書式。client_design.md 7-2）の単体テスト。
extends GdUnitTestSuite


func _parse(args: Dictionary) -> Dictionary:
	return E2eMailboxPlan.parse(args)


## 前提: メール系の引数が無い。期待: 何もしない（active でも偽の失敗でもない・エラーなし）。
func test_no_mailbox_args_is_inactive() -> void:
	var plan := _parse({"e2e-case": "x", "e2e-dwell": "2"})
	assert_str(plan["error"]).is_empty()
	assert_bool(plan["active"]).is_false()
	assert_array(plan["steps"]).is_empty()
	assert_str(plan["fail_target"]).is_empty()


## 前提: --e2e-open-mailbox（値なし・button・direct）。期待: 値なしは button。不正な値はエラー。
func test_open_mode() -> void:
	assert_str(_parse({"e2e-open-mailbox": true})["open_mode"]).is_equal("button")
	assert_str(_parse({"e2e-open-mailbox": "button"})["open_mode"]).is_equal("button")
	var direct := _parse({"e2e-open-mailbox": "direct"})
	assert_bool(direct["active"]).is_true()
	assert_str(direct["open_mode"]).is_equal("direct")
	assert_str(_parse({"e2e-open-mailbox": "tap"})["error"]).is_equal("bad-open-mode tap")


## 前提: メールの操作の引数だけで --e2e-open-mailbox が無い。
## 期待: エラー（画面が開かれず黙って何もしないのを防ぐ）。
func test_steps_need_open_mailbox() -> void:
	assert_str(_parse({"e2e-mailbox-receive": "locked"})["error"]).is_equal("needs-open-mailbox")
	assert_str(_parse({"e2e-mailbox-back": true})["error"]).is_equal("needs-open-mailbox")


## 前提: 全部の操作の引数。期待: 順 filter → wait → stale → open → receive → lock →
## receive_all → back の steps になる。
func test_steps_order_and_content() -> void:
	var plan := _parse(
		{
			"e2e-open-mailbox": true,
			"e2e-mailbox-back": true,
			"e2e-mailbox-receive-all": "reward",
			"e2e-mailbox-lock": "unread",
			"e2e-mailbox-receive": "opened",
			"e2e-mailbox-open": "locked",
			"e2e-mailbox-stale": true,
			"e2e-mailbox-wait": "330",
			"e2e-mailbox-filter": "category:reward,priority:important,unread,locked",
		}
	)
	assert_str(plan["error"]).is_empty()
	var ops: Array[String] = []
	for step in plan["steps"]:
		ops.append(step["op"])
	assert_array(ops).is_equal(
		["filter", "wait", "stale", "open", "receive", "lock", "receive_all", "back"]
	)
	var steps: Array = plan["steps"]
	assert_int(steps[0]["conds"].size()).is_equal(4)
	assert_str(steps[0]["conds"][0]["value"]).is_equal("reward")
	assert_float(steps[1]["sec"]).is_equal(330.0)
	assert_str(steps[2]["name"]).is_equal("opened")
	assert_str(steps[6]["category"]).is_equal("reward")
	# カテゴリなしの一括受け取り
	var all := _parse({"e2e-open-mailbox": true, "e2e-mailbox-receive-all": true})
	assert_str(all["steps"][0]["category"]).is_empty()


## 前提: 不正な操作の引数。期待: error に理由が入る（FAIL bad-mailbox-arg の理由）。
func test_invalid_step_args() -> void:
	var base := {"e2e-open-mailbox": true}
	var cases := {
		"e2e-mailbox-filter": ["", "category:nope", "priority:high", "everything"],
		"e2e-mailbox-wait": ["abc", "-1"],
		"e2e-mailbox-open": [true, "Bad Name", ""],
		"e2e-mailbox-receive-all": ["nope"],
	}
	for key in cases:
		for value in cases[key]:
			var args := base.duplicate()
			args[key] = value
			assert_str(_parse(args)["error"]).is_not_empty()
	# stale は receive が要る
	var stale := base.duplicate()
	stale["e2e-mailbox-stale"] = true
	assert_str(_parse(stale)["error"]).is_equal("stale-needs-receive")


## 前提: --e2e-mailbox-fail。期待: 種別@対象が通る。@ が無い・対象不明・種別不明はエラー。--e2e-fail-count・skip を読む。
func test_fail_arg() -> void:
	var ok := _parse(
		{"e2e-mailbox-fail": "network@receive", "e2e-fail-count": "2", "e2e-fail-skip": "1"}
	)
	assert_str(ok["error"]).is_empty()
	assert_str(ok["fail_kind"]).is_equal("network")
	assert_str(ok["fail_target"]).is_equal("receive")
	assert_int(ok["fail_count"]).is_equal(2)
	assert_int(ok["fail_skip"]).is_equal(1)
	# 偽の失敗だけで、画面は開かない（active でなくてよい）
	assert_bool(ok["active"]).is_false()
	assert_str(_parse({"e2e-mailbox-fail": "network"})["error"]).is_equal(
		"mailbox-fail-needs-target network"
	)
	assert_str(_parse({"e2e-mailbox-fail": "503@login"})["error"]).is_equal(
		"bad-mailbox-fail-target login"
	)
	assert_str(_parse({"e2e-mailbox-fail": "500@list"})["error"]).is_equal(
		"bad-mailbox-fail-kind 500"
	)
	assert_str(_parse({"e2e-mailbox-fail": true})["error"]).is_not_empty()
	for kind in ["503", "409", "429", "network"]:
		for target in ["list", "open", "receive", "receive_all", "lock"]:
			assert_str(_parse({"e2e-mailbox-fail": "%s@%s" % [kind, target]})["error"]).is_empty()


## 前提: --e2e-fail-skip だけ・不正な値。期待: エラー。
func test_fail_skip_validation() -> void:
	assert_str(_parse({"e2e-fail-skip": "1"})["error"]).is_equal("fail-skip-without-mailbox-fail")
	# お知らせ・通知の偽の失敗と併用するときは、メールの偽の失敗が無くても誤りにしない
	(
		assert_str(_parse({"e2e-notification-fail": "network@list", "e2e-fail-skip": "1"})["error"])
		. is_empty()
	)
	assert_str(_parse({"e2e-mailbox-fail": "503@list", "e2e-fail-skip": "x"})["error"]).is_equal(
		"bad-fail-skip x"
	)
	assert_str(_parse({"e2e-mailbox-fail": "503@list", "e2e-fail-skip": "-1"})["error"]).is_equal(
		"bad-fail-skip -1"
	)


func _fault(args: Dictionary) -> Array:
	var plan := _parse(args)
	return [plan, {"seen": 0, "remaining": plan["fail_count"]}]


## 前提: network@receive・既定 1 回。期待: /mailbox/receive の最初の 1 回だけ失敗を返し、他のエンドポイント
## （list・open など）は数えず通す。2 回目以降は通す。
func test_take_fault_only_target_and_count() -> void:
	var pair := _fault({"e2e-mailbox-fail": "network@receive"})
	var plan: Dictionary = pair[0]
	var state: Dictionary = pair[1]
	assert_str(E2eMailboxPlan.take_fault(plan, state, "/mailbox/list")).is_empty()
	assert_str(E2eMailboxPlan.take_fault(plan, state, "/mailbox/open")).is_empty()
	assert_str(E2eMailboxPlan.take_fault(plan, state, "/login_bonus/list")).is_empty()
	assert_str(E2eMailboxPlan.take_fault(plan, state, "/mailbox/receive")).is_equal("network")
	assert_str(E2eMailboxPlan.take_fault(plan, state, "/mailbox/receive")).is_empty()


## 前提: network@list・--e2e-fail-skip=1・--e2e-fail-count=2。期待: 最初の 1 回は通し、その次から 2 回だけ失敗。
func test_take_fault_skip_then_fail_count() -> void:
	var pair := _fault(
		{"e2e-mailbox-fail": "network@list", "e2e-fail-skip": "1", "e2e-fail-count": "2"}
	)
	var plan: Dictionary = pair[0]
	var state: Dictionary = pair[1]
	var results: Array[String] = []
	for i in range(5):
		results.append(E2eMailboxPlan.take_fault(plan, state, "/mailbox/list"))
	assert_array(results).is_equal(["", "network", "network", "", ""])


## 前提: 偽の失敗の指定が無い。期待: どのエンドポイントでも空文字（本物のサーバーへ送る）。
func test_take_fault_without_target() -> void:
	var pair := _fault({})
	assert_str(E2eMailboxPlan.take_fault(pair[0], pair[1], "/mailbox/list")).is_empty()


## 前提: 最後の書き込み操作の結果。期待: ok なら received つき、失敗なら error:<コード>。無ければ空。
func test_format_suffix() -> void:
	assert_str(E2eMailboxPlan.format_suffix({})).is_empty()
	var ok := {"kind": "receive", "ok": true, "error_code": -1, "received": "gold:gold:5000"}
	assert_str(E2eMailboxPlan.format_suffix(ok)).is_equal(
		" mailbox_action=receive result=ok received=gold:gold:5000"
	)
	var failed := {"kind": "receive", "ok": false, "error_code": 20002, "received": ""}
	assert_str(E2eMailboxPlan.format_suffix(failed)).is_equal(
		" mailbox_action=receive result=error:20002"
	)
	var lock := {"kind": "lock", "ok": true, "error_code": -1, "received": ""}
	assert_str(E2eMailboxPlan.format_suffix(lock)).is_equal(" mailbox_action=lock result=ok")


## 前提: --e2e-fail-count が数字でない・負（メールの失敗と併用）。期待: bad-fail-count のエラー。0 と正の数は通る。
## メールの失敗が無いとき（login・ボーナス用）は検査しない。
func test_fail_count_validation() -> void:
	var base := {"e2e-mailbox-fail": "503@list"}
	for bad in ["x", "-1", "1.5", ""]:
		var args := base.duplicate()
		args["e2e-fail-count"] = bad
		assert_str(_parse(args)["error"]).is_equal("bad-fail-count %s" % bad)
	var zero := base.duplicate()
	zero["e2e-fail-count"] = "0"
	assert_str(_parse(zero)["error"]).is_empty()
	assert_int(_parse(zero)["fail_count"]).is_equal(0)
	assert_str(_parse({"e2e-fail-count": "x"})["error"]).is_empty()


## 前提: --e2e-open-mailbox と --e2e-open-login-bonus の併用。期待: エラー（ホームで両方は開けない）。
func test_open_mailbox_conflicts_with_open_login_bonus() -> void:
	var plan := _parse({"e2e-open-mailbox": true, "e2e-open-login-bonus": true})
	assert_str(plan["error"]).is_equal("open-mailbox-conflicts-with-open-login-bonus")
	assert_str(_parse({"e2e-open-login-bonus": true})["error"]).is_empty()
