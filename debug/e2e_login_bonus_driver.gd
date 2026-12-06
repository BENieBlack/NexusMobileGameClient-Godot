## ログインボーナス画面の e2e 操作（デバッグ専用。debug/ なので製品の複製には入らない）。
##
## 目的: E2EDriver が大きくなりすぎないよう、ログインボーナス画面（login 直後・ホームから）の操作の流れと、
##       ホームの「ログインボーナス」ボタンを押す操作をここへ分ける。クリック・静止画・画面の時間のリセットは
##       E2EDriver のものを E2eScreenOps で受ける。状態の整形は E2eBonusFormat。
## 流れ: 読み込み完了を待つ（FROM_HOME。失敗表示も完了）→ 写真と最後の状態の記録 →
##   --e2e-receive が指定した入口なら受け取りボタンを押して応答を待つ → ボタンの無い位置をクリックしてホームへ。
##   指定と違う入口では押さず、ボタンの無い位置をクリックして進む（ボタンが出ていても押さない）。
class_name E2eLoginBonusDriver
extends RefCounted

## 受け取りボタンの操作の段階（--e2e-receive）
enum ReceivePhase { NONE, PRESSED, DONE }

## 画面が出てから操作するまでの待ち（秒。E2EDriver.ACTION_DELAY と同じ）
const ACTION_DELAY := 1.5
## 画面のスクリーンショットを撮るまでの待ち（秒。E2EDriver.SHOT_DELAY と同じ）
const SHOT_DELAY := 1.0
## ログインボーナス画面の写真だけ待つ秒数。VIP のスタンプの演出が 1.0 秒ちょうどで終わるので、終わった後に撮る
## （client_design.md 6 節「e2e との関係」・11-1）
const BONUS_SHOT_DELAY := 1.2

## ログインボーナス画面（login_bonus.tscn）の部品のパス
const BONUS_VBOX := "Margin/Center/Panel/VBox/"
const BONUS_STATUS_PATH := BONUS_VBOX + "StatusLabel"
const BONUS_RETRY_PATH := BONUS_VBOX + "RetryButton"
const BONUS_RECEIVE_PATH := BONUS_VBOX + "ReceiveSlot/ReceiveButton"
const BONUS_RECEIVE_MESSAGE_PATH := BONUS_VBOX + "ReceiveSlot/ReceiveMessageLabel"
## 「ボタンの無い位置」: 「タップして続ける」の枠（画面を閉じるタップを受ける。ボタンと重ならない）
const BONUS_TAP_AREA_PATH := BONUS_VBOX + "TapBg"
## ホームの「ログインボーナス」ボタン
const HOME_LOGIN_BONUS_BUTTON_PATH := "Margin/Root/Middle/RightNav/LoginBonusButton"
## 受け取りボタンの結果を待つ最長（秒）。失敗の文が出ない・ボタンも消えない異常でも、閉じる操作へ進む
const RECEIVE_WAIT_MAX := 8.0

var _args: Dictionary
var _dwell: float
var _ops: E2eScreenOps
## ホームの「ログインボーナス」ボタンを押したか（--e2e-open-login-bonus は 1 回だけ）
var _bonus_opened: bool = false
## 受け取りボタンの操作の段階（NONE → PRESSED → DONE）。入口ごとではなく通しで 1 回だけ押す
var _receive_phase: ReceivePhase = ReceivePhase.NONE
## 受け取りボタンを押してからの秒数（応答待ちの上限 RECEIVE_WAIT_MAX の判定用）
var _receive_wait: float = 0.0
## 先行受け取り（--e2e-stale-receive）を実行中か・済んだか
var _stale_running: bool = false
var _stale_done: bool = false
## 受け取りの結果（none / no_button / ok / refreshed / failed）。E2E_RESULT に出す
var _receive_outcome: String = "none"
## 入口ごとの、ログインボーナス画面の最後の状態の文字列（キー: login / home）。E2E_RESULT に出す
var _bonus_states: Dictionary = {}
## FROM_HOME の画面が読み込み完了（描画済み or 失敗表示）になったか。完了時に画面の時間を 0 に戻す
var _bonus_home_loaded: bool = false


func _init(p_args: Dictionary, p_dwell: float, p_ops: E2eScreenOps) -> void:
	_args = p_args
	_dwell = p_dwell
	_ops = p_ops


## --e2e-receive の値（home / login）。無い・値なし・他の値は ""（押さない）。
static func receive_entry(args: Dictionary) -> String:
	var value: Variant = args.get("e2e-receive", null)
	if value is String and (value == "home" or value == "login"):
		return value
	return ""


## ホームの「ログインボーナス」ボタンを押したか（ホームの写真の名前の出し分けに使う）。
func has_opened() -> bool:
	return _bonus_opened


## E2E_RESULT: OK の末尾に足す、ログインボーナス画面の最後の状態と受け取りの結果。
func result_suffix() -> String:
	return E2eBonusFormat.bonus_result_suffix(_bonus_states, _receive_outcome)


## ホームで --e2e-open-login-bonus なら「ログインボーナス」ボタンを押して FROM_HOME へ進む（1 回だけ）。
## 戻り値: このフレームの操作を済ませた（ホームの呼び出し側は以降の処理をしない）なら true。
func open_from_home(scene: Node, scene_time: float) -> bool:
	if not _args.has("e2e-open-login-bonus") or _bonus_opened:
		return false
	var button := scene.get_node_or_null(HOME_LOGIN_BONUS_BUTTON_PATH) as Button
	if button == null:
		# ボタンが無い（開けない）。そのまま終了へ進む
		print("E2E: ホームにログインボーナスのボタンがありません")
		_bonus_opened = true
		return true
	if scene_time < ACTION_DELAY + _dwell or _ops.is_clicking.call():
		return true
	_bonus_opened = true
	_ops.reset_scene_time.call()
	_ops.click_at.call(button.get_global_rect().get_center(), true)
	return true


## ログインボーナス画面（entry = "login" か "home"）の操作。
## scene_time は画面に入ってからの秒、error_delta はこのフレームの経過秒、elapsed は起動からの秒（出力の t=）。
func drive(
	scene: Node, entry: String, scene_time: float, error_delta: float, elapsed: float
) -> void:
	var presenter := scene as LoginBonusPresenter
	var retry := scene.get_node_or_null(BONUS_RETRY_PATH) as Button
	var is_error := retry != null and retry.visible
	# --- 1. 読み込み完了（描画済み・または失敗表示）まで待つ。FROM_HOME は通信が入るので、完了時に画面の時間を 0 に戻し、
	#        写真・操作の待ちを完了からの時間で数える（FROM_LOGIN は従来どおり画面が出てからの時間） ---
	if entry == "home" and not _bonus_home_loaded:
		if presenter == null or (presenter.current_screen == null and not is_error):
			return
		_bonus_home_loaded = true
		_ops.reset_scene_time.call()
		return
	# --- 2. 写真（FROM_HOME は bonus_home、エラー表示は bonus_home_error）と最後の状態の記録 ---
	if is_error:
		_ops.shot.call("bonus_home_error", SHOT_DELAY, "bonus_home_error")
	elif entry == "home":
		_ops.shot.call("bonus_home", BONUS_SHOT_DELAY, "bonus_home")
	else:
		_ops.shot.call("bonus", BONUS_SHOT_DELAY, "")
	if presenter != null and presenter.current_screen != null:
		_bonus_states[entry] = E2eBonusFormat.format_bonus_state(
			presenter.current_screen, _is_node_visible(scene.get_node_or_null(BONUS_RECEIVE_PATH))
		)
	# --- 3. 受け取りボタン（指定した入口だけ。1 回だけ） ---
	if receive_entry(_args) == entry and _receive_phase != ReceivePhase.DONE:
		_drive_receive(scene, scene_time, error_delta, elapsed)
		return
	# --- 4. 閉じる（ボタンの無い位置をクリック） ---
	if scene_time > ACTION_DELAY + _dwell and not _ops.is_clicking.call():
		_ops.reset_scene_time.call()
		_ops.click_at.call(_tap_point(scene), true)


## 受け取りボタンの操作。ボタンが出ていれば（先行受け取りの後）押し、応答を待つ。
## 応答の判定: ボタンが消えた（成功 or 取り直しでもう受け取れない）→ `E2E: 受け取り応答` の行（基準時刻）。
##   失敗の文が出た（通信断など。ボタンは残る）・待ちの上限（RECEIVE_WAIT_MAX）→ 失敗として次へ進む。
func _drive_receive(scene: Node, scene_time: float, error_delta: float, elapsed: float) -> void:
	var button := scene.get_node_or_null(BONUS_RECEIVE_PATH) as Button
	if _stale_running:
		return
	if _receive_phase == ReceivePhase.NONE:
		if not _is_node_visible(button):
			# ボタンが出ていない画面。押さずに進む（確認用に出力する）
			if scene_time > ACTION_DELAY + _dwell:
				print("E2E: 受け取りボタン無し")
				_receive_outcome = "no_button"
				_receive_phase = ReceivePhase.DONE
			return
		if scene_time < ACTION_DELAY + _dwell or _ops.is_clicking.call():
			return
		# 押す直前に、別の経路でサーバー側を受け取り済みにする（古い画面のボタンを押して業務エラーにする）
		if _args.has("e2e-stale-receive") and not _stale_done:
			_do_stale_receive(scene as LoginBonusPresenter)
			return
		_receive_phase = ReceivePhase.PRESSED
		_receive_wait = 0.0
		# 受け取りボタンのクリックは「画面を進めるクリック」に数えない（進まない検出の誤検出を避ける）
		_ops.click_at.call(button.get_global_rect().get_center(), false)
		return
	# PRESSED: 応答待ち
	_receive_wait += error_delta
	if _ops.is_clicking.call():
		return
	var message := scene.get_node_or_null(BONUS_RECEIVE_MESSAGE_PATH) as Label
	if not _is_node_visible(button):
		# 応答を受けた。再生するスタンプがあれば成功、無ければ取り直し（業務エラー）の画面
		_receive_outcome = "ok" if _has_playing_stamp(scene as LoginBonusPresenter) else "refreshed"
		print(
			"E2E: 受け取り応答 frame=",
			Engine.get_frames_drawn(),
			" t=",
			"%.3f" % elapsed,
			" outcome=",
			_receive_outcome
		)
		_finish_receive()
	elif (message != null and message.visible) or _receive_wait > RECEIVE_WAIT_MAX:
		_receive_outcome = "failed"
		print("E2E: 受け取り失敗 message=", message.text if message != null else "")
		_finish_receive()


func _finish_receive() -> void:
	_receive_phase = ReceivePhase.DONE
	# 押した後は dwell 待ってから閉じる（応答の後の画面を見せる）
	_ops.reset_scene_time.call()


## 先行受け取り: ドライバーが ReceiveVipLoginBonusUseCase を直接呼ぶ（画面は触らない）。
## 画面のボタンは古い値のまま残るので、その後に押すとサーバーが業務エラーを返す。
func _do_stale_receive(presenter: LoginBonusPresenter) -> void:
	_stale_running = true
	var offer := presenter.current_screen.receive_offer
	var result: ReceiveVipLoginBonusResult = await (
		AppContext
		. receive_vip_login_bonus_use_case()
		. handle(offer.mst_vip_login_bonus_id, IdempotencyKey.generate())
	)
	print("E2E: 先行受け取り ok=", result.ok)
	_stale_running = false
	_stale_done = true
	# 先行受け取りの後も、画面の待ち時間を計り直して押す（連続で押さない）
	_ops.reset_scene_time.call()


## 画面を閉じるタップの位置（ボタンの無い位置）。「タップして続ける」の枠の中心。無ければ画面中央。
func _tap_point(scene: Node) -> Vector2:
	var area := scene.get_node_or_null(BONUS_TAP_AREA_PATH) as Control
	if area != null and area.is_visible_in_tree():
		return area.get_global_rect().get_center()
	return scene.get_viewport().get_visible_rect().size / 2.0


func _is_node_visible(node: Node) -> bool:
	return node is Control and (node as Control).is_visible_in_tree()


## VIP の今日のマスにスタンプの再生（押し直し）があるか。再受け取りの成功の判定に使う。
func _has_playing_stamp(presenter: LoginBonusPresenter) -> bool:
	if (
		presenter == null
		or presenter.current_screen == null
		or presenter.current_screen.vip == null
	):
		return false
	for cell in presenter.current_screen.vip.cells:
		if cell.play_stamp:
			return true
	return false
