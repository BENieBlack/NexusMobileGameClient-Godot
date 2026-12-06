## お知らせ画面の e2e 操作（デバッグ専用。debug/ なので製品の複製には入らない。information の client_design.md 7-2・7-3）。
##
## 目的: E2EDriver が大きくなりすぎないよう、お知らせ画面の操作の流れをここへ分ける。引数の解釈は E2eInformationPlan。
##       実際のマウス操作に近づけ、ボタン・行の中心をクリックする（クリックそのものは E2EDriver の送り方を Callable で受ける）。
## 流れ:
##   - ホーム: 「お知らせ」ボタンを押す前に ACTION_DELAY + dwell（+ --e2e-information-wait）待つ。押す前のバッジを出力する
##   - お知らせ画面: 取り直しが済む（has_fetched かつ取り直し中でない）のを待ち、`E2E: information rows=…` を出す。
##     操作（step）を 1 つずつ、操作の間に ACTION_DELAY + dwell を空けて行う。1 つ済むたびに状態の行を出す
##     - tab    タブを押す（横スクロールの外なら見える位置まで動かす）
##     - open   行 → 本文（dwell。--e2e-information-scroll-end なら最下部へ動かして dwell）→「戻る」。指定の数だけ繰り返す。
##              本文の結果を `E2E: information body=<タイトル> state=shown|error` で出す
##     - retry  取り直しの失敗の「再試行」（帯または中央）。本文の失敗なら、本文を開いている間に 1 回だけ押す
##     - back   一覧の「戻る」を押す（ホームへ戻ったあとの終了は E2EDriver）
##   - mark-all-read: ホームのシーンがツリーに入った時点（node_added。_ready の前）で、メモリの一覧の全件を既読にする
## 注意: クリックは「画面を進めるクリック」に数えない（進まない検出の誤検出を避ける）。鍵・トークンは扱わない。
class_name E2eInformationDriver
extends RefCounted

## 操作の間の待ち（秒。E2EDriver.ACTION_DELAY と同じ）
const ACTION_DELAY := 1.5
## 静止画を撮るまでに、最後の操作から空ける秒数（クリックの反映・描画を待つ）
const SHOT_SETTLE := 0.5

## ホームの「お知らせ」ボタンとバッジ
const HOME_BUTTON := "Margin/Root/Middle/LeftNav/NoticeButton"
const HOME_BADGE := "Margin/Root/Middle/LeftNav/NoticeButton/NoticeBadge"
const SCROLL := "Margin/Root/ListArea/ListScroll"
const TABS_SCROLL := "Margin/Root/CategoryScroll"
const TABS := "Margin/Root/CategoryScroll/CategoryTabs"
const BACK := "Margin/Root/Header/HeaderRow/BackButton"
const BANNER_RETRY := "Margin/Root/Banner/BannerRow/BannerRetryButton"
const LIST_RETRY := "Margin/Root/ListArea/StatusBox/RetryButton"
const BODY := "BodyOverlay/InformationBody/VBox/"
const BODY_BACK := BODY + "Header/HeaderRow/BackButton"
const BODY_SCROLL := BODY + "Panel/Content/BodyArea/BodyScroll"
const BODY_RETRY := BODY + "Panel/Content/BodyArea/StatusBox/RetryButton"

var _steps: Array = []
var _dwell: float = 0.0
## クリックを送る Callable（引数: ビューポート座標の Vector2）と、クリック送信中かを返す Callable
var _click: Callable
var _is_clicking: Callable
## 最後に操作してからの秒数（操作の間の待ちの基準）
var _since: float = 0.0
var _index: int = 0
var _phase: int = 0
var _spec_index: int = 0
var _announced: bool = false
var _body_announced: bool = false
var _scrolled: bool = false
var _title: String = ""
var _plan: Dictionary = {}
var _fault_state: Dictionary = {}
## 「再試行」をまだ押していないか（plan の retry があるときだけ真。本文の失敗か取り直しの失敗で 1 回だけ）
var _retry_pending: bool = false
## ホームの「お知らせ」ボタンを押した（または direct で開いた）か。1 回だけ
var _opened: bool = false
## 全件を既読にしたか。1 回だけ
var _marked: bool = false


func _init(plan: Dictionary, dwell: float, click: Callable, is_clicking: Callable) -> void:
	_plan = plan
	_steps = plan["steps"]
	_fault_state = {"seen": 0, "remaining": plan["fail_count"]}
	_retry_pending = plan["retry"]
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
	return E2eInformationPlan.take_fault(_plan, _fault_state, endpoint)


## 起動時の端末の既読の消去（--e2e-information-reset-read）。login の前に呼ぶ。
func reset_read_if_needed() -> void:
	if _plan["reset_read"]:
		AppContext.debug_information_read_repository().retain_only([])
		print("E2E: 端末のお知らせの既読を消しました")


## 全件を既読にする差し込みがあるか（あれば E2EDriver が node_added へ on_node_added を接続する）。
func has_mark_all_read() -> bool:
	return _plan["mark_all_read"]


## ホームのシーンがツリーに入った直後（_ready の前）に、メモリの一覧の全件を既読にする（1 回だけ）。
## ホームの _ready が reload() でバッジを決めるので、その前に既読にすれば最初のバッジから消えている。
func on_node_added(node: Node) -> void:
	if _marked or node.scene_file_path != SceneRouter.HOME_SCENE:
		return
	_marked = true
	var count := 0
	for entry in AppContext.get_information_list_use_case().handle():
		AppContext.mark_information_read_use_case().handle(entry.item.id)
		count += 1
	print("E2E: お知らせを全件既読にしました count=", count)


## ホームからお知らせ画面をまだ開いていないか（--e2e-open-information があるときだけ真）。
func open_pending() -> bool:
	return _plan["active"] and not _opened


## お知らせ画面を開く。button: ホームの「お知らせ」ボタンをクリック。direct: 直接遷移する（保険）。
## ボタンを押す前に ACTION_DELAY + dwell + wait 秒待つ（scene_time は画面に入ってからの秒数。待つ間に別の端末で
## お知らせを足す。ケース G）。押す前のバッジを `E2E: information home badge=…` で出す。動いたら true。
func open_from_home(scene: Node, scene_time: float) -> bool:
	if scene_time < ACTION_DELAY + _dwell + float(_plan["wait_sec"]) or _is_clicking.call():
		return false
	_opened = true
	print("E2E: information home", E2eInformationPlan.format_badge_suffix(_badge_visible(scene)))
	if _plan["open_mode"] == "direct":
		print("E2E: お知らせ画面へ直接遷移します（direct）")
		SceneRouter.goto_information()
		return true
	var button := scene.get_node_or_null(HOME_BUTTON) as Button
	if button == null:
		print("E2E: ホームにお知らせのボタンがありません")
		return true
	_click.call(button.get_global_rect().get_center())
	return true


## E2E_RESULT: OK の末尾に足す文字列（ホームのバッジ。お知らせの引数を使ったときだけ。それ以外は空）。
func result_suffix(home_scene: Node) -> String:
	if not (_plan["active"] or _plan["reset_read"] or _plan["mark_all_read"]):
		return ""
	return E2eInformationPlan.format_badge_suffix(_badge_visible(home_scene))


## 静止画の [ファイル名, 状態のキー]。取り直し前・取り直し中は空（撮らない）。状態が変わるたび別のキーになる。
func shot_info(scene: Node) -> Array[String]:
	var presenter := scene as InformationPresenter
	if presenter == null or not presenter.has_fetched() or presenter.is_fetching():
		return []
	# 操作の直後（クリックの送信中・反映前）は撮らない。撮った画像は 1 フレーム前の画面のことがある
	if _is_clicking.call() or _since < SHOT_SETTLE:
		return []
	var label := "information"
	if presenter.is_body_open():
		if presenter.body_state() == InformationBody.State.LOADING:
			return []
		label = (
			"information_body_error"
			if presenter.body_state() == InformationBody.State.ERROR
			else "information_body"
		)
	elif presenter.current_view() == InformationPresenter.View.ERROR:
		label = "information_error"
	elif presenter.current_view() == InformationPresenter.View.EMPTY:
		label = "information_empty"
	var banner := scene.get_node_or_null("Margin/Root/Banner") as Control
	var state := presenter.summary_line() + label + str(banner != null and banner.visible)
	return [label, label + str(state.hash()) + str(_index) + str(_spec_index)]


## 毎フレーム呼ぶ。全部の操作が済んで待ちも終えたら true（呼び出し側が結果を出して終了する）。
func drive(scene: Node, delta: float) -> bool:
	var presenter := scene as InformationPresenter
	if presenter == null:
		return false
	_since += delta
	if not presenter.has_fetched() or presenter.is_fetching():
		return false
	if not _announced:
		_announced = true
		_since = 0.0
		print("E2E: ", presenter.summary_line())
	if _index >= _steps.size():
		return _is_ready()
	_run_step(scene, presenter, _steps[_index])
	return false


func _run_step(scene: Node, presenter: InformationPresenter, step: Dictionary) -> void:
	match step["op"]:
		"tab":
			_step_tab(scene, presenter, step)
		"open":
			_step_open(scene, presenter, step)
		"retry":
			_step_retry(scene, presenter)
		"back":
			if _is_ready():
				_press(scene, BACK)
				_index += 1


# --- 操作 ---


## タブを押す。段階: 0 タブを押す → 1 選択中のタブが指定どおりに変わるのを待ち、待ちの後に次へ。
## クリックは数フレームかけて届く（移動 → 押下 → 解放）ので、押した直後に進めると、状態の行（`E2E: information rows=…`）が
## 切り替わる前の値で出る・静止画が切り替わる前の画面になる。実際に変わったことを見てから進める。
## 5 秒たっても変わらなければ（クリックが取りこぼされた）押し直す。
func _step_tab(scene: Node, presenter: InformationPresenter, step: Dictionary) -> void:
	if _phase == 0:
		var index := InformationText.TAB_CODES.find(step["code"])
		if _press_scrolled(scene, TABS_SCROLL, scene.get_node(TABS).get_child(index) as Button):
			_to_phase(1)
		return
	if presenter.current_category() == step["code"]:
		if _is_ready():
			_advance(presenter)
	elif _since > 5.0:
		_to_phase(0)


## 行を開いて本文を見せ、戻る。specs を 1 つずつ。
## 段階: 0 行を押す → 1 本文の結果を待つ（表示・失敗。失敗で再試行が残っていれば 1 回押す）→ 2 「戻る」→ 3 閉じるのを待つ。
func _step_open(scene: Node, presenter: InformationPresenter, step: Dictionary) -> void:
	var specs: Array = step["specs"]
	if _spec_index >= specs.size():
		_spec_index = 0
		_advance(presenter)
		return
	match _phase:
		0:
			var row := presenter.row_of(specs[_spec_index])
			if row == null:
				print("E2E: お知らせの行が見つかりません spec=", specs[_spec_index])
				_spec_index += 1
				return
			_title = row.item.title
			if _press_scrolled(scene, SCROLL, row):
				_to_phase(1)
		1:
			_step_body_wait(scene, presenter)
		2:
			if _is_ready():
				_press(scene, BODY_BACK)
				_to_phase(3)
		3:
			if not presenter.is_body_open():
				_spec_index += 1
				_body_announced = false
				_scrolled = false
				_since = 0.0
				_phase = 0


## 本文の結果を待つ。表示できたら（scroll-end なら最下部へ動かして）dwell → 戻る段階へ。
## 失敗なら状態を出し、再試行が残っていれば dwell 後に 1 回押す。押さない失敗は dwell 後に戻る段階へ。
func _step_body_wait(scene: Node, presenter: InformationPresenter) -> void:
	if not presenter.is_body_open():
		# 押しても開かなかった（取り直しの競合など）。時間を置いてもう一度押す
		if _since > 5.0:
			_to_phase(0)
		return
	var state := presenter.body_state()
	if state == InformationBody.State.LOADING or state == InformationBody.State.IDLE:
		return
	var shown := state == InformationBody.State.SHOWN
	if not _body_announced:
		_body_announced = true
		_since = 0.0
		print("E2E: ", E2eInformationPlan.format_body_line(_title, shown))
		return
	if not _is_ready():
		return
	if shown and _plan["scroll_end"] and not _scrolled:
		_scrolled = true
		var scroll := scene.get_node(BODY_SCROLL) as ScrollContainer
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
		_since = 0.0
		return
	if not shown and _retry_pending:
		_retry_pending = false
		_body_announced = false
		_press(scene, BODY_RETRY)
		return
	_to_phase(2)


## 取り直しの失敗の「再試行」を 1 回押す（帯があれば帯、中央の失敗なら中央。出ていなければ何もしない）。
## 本文の失敗で既に押していたら何もしない。押したら、次の操作の待ちの後（取り直しの完了を drive の先頭で待った後）に進む。
func _step_retry(scene: Node, presenter: InformationPresenter) -> void:
	if not _is_ready():
		return
	if _retry_pending:
		_retry_pending = false
		for path in [BANNER_RETRY, LIST_RETRY]:
			var button := scene.get_node_or_null(path) as Button
			if button != null and button.is_visible_in_tree() and not button.disabled:
				_press(scene, path)
				return
	_advance(presenter)


# --- 小さな部品 ---


## 次の操作へ。状態の行を出す。
func _advance(presenter: InformationPresenter) -> void:
	_index += 1
	_phase = 0
	_since = 0.0
	print("E2E: ", presenter.summary_line())


func _to_phase(phase: int) -> void:
	_phase = phase
	_since = 0.0


func _badge_visible(home_scene: Node) -> bool:
	var badge := home_scene.get_node_or_null(HOME_BADGE) as Control
	return badge != null and badge.visible


## 操作の間の待ちが済み、クリック送信中でないか。
func _is_ready() -> bool:
	return _since >= ACTION_DELAY + _dwell and not _is_clicking.call()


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
