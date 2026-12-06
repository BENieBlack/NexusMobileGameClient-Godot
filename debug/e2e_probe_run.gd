## 描画の指標の記録の進行（--e2e-frame-probe。デバッグ専用。E2EDriver が大きくなりすぎないよう分けた）。
##
## 集計と出力の形は FrameProbe。ここは「どの画面で・いつ記録し、記録中は画面の操作を止めるか」を持つ。
class_name E2eProbeRun
extends RefCounted

const FrameProbe := preload("res://debug/frame_probe.gd")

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
func run(args: Dictionary, scene_path: String, delta: float) -> bool:
	var seconds := frame_probe_seconds(args)
	if seconds <= 0.0 or _probed_scenes.has(scene_path):
		return true
	if (
		scene_path != SceneRouter.LOGIN_BONUS_SCENE
		and scene_path != SceneRouter.LOGIN_BONUS_FROM_HOME_SCENE
		and scene_path != SceneRouter.HOME_SCENE
	):
		return true
	if _probe == null:
		_probe = FrameProbe.new(seconds)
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
