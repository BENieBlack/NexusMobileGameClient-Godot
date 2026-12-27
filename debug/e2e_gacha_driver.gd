## ガチャ画面の e2e 操作（デバッグ専用。debug/ なので製品の複製には入らない。gacha の client_design.md 7-2・7-3）。
##
## 目的: E2EDriver が大きくなりすぎないよう、ガチャ画面の操作の流れをここへ分ける。引数の解釈は E2eGachaPlan。
##       実際のマウス操作に近づけ、ボタン・行の中心をクリックする（クリックそのものは E2EDriver の送り方を Callable で受ける）。
## 流れ: 画面が落ち着く（通信中でない）のを待ち、`E2E: gacha rows=<件数> ids=<表示順>` の行を出す。
##   一覧 → （--e2e-gacha-select）行を押して詳細 → 操作（steps）を 1 つずつ → 最後に「戻る」で一覧・ホームへ戻る。
##   操作の間に ACTION_DELAY + dwell を空ける。
##   - rates  「排出率」→ 開いて dwell → 「閉じる」
##   - draw   「1 回」「10 回」（無効なら押さず dwell して次へ。足りない・上限の表示の確認）
##            → 候補の選択が開いたら --e2e-gacha-candidate の行を選んで「決定」（指定が無ければ「キャンセル」）
##            → 結果が出たら dwell して「閉じる」
##            → 失敗は文を dwell 見せてから「再試行」が出ていれば押す（最大 MAX_RETRY 回。自動では再送しない画面の確認）
##            → 日跨ぎ（1700）の再ログインが済んだら、同じ画面のまま「1 回」「10 回」を 1 度だけ押し直す（ケース K）
## 注意: クリックは「画面を進めるクリック」に数えない（進まない検出の誤検出を避ける）。鍵・冪等キー・トークンは扱わない。
class_name E2eGachaDriver
extends RefCounted

## 操作の間の待ち（秒。E2EDriver.ACTION_DELAY と同じ）
const ACTION_DELAY := 1.5
## 失敗のあと「再試行」を押す回数の上限（--e2e-fail-count が大きいときに終わらなくなるのを防ぐ）
const MAX_RETRY := 3

## ホームの「ガチャ」ボタン
const HOME_BUTTON := "Margin/Root/Footer/FooterGachaButton"
const BACK := "Margin/Root/Header/BackButton"
const SCROLL := "Margin/Root/ListArea/ListScroll"
const ROW_LIST := "Margin/Root/ListArea/ListScroll/RowList"
const DETAIL := "Margin/Root/DetailArea/VBox/"
const DRAW_BUTTONS := {
	1: DETAIL + "DrawButtons/Draw1Button",
	10: DETAIL + "DrawButtons/Draw10Button",
}
const RATES_BUTTON := DETAIL + "RatesButton"
const DAILY_LABEL := DETAIL + "DailyLabel"
const SHORTAGE_LABEL := DETAIL + "ShortageLabel"
const MESSAGE := "Margin/Root/MessageBox/MessageLabel"
const RETRY := "Margin/Root/MessageBox/RetryButton"
const RATES_CLOSE := "Overlay/Center/RatesPanel/VBox/CloseButton"
const RESULT_CLOSE := "Overlay/Center/ResultPanel/VBox/CloseButton"
const CANDIDATE := "Overlay/Center/CandidatePanel/VBox/"
const CANDIDATE_ROWS := CANDIDATE + "RowList"
const CANDIDATE_DECIDE := CANDIDATE + "ButtonRow/DecideButton"
const CANDIDATE_CANCEL := CANDIDATE + "ButtonRow/CancelButton"

var _steps: Array = []
var _dwell: float = 0.0
## クリックを送る Callable（引数: ビューポート座標の Vector2）と、クリック送信中かを返す Callable
var _click: Callable
var _is_clicking: Callable
## 最後に操作してからの秒数（操作の間の待ちの基準）
var _since: float = 0.0
var _announced: bool = false
var _selected: bool = false
var _index: int = 0
var _phase: int = 0
## 結果・排出率の画面が出てから、その画面の dwell を数え始めたか（押した時点から数えると、通信中に閉じてしまう）
var _overlay_seen: bool = false
var _error_seen: bool = false
var _retries: int = 0
var _redrawn: bool = false
## presenter が解放されたあとも出力できるよう、最後の draw の結果（日次・ステップを足したもの）を写しておく
var _last_draw: Dictionary = {}
var _plan: Dictionary = {}
var _fault_state: Dictionary = {}
## ホームの「ガチャ」ボタンを押した（または direct で開いた）か。1 回だけ
var _opened: bool = false


func _init(plan: Dictionary, dwell: float, click: Callable, is_clicking: Callable) -> void:
	_plan = plan
	_steps = plan["steps"]
	_fault_state = {"seen": 0, "remaining": plan["fail_count"], "day_done": false}
	_dwell = dwell
	_click = click
	_is_clicking = is_clicking


## 引数の不正の理由（空なら正常）。
func plan_error() -> String:
	return _plan["error"]


## 偽の失敗（失敗・日跨ぎ）の指定があるか（あれば E2EDriver が通信の差し替えの口へ登録する）。
func has_fault() -> bool:
	return _plan["fail_target"] != "" or _plan["day_changed"]


## endpoint を偽の失敗にするなら種別（503・1700 など）、しないなら空文字（回数・skip を数える）。
func fault_kind(endpoint: String) -> String:
	return E2eGachaPlan.take_fault(_plan, _fault_state, endpoint)


## ホームからガチャ画面をまだ開いていないか（--e2e-open-gacha があるときだけ真）。
func open_pending() -> bool:
	return _plan["active"] and not _opened


## ガチャ画面を開く。button: ホームの「ガチャ」ボタンをクリック。direct: 直接遷移する。
## 画面に出てから ACTION_DELAY + dwell 待つ（scene_time は画面に入ってからの秒数）。動いたら true。
func open_from_home(scene: Node, scene_time: float) -> bool:
	if scene_time < ACTION_DELAY + _dwell or _is_clicking.call():
		return false
	_opened = true
	if _plan["open_mode"] == "direct":
		print("E2E: ガチャ画面へ直接遷移します（direct）")
		SceneRouter.goto_gacha()
		return true
	var button := scene.get_node_or_null(HOME_BUTTON) as Button
	if button == null:
		print("E2E: ホームにガチャのボタンがありません")
		return true
	_click.call(button.get_global_rect().get_center())
	return true


## E2E_RESULT: OK の末尾に足す文字列（最後の draw の結果。無ければ空）。
func result_suffix() -> String:
	return E2eGachaPlan.format_suffix(_last_draw)


## 静止画の [ファイル名, 状態のキー]。通信中は空（撮らない）。状態が変わるたび別のキーになる。
func shot_info(scene: Node) -> Array[String]:
	var presenter := scene as GachaPresenter
	if presenter == null or presenter.is_busy():
		return []
	var label := "gacha"
	match presenter.current_overlay():
		GachaOverlayFlow.Overlay.RATES:
			label = "gacha_rates"
		GachaOverlayFlow.Overlay.CANDIDATE:
			label = "gacha_candidate"
		GachaOverlayFlow.Overlay.RESULT:
			label = "gacha_result"
		_:
			if presenter.current_view() == GachaPresenter.View.DETAIL:
				label = "gacha_detail"
			elif presenter.current_view() == GachaPresenter.View.EMPTY:
				label = "gacha_empty"
	var state := (
		str(presenter.current_view())
		+ str(presenter.current_overlay())
		+ _text_of(scene, MESSAGE)
		+ _text_of(scene, DAILY_LABEL)
		+ _text_of(scene, SHORTAGE_LABEL)
	)
	return [label, label + str(state.hash())]


## 毎フレーム呼ぶ。操作は帰り道（ホームへ戻る）まで含めて進める。ホームでの終了は E2EDriver が行うので常に false。
func drive(scene: Node, delta: float) -> bool:
	var presenter := scene as GachaPresenter
	if presenter == null:
		return false
	_since += delta
	_capture(presenter)
	if presenter.is_busy():
		return false
	if not _announced:
		_announced = true
		print("E2E: ", E2eGachaPlan.format_rows(_row_ids(scene)))
	if not _selected and _plan["select"] != "":
		_select_row(scene)
		return false
	if _index < _steps.size():
		_run_step(scene, presenter, _steps[_index])
		return false
	_go_back(scene, presenter)
	return false


## 最後の draw の結果を写す。日次・ステップは保持の値（GetGachaDetailUseCase。結果のあとに更新済みの値）。
## 詳細が引けない（一覧から消えた）ときは前回の値のまま。
func _capture(presenter: GachaPresenter) -> void:
	if presenter.last_draw.is_empty():
		return
	var daily: int = _last_draw.get("daily", 0)
	var step: int = _last_draw.get("step", 0)
	if _plan["select"] != "":
		var detail := AppContext.get_gacha_detail_use_case().handle(_plan["select"])
		if detail != null:
			daily = detail.daily_draw_count
			step = detail.current_step
	_last_draw = presenter.last_draw.duplicate()
	_last_draw["daily"] = daily
	_last_draw["step"] = step


## 一覧の行の mst_gacha_id（表示順）。
func _row_ids(scene: Node) -> Array[String]:
	var ids: Array[String] = []
	for row in scene.get_node(ROW_LIST).get_children():
		ids.append((row as GachaRow).mst_gacha_id)
	return ids


## 一覧から --e2e-gacha-select の行を押す。見つからなければ文を出して詳細の操作を諦める。
func _select_row(scene: Node) -> void:
	var presenter := scene as GachaPresenter
	if presenter.current_view() == GachaPresenter.View.DETAIL:
		_selected = true
		_since = 0.0
		return
	for row in scene.get_node(ROW_LIST).get_children():
		if (row as GachaRow).mst_gacha_id == _plan["select"]:
			if _press_scrolled(scene, row as Control):
				_since = 0.0
			return
	print("E2E: ガチャの行が見つかりません（一覧に無い）")
	_selected = true
	_steps = []


func _run_step(scene: Node, presenter: GachaPresenter, step: Dictionary) -> void:
	if presenter.current_view() != GachaPresenter.View.DETAIL:
		# 失敗でガチャが一覧から消えた（19001〜19003 など）。詳細の操作は続けない
		if presenter.current_overlay() == GachaOverlayFlow.Overlay.NONE:
			print("E2E: 詳細を出していないので以降の操作を省きます")
			_steps = []
		return
	match step["op"]:
		"rates":
			_step_rates(scene, presenter)
		"draw":
			_step_draw(scene, presenter, step)


# --- 操作 ---


## 排出率: 「排出率」→ 開いたら dwell → 「閉じる」→ 閉じたら次へ。
func _step_rates(scene: Node, presenter: GachaPresenter) -> void:
	match _phase:
		0:
			if _press_if_ready(scene, RATES_BUTTON):
				_overlay_seen = false
				_phase = 1
			elif _is_ready() and (scene.get_node(RATES_BUTTON) as Button).disabled:
				print("E2E: 排出率のボタンが押せません（読めない）")
				_advance()
		1:
			if presenter.current_overlay() == GachaOverlayFlow.Overlay.RATES:
				if not _overlay_seen:
					# 画面が出てから dwell を数える（押した時点からでは、すぐ閉じてしまう）
					_overlay_seen = true
					_since = 0.0
					return
				if _is_ready():
					_press(scene, RATES_CLOSE)
					_phase = 2
		2:
			if presenter.current_overlay() == GachaOverlayFlow.Overlay.NONE:
				_advance()


## 引く。段階: 0 ボタンを押す → 1 結果・候補・失敗を待つ → 2 結果を閉じるのを待つ。
func _step_draw(scene: Node, presenter: GachaPresenter, step: Dictionary) -> void:
	match _phase:
		0:
			_draw_press(scene, presenter, int(step["count"]))
		1:
			_draw_wait(scene, presenter)
		2:
			if presenter.current_overlay() == GachaOverlayFlow.Overlay.NONE:
				_advance()


func _draw_press(scene: Node, presenter: GachaPresenter, count: int) -> void:
	var button := scene.get_node(DRAW_BUTTONS[count]) as Button
	if not _is_ready():
		return
	if not button.is_visible_in_tree() or button.disabled:
		# 足りない・日次の上限・ステップに無い回数: 押さず、表示を dwell 見せて次へ
		print("E2E: 「", count, " 回」は押せません（無効または非表示）")
		_advance()
		return
	presenter.last_draw = {}
	_error_seen = false
	_overlay_seen = false
	_press(scene, DRAW_BUTTONS[count])
	_phase = 1


func _draw_wait(scene: Node, presenter: GachaPresenter) -> void:
	match presenter.current_overlay():
		GachaOverlayFlow.Overlay.RESULT:
			if not _overlay_seen:
				# 結果が出てから dwell を数える（通信中に時間が経っていると、出た直後に閉じてしまう）
				_overlay_seen = true
				_since = 0.0
				return
			if _is_ready():
				_press(scene, RESULT_CLOSE)
				_phase = 2
			return
		GachaOverlayFlow.Overlay.CANDIDATE:
			_choose_candidate(scene)
			return
	if presenter.last_draw.is_empty() or presenter.last_draw.get("ok", false):
		return
	# 失敗。文を dwell 見せてから、再試行・押し直しをする
	if not _error_seen:
		_error_seen = true
		_since = 0.0
		return
	if not _is_ready():
		return
	var retry := scene.get_node(RETRY) as Button
	if retry.is_visible_in_tree() and not retry.disabled and _retries < MAX_RETRY:
		_retries += 1
		_error_seen = false
		presenter.last_draw = {}
		_press(scene, RETRY)
	elif str(presenter.last_draw.get("error", "")) == "1700" and not _redrawn:
		# 日跨ぎ: 再ログインが済んだ（通信中でない）。自動では引き直さないので、ここで押し直す
		_redrawn = true
		_phase = 0
	else:
		_advance()


## 候補の選択: 指定の行を選び（選ぶまで「決定」は無効）、「決定」を押す。指定が無い・見つからなければ「キャンセル」。
func _choose_candidate(scene: Node) -> void:
	if not _is_ready():
		return
	var decide := scene.get_node(CANDIDATE_DECIDE) as Button
	if not decide.disabled:
		(scene as GachaPresenter).last_draw = {}
		_press(scene, CANDIDATE_DECIDE)
		return
	for row in scene.get_node(CANDIDATE_ROWS).get_children():
		if str(row.get_meta("candidate_id", "")) == _plan["candidate"] and _plan["candidate"] != "":
			_click.call((row as Control).get_global_rect().get_center())
			_since = 0.0
			return
	print("E2E: 候補が指定されていない・見つからないので「キャンセル」します")
	_press(scene, CANDIDATE_CANCEL)
	# draw は送られないので、次の操作へ進む（止めると stalled で FAIL になる）
	_advance()


## 全部の操作が済んだら、「戻る」で詳細 → 一覧 → ホームへ。重ねた部品が閉じ、操作の間の待ちを過ぎてから押す。
func _go_back(scene: Node, presenter: GachaPresenter) -> void:
	if presenter.current_overlay() != GachaOverlayFlow.Overlay.NONE:
		return
	_press_if_ready(scene, BACK)


# --- 小さな部品 ---


func _advance() -> void:
	_index += 1
	_phase = 0
	_error_seen = false
	_retries = 0
	_redrawn = false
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


## 一覧の行を押す。画面の外なら見える位置までスクロールして、次のフレームに押す。押したら true。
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


func _text_of(scene: Node, path: String) -> String:
	var label := scene.get_node_or_null(path) as Label
	return label.text if label != null else ""
