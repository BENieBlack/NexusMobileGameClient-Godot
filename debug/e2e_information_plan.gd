## お知らせ画面の e2e 引数（--e2e-open-information ほか）の解釈と、偽の失敗の数え方・出力の書式。
## 設計は information の client_design.md 7-2。debug/ なので製品の複製には入らない。状態を持たない純関数。
##
## 目的: E2EDriver（debug/e2e_driver.gd）が大きくなりすぎないよう、お知らせの引数の解釈をここへ分ける
##       （E2eMailboxPlan と同じ流儀）。
## 引数（`--名前` か `--名前=値`。お知らせの行は、表示順の番号 `#<n>`（1 始まり）かタイトル全文で指す）:
##   --e2e-open-information[=button|direct]
##                                       ホームからお知らせ画面を開く。--e2e-open-mailbox・
##                                       --e2e-open-login-bonus とは併用不可。
##                                       button: ホームのボタンを押す。direct: SceneRouter.goto_information() を
##                                       直接呼ぶ保険。以下の画面の操作の引数はこれが必要
##   --e2e-information-reset-read        端末の既読を空にする（ドライバーの起動時。login の前）。画面を開かなくても使える
##   --e2e-information-mark-all-read     ホームのシーンがツリーに入った時点（_ready の前）に、メモリの一覧の全件を既読にする。
##                                       画面を開かなくても使える
##   --e2e-information-tab=<コード>      タブを押す（important・event・gacha・maintenance・bug。
##                                       「すべて」は無い。省略時は重要が開く）
##   --e2e-information-open=<指定>[,<指定>...]  その行を押して本文を開き、dwell 待ってから「戻る」。カンマ区切りは順に
##   --e2e-information-retry             取り直しの帯（または中央）、本文の失敗の「再試行」を 1 回押す（出ていなければ何もしない）
##   --e2e-information-scroll-end        本文を開くたびに最下部までスクロールして dwell する
##   --e2e-information-wait=<秒>         ホームで「お知らせ」ボタンを押す前に、その秒数だけ待つ（待つ間に別の端末で
##                                       お知らせを足す。ケース G。仮置き: 設計の「次の操作の前」を「画面を開く前」と読む）
##   --e2e-information-back              操作が済んだあと一覧の「戻る」を押してホームへ戻る
##   --e2e-information-fail=<種別>@list  POST /information/list の応答だけを偽の失敗にする。種別は 503・409・429・network、
##                                       対象は list だけ（@ が無い・不明は FAIL）。回数は --e2e-fail-count（既定 1）、
##                                       最初の n 回を通すのは --e2e-fail-skip（メール・login と共有。単独で使う）
## 不正な引数は parse の error に理由が入る。E2EDriver が起動直後に
## `E2E_RESULT: FAIL bad-information-arg <理由>`（コード 1）で止める。
class_name E2eInformationPlan
extends RefCounted

const FAIL_KINDS: Array[String] = ["503", "409", "429", "network"]
## 偽の失敗の対象（/information/<対象>）。本文の取得は ApiClient.download で偽の失敗にできない
const FAIL_TARGETS: Array[String] = ["list"]
const FAIL_ENDPOINT := "/information/list"
## --e2e-open-information なしでも指定できる引数
const STANDALONE_ARGS: Array[String] = [
	"e2e-information-fail", "e2e-information-reset-read", "e2e-information-mark-all-read"
]


## 引数を解釈する。戻り値:
##   error          空なら正常。不正ならその理由（鍵・値の中身は入れない）
##   active         お知らせ画面を開いて操作するか（--e2e-open-information がある）
##   open_mode      "button" か "direct"（active のとき）
##   reset_read     既読を空にするか
##   mark_all_read  ホームで全件を既読にするか
##   wait_sec       ボタンを押す前に待つ秒数（無ければ 0）
##   scroll_end     本文を最下部までスクロールするか
##   retry          「再試行」を押すか
##   steps          操作の列（{op, ...}）。順: tab → open → retry → back
##   fail_kind・fail_target・fail_skip・fail_count  偽の失敗（fail_target が空なら無し）
static func parse(args: Dictionary) -> Dictionary:
	var plan := {
		"error": "",
		"active": false,
		"open_mode": "",
		"reset_read": args.has("e2e-information-reset-read"),
		"mark_all_read": args.has("e2e-information-mark-all-read"),
		"wait_sec": 0.0,
		"scroll_end": args.has("e2e-information-scroll-end"),
		"retry": args.has("e2e-information-retry"),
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


## 偽の失敗を 1 回分数える。plan の対象の endpoint に当たり、最初の fail_skip 回を過ぎ、残り回数があれば
## 種別（503 など）を返し、state の残りを減らす。それ以外は空文字（本物のサーバーへ送る）。
## state は {"seen": 0, "remaining": plan["fail_count"]} で始める。他のエンドポイント（login を含む）は数えない。
static func take_fault(plan: Dictionary, state: Dictionary, endpoint: String) -> String:
	if plan["fail_target"] == "" or endpoint != FAIL_ENDPOINT:
		return ""
	if int(state["seen"]) < int(plan["fail_skip"]):
		state["seen"] = int(state["seen"]) + 1
		return ""
	if int(state["remaining"]) <= 0:
		return ""
	state["remaining"] = int(state["remaining"]) - 1
	return str(plan["fail_kind"])


## E2E_RESULT: OK の末尾に足す文字列 ` info_badge=on|off`（ホームの NoticeBadge の可視）。
static func format_badge_suffix(badge_visible: bool) -> String:
	return " info_badge=" + ("on" if badge_visible else "off")


## `E2E: information body=<タイトル> state=shown|error` の本体。
static func format_body_line(title: String, shown: bool) -> String:
	return "information body=%s state=%s" % [title, "shown" if shown else "error"]


static func _parse_fail(args: Dictionary, plan: Dictionary) -> String:
	if args.has("e2e-information-fail") and args.has("e2e-fail-count"):
		var count_text := str(args["e2e-fail-count"])
		if not count_text.is_valid_int() or count_text.to_int() < 0:
			return "bad-fail-count %s" % count_text
		plan["fail_count"] = count_text.to_int()
	if args.has("e2e-fail-skip") and args.has("e2e-information-fail"):
		var skip_text := str(args["e2e-fail-skip"])
		if not skip_text.is_valid_int() or skip_text.to_int() < 0:
			return "bad-fail-skip %s" % skip_text
		plan["fail_skip"] = skip_text.to_int()
	if not args.has("e2e-information-fail"):
		return ""
	var value := str(args["e2e-information-fail"])
	if not value.contains("@"):
		return "information-fail-needs-target %s" % value
	var kind := value.get_slice("@", 0)
	var target := value.get_slice("@", 1)
	if not FAIL_KINDS.has(kind):
		return "bad-information-fail-kind %s" % kind
	if not FAIL_TARGETS.has(target):
		return "bad-information-fail-target %s" % target
	plan["fail_kind"] = kind
	plan["fail_target"] = target
	return ""


static func _parse_open_mode(args: Dictionary, plan: Dictionary) -> String:
	if args.has("e2e-open-information"):
		var mode := (
			"button" if args["e2e-open-information"] is bool else str(args["e2e-open-information"])
		)
		if mode != "button" and mode != "direct":
			return "bad-open-mode %s" % mode
		if args.has("e2e-open-login-bonus"):
			return "open-information-conflicts-with-open-login-bonus"
		if args.has("e2e-open-mailbox"):
			return "open-information-conflicts-with-open-mailbox"
		plan["active"] = true
		plan["open_mode"] = mode
		return ""
	# 画面を開かない指定でも使えるもの（偽の失敗・既読の操作）以外は、開く指定が要る
	for key in args:
		var arg_name := str(key)
		if arg_name.begins_with("e2e-information-") and not STANDALONE_ARGS.has(arg_name):
			return "needs-open-information"
	return ""


static func _parse_steps(args: Dictionary, plan: Dictionary) -> String:
	var steps: Array[Dictionary] = []
	if args.has("e2e-information-wait"):
		var wait_text := str(args["e2e-information-wait"])
		if not wait_text.is_valid_float() or wait_text.to_float() < 0.0:
			return "bad-wait %s" % wait_text
		plan["wait_sec"] = wait_text.to_float()
	if args.has("e2e-information-tab"):
		var code := str(args["e2e-information-tab"])
		if not InformationText.TAB_CODES.has(code):
			return "bad-tab %s" % code
		steps.append({"op": "tab", "code": code})
	if args.has("e2e-information-open"):
		var specs: Array[String] = []
		for part in str(args["e2e-information-open"]).split(","):
			if not _is_valid_spec(part):
				return "bad-information-spec %s" % part
			specs.append(part)
		steps.append({"op": "open", "specs": specs})
	if args.has("e2e-information-retry"):
		steps.append({"op": "retry"})
	if args.has("e2e-information-back"):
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
