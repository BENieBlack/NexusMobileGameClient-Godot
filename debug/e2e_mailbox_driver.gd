## メール画面の e2e 操作（デバッグ専用。debug/ なので製品の複製には入らない。mailbox の client_design.md 7-2・7-3）。
##
## 目的: E2EDriver が大きくなりすぎないよう、メール画面の操作の流れをここへ分ける。引数の解釈は E2eMailboxPlan。
##       実際のマウス操作に近づけ、ボタン・行の中心をクリックする（クリックそのものは E2EDriver の送り方を Callable で受ける）。
## 流れ: 画面が落ち着く（読み込み中・通信中でない）のを待ち、`E2E: mailbox rows=…` の行を出す。操作（step）を 1 つずつ、
##   操作の間に ACTION_DELAY + dwell を空けて行う。1 つの操作が終わるたびに状態の行を出す。
##   一覧の取得に失敗したら（--e2e-mailbox-fail=…@list）「再試行」を押す。
##   - filter       タブ・優先度（ボタンを押して開き、選択肢を選ぶ）・未読のみ・ロック中のみを押す
##   - wait         指定秒数だけ何もしない（一覧は自動で取り直さない約束の確認。通信もしない）
##   - stale        ドライバーが ReceiveMailUseCase を直接呼んで先に受け取り済みにする（古い画面で 20002 を出す）
##   - open         行 → 詳細（dwell）→ 閉じる
##   - receive      行 → 詳細 →「受け取る」→（失敗に「再試行」があれば押す）→ 結果（dwell）→ 閉じる
##   - lock         行 → 詳細 → ロックのボタン →（失敗に再試行があれば押す）→ dwell → 閉じる
##   - receive_all  （カテゴリのタブ）→「一括受け取り」→ 確認「受け取る」→（再試行）→ 結果（dwell）→ 閉じる
##   - back         「戻る」を押す（ホームへ戻ったあとの終了は E2EDriver）
## 注意: クリックは「画面を進めるクリック」に数えない（進まない検出の誤検出を避ける）。鍵・トークンは扱わない。
class_name E2eMailboxDriver
extends RefCounted

## 操作の間の待ち（秒。E2EDriver.ACTION_DELAY と同じ）
const ACTION_DELAY := 1.5

## ホームの「メール」ボタン
const HOME_BUTTON := "Margin/Root/Middle/RightNav/MailButton"
const SCROLL := "Margin/Root/ListArea/ListScroll"
const TABS_SCROLL := "Margin/Root/CategoryScroll"
const TABS := "Margin/Root/CategoryScroll/CategoryTabs"
const PRIORITY := "Margin/Root/FilterRow/PriorityButton"
const UNREAD_ONLY := "Margin/Root/FilterRow/UnreadOnlyButton"
const LOCKED_ONLY := "Margin/Root/FilterRow/LockedOnlyButton"
const RECEIVE_ALL := "Margin/Root/BottomBar/ReceiveAllButton"
const BACK := "Margin/Root/Header/HeaderRow/BackButton"
const LIST_RETRY := "Margin/Root/ListArea/StatusBox/RetryButton"
const DETAIL := "Overlay/Center/MailDetail/VBox/"
const DETAIL_RECEIVE := DETAIL + "ReceiveButton"
const DETAIL_LOCK := DETAIL + "BottomRow/LockButton"
const DETAIL_CLOSE := DETAIL + "BottomRow/CloseButton"
const DETAIL_RETRY := DETAIL + "RetryButton"
const DETAIL_NOTICE := DETAIL + "NoticeLabel"
const RESULT_CLOSE := "Overlay/Center/ReceiveResult/VBox/CloseButton"
const CONFIRM := "Overlay/Center/ConfirmDialog/VBox/"
const CONFIRM_OK := CONFIRM + "ButtonRow/ConfirmButton"
const CONFIRM_CANCEL := CONFIRM + "ButtonRow/CancelButton"
const CONFIRM_RETRY := CONFIRM + "RetryButton"
const CONFIRM_ERROR := CONFIRM + "ErrorLabel"

var _steps: Array = []
var _dwell: float = 0.0
## クリックを送る Callable（引数: ビューポート座標の Vector2）と、クリック送信中かを返す Callable
var _click: Callable
var _is_clicking: Callable
## 最後に操作してからの秒数（操作の間の待ちの基準）
var _since: float = 0.0
var _delta: float = 0.0
var _index: int = 0
var _phase: int = 0
var _cond: int = 0
var _sub: int = 0
var _wait_left: float = -1.0
var _announced: bool = false
var _error_seen: bool = false
var _stale_running: bool = false
## presenter が解放されたあとも出力できるよう、最後の書き込み操作の結果を写しておく
var _last_action: Dictionary = {}
var _plan: Dictionary = {}
var _fault_state: Dictionary = {}
## ホームの「メール」ボタンを押した（または direct で開いた）か。1 回だけ
var _opened: bool = false


func _init(plan: Dictionary, dwell: float, click: Callable, is_clicking: Callable) -> void:
	_plan = plan
	_steps = plan["steps"]
	_fault_state = {"seen": 0, "remaining": plan["fail_count"]}
	_dwell = dwell
	_click = click
	_is_clicking = is_clicking


## 引数の不正の理由（空なら正常）。
func plan_error() -> String:
	return _plan["error"]


## 偽の失敗の指定があるか（あれば E2EDriver が通信の差し替えの口へ登録する）。
func has_fault() -> bool:
	return _plan["fail_target"] != ""


## endpoint を偽の失敗にするなら種別（503 など）、しないなら空文字（回数・skip を数える）。
func fault_kind(endpoint: String) -> String:
	return E2eMailboxPlan.take_fault(_plan, _fault_state, endpoint)


## ホームからメール画面をまだ開いていないか（--e2e-open-mailbox があるときだけ真）。
func open_pending() -> bool:
	return _plan["active"] and not _opened


## メール画面を開く。button: ホームの「メール」ボタンをクリック。direct: 直接遷移する
## （ホームのボタンの接続を足さない場合の保険。ボタンの動作の確認はしない）。
## 画面に出てから ACTION_DELAY + dwell 待つ（scene_time は画面に入ってからの秒数）。動いたら true。
func open_from_home(scene: Node, scene_time: float) -> bool:
	if scene_time < ACTION_DELAY + _dwell or _is_clicking.call():
		return false
	_opened = true
	if _plan["open_mode"] == "direct":
		print("E2E: メール画面へ直接遷移します（direct）")
		SceneRouter.goto_mailbox()
		return true
	var button := scene.get_node_or_null(HOME_BUTTON) as Button
	if button == null:
		print("E2E: ホームにメールのボタンがありません")
		return true
	_click.call(button.get_global_rect().get_center())
	return true


## 最後の書き込み操作の結果の文字列（E2E_RESULT の末尾。無ければ空）。
func result_suffix() -> String:
	return E2eMailboxPlan.format_suffix(_last_action)


## 静止画の [ファイル名, 状態のキー]。読み込み中・通信中は空（撮らない）。状態が変わるたび別のキーになる。
func shot_info(scene: Node) -> Array[String]:
	var presenter := scene as MailboxPresenter
	if presenter == null or presenter.is_busy():
		return []
	var label := "mailbox"
	match presenter.current_overlay():
		MailboxPresenter.Overlay.DETAIL:
			label = "mailbox_detail"
		MailboxPresenter.Overlay.RESULT:
			label = "mailbox_result"
		MailboxPresenter.Overlay.CONFIRM:
			label = "mailbox_confirm"
		_:
			if presenter.current_view() == MailboxPresenter.View.ERROR:
				label = "mailbox_error"
			elif presenter.current_view() == MailboxPresenter.View.EMPTY:
				label = "mailbox_empty"
	var state := (
		presenter.summary_line()
		+ _text_of(scene, DETAIL_NOTICE)
		+ _text_of(scene, CONFIRM_ERROR)
		+ str(presenter.current_overlay())
	)
	return [label, label + str(state.hash())]


## 毎フレーム呼ぶ。全部の操作が済んで待ちも終えたら true（呼び出し側が結果を出して終了する）。
func drive(scene: Node, delta: float) -> bool:
	var presenter := scene as MailboxPresenter
	if presenter == null:
		return false
	_since += delta
	_delta = delta
	_last_action = presenter.last_action.duplicate()
	if presenter.is_busy() or presenter.current_view() == MailboxPresenter.View.LOADING:
		return false
	if not _announced:
		_announced = true
		print("E2E: ", presenter.summary_line())
	if presenter.current_view() == MailboxPresenter.View.ERROR:
		_press_if_ready(scene, LIST_RETRY)
		return false
	if _index >= _steps.size():
		return _is_ready()
	_run_step(scene, presenter, _steps[_index])
	return false


func _run_step(scene: Node, presenter: MailboxPresenter, step: Dictionary) -> void:
	match step["op"]:
		"filter":
			_step_filter(scene, presenter, step)
		"wait":
			_step_wait(presenter, step)
		"stale":
			_step_stale(presenter, step)
		"open", "receive", "lock":
			_step_mail(scene, presenter, step)
		"receive_all":
			_step_receive_all(scene, presenter, step)
		"back":
			if _is_ready():
				_press(scene, BACK)
				_index += 1


# --- 操作 ---


## 絞り込み。条件を 1 つずつ押す。優先度は 1 回目にボタンを押して開き、2 回目に選択肢を選ぶ。
func _step_filter(scene: Node, presenter: MailboxPresenter, step: Dictionary) -> void:
	var conds: Array = step["conds"]
	if _cond >= conds.size():
		_advance(presenter)
		return
	var cond: Dictionary = conds[_cond]
	var type: String = cond["type"]
	if type == "category":
		var index := MailFilter.CATEGORIES.find(cond["value"]) + 1
		if _press_scrolled(scene, TABS_SCROLL, scene.get_node(TABS).get_child(index) as Button):
			_cond += 1
	elif type == "priority":
		_step_priority(scene, cond["value"])
	elif _press_if_ready(scene, UNREAD_ONLY if type == "unread" else LOCKED_ONLY):
		_cond += 1


## 優先度: ボタンを押して開く（動画に映る）→ 待ってから選択肢を選ぶ（ポップアップの項目は座標で押さず直接選ぶ）。
func _step_priority(scene: Node, priority: String) -> void:
	var option := scene.get_node(PRIORITY) as OptionButton
	if _sub == 0:
		if _press_if_ready(scene, PRIORITY):
			_sub = 1
		return
	if not _is_ready():
		return
	for i in range(option.item_count):
		if option.get_item_metadata(i) == priority:
			option.select(i)
			option.item_selected.emit(i)
	option.get_popup().hide()
	_since = 0.0
	_sub = 0
	_cond += 1


func _step_wait(presenter: MailboxPresenter, step: Dictionary) -> void:
	if _wait_left < 0.0:
		_wait_left = float(step["sec"])
		print("E2E: mailbox wait ", _wait_left, " 秒（この間は操作も通信もしない）")
		return
	_wait_left -= _delta
	if _wait_left <= 0.0:
		_wait_left = -1.0
		_advance(presenter)


## 先行受け取り: ドライバーが UseCase を直接呼ぶ（画面は触らない）。画面の一覧は古いまま残り、
## その後に押すとサーバーが 20002 を返す。
func _step_stale(presenter: MailboxPresenter, step: Dictionary) -> void:
	if _stale_running:
		return
	var mail := presenter.mail_of(step["name"])
	if mail == null:
		print("E2E: メールが見つかりません name=", step["name"])
		_advance(presenter)
		return
	_stale_running = true
	var result: ReceiveMailResult = await (AppContext.receive_mail_use_case().handle(
		mail, IdempotencyKey.generate(), IdempotencyKey.generate()
	))
	print("E2E: 先行受け取り ok=", result.ok)
	_stale_running = false
	_since = 0.0
	_index += 1
	_phase = 0


## 行を開いて、open（閉じるだけ）・receive・lock をする。
## 段階: 0 行を押す → 1 詳細が出て既読の記録が済んだら操作ボタンを押す → 2 結果・失敗を待つ（再試行を押す）→ 3 閉じる。
func _step_mail(scene: Node, presenter: MailboxPresenter, step: Dictionary) -> void:
	var op: String = step["op"]
	match _phase:
		0:
			var row := presenter.row_of(step["name"])
			if row == null:
				print("E2E: メールの行が見つかりません name=", step["name"])
				_advance(presenter)
				return
			presenter.last_action = {}
			if _press_scrolled(scene, SCROLL, row):
				_phase = 1
		1:
			if presenter.current_overlay() != MailboxPresenter.Overlay.DETAIL:
				if _since > 5.0:
					_phase = 0
				return
			if not _is_ready():
				return
			if op == "open":
				_to_phase(3)
				return
			presenter.last_action = {}
			_press(scene, DETAIL_RECEIVE if op == "receive" else DETAIL_LOCK)
			_phase = 2
		2:
			_wait_operation(scene, presenter, op, DETAIL_RETRY, 3)
		3:
			_close_overlay(scene, presenter)


## 書き込み操作の応答を待つ。成功（結果の画面・ロックの反映）→ 閉じる段階へ。失敗は文を dwell 見せてから
## 「再試行」が出ていれば押し、出ていなければ閉じる段階へ。
func _wait_operation(
	scene: Node, presenter: MailboxPresenter, op: String, retry_path: String, close_phase: int
) -> void:
	var overlay := presenter.current_overlay()
	if overlay == MailboxPresenter.Overlay.RESULT or overlay == MailboxPresenter.Overlay.NONE:
		_to_phase(close_phase)
		return
	if str(presenter.last_action.get("kind", "")) != op:
		return
	if presenter.last_action.get("ok", false):
		_to_phase(close_phase)
		return
	if not _error_seen:
		_error_seen = true
		_since = 0.0
		return
	if not _is_ready():
		return
	var retry := scene.get_node(retry_path) as Button
	if retry.is_visible_in_tree() and not retry.disabled:
		presenter.last_action = {}
		_error_seen = false
		_press(scene, retry_path)
	elif not retry.is_visible_in_tree():
		_to_phase(close_phase)


## 一括受け取り。段階: 0 （カテゴリのタブ）→ 1 「一括受け取り」→ 2 確認で「受け取る」→ 3 結果・失敗を待つ → 4 閉じる。
func _step_receive_all(scene: Node, presenter: MailboxPresenter, step: Dictionary) -> void:
	match _phase:
		0:
			var category: String = step["category"]
			if category == "":
				_phase = 1
			elif _press_scrolled(
				scene,
				TABS_SCROLL,
				scene.get_node(TABS).get_child(MailFilter.CATEGORIES.find(category) + 1) as Button
			):
				_phase = 1
		1:
			if _press_if_ready(scene, RECEIVE_ALL):
				_phase = 2
		2:
			if presenter.current_overlay() == MailboxPresenter.Overlay.CONFIRM and _is_ready():
				presenter.last_action = {}
				_press(scene, CONFIRM_OK)
				_phase = 3
		3:
			_wait_operation(scene, presenter, "receive_all", CONFIRM_RETRY, 4)
		4:
			_close_overlay(scene, presenter)


## 重ねている部品を閉じる（待ちの後）。閉じて一覧が落ち着いたら次の操作へ。
func _close_overlay(scene: Node, presenter: MailboxPresenter) -> void:
	var overlay := presenter.current_overlay()
	if overlay == MailboxPresenter.Overlay.NONE:
		_advance(presenter)
		return
	if not _is_ready():
		return
	match overlay:
		MailboxPresenter.Overlay.DETAIL:
			_press(scene, DETAIL_CLOSE)
		MailboxPresenter.Overlay.RESULT:
			_press(scene, RESULT_CLOSE)
		_:
			_press(scene, CONFIRM_CANCEL)


# --- 小さな部品 ---


## 次の操作へ。状態の行を出す。
func _advance(presenter: MailboxPresenter) -> void:
	_index += 1
	_phase = 0
	_cond = 0
	_sub = 0
	_error_seen = false
	print("E2E: ", presenter.summary_line())


func _to_phase(phase: int) -> void:
	_phase = phase
	_since = 0.0


## 操作の間の待ちが済み、クリック送信中でないか。
func _is_ready() -> bool:
	return _since >= ACTION_DELAY + _dwell and not _is_clicking.call()


func _press_if_ready(scene: Node, path: String) -> bool:
	var button := scene.get_node_or_null(path) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled or not _is_ready():
		return false
	_press(scene, path)
	return true


func _press(scene: Node, path: String) -> void:
	var button := scene.get_node(path) as Button
	_click.call(button.get_global_rect().get_center())
	_since = 0.0


## スクロールの中の部品（行・タブ）を押す。画面の外なら見える位置までスクロールして、次のフレームに押す。
func _press_scrolled(scene: Node, scroll_path: String, control: Control) -> bool:
	var scroll := scene.get_node(scroll_path) as ScrollContainer
	if not scroll.get_global_rect().encloses(control.get_global_rect()):
		scroll.ensure_control_visible(control)
		return false
	if not _is_ready():
		return false
	_click.call(control.get_global_rect().get_center())
	_since = 0.0
	return true


func _text_of(scene: Node, path: String) -> String:
	var label := scene.get_node_or_null(path) as Label
	return label.text if label != null else ""
