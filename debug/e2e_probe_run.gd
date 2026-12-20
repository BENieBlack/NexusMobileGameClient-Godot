## 描画の指標の記録の進行（--e2e-frame-probe。デバッグ専用。E2EDriver が大きくなりすぎないよう分けた）。
##
## 集計と出力の形は FrameProbe。ここは「どの画面で・いつ記録し、記録中は画面の操作を止めるか」を持つ。
class_name E2eProbeRun
extends RefCounted

const FrameProbe := preload("res://debug/frame_probe.gd")

## メールの一覧の画面（件数の多い一覧の重さを見る。--e2e-frame-probe と --e2e-probe-scroll を併用）
const MAILBOX_SCENE := "res://contexts/mailbox/presentation/mailbox/mailbox.tscn"
const MAILBOX_LIST_SCROLL := "Margin/Root/ListArea/ListScroll"

## 描画の指標の記録。画面が変わるたびに作り直す。記録済みの画面は _probed_scenes に入れて 1 回だけにする
var _probe: RefCounted = null
var _probed_scenes: Dictionary = {}
## 現在の画面に入ってからの秒数を 0 に戻す Callable（E2EDriver のもの）
var _reset_scene_time: Callable


func _init(p_reset_scene_time: Callable) -> void:
	_reset_scene_time = p_reset_scene_time


## 記録の秒数（--e2e-frame-probe=<秒>）。無い・数値でない・0 以下は 0（記録しない）。
static func frame_probe_seconds(args: Dictionary) -> float:
	var value: Variant = args.get("e2e-frame-probe", null)
	if value is String and value.is_valid_float():
		return maxf(0.0, value.to_float())
	return 0.0


## ログインボーナス画面とホームで、画面が出てから指定秒のあいだ指標を集める。
## 戻り値: 記録中なら false（呼び出し側は画面の操作をしない）、記録しない・済んだなら true。
## 流れ: 画面が出た最初のフレームで FrameProbe を作る → 毎フレーム advance → 指定秒に達したら 1 行出して済みにする。
## 画面ごとに 1 回だけ（_probed_scenes）。ホームはタイマーが動き続けるので、窓の外の値は見ない。
func run(args: Dictionary, scene_path: String, delta: float, scene: Node = null) -> bool:
	var seconds := frame_probe_seconds(args)
	if seconds <= 0.0 or _probed_scenes.has(scene_path):
		return true
	if (
		scene_path != SceneRouter.LOGIN_BONUS_SCENE
		and scene_path != SceneRouter.LOGIN_BONUS_FROM_HOME_SCENE
		and scene_path != SceneRouter.HOME_SCENE
		and scene_path != MAILBOX_SCENE
	):
		return true
	# メールの一覧は、一覧（LIST）が出てから測る。読み込み中・失敗・空の間は記録を始めず、操作は止めない
	# （ERROR・EMPTY では一覧が隠れたままなので、止めると画面の操作が永久に動かない）。scene が無いときも始めない
	if scene_path == MAILBOX_SCENE and (scene == null or not _mailbox_list_ready(scene)):
		return true
	if _probe == null:
		_probe = FrameProbe.new(seconds)
	# メールの一覧では、--e2e-probe-scroll の速さ（px/秒）で一覧を往復させながら測る（件数の多い一覧の重さ）
	if scene_path == MAILBOX_SCENE and scene != null:
		_scroll_mailbox_list(scene, scroll_speed(args), _probe.elapsed())
	if not _probe.advance(delta):
		return false
	var summary: Dictionary = _probe.result()
	print(
		FrameProbe.format_line(
			scene_path.get_file().get_basename(), _probe.frames(), summary, FrameProbe.is_headless()
		)
	)
	_probed_scenes[scene_path] = true
	_probe = null
	# 記録の間に進んだ画面の時間は、操作の待ち（ACTION_DELAY など）に数えず 0 から数え直す
	_reset_scene_time.call()
	return true


## 一覧を往復させる速さ（--e2e-probe-scroll=<px/秒>）。無い・数値でない・0 以下は 0（スクロールしない）。
static func scroll_speed(args: Dictionary) -> float:
	var value: Variant = args.get("e2e-probe-scroll", null)
	if value is String and value.is_valid_float():
		return maxf(0.0, value.to_float())
	return 0.0


## 経過秒に応じた一覧の位置（px）。最大位置で折り返して往復させる（最大位置が 0 以下なら 0）。
static func scroll_offset(elapsed: float, speed: float, max_scroll: float) -> float:
	if speed <= 0.0 or max_scroll <= 0.0:
		return 0.0
	var travel := fmod(elapsed * speed, max_scroll * 2.0)
	return travel if travel <= max_scroll else max_scroll * 2.0 - travel


## 一覧が出ているか。読み込み中は一覧（ListScroll）が隠れていて、一覧（LIST）になると表示される。
## 件数が画面に収まる短い一覧でも準備完了になる（スクロールの範囲が無ければ _scroll_mailbox_list が動かさない）。
func _mailbox_list_ready(scene: Node) -> bool:
	var scroll := scene.get_node_or_null(MAILBOX_LIST_SCROLL) as ScrollContainer
	return scroll != null and scroll.is_visible_in_tree()


func _scroll_mailbox_list(scene: Node, speed: float, elapsed: float) -> void:
	if speed <= 0.0:
		return
	var scroll := scene.get_node_or_null(MAILBOX_LIST_SCROLL) as ScrollContainer
	if scroll == null:
		return
	# 範囲が画面より短い（max_scroll が 0 以下）ときは scroll_offset が 0 を返すので、動かさない
	var bar := scroll.get_v_scroll_bar()
	var max_scroll := float(bar.max_value - bar.page)
	scroll.scroll_vertical = int(scroll_offset(elapsed, speed, max_scroll))
