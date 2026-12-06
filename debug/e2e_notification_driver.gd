## 通知画面の e2e 操作（デバッグ専用。debug/ なので製品の複製には入らない。notification の client_design.md 7-2・7-3）。
##
## 目的: E2EDriver が大きくなりすぎないよう、通知画面の操作の流れをここへ分ける。引数の解釈は E2eNotificationPlan。
##       実際のマウス操作に近づけ、ボタン・行の中心をクリックする（クリックそのものは E2EDriver の送り方を Callable で受ける）。
## 流れ:
##   - ホーム: 鈴を押す前に ACTION_DELAY + dwell 待ち、さらにホームの未読の確認（Ensure）の通信が終わる（成功・失敗）のを待つ
##     （上限 ENSURE_WAIT_LIMIT 秒。待たないと Ensure と画面の list が player.lock で並び、画面側が 409 になりうるため。
##     本番の挙動の確認ではなく、録画を安定させるための待ち）。押す前の点を出力する
##   - 通知画面: 一覧の取得が終わる（成功・失敗とも）のを待ち、`E2E: notification rows=…` を出す。
##     操作（step）を 1 つずつ、操作の間に ACTION_DELAY + dwell を空けて行う。1 つ済むたびに状態の行を出す
##     - wait      指定の秒数だけ待つ
##     - read      行をクリック → 通信が終わるまで待つ。指定の数だけ繰り返す
##     - read_all  「すべて既読」をクリック（無効なら何もしない）
##     - retry     帯、または中央の「再試行」を 1 回クリック（出ていなければ何もしない）
##     - back      「戻る」をクリック（ホームへ戻ったあとの終了は E2EDriver）
##   - reenter: 操作がすべて済んだあと「戻る」→ ホームで dwell → もう一度鈴を押して開き直す。開き直すたびに
##     状態の行を出す（出力済みの印を、鈴を押すたびに下ろす）
##   - fake-received: ホームで指定の秒数後に EventBus.notification_received を出す（Reverb・Toast は通らない）
## 注意: クリックは「画面を進めるクリック」に数えない（進まない検出の誤検出を避ける）。鍵・トークンは扱わない。
class_name E2eNotificationDriver
extends RefCounted

## 操作の間の待ち（秒。E2EDriver.ACTION_DELAY と同じ）
const ACTION_DELAY := 1.5
## 静止画を撮るまでに、最後の操作から空ける秒数（クリックの反映・描画を待つ）
const SHOT_SETTLE := 0.5
## ホームの未読の確認（Ensure）の完了を待つ上限（秒。ACTION_DELAY の後から数える）
const ENSURE_WAIT_LIMIT := 5.0

## ホームの「通知」ボタンと点
const HOME_BUTTON := "Margin/Root/Middle/LeftNav/NotificationButton"
const HOME_BADGE := "Margin/Root/Middle/LeftNav/NotificationButton/NotificationBadge"
const ROOT := "Margin/Root/"
const SCROLL := ROOT + "ListArea/ListScroll"
const BACK := ROOT + "Header/HeaderRow/BackButton"
const READ_ALL := ROOT + "Header/HeaderRow/ReadAllButton"
const UNREAD_LABEL := ROOT + "SubHeader/UnreadLabel"
const BANNER := ROOT + "Banner"
const BANNER_RETRY := ROOT + "Banner/BannerRow/BannerRetryButton"
const LIST_RETRY := ROOT + "ListArea/StatusBox/RetryButton"

var _steps: Array = []
var _dwell: float = 0.0
## クリックを送る Callable（引数: ビューポート座標の Vector2）と、クリック送信中かを返す Callable
var _click: Callable
var _is_clicking: Callable
## 通知の未読の状態（メモリ）。null なら AppContext のデバッグ用の窓口を使う（テストは偽物を渡す）
var _unread: NotificationUnreadRepository
## 最後に操作してからの秒数（操作の間の待ちの基準）
var _since: float = 0.0
var _index: int = 0
var _phase: int = 0
var _spec_index: int = 0
var _announced: bool = false
var _plan: Dictionary = {}
var _fault_state: Dictionary = {}
## 「再試行」をまだ押していないか（retry の操作が 1 回だけ押すため）
var _retry_pending: bool = false
## ホームの鈴を押した（または押す準備に入った）か。最初の 1 回だけ
var _opened: bool = false
## 開き直しの途中（「戻る」を押してホームへ戻り、鈴を押し直すのを待っている）か
var _reenter_waiting: bool = false
## 開き直しを済ませたか（1 回だけ）
var _reentered: bool = false
## fake-received を出したか（1 回だけ）
var _fake_sent: bool = false


func _init(
	plan: Dictionary,
	dwell: float,
	click: Callable,
	is_clicking: Callable,
	unread: NotificationUnreadRepository = null
) -> void:
	_plan = plan
	_steps = plan["steps"]
	_fault_state = {"seen": 0, "remaining": plan["fail_count"]}
	_retry_pending = true
	_dwell = dwell
	_click = click
	_is_clicking = is_clicking
	_unread = unread


## 引数の不正の理由（空なら正常）。
func plan_error() -> String:
	return _plan["error"]


## 偽の失敗の指定があるか（あれば E2EDriver が通信の差し替えの口へ登録する）。
func has_fault() -> bool:
	return _plan["fail_target"] != ""


## endpoint を偽の失敗にするなら種別（503 など）、しないなら空文字（回数・skip を数える）。
## /notification/list は、ホームの Ensure が通信中（is_fetching）かで list_home と list に振り分ける。
func fault_kind(endpoint: String) -> String:
	if not endpoint.begins_with("/notification/"):
		return ""
	return E2eNotificationPlan.take_fault(_plan, _fault_state, endpoint, _home_fetching())


## ホームから通知画面をまだ開いていない、または開き直しを待っているか。
func open_pending() -> bool:
	return (_plan["active"] and not _opened) or _reenter_waiting


## 鈴を押して通知画面を開く。押す前に ACTION_DELAY + dwell 待ち、Ensure の完了を待つ
## （scene_time は画面に入ってからの秒数。Ensure が終わらなくても ENSURE_WAIT_LIMIT 秒で押す）。
## 押す前の点を `E2E: notification home notif_badge=…` で出す。動いたら true。
func open_from_home(scene: Node, scene_time: float) -> bool:
	var ready_at := ACTION_DELAY + _dwell
	if scene_time < ready_at or _is_clicking.call():
		return false
	if _home_fetching() and scene_time < ready_at + ENSURE_WAIT_LIMIT:
		return false
	var reenter := _reenter_waiting
	_opened = true
	print("E2E: notification home", E2eNotificationPlan.format_badge_suffix(_badge_visible(scene)))
	var button := scene.get_node_or_null(HOME_BUTTON) as Button
	if button == null:
		print("E2E: ホームに通知のボタンがありません")
		_reenter_waiting = false
		return true
	if reenter:
		# 開き直し: 2 回目の画面でも状態の行を出す（出力済みの印を下ろす）
		_reenter_waiting = false
		_reentered = true
		_announced = false
		_since = 0.0
	_click.call(button.get_global_rect().get_center())
	return true


## ホームで fake-received の時刻になったら、EventBus.notification_received を 1 回出す（デバッグ専用）。
## Reverb・Toast は通らない。メモリの更新は AppContext の受け手が行い、点の付け直しは HomePresenter が行う。
func drive_home(scene_time: float) -> void:
	var sec: float = _plan["fake_received_sec"]
	if sec < 0.0 or _fake_sent or scene_time < sec:
		return
	_fake_sent = true
	print("E2E: notification_received を偽装して出します（Reverb・Toast は通りません）")
	EventBus.notification_received.emit("e2e_fake")


## E2E_RESULT: OK の末尾に足す文字列 ` notif_badge=on|off`（ホームの NotificationBadge の可視）。
## ホームで終わるときだけ呼ぶ。通知の引数がなくても付ける（ケース A は引数なしのホーム保持で点を見るため。
## お知らせの info_badge は引数があるときだけだが、設計 7-3 のケース A に合わせて条件を付けない）。
func result_suffix(home_scene: Node) -> String:
	return E2eNotificationPlan.format_badge_suffix(_badge_visible(home_scene))


## 静止画の [ファイル名, 状態のキー]。取得前・通信中・クリック直後は空（撮らない）。状態が変わるたび別のキーになる。
func shot_info(scene: Node) -> Array[String]:
	var presenter := scene as NotificationPresenter
	if presenter == null or not presenter.has_fetched() or presenter.is_busy():
		return []
	# 操作の直後（クリックの送信中・反映前）は撮らない。撮った画像は 1 フレーム前の画面のことがある
	if _is_clicking.call() or _since < SHOT_SETTLE:
		return []
	var label := "notification"
	match presenter.current_view():
		NotificationPresenter.View.ERROR:
			label = "notification_error"
		NotificationPresenter.View.EMPTY:
			label = "notification_empty"
	var state := _state_line(scene, presenter) + label
	return [label, label + str(state.hash()) + str(_index) + str(_spec_index)]


## 毎フレーム呼ぶ。全部の操作が済んで待ちも終えたら true（呼び出し側が結果を出して終了する）。
func drive(scene: Node, delta: float) -> bool:
	var presenter := scene as NotificationPresenter
	if presenter == null:
		return false
	_since += delta
	if _reenter_waiting:
		return false
	if not presenter.has_fetched() or presenter.is_busy():
		return false
	if not _announced:
		_announced = true
		_since = 0.0
		print("E2E: ", _state_line(scene, presenter))
	if _index >= _steps.size():
		return _finish(scene)
	_run_step(scene, presenter, _steps[_index])
	return false


## 操作がすべて済んだあと。開き直しがあれば「戻る」を押してホームでの待ちに入り（まだ終わらない）、
## なければ待ちが済んだら true。
func _finish(scene: Node) -> bool:
	if not _is_ready():
		return false
	if _plan["reenter"] and not _reentered:
		_press(scene, BACK)
		_reenter_waiting = true
		return false
	return true


func _run_step(scene: Node, presenter: NotificationPresenter, step: Dictionary) -> void:
	match step["op"]:
		"wait":
			if _since >= float(step["sec"]):
				_advance(scene, presenter)
		"read":
			_step_read(scene, presenter, step)
		"read_all":
			_step_read_all(scene, presenter)
		"retry":
			_step_retry(scene, presenter)
		"back":
			if _is_ready():
				_press(scene, BACK)
				_index += 1


# --- 操作 ---


## 行をクリックして既読にする。specs を 1 つずつ。
## 段階: 0 行をクリック → 1 通信が終わって待ちが済むのを待つ（失敗でも進む）。
func _step_read(scene: Node, presenter: NotificationPresenter, step: Dictionary) -> void:
	var specs: Array = step["specs"]
	if _spec_index >= specs.size():
		_spec_index = 0
		_advance(scene, presenter)
		return
	if _phase == 0:
		var row := presenter.row_of(specs[_spec_index])
		if row == null:
			print("E2E: 通知の行が見つかりません spec=", specs[_spec_index])
			_spec_index += 1
			return
		if _press_scrolled(scene, row):
			_to_phase(1)
		return
	if _is_ready() and not presenter.is_busy():
		_spec_index += 1
		_phase = 0
		_since = 0.0
		print("E2E: ", _state_line(scene, presenter))


## 「すべて既読」をクリックする（無効なら何もせず次へ）。クリック後、通信が終わって待ちが済むのを待つ。
func _step_read_all(scene: Node, presenter: NotificationPresenter) -> void:
	if _phase == 0:
		if not _is_ready():
			return
		var button := scene.get_node(READ_ALL) as Button
		if button.disabled:
			_advance(scene, presenter)
			return
		_press(scene, READ_ALL)
		_to_phase(1)
		return
	if _is_ready() and not presenter.is_busy():
		_advance(scene, presenter)


## 「再試行」を 1 回クリックする（帯があれば帯、中央の失敗なら中央。出ていなければ何もしない）。
## 押したら、通信が終わって待ちが済むのを待ってから次へ。
func _step_retry(scene: Node, presenter: NotificationPresenter) -> void:
	if not _is_ready():
		return
	if _phase == 1:
		if not presenter.is_busy():
			_advance(scene, presenter)
		return
	if _retry_pending:
		_retry_pending = false
		for path in [BANNER_RETRY, LIST_RETRY]:
			var button := scene.get_node_or_null(path) as Button
			if button != null and button.is_visible_in_tree() and not button.disabled:
				_press(scene, path)
				_to_phase(1)
				return
	_advance(scene, presenter)


# --- 小さな部品 ---


## 次の操作へ。状態の行を出す。
func _advance(scene: Node, presenter: NotificationPresenter) -> void:
	_index += 1
	_phase = 0
	_since = 0.0
	print("E2E: ", _state_line(scene, presenter))


func _to_phase(phase: int) -> void:
	_phase = phase
	_since = 0.0


## 画面の状態の行（E2eNotificationPlan.format_state_line）。画面のノードから読む（presenter の公開は増やさない）。
func _state_line(scene: Node, presenter: NotificationPresenter) -> String:
	var read_all := scene.get_node(READ_ALL) as Button
	var banner := scene.get_node(BANNER) as Control
	var header := scene.get_node(UNREAD_LABEL) as Label
	return E2eNotificationPlan.format_state_line(
		presenter.displayed_titles(),
		presenter.displayed_unread_count(),
		header.text,
		not read_all.disabled,
		banner.visible
	)


func _badge_visible(home_scene: Node) -> bool:
	var badge := home_scene.get_node_or_null(HOME_BADGE) as Control
	return badge != null and badge.visible


## ホームの未読の確認（Ensure）が通信中か。
func _home_fetching() -> bool:
	var unread := _unread
	if unread == null:
		unread = AppContext.debug_notification_unread_repository()
	return unread != null and unread.is_fetching()


## 操作の間の待ちが済み、クリック送信中でないか。
func _is_ready() -> bool:
	return _since >= ACTION_DELAY + _dwell and not _is_clicking.call()


func _press(scene: Node, path: String) -> void:
	var button := scene.get_node(path) as Button
	_click.call(button.get_global_rect().get_center())
	_since = 0.0


## 一覧の中の行を押す。画面の外なら見える位置までスクロールして、次のフレームに押す。
func _press_scrolled(scene: Node, control: Control) -> bool:
	var scroll := scene.get_node(SCROLL) as ScrollContainer
	if not scroll.get_global_rect().encloses(control.get_global_rect()):
		scroll.ensure_control_visible(control)
		return false
	if not _is_ready():
		return false
	_click.call(control.get_global_rect().get_center())
	_since = 0.0
	return true
