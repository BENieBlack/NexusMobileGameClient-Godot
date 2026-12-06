## 通知画面の e2e 引数（--e2e-open-notification ほか）の解釈と、偽の失敗の数え方・出力の書式。
## 設計は notification の client_design.md 7-2。debug/ なので製品の複製には入らない。状態を持たない純関数。
##
## 目的: E2EDriver（debug/e2e_driver.gd）が大きくなりすぎないよう、通知の引数の解釈をここへ分ける
##       （E2eInformationPlan と同じ流儀）。
## 引数（`--名前` か `--名前=値`。行は、表示順の番号 `#<n>`（1 始まり）かタイトル全文で指す）:
##   --e2e-open-notification             ホームの通知ボタン（鈴）を押して通知画面を開く。--e2e-open-mailbox・
##                                       --e2e-open-information・--e2e-open-login-bonus とは併用不可。
##                                       以下の画面の操作の引数（wait・read・read-all・retry・back・reenter）はこれが必要
##   --e2e-notification-wait=<秒>        次の操作の前に待つ（操作の列の先頭に 1 回。仮置き）
##   --e2e-notification-read=<指定>[,..] その行をクリックして既読にする。カンマ区切りは順に
##   --e2e-notification-read-all         「すべて既読」をクリックする
##   --e2e-notification-retry            帯、または取得失敗の中央の「再試行」を 1 回クリックする
##   --e2e-notification-back             操作が済んだあと「戻る」でホームへ戻る
##   --e2e-notification-reenter          操作が済んだあと「戻る」でホームへ戻り、もう一度鈴を押して開き直す
##                                       （--e2e-notification-back とは併用不可）
##   --e2e-notification-fake-received[=<秒>]
##                                       ホームを開いてから指定の秒数後に EventBus.notification_received を出す
##                                       （デバッグ専用。Reverb・Toast は通らない。値なしは 1 秒。仮置き）。画面を開かなくても使える
##   --e2e-notification-fail=<種別>@<対象>
##                                       指定の対象の応答だけを偽の失敗にする。種別は 503・409・429・network、
##                                       対象は list_home（ホームの未読の確認）・list（通知画面の一覧）・read・read_all。
##                                       回数は --e2e-fail-count（既定 1）、先に通す回数は
##                                       --e2e-fail-skip（対象の中での回数）。
##                                       画面を開かなくても使える。他の機能の偽の失敗とは併用しない
## 不正な引数は parse の error に理由が入る。E2EDriver が起動直後に
## `E2E_RESULT: FAIL bad-notification-arg <理由>`（コード 1）で止める。
class_name E2eNotificationPlan
extends RefCounted

const FAIL_KINDS: Array[String] = ["503", "409", "429", "network"]
## 偽の失敗の対象。list_home と list は endpoint が同じなので、ホームの Ensure の通信中かで見分ける
const FAIL_TARGETS: Array[String] = ["list_home", "list", "read", "read_all"]
const ENDPOINT_LIST := "/notification/list"
const ENDPOINT_READ := "/notification/read"
const ENDPOINT_READ_ALL := "/notification/read_all"
## --fake-received の値なしのときの秒数（仮置き）
const FAKE_RECEIVED_DEFAULT_SEC := 1.0
## --e2e-open-notification なしでも指定できる引数
const STANDALONE_ARGS: Array[String] = ["e2e-notification-fail", "e2e-notification-fake-received"]


## 引数を解釈する。戻り値:
##   error          空なら正常。不正ならその理由（鍵・値の中身は入れない）
##   active         通知画面を開いて操作するか（--e2e-open-notification がある）
##   reenter        開き直すか
##   fake_received_sec  fake-received を出す秒数（無ければ -1）
##   steps          操作の列（{op, ...}）。順: wait → read → read_all → retry → back
##   fail_kind・fail_target・fail_skip・fail_count  偽の失敗（fail_target が空なら無し）
static func parse(args: Dictionary) -> Dictionary:
	var plan := {
		"error": "",
		"active": false,
		"reenter": args.has("e2e-notification-reenter"),
		"fake_received_sec": -1.0,
		"steps": [],
		"fail_kind": "",
		"fail_target": "",
		"fail_skip": 0,
		"fail_count": 1,
	}
	var error := _parse_fail(args, plan)
	if error == "":
		error = _parse_fake_received(args, plan)
	if error == "":
		error = _parse_open_mode(args, plan)
	if error == "":
		error = _parse_steps(args, plan)
	plan["error"] = error
	return plan


## 通信の endpoint を、偽の失敗の対象（list_home・list・read・read_all）に直す。通知の endpoint でなければ空。
## list は、ホームの未読の確認（Ensure）が通信中なら list_home、そうでなければ list
## （差し替えの口は endpoint しか渡さないため。設計 7-2 の M1 (b)）。
static func target_of(endpoint: String, home_fetching: bool) -> String:
	match endpoint:
		ENDPOINT_LIST:
			return "list_home" if home_fetching else "list"
		ENDPOINT_READ:
			return "read"
		ENDPOINT_READ_ALL:
			return "read_all"
	return ""


## 偽の失敗を 1 回分数える。plan の対象に当たり、最初の fail_skip 回を過ぎ、残り回数があれば種別を返し、
## state の残りを減らす。それ以外は空文字（本物のサーバーへ送る）。state は {"seen": 0, "remaining": fail_count} で始める。
## 数えるのは plan の対象だけ（別の対象の通信は seen・remaining を動かさない＝対象ごとに別々に数える）。
static func take_fault(
	plan: Dictionary, state: Dictionary, endpoint: String, home_fetching: bool
) -> String:
	if plan["fail_target"] == "" or target_of(endpoint, home_fetching) != plan["fail_target"]:
		return ""
	if int(state["seen"]) < int(plan["fail_skip"]):
		state["seen"] = int(state["seen"]) + 1
		return ""
	if int(state["remaining"]) <= 0:
		return ""
	state["remaining"] = int(state["remaining"]) - 1
	return str(plan["fail_kind"])


## E2E_RESULT: OK の末尾に足す文字列 ` notif_badge=on|off`（ホームの NotificationBadge の可視）。
static func format_badge_suffix(badge_visible: bool) -> String:
	return " notif_badge=" + ("on" if badge_visible else "off")


## `E2E: notification rows=… order=… unread_rows=… header=… read_all=… banner=…` の本体
## （read_all は enabled|disabled、banner は on|off）。
static func format_state_line(
	titles: Array[String], unread_rows: int, header: String, read_all_enabled: bool, banner_on: bool
) -> String:
	return (
		"notification rows=%d order=%s unread_rows=%d header=%s read_all=%s banner=%s"
		% [
			titles.size(),
			",".join(titles),
			unread_rows,
			header,
			"enabled" if read_all_enabled else "disabled",
			"on" if banner_on else "off",
		]
	)


static func _parse_fail(args: Dictionary, plan: Dictionary) -> String:
	if args.has("e2e-notification-fail") and args.has("e2e-fail-count"):
		var count_text := str(args["e2e-fail-count"])
		if not count_text.is_valid_int() or count_text.to_int() < 0:
			return "bad-fail-count %s" % count_text
		plan["fail_count"] = count_text.to_int()
	if args.has("e2e-notification-fail") and args.has("e2e-fail-skip"):
		var skip_text := str(args["e2e-fail-skip"])
		if not skip_text.is_valid_int() or skip_text.to_int() < 0:
			return "bad-fail-skip %s" % skip_text
		plan["fail_skip"] = skip_text.to_int()
	if not args.has("e2e-notification-fail"):
		return ""
	var value := str(args["e2e-notification-fail"])
	if not value.contains("@"):
		return "notification-fail-needs-target %s" % value
	var kind := value.get_slice("@", 0)
	var target := value.get_slice("@", 1)
	if not FAIL_KINDS.has(kind):
		return "bad-notification-fail-kind %s" % kind
	if not FAIL_TARGETS.has(target):
		return "bad-notification-fail-target %s" % target
	plan["fail_kind"] = kind
	plan["fail_target"] = target
	return ""


static func _parse_fake_received(args: Dictionary, plan: Dictionary) -> String:
	if not args.has("e2e-notification-fake-received"):
		return ""
	if args["e2e-notification-fake-received"] is bool:
		plan["fake_received_sec"] = FAKE_RECEIVED_DEFAULT_SEC
		return ""
	var text := str(args["e2e-notification-fake-received"])
	if not text.is_valid_float() or text.to_float() < 0.0:
		return "bad-fake-received %s" % text
	plan["fake_received_sec"] = text.to_float()
	return ""


static func _parse_open_mode(args: Dictionary, plan: Dictionary) -> String:
	if args.has("e2e-open-notification"):
		for other in ["login-bonus", "mailbox", "information"]:
			if args.has("e2e-open-" + other):
				return "open-notification-conflicts-with-open-%s" % other
		plan["active"] = true
		return ""
	# 画面を開かない指定でも使えるもの（偽の失敗・受信の偽装）以外は、開く指定が要る
	for key in args:
		var arg_name := str(key)
		if arg_name.begins_with("e2e-notification-") and not STANDALONE_ARGS.has(arg_name):
			return "needs-open-notification"
	return ""


static func _parse_steps(args: Dictionary, plan: Dictionary) -> String:
	var steps: Array[Dictionary] = []
	if args.has("e2e-notification-reenter") and args.has("e2e-notification-back"):
		return "reenter-conflicts-with-back"
	if args.has("e2e-notification-wait"):
		var wait_text := str(args["e2e-notification-wait"])
		if not wait_text.is_valid_float() or wait_text.to_float() < 0.0:
			return "bad-wait %s" % wait_text
		steps.append({"op": "wait", "sec": wait_text.to_float()})
	if args.has("e2e-notification-read"):
		var specs: Array[String] = []
		if args["e2e-notification-read"] is bool:
			return "bad-notification-spec (empty)"
		for part in str(args["e2e-notification-read"]).split(","):
			if not _is_valid_spec(part):
				return "bad-notification-spec %s" % part
			specs.append(part)
		steps.append({"op": "read", "specs": specs})
	if args.has("e2e-notification-read-all"):
		steps.append({"op": "read_all"})
	if args.has("e2e-notification-retry"):
		steps.append({"op": "retry"})
	if args.has("e2e-notification-back"):
		steps.append({"op": "back"})
	plan["steps"] = steps
	return ""


## 行の指定が正しいか。`#<n>`（n は 1 以上の整数）か、空でないタイトル全文。
static func _is_valid_spec(spec: String) -> bool:
	if spec == "":
		return false
	if spec.begins_with("#"):
		return spec.substr(1).is_valid_int() and spec.substr(1).to_int() >= 1
	return true
