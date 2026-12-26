## ガチャ画面の e2e 引数（--e2e-open-gacha ほか）の解釈と、偽の失敗の数え方・E2E_RESULT の書式。
## 設計は gacha の client_design.md 7-2・7-3。debug/ なので製品の複製には入らない。状態を持たない純関数。
##
## 目的: E2EDriver（debug/e2e_driver.gd）が大きくなりすぎないよう、ガチャの引数の解釈をここへ分ける（E2eMailboxPlan と同じ）。
## 引数（`--名前` か `--名前=値`）:
##   --e2e-open-gacha[=button|direct]  ホームからガチャ画面を開く。他の --e2e-open-* とは併用不可。
##                                     button: ホームの「ガチャ」ボタンを押す。
##                                     direct: SceneRouter.goto_gacha() を直接呼ぶ保険。
##                                     以下のガチャ引数（fail 以外）はこれが必要
##   --e2e-gacha-select=<mst_gacha_id>  一覧からそのガチャを選んで詳細を開く
##   --e2e-gacha-rates                  詳細で「排出率」を開き、dwell して閉じる（--e2e-gacha-select が必要）
##   --e2e-gacha-draw=<1|10>            詳細で「1 回」「10 回」を押す。結果が出たら dwell して閉じる（--e2e-gacha-select が必要）
##   --e2e-gacha-candidate=<候補 id>    候補の選択が開いたら、その id の行を選んで「決定」（--e2e-gacha-draw が必要）
##   --e2e-gacha-day-changed            最初の draw を偽の 1700（日跨ぎ）にする（--e2e-gacha-draw が必要）
##   --e2e-gacha-fail=<種別>@draw       draw の応答だけを偽の失敗にする。種別は 503・409・network
##                                     （@ が無い・対象が draw でない・不明な種別は FAIL）。
##                                     回数は --e2e-fail-count（既定 1）、最初の n 回を通すのは --e2e-fail-skip（既定 0）
## 不正な引数は parse の error に理由が入る。E2EDriver が起動直後に
## `E2E_RESULT: FAIL bad-gacha-arg <理由>`（コード 1）で止める。
class_name E2eGachaPlan
extends RefCounted

const FAIL_KINDS: Array[String] = ["503", "409", "network"]
const FAIL_TARGETS: Array[String] = ["draw"]
## 偽の 1700 の種別（E2eFakeFailure.make が BUSINESS・error_code 1700 の結果を作る）
const DAY_CHANGED_KIND := "1700"
## ガチャ id・候補 id に使える文字
const ID_PATTERN := "^[A-Za-z0-9_.-]+$"
## ガチャの画面を開く引数と衝突する、他の画面の入口（--e2e-open-<名前>）
const OTHER_OPENS: Array[String] = [
	"mailbox", "information", "notification", "login-bonus", "settings"
]


## 引数を解釈する。戻り値:
##   error        空なら正常。不正ならその理由（鍵・値の中身は入れない）
##   active       ガチャ画面を開いて操作するか（--e2e-open-gacha がある）
##   open_mode    "button" か "direct"（active のとき）
##   select       選ぶガチャの id（無ければ空）
##   candidate    選ぶ候補の id（無ければ空）
##   steps        詳細での操作の列（{op: "rates"} → {op: "draw", count}）
##   day_changed  最初の draw を偽の 1700 にするか
##   fail_kind・fail_target・fail_skip・fail_count  偽の失敗（fail_target が空なら無し）
static func parse(args: Dictionary) -> Dictionary:
	var plan := {
		"error": "",
		"active": false,
		"open_mode": "",
		"select": "",
		"candidate": "",
		"steps": [],
		"day_changed": false,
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


## 偽の失敗を 1 回分数える。draw（/gacha/draw）だけが対象。day_changed なら最初の 1 回は 1700 を返す。
## 続いて fail_target に当たり、最初の fail_skip 回を過ぎ、残り回数があれば種別を返す。
## それ以外は空文字（本物のサーバーへ送る）。state は {"seen": 0, "remaining": plan["fail_count"], "day_done": false}。
static func take_fault(plan: Dictionary, state: Dictionary, endpoint: String) -> String:
	if endpoint != "/gacha/draw":
		return ""
	if plan["day_changed"] and not state.get("day_done", false):
		state["day_done"] = true
		return DAY_CHANGED_KIND
	if plan["fail_target"] == "":
		return ""
	if int(state["seen"]) < int(plan["fail_skip"]):
		state["seen"] = int(state["seen"]) + 1
		return ""
	if int(state["remaining"]) <= 0:
		return ""
	state["remaining"] = int(state["remaining"]) - 1
	return str(plan["fail_kind"])


## E2E_RESULT: OK の末尾に足す文字列。最後の draw の結果（presenter の last_draw に daily・step を足したもの）。無ければ空。
## 形: ` gacha_action=draw result=ok prizes=item:item_1:1,item:item_2:3 daily=1 step=1` /
## ` gacha_action=draw result=error:19004 prizes= daily=10 step=1`。
static func format_suffix(last_draw: Dictionary) -> String:
	if last_draw.is_empty():
		return ""
	var result := "ok" if last_draw.get("ok", false) else "error:%s" % str(last_draw["error"])
	return (
		" gacha_action=draw result=%s prizes=%s daily=%d step=%d"
		% [
			result,
			str(last_draw.get("prizes", "")),
			int(last_draw.get("daily", 0)),
			int(last_draw.get("step", 0)),
		]
	)


## 一覧の行の出力（`E2E: gacha rows=<件数> ids=<表示順>` の本文）。
static func format_rows(ids: Array[String]) -> String:
	return "gacha rows=%d ids=%s" % [ids.size(), ",".join(ids)]


static func _parse_fail(args: Dictionary, plan: Dictionary) -> String:
	if args.has("e2e-gacha-fail") and args.has("e2e-fail-count"):
		var count_text := str(args["e2e-fail-count"])
		if not count_text.is_valid_int() or count_text.to_int() < 0:
			return "bad-fail-count %s" % count_text
		plan["fail_count"] = count_text.to_int()
	if args.has("e2e-gacha-fail") and args.has("e2e-fail-skip"):
		var skip_text := str(args["e2e-fail-skip"])
		if not skip_text.is_valid_int() or skip_text.to_int() < 0:
			return "bad-fail-skip %s" % skip_text
		plan["fail_skip"] = skip_text.to_int()
	if not args.has("e2e-gacha-fail"):
		return ""
	var value := str(args["e2e-gacha-fail"])
	if not value.contains("@"):
		return "gacha-fail-needs-target %s" % value
	var kind := value.get_slice("@", 0)
	var target := value.get_slice("@", 1)
	if not FAIL_KINDS.has(kind):
		return "bad-gacha-fail-kind %s" % kind
	if not FAIL_TARGETS.has(target):
		return "bad-gacha-fail-target %s" % target
	plan["fail_kind"] = kind
	plan["fail_target"] = target
	return ""


static func _parse_open_mode(args: Dictionary, plan: Dictionary) -> String:
	if args.has("e2e-open-gacha"):
		var mode := "button" if args["e2e-open-gacha"] is bool else str(args["e2e-open-gacha"])
		if mode != "button" and mode != "direct":
			return "bad-open-mode %s" % mode
		for other in OTHER_OPENS:
			if args.has("e2e-open-" + other):
				return "open-gacha-conflicts-with-open-%s" % other
		plan["active"] = true
		plan["open_mode"] = mode
		return ""
	# 偽の失敗だけは画面を開かなくても指定できる（mailbox と同じ）
	for key in args:
		if str(key).begins_with("e2e-gacha-") and key != "e2e-gacha-fail":
			return "needs-open-gacha"
	return ""


static func _parse_steps(args: Dictionary, plan: Dictionary) -> String:
	if not plan["active"]:
		return ""
	var steps: Array[Dictionary] = []
	if args.has("e2e-gacha-select"):
		var select := _id_of(args["e2e-gacha-select"])
		if select == "":
			return "bad-gacha-select"
		plan["select"] = select
	var needs_select := ["rates", "draw", "candidate", "day-changed"]
	for key in needs_select:
		if args.has("e2e-gacha-" + key) and plan["select"] == "":
			return "%s-needs-select" % key
	if args.has("e2e-gacha-rates"):
		steps.append({"op": "rates"})
	if args.has("e2e-gacha-draw"):
		var count_text := str(args["e2e-gacha-draw"])
		if count_text != "1" and count_text != "10":
			return "bad-gacha-draw %s" % count_text
		steps.append({"op": "draw", "count": count_text.to_int()})
	for key in ["candidate", "day-changed"]:
		if args.has("e2e-gacha-" + key) and not args.has("e2e-gacha-draw"):
			return "%s-needs-draw" % key
	if args.has("e2e-gacha-candidate"):
		var candidate := _id_of(args["e2e-gacha-candidate"])
		if candidate == "":
			return "bad-gacha-candidate"
		plan["candidate"] = candidate
	plan["day_changed"] = args.has("e2e-gacha-day-changed")
	plan["steps"] = steps
	return ""


## id として使える文字列ならそのまま、そうでなければ空文字（値なしの true も空）。
static func _id_of(value: Variant) -> String:
	if not value is String:
		return ""
	if not RegEx.create_from_string(ID_PATTERN).search(value):
		return ""
	return value
