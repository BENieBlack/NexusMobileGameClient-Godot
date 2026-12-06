## E2eNotificationPlan（通知画面の e2e 引数の解釈・偽の失敗の数え方・出力の書式。client_design.md 7-2）の単体テスト。
extends GdUnitTestSuite


func _parse(args: Dictionary) -> Dictionary:
	return E2eNotificationPlan.parse(args)


## 前提: 通知系の引数が無い。期待: 何もしない（active でも偽の失敗でもない・エラーなし）。
func test_no_notification_args_is_inactive() -> void:
	var plan := _parse({"e2e-case": "x", "e2e-dwell": "2"})
	assert_str(plan["error"]).is_empty()
	assert_bool(plan["active"]).is_false()
	assert_bool(plan["reenter"]).is_false()
	assert_float(plan["fake_received_sec"]).is_less(0.0)
	assert_array(plan["steps"]).is_empty()
	assert_str(plan["fail_target"]).is_empty()


## 前提: --e2e-open-notification と他の入口の併用。期待: エラー（入口が 2 つになるのを防ぐ）。
func test_open_conflicts() -> void:
	assert_bool(_parse({"e2e-open-notification": true})["active"]).is_true()
	for other in ["login-bonus", "mailbox", "information"]:
		var plan := _parse({"e2e-open-notification": true, "e2e-open-" + other: true})
		assert_str(plan["error"]).is_equal("open-notification-conflicts-with-open-%s" % other)


## 前提: 画面の操作の引数だけで --e2e-open-notification が無い。期待: エラー。偽の失敗と受信の偽装は単独で使える。
func test_steps_need_open_notification() -> void:
	for key in [
		"e2e-notification-read",
		"e2e-notification-read-all",
		"e2e-notification-retry",
		"e2e-notification-back",
		"e2e-notification-wait",
		"e2e-notification-reenter"
	]:
		assert_str(_parse({key: "#1"})["error"]).is_equal("needs-open-notification")
	assert_str(_parse({"e2e-notification-fail": "network@list_home"})["error"]).is_empty()
	assert_str(_parse({"e2e-notification-fake-received": true})["error"]).is_empty()


## 前提: 操作の引数を全部指定。期待: steps は wait → read → read_all → retry → back の順。
func test_steps_order_and_specs() -> void:
	var plan := _parse(
		{
			"e2e-open-notification": true,
			"e2e-notification-back": true,
			"e2e-notification-retry": true,
			"e2e-notification-read-all": true,
			"e2e-notification-read": "#1,長いタイトル",
			"e2e-notification-wait": "2.5",
		}
	)
	assert_str(plan["error"]).is_empty()
	var ops: Array[String] = []
	for step: Dictionary in plan["steps"]:
		ops.append(step["op"])
	assert_array(ops).is_equal(["wait", "read", "read_all", "retry", "back"])
	assert_array(plan["steps"][1]["specs"]).is_equal(["#1", "長いタイトル"])
	assert_float(plan["steps"][0]["sec"]).is_equal(2.5)


## 前提: 不正な値。期待: FAIL の理由（bad-notification-arg の本体）が入る。
func test_invalid_values() -> void:
	var base := {"e2e-open-notification": true}
	var cases := {
		"e2e-notification-read": ["#0", "bad-notification-spec #0"],
		"e2e-notification-wait": ["x", "bad-wait x"],
	}
	for key: String in cases:
		var args := base.duplicate()
		args[key] = cases[key][0]
		assert_str(_parse(args)["error"]).is_equal(cases[key][1])
	var empty := base.duplicate()
	empty["e2e-notification-read"] = true
	assert_str(_parse(empty)["error"]).is_equal("bad-notification-spec (empty)")
	var trailing := base.duplicate()
	trailing["e2e-notification-read"] = "#1,"
	assert_str(_parse(trailing)["error"]).is_equal("bad-notification-spec ")
	var both := base.duplicate()
	both["e2e-notification-reenter"] = true
	both["e2e-notification-back"] = true
	assert_str(_parse(both)["error"]).is_equal("reenter-conflicts-with-back")
	assert_str(_parse({"e2e-notification-fake-received": "x"})["error"]).is_equal(
		"bad-fake-received x"
	)


## 前提: --e2e-notification-fake-received（値なし・秒）。期待: 値なしは既定の秒、値ありはその秒。
func test_fake_received_seconds() -> void:
	var none := _parse({"e2e-notification-fake-received": true})
	assert_float(none["fake_received_sec"]).is_equal(E2eNotificationPlan.FAKE_RECEIVED_DEFAULT_SEC)
	assert_float(_parse({"e2e-notification-fake-received": "3"})["fake_received_sec"]).is_equal(3.0)


## 前提: --e2e-notification-fail。期待: 種別@対象が通る。@ が無い・対象不明・種別不明はエラー。count・skip を読む。
func test_fail_parsing() -> void:
	var ok := _parse(
		{"e2e-notification-fail": "503@read_all", "e2e-fail-count": "2", "e2e-fail-skip": "1"}
	)
	assert_str(ok["error"]).is_empty()
	assert_str(ok["fail_kind"]).is_equal("503")
	assert_str(ok["fail_target"]).is_equal("read_all")
	assert_int(ok["fail_count"]).is_equal(2)
	assert_int(ok["fail_skip"]).is_equal(1)
	for target in ["list_home", "list", "read", "read_all"]:
		assert_str(_parse({"e2e-notification-fail": "network@" + target})["error"]).is_empty()
	assert_str(_parse({"e2e-notification-fail": "network"})["error"]).is_equal(
		"notification-fail-needs-target network"
	)
	assert_str(_parse({"e2e-notification-fail": "network@login"})["error"]).is_equal(
		"bad-notification-fail-target login"
	)
	assert_str(_parse({"e2e-notification-fail": "500@list"})["error"]).is_equal(
		"bad-notification-fail-kind 500"
	)
	(
		assert_str(_parse({"e2e-notification-fail": "network@list", "e2e-fail-skip": "x"})["error"])
		. is_equal("bad-fail-skip x")
	)
	(
		assert_str(
			_parse({"e2e-notification-fail": "network@list", "e2e-fail-count": "-1"})["error"]
		)
		. is_equal("bad-fail-count -1")
	)


## 前提: endpoint と Ensure の通信中かどうか。期待: list は通信中なら list_home、そうでなければ list。
func test_target_of() -> void:
	assert_str(E2eNotificationPlan.target_of("/notification/list", true)).is_equal("list_home")
	assert_str(E2eNotificationPlan.target_of("/notification/list", false)).is_equal("list")
	assert_str(E2eNotificationPlan.target_of("/notification/read", false)).is_equal("read")
	assert_str(E2eNotificationPlan.target_of("/notification/read_all", true)).is_equal("read_all")
	assert_str(E2eNotificationPlan.target_of("/information/list", false)).is_empty()


## 前提: list_home を 1 回失敗させる。期待: 画面の list（通信中でない）は数えず、通す。list_home だけが 1 回失敗。
func test_take_fault_counts_per_target() -> void:
	var plan := _parse({"e2e-notification-fail": "network@list_home"})
	var state := {"seen": 0, "remaining": plan["fail_count"]}
	var list_screen := E2eNotificationPlan.take_fault(plan, state, "/notification/list", false)
	assert_str(list_screen).is_empty()
	assert_int(state["remaining"]).is_equal(1)
	assert_str(E2eNotificationPlan.take_fault(plan, state, "/notification/list", true)).is_equal(
		"network"
	)
	assert_str(E2eNotificationPlan.take_fault(plan, state, "/notification/list", true)).is_empty()
	assert_str(E2eNotificationPlan.take_fault(plan, state, "/auth/login", true)).is_empty()


## 前提: read に network・skip=1・count=2。期待: 最初の 1 回は通し、その次から 2 回だけ失敗。
func test_take_fault_skip_then_fail_count() -> void:
	var plan := _parse(
		{"e2e-notification-fail": "network@read", "e2e-fail-skip": "1", "e2e-fail-count": "2"}
	)
	var state := {"seen": 0, "remaining": plan["fail_count"]}
	var results: Array[String] = []
	for i in range(4):
		results.append(E2eNotificationPlan.take_fault(plan, state, "/notification/read", false))
	assert_array(results).is_equal(["", "network", "network", ""])


## 書式: 点と状態の行。
func test_formats() -> void:
	assert_str(E2eNotificationPlan.format_badge_suffix(true)).is_equal(" notif_badge=on")
	assert_str(E2eNotificationPlan.format_badge_suffix(false)).is_equal(" notif_badge=off")
	var titles: Array[String] = ["a", "b"]
	assert_str(E2eNotificationPlan.format_state_line(titles, 1, "未読 1 件", true, false)).is_equal(
		"notification rows=2 order=a,b unread_rows=1 header=未読 1 件 read_all=enabled banner=off"
	)
