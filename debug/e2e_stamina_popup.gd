## スタミナのポップアップの e2e 操作（デバッグ専用。debug/ なので製品の複製には入らない。home-player-info 10-8）。
##
## 目的: E2EDriver が大きくなりすぎないよう、ポップアップの引数の解釈と操作の流れをここへ分ける。
##       クリックの送り方は E2EDriver のものを Callable で受ける（実際のマウス操作に近い送り方）。
## 引数: `--e2e-stamina-popup[=auto|outside|toggle|repeat]`（値なしは auto。--e2e-home-hold と併用できる）
##   auto     ホームが落ち着いた後（ACTION_DELAY + dwell 後）に値側の StaminaTapButton の中心を
##            クリックして開き、
##            何もせず 5 秒の自動（OverlayHost のタイマー）で閉じるのを待つ
##   outside  開いている間に、背景（画面の中央。ボタンのない位置）をクリックして閉じる
##   toggle   開いている間に、スタミナの位置をもう一度クリックして閉じる（この 2 回目のクリックは StaminaTapButton
##            ではなく前面の StaminaPopupLayer が受ける。ポップアップが開き直らないことの確認）
##   repeat   自動で閉じるたびに、もう一度スタミナをクリックして開き直す（--e2e-home-hold の間くり返す。
##            5 秒の自動クローズをまたいで回復の進みを 1 本で撮る）
##   不正な値は parse の error に理由が入り、E2EDriver が
##   `E2E_RESULT: FAIL bad-stamina-popup-arg <理由>`（コード 1）で止める。
## 出力: 開いたとき・閉じたとき・開いている間の文が変わるたび（1 秒ごと）に
##       `E2E: stamina_popup state=open|closed text=<文>` を出す。
##       E2E_RESULT の末尾に ` stamina_popup=open|closed` を足す。
## 注意: スタミナの行が無いときは開かない。クリックの 1 秒後に開いていなければ「開かなかった」として終える。
class_name E2eStaminaPopup
extends RefCounted

## 操作の種類（next_action の戻り値）
enum Action { NONE, OPEN, CLOSE_OUTSIDE, CLOSE_TOGGLE }

const MODES: Array[String] = ["auto", "outside", "toggle", "repeat"]
## 開いてから、背景・スタミナの位置をクリックして閉じるまでの待ち（秒。文が減るのを見せる）
const CLOSE_AFTER := 2.5
## 閉じてから、repeat で開き直すまでの待ち（秒）
const REOPEN_AFTER := 0.5
## クリックしてから、開いたかを見届けるまでの待ち（秒。行が無いと開かない）
const OPEN_WAIT := 1.0

## ホーム（home.tscn）の部品のパス
const TAP_PATH := "Margin/Root/TopBar/Row/StaminaBox/StaminaValueArea/StaminaTapButton"
const LAYER_PATH := "StaminaPopupLayer"
const LABEL_PATH := "StaminaPopupLayer/StaminaPopup/StaminaRemainLabel"

var _plan: Dictionary = {}
var _mode: String = ""
var _dwell: float = 0.0
## クリックを送る Callable（引数: ビューポート座標の Vector2）と、クリック送信中かを返す Callable
var _click: Callable
var _is_clicking: Callable
## 開いた回数（開いたのを見届けた回数）
var _opened_count: int = 0
## 直前に観測した状態（開いているか）と文（文が変わったときだけ出力するため）
var _was_open: bool = false
var _last_text: String = ""
## 開いた（または閉じた）ときの scene_time。待ちの基準
var _event_time: float = 0.0
## OPEN のクリックを送った scene_time（見届け待ちの基準）。送っていなければ -1
var _open_click_time: float = -1.0
## 開かなかった（行が無い）と判断して終えたか
var _gave_up: bool = false


func _init(plan: Dictionary, dwell: float, click: Callable, is_clicking: Callable) -> void:
	_plan = plan
	_mode = plan["mode"]
	_dwell = dwell
	_click = click
	_is_clicking = is_clicking


## 引数からドライバーを作る。--e2e-stamina-popup が無ければ null。
static func create(
	args: Dictionary, dwell: float, click: Callable, is_clicking: Callable
) -> E2eStaminaPopup:
	var plan := parse(args)
	if not plan["active"]:
		return null
	return E2eStaminaPopup.new(plan, dwell, click, is_clicking)


## 引数の不正の理由（空なら正常）。
func plan_error() -> String:
	return _plan["error"]


## E2E_RESULT の末尾（ドライバーが無ければ空）。
static func suffix_of(driver: E2eStaminaPopup) -> String:
	return "" if driver == null else format_suffix(driver.is_open())


## 引数を解釈する純関数。戻り値: {"active": bool, "mode": String, "error": String}。
## 引数が無ければ active=false。値なし（true）と空文字は auto。
static func parse(args: Dictionary) -> Dictionary:
	var plan := {"active": false, "mode": "", "error": ""}
	if not args.has("e2e-stamina-popup"):
		return plan
	plan["active"] = true
	var value: Variant = args["e2e-stamina-popup"]
	var mode := "auto" if (value is bool or str(value) == "") else str(value)
	if not MODES.has(mode):
		plan["error"] = "unknown-mode"
		return plan
	plan["mode"] = mode
	return plan


## 状態の行（E2E: stamina_popup state=open|closed text=<文>）。
static func format_line(is_open: bool, text: String) -> String:
	return "E2E: stamina_popup state=%s text=%s" % ["open" if is_open else "closed", text]


## E2E_RESULT の末尾に足す文字列。
static func format_suffix(is_open: bool) -> String:
	return " stamina_popup=" + ("open" if is_open else "closed")


## 次の操作を決める純関数（時刻はすべてホームに入ってからの秒）。
##   mode          auto / outside / toggle / repeat
##   is_open       いま開いているか
##   opened_count  これまでに開いた回数
##   scene_time    いまの時刻
##   open_time     今の開き始めの時刻（開いているとき）／最後に閉じた時刻（閉じているとき）
##   start_time    最初に開く時刻（ACTION_DELAY + dwell）
##   end_time      repeat の打ち切り時刻（HOME_QUIT_DELAY + dwell + home-hold。これを過ぎたら開き直さない）
static func next_action(
	mode: String,
	is_open: bool,
	opened_count: int,
	scene_time: float,
	open_time: float,
	start_time: float,
	end_time: float
) -> Action:
	if is_open:
		if scene_time - open_time < CLOSE_AFTER:
			return Action.NONE
		match mode:
			"outside":
				return Action.CLOSE_OUTSIDE
			"toggle":
				return Action.CLOSE_TOGGLE
		return Action.NONE
	if opened_count == 0:
		return Action.OPEN if scene_time >= start_time else Action.NONE
	if mode == "repeat" and scene_time < end_time and scene_time - open_time >= REOPEN_AFTER:
		return Action.OPEN
	return Action.NONE


## 操作を全部終えたか（呼び出し側は、これが真になるまでホームの終了を待つ）。
## 1 回も開かなかった（行が無い）場合・開いて閉じ終えた場合（repeat は打ち切り時刻の後）に真。
func is_finished(scene_time: float, end_time: float) -> bool:
	if _gave_up:
		return true
	if _was_open or _opened_count == 0:
		return false
	if _mode == "repeat":
		return scene_time >= end_time
	return true


## いま開いているか（E2E_RESULT 用）。
func is_open() -> bool:
	return _was_open


## 毎フレーム呼ぶ。状態の変化と文の変化を出力し、次の操作を 1 つ送る。
## scene: ホーム。scene_time: ホームに入ってからの秒。end_time: repeat の打ち切り時刻。
func drive(scene: Node, scene_time: float, end_time: float, start_time: float) -> void:
	var layer := scene.get_node_or_null(LAYER_PATH) as Control
	var label := scene.get_node_or_null(LABEL_PATH) as Label
	var tap := scene.get_node_or_null(TAP_PATH) as Button
	if layer == null or label == null or tap == null:
		_gave_up = true
		print("E2E: stamina_popup ホームにポップアップの部品がありません")
		return
	_observe(layer.visible, label.text, scene_time)
	if _gave_up or _is_clicking.call():
		return
	# OPEN のクリックを送った後、開いたかを見届ける。開かなければ終える
	if _open_click_time >= 0.0 and not _was_open:
		if scene_time - _open_click_time >= OPEN_WAIT:
			if _opened_count == 0:
				_gave_up = true
				print("E2E: stamina_popup 開きませんでした（スタミナの行なし）")
			else:
				# 開き直しが届かなかった: もう一度試せるようにする
				_open_click_time = -1.0
		return
	var action := next_action(
		_mode, _was_open, _opened_count, scene_time, _event_time, start_time, end_time
	)
	match action:
		Action.OPEN:
			_open_click_time = scene_time
			_click.call(tap.get_global_rect().get_center())
		Action.CLOSE_OUTSIDE:
			_click.call(scene.get_viewport().get_visible_rect().size / 2.0)
		Action.CLOSE_TOGGLE:
			_click.call(tap.get_global_rect().get_center())


## 状態（開閉）と文の変化を出力する。開いた・閉じたとき、開いている間に文が変わったときに 1 行出す。
func _observe(is_open_now: bool, text: String, scene_time: float) -> void:
	if is_open_now and not _was_open:
		_was_open = true
		_opened_count += 1
		_event_time = scene_time
		_open_click_time = -1.0
		_last_text = text
		print(format_line(true, text))
	elif not is_open_now and _was_open:
		_was_open = false
		_event_time = scene_time
		_last_text = ""
		print(format_line(false, ""))
	elif is_open_now and text != _last_text:
		_last_text = text
		print(format_line(true, text))
