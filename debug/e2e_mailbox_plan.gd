## メール画面の e2e 引数（--e2e-open-mailbox ほか）の解釈と、偽の失敗の数え方・E2E_RESULT の書式。
## 設計は mailbox の client_design.md 7-2。debug/ なので製品の複製には入らない。状態を持たない純関数。
##
## 目的: E2EDriver（debug/e2e_driver.gd）が大きくなりすぎないよう、メールの引数の解釈をここへ分ける（E2eMoonArgs と同じ）。
## 引数（`--名前` か `--名前=値`。メールの画面の操作は mst_mailbox_id の rec_mail_ の後ろの名前で指す）:
##   --e2e-open-mailbox[=button|direct]  ホームからメール画面を開く。--e2e-open-login-bonus とは併用不可。
##                                       button: ホームのボタンを押す。
##                                       direct: SceneRouter.goto_mailbox() を直接呼ぶ保険。
##                                       以下のメール引数はこれが必要
##   --e2e-mailbox-filter=<条件>          絞り込みを操作する。カンマ区切り:
##                                       category:<カテゴリ>・priority:<優先度>・unread・locked
##   --e2e-mailbox-open=<名前>            その行を開き、dwell 待って閉じる（既読の確認）
##   --e2e-mailbox-receive=<名前>         その行を開き「受け取る」。結果が出たら dwell して「閉じる」
##   --e2e-mailbox-lock=<名前>            その行を開き、ロックのボタンを押す。dwell して「閉じる」
##   --e2e-mailbox-receive-all[=<カテゴリ>] カテゴリを指定したらそのタブを選び、「一括受け取り」→確認で「受け取る」
##   --e2e-mailbox-wait=<秒>              次の操作の前に、その秒数だけ待つ（期限が過ぎるのを待つ。ケース H）
##   --e2e-mailbox-stale                  --e2e-mailbox-receive の対象を、先にドライバーが受け取り済みにする（ケース G）
##   --e2e-mailbox-back                   操作が済んだあと「戻る」を押してホームへ戻る
##   --e2e-mailbox-fail=<種別>@<対象>     /mailbox/<対象> の応答だけを偽の失敗にする。種別は 503・409・429・network、
##                                       対象は list・open・receive・receive_all・lock（@ が無い・不明は FAIL）。
##                                       回数は --e2e-fail-count（login・bonus と共有の引数。既定 1）
##   --e2e-fail-skip=<n>                  --e2e-mailbox-fail の対象の最初の n 回は通す（既定 0）
## 不正な引数は parse の error に理由が入る。E2EDriver が起動直後に
## `E2E_RESULT: FAIL bad-mailbox-arg <理由>`（コード 1）で止める。
class_name E2eMailboxPlan
extends RefCounted

const FAIL_KINDS: Array[String] = ["503", "409", "429", "network"]
const FAIL_TARGETS: Array[String] = ["list", "open", "receive", "receive_all", "lock"]
## 操作の名前（rec_mail_ の後ろ）に使える文字
const NAME_PATTERN := "^[a-z0-9_]+$"


## 引数を解釈する。戻り値:
##   error        空なら正常。不正ならその理由（鍵・値の中身は入れない）
##   active       メール画面を開いて操作するか（--e2e-open-mailbox がある）
##   open_mode    "button" か "direct"（active のとき）
##   steps        操作の列（{op, ...}）。順: filter → wait → stale → open → receive → lock
##                → receive_all → back
##   fail_kind・fail_target・fail_skip・fail_count  偽の失敗（fail_target が空なら無し）
static func parse(args: Dictionary) -> Dictionary:
	var plan := {
		"error": "",
		"active": false,
		"open_mode": "",
		"steps": [],
		"fail_kind": "",
		"fail_target": "",
		"fail_skip": 0,
		"fail_count": 1,
	}
	var error := _parse_fail(args, plan)
	if error == "":
		error = _parse_open_mode(args, plan)
	if error == "":
		error = _parse_steps(args, plan)
	plan["error"] = error
	return plan


## 偽の失敗を 1 回分数える。plan の対象の endpoint（/mailbox/<対象>）に当たり、最初の fail_skip 回を過ぎ、
## 残り回数があれば種別（503 など）を返し、state の残りを減らす。それ以外は空文字（本物のサーバーへ送る）。
## state は {"seen": 0, "remaining": plan["fail_count"]} で始める。他のエンドポイントは数えない。
static func take_fault(plan: Dictionary, state: Dictionary, endpoint: String) -> String:
	if plan["fail_target"] == "" or endpoint != "/mailbox/" + str(plan["fail_target"]):
		return ""
	if int(state["seen"]) < int(plan["fail_skip"]):
		state["seen"] = int(state["seen"]) + 1
		return ""
	if int(state["remaining"]) <= 0:
		return ""
	state["remaining"] = int(state["remaining"]) - 1
	return str(plan["fail_kind"])


## E2E_RESULT: OK の末尾に足す文字列。最後の書き込み操作の結果（presenter の last_action）。無ければ空。
## 形: ` mailbox_action=receive result=ok received=gold:gold:5000` /
## ` mailbox_action=receive result=error:20002`。
static func format_suffix(last_action: Dictionary) -> String:
	if last_action.is_empty():
		return ""
	var result := (
		"ok" if last_action.get("ok", false) else "error:%d" % int(last_action["error_code"])
	)
	var suffix := " mailbox_action=%s result=%s" % [last_action["kind"], result]
	if str(last_action.get("received", "")) != "":
		suffix += " received=" + str(last_action["received"])
	return suffix


static func _parse_fail(args: Dictionary, plan: Dictionary) -> String:
	# --e2e-fail-skip はお知らせ・通知・ガチャの偽の失敗（--e2e-information-fail・--e2e-notification-fail・
	# --e2e-gacha-fail）とも共有する。
	# どれも無ければ誤り
	if (
		args.has("e2e-fail-skip")
		and not args.has("e2e-mailbox-fail")
		and not args.has("e2e-information-fail")
		and not args.has("e2e-notification-fail")
		and not args.has("e2e-gacha-fail")
	):
		return "fail-skip-without-mailbox-fail"
	if args.has("e2e-mailbox-fail") and args.has("e2e-fail-count"):
		var count_text := str(args["e2e-fail-count"])
		if not count_text.is_valid_int() or count_text.to_int() < 0:
			return "bad-fail-count %s" % count_text
		plan["fail_count"] = count_text.to_int()
	if args.has("e2e-fail-skip"):
		var skip_text := str(args["e2e-fail-skip"])
		if not skip_text.is_valid_int() or skip_text.to_int() < 0:
			return "bad-fail-skip %s" % skip_text
		plan["fail_skip"] = skip_text.to_int()
	if not args.has("e2e-mailbox-fail"):
		return ""
	var value := str(args["e2e-mailbox-fail"])
	if not value.contains("@"):
		return "mailbox-fail-needs-target %s" % value
	var kind := value.get_slice("@", 0)
	var target := value.get_slice("@", 1)
	if not FAIL_KINDS.has(kind):
		return "bad-mailbox-fail-kind %s" % kind
	if not FAIL_TARGETS.has(target):
		return "bad-mailbox-fail-target %s" % target
	plan["fail_kind"] = kind
	plan["fail_target"] = target
	return ""


static func _parse_open_mode(args: Dictionary, plan: Dictionary) -> String:
	if args.has("e2e-open-mailbox"):
		var mode := "button" if args["e2e-open-mailbox"] is bool else str(args["e2e-open-mailbox"])
		if mode != "button" and mode != "direct":
			return "bad-open-mode %s" % mode
		if args.has("e2e-open-login-bonus"):
			return "open-mailbox-conflicts-with-open-login-bonus"
		plan["active"] = true
		plan["open_mode"] = mode
		return ""
	for key in args:
		if str(key).begins_with("e2e-mailbox-") and key != "e2e-mailbox-fail":
			return "needs-open-mailbox"
	return ""


static func _parse_steps(args: Dictionary, plan: Dictionary) -> String:
	var steps: Array[Dictionary] = []
	if args.has("e2e-mailbox-filter"):
		var conditions := _parse_filter(str(args["e2e-mailbox-filter"]))
		if conditions.has("error"):
			return conditions["error"]
		steps.append({"op": "filter", "conds": conditions["conds"]})
	if args.has("e2e-mailbox-wait"):
		var wait_text := str(args["e2e-mailbox-wait"])
		if not wait_text.is_valid_float() or wait_text.to_float() < 0.0:
			return "bad-wait %s" % wait_text
		steps.append({"op": "wait", "sec": wait_text.to_float()})
	if args.has("e2e-mailbox-stale"):
		if not args.has("e2e-mailbox-receive"):
			return "stale-needs-receive"
		steps.append({"op": "stale", "name": str(args["e2e-mailbox-receive"])})
	for op in ["open", "receive", "lock"]:
		if not args.has("e2e-mailbox-" + op):
			continue
		var mail_name := (
			str(args["e2e-mailbox-" + op]) if args["e2e-mailbox-" + op] is String else ""
		)
		if not RegEx.create_from_string(NAME_PATTERN).search(mail_name):
			return "bad-mailbox-name %s" % op
		steps.append({"op": op, "name": mail_name})
	if args.has("e2e-mailbox-receive-all"):
		var category := ""
		if args["e2e-mailbox-receive-all"] is String:
			category = args["e2e-mailbox-receive-all"]
		if category != "" and not MailFilter.CATEGORIES.has(category):
			return "bad-category %s" % category
		steps.append({"op": "receive_all", "category": category})
	if args.has("e2e-mailbox-back"):
		steps.append({"op": "back"})
	plan["steps"] = steps
	return ""


## 絞り込みの条件（カンマ区切り）。戻り値は {"conds": [{type, value}]} か {"error": 理由}。
static func _parse_filter(text: String) -> Dictionary:
	var conds: Array[Dictionary] = []
	if text == "":
		return {"error": "bad-filter-empty"}
	for part in text.split(","):
		if part == "unread" or part == "locked":
			conds.append({"type": part, "value": ""})
			continue
		var type := part.get_slice(":", 0)
		var value := part.get_slice(":", 1) if part.contains(":") else ""
		if type == "category" and MailFilter.CATEGORIES.has(value):
			conds.append({"type": type, "value": value})
		elif type == "priority" and MailFilter.PRIORITIES.has(value):
			conds.append({"type": type, "value": value})
		else:
			return {"error": "bad-filter-condition %s" % type}
	return {"conds": conds}
