## ガチャ画面の presenter（gacha client_design.md 1-1〜1-8・4-2〜4-5）。
##
## 目的: 一覧・詳細・引く・結果・エラーを、UseCase を呼んで描く。業務の判断はしない（引けるかの印は GachaBlockReason、
##       手順は UseCase、文言は GachaText、重ねる部品は GachaOverlayFlow）。
## 流れ: 開いたとき通信しない（保持の trx_gacha_list とローカルのマスターから一覧。並びは sort_desc 降順）。行 → 詳細（同じ画面内）。
##   「1 回」「10 回」→ 候補が要る（selection_type = choice）なら先に選ばせ、結果は prize_list の順に重ねる。
##   閉じても一覧・詳細は作り直さず、表示値だけ更新する。失敗は error_code で分ける（BUSINESS の message は使わない）:
##   19001〜19003 は保持の一覧から外す（取り直さない。G-U2）、1901・1902 は保持のまま表示し直す（G-U4）、
##   19008 は候補の選択を開き、19007 は選び直し、1700 はこの画面のまま LoginUseCase を呼び直す（引き直しは自動でしない）。
## 同時 1 リクエスト（_busy）: 通信中は引くボタン・行・排出率・「戻る」を無効にし「通信中…」を出す（G-U5 (c)）。部品も閉じない。
## 冪等キー（4-3）: 持つのはここ（_draw_key）。操作の開始で新しく作り、再試行は IdempotencyKey.can_reuse に従う
##   （通信断・409・503 は同じ、BUSINESS は新しい）。成功したら捨てる。値は出力しない。
## セッション切れは部品を先に閉じてから文を出し、session_notice_sec 秒後にタイトルへ。await のあとツリーの外なら何も触らない。
class_name GachaPresenter
extends Control

## 画面の領域の状態。LIST・EMPTY・ERROR は一覧の領域、DETAIL は詳細の領域
enum View { LIST, EMPTY, DETAIL, ERROR }
## 失敗のあと「再試行」で何をやり直すか。LOCKED は消費済みで結果を出せない状態（引き直しを止める）
enum Op { NONE, DRAW, RELOGIN, LOCKED }

const BASE_MARGIN_SIDE := 48
const BASE_MARGIN_VERTICAL := 48
const SESSION_NOTICE_SEC := 2.0
const DRAW_COUNTS: Array[int] = [1, 10]  # 引くボタンの回数（サーバーが受けるのは 1 か 10）
const ROW_SCENE := preload("res://contexts/gacha/presentation/gacha/gacha_row.tscn")

## SESSION_EXPIRED の文を見せてからタイトルへ戻るまでの秒数（テストで短くできるよう変数にしてある）
var session_notice_sec: float = SESSION_NOTICE_SEC
var last_draw: Dictionary = {}  # 最後の draw の結果の写し（録画ドライバーが読む。押す前に空へ戻すのも録画ドライバー。GachaDrawRecord）

var _get_list: GetGachaListUseCase
var _get_detail: GetGachaDetailUseCase
var _get_candidates: GetGachaCandidatesUseCase
var _build_prize_views: BuildGachaPrizeViewsUseCase
var _draw: DrawGachaUseCase
var _remove_gacha: RemoveGachaUseCase
var _get_owned: GetOwnedAmountUseCase
var _login: LoginUseCase
var _router: Object
var _is_configured: bool = false
var _flow: GachaOverlayFlow = GachaOverlayFlow.new()
var _view: View = View.LIST
var _busy: bool = false
var _detail: GachaDetail = null
var _current_id: String = ""
var _op: Op = Op.NONE
var _op_count: int = 0
var _op_candidate: String = ""
var _draw_key: String = ""
var _login_key: String = ""
var _last_error: AppError = null
## 再ログインの直後で、まだ draw が成功していない（この間にもう一度 1700 が来たら、再ログインを重ねない）
var _relogged_in: bool = false
var _draw_buttons: Dictionary = {}

@onready var _margin: MarginContainer = $Margin
@onready var _back_button: Button = $Margin/Root/Header/BackButton
@onready var _diamond_label: Label = $Margin/Root/Header/DiamondLabel
@onready var _title_label: Label = $Margin/Root/Header/TitleLabel
@onready var _list_area: Control = $Margin/Root/ListArea
@onready var _list_scroll: ScrollContainer = $Margin/Root/ListArea/ListScroll
@onready var _row_list: VBoxContainer = $Margin/Root/ListArea/ListScroll/RowList
@onready var _status_box: Control = $Margin/Root/ListArea/StatusBox
@onready var _status_label: Label = $Margin/Root/ListArea/StatusBox/StatusLabel
@onready var _empty_box: Control = $Margin/Root/ListArea/EmptyBox
@onready var _empty_label: Label = $Margin/Root/ListArea/EmptyBox/EmptyLabel
@onready var _detail_area: Control = $Margin/Root/DetailArea
@onready var _detail_title: Label = $Margin/Root/DetailArea/VBox/DetailTitle
@onready var _detail_description: Label = $Margin/Root/DetailArea/VBox/DetailDescription
@onready var _step_label: Label = $Margin/Root/DetailArea/VBox/StepLabel
@onready var _daily_label: Label = $Margin/Root/DetailArea/VBox/DailyLabel
@onready var _shortage_label: Label = $Margin/Root/DetailArea/VBox/ShortageLabel
@onready var _rates_button: Button = $Margin/Root/DetailArea/VBox/RatesButton
@onready var _to_list_button: Button = $Margin/Root/DetailArea/VBox/BackToListButton
@onready var _message_label: Label = $Margin/Root/MessageBox/MessageLabel
@onready var _retry_button: Button = $Margin/Root/MessageBox/RetryButton


## UseCase・遷移の相手を渡す。_ready より前に呼ぶとその値を使い、呼ばなければ _ready がオートロードから取る。
func setup(
	get_list: GetGachaListUseCase,
	get_detail: GetGachaDetailUseCase,
	get_candidates: GetGachaCandidatesUseCase,
	build_prize_views: BuildGachaPrizeViewsUseCase,
	draw: DrawGachaUseCase,
	remove_gacha: RemoveGachaUseCase,
	get_owned: GetOwnedAmountUseCase,
	login: LoginUseCase,
	router: Object
) -> void:
	_get_list = get_list
	_get_detail = get_detail
	_get_candidates = get_candidates
	_build_prize_views = build_prize_views
	_draw = draw
	_remove_gacha = remove_gacha
	_get_owned = get_owned
	_login = login
	_router = router
	_is_configured = true


func _ready() -> void:
	if not _is_configured:
		setup(
			AppContext.get_gacha_list_use_case(),
			AppContext.get_gacha_detail_use_case(),
			AppContext.get_gacha_candidates_use_case(),
			AppContext.build_gacha_prize_views_use_case(),
			AppContext.draw_gacha_use_case(),
			AppContext.remove_gacha_use_case(),
			AppContext.get_owned_amount_use_case(),
			AppContext.login_use_case(),
			SceneRouter
		)
	_flow.setup(self, _can_close_overlay)
	_flow.candidate_decided.connect(_on_candidate_decided)
	_draw_buttons = {
		1: $Margin/Root/DetailArea/VBox/DrawButtons/Draw1Button,
		10: $Margin/Root/DetailArea/VBox/DrawButtons/Draw10Button,
	}
	for count: int in DRAW_COUNTS:
		(_draw_buttons[count] as Button).pressed.connect(_on_draw_pressed.bind(count))
	_back_button.pressed.connect(_on_back_pressed)
	_to_list_button.pressed.connect(_on_to_list_pressed)
	_rates_button.pressed.connect(_on_rates_pressed)
	_retry_button.pressed.connect(_on_retry_pressed)
	_back_button.text = GachaText.back()
	_title_label.text = GachaText.title()
	_to_list_button.text = GachaText.back_to_list()
	_retry_button.text = GachaText.retry()
	_empty_label.text = GachaText.empty()
	_apply_safe_area()
	_show_list()


## Android の戻る操作: 重ねる部品があれば閉じ（通信中は閉じない）、無ければ「戻る」と同じ（仮置き。実機は未確認）。
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or BackRequest.is_consumed(self):
		return
	if not _flow.handle_back_request():
		_on_back_pressed()


# --- 一覧・詳細の描画（通信しない）---


## 保持とマスターから一覧を作り直して出す。0 件は空の表示。
func _show_list() -> void:
	_detail = null
	_current_id = ""
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	var summaries := _get_list.handle()
	for summary in summaries:
		var row: GachaRow = ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(summary)
		row.pressed_gacha.connect(_on_row_pressed)
	_apply_view(View.LIST if not summaries.is_empty() else View.EMPTY)
	_refresh_diamond()
	_update_controls()


## 詳細を（保持の値で）作り直して出す。ガチャが一覧から消えていれば一覧へ戻る（保持から外れた・マスターに無い）。
func _show_detail(mst_gacha_id: String) -> void:
	var detail := _get_detail.handle(mst_gacha_id)
	if detail == null:
		_show_list()
		return
	_detail = detail
	_current_id = mst_gacha_id
	_detail_title.text = detail.title if detail.title != "" else mst_gacha_id
	_detail_description.text = detail.description
	_detail_description.visible = detail.description != ""
	_step_label.visible = detail.has_step_up
	_step_label.text = GachaText.step_text(detail.current_step) if detail.has_step_up else ""
	_daily_label.visible = detail.has_daily_limit()
	_daily_label.text = GachaText.daily_text(detail.daily_draw_count, detail.daily_limit)
	_shortage_label.text = (
		GachaText.master_unreadable()
		if not detail.costs_readable
		else GachaText.shortage_text(detail.options)
	)
	_apply_view(View.DETAIL)
	_refresh_diamond()
	_update_controls()


## 今の詳細を保持の値で出し直す（引いたあと・失敗のあと。所持・日次・ステップ・ボタンの状態を揃える）。
func _redraw() -> void:
	if _view == View.DETAIL:
		_show_detail(_current_id)
	else:
		_show_list()


func _apply_view(next: View) -> void:
	_view = next
	_list_area.visible = next != View.DETAIL
	_list_scroll.visible = next == View.LIST
	_status_box.visible = next == View.ERROR
	_empty_box.visible = next == View.EMPTY
	_detail_area.visible = next == View.DETAIL


func _refresh_diamond() -> void:
	var total := _get_owned.handle(GetOwnedAmountUseCase.KIND_DIAMOND)
	_diamond_label.text = GachaText.diamond_text(total)


## 通信中・引けない理由に合わせて、ボタン・行の有効と文言を合わせる。
func _update_controls() -> void:
	_back_button.disabled = _busy
	_to_list_button.disabled = _busy
	for row in _row_list.get_children():
		(row as GachaRow).disabled = _busy
	for count: int in DRAW_COUNTS:
		var button: Button = _draw_buttons[count]
		var option := _option_of(count)
		button.visible = option != null
		if option != null:
			button.text = GachaText.draw_button_text(option, _busy)
			button.disabled = _busy or _op == Op.LOCKED or not option.can_draw()
	var rates_ok := _detail != null and _detail.rates_readable
	_rates_button.text = GachaText.rates_button() if rates_ok else GachaText.rates_unavailable()
	_rates_button.disabled = _busy or not rates_ok


func _option_of(draw_count: int) -> GachaDrawOption:
	if _detail == null:
		return null
	for option in _detail.options:
		if option.draw_count == draw_count:
			return option
	return null


# --- 操作 ---


func _on_row_pressed(mst_gacha_id: String) -> void:
	if _is_input_blocked() or _view != View.LIST:
		return
	_clear_message()
	_show_detail(mst_gacha_id)


func _on_to_list_pressed() -> void:
	if _is_input_blocked():
		return
	_clear_message()
	_show_list()


func _on_back_pressed() -> void:
	if _is_input_blocked():
		return
	if _view == View.DETAIL:
		_on_to_list_pressed()
		return
	if _router == null:
		return
	_flow.is_leaving = true
	_router.goto_home()


func _on_rates_pressed() -> void:
	if _is_input_blocked() or _detail == null or not _detail.rates_readable:
		return
	_flow.open_rates(_detail.rates)


## 通信中・タイトルへ戻る途中・重ねた部品が開いている間は、操作を受けない。
func _is_input_blocked() -> bool:
	return _busy or _flow.is_leaving or _flow.is_open()


func _can_close_overlay() -> bool:
	return not _busy


func _set_busy(value: bool) -> void:
	_busy = value
	_update_controls()


# --- 引く ---


## 「1 回」「10 回」。候補が要るなら先に選ばせ、要らなければすぐ draw。
func _on_draw_pressed(draw_count: int) -> void:
	var option := _option_of(draw_count)
	if _is_input_blocked() or option == null or not option.can_draw():
		return
	_clear_message()
	_op_count = draw_count
	if await _open_candidates_if_needed(""):
		return
	await _begin_draw("")


## 候補が要るなら選択を開いて true。候補が 0 件なら文を出して true（引かない。選択なしで送ると 19008 になりうる）。
func _open_candidates_if_needed(notice: String) -> bool:
	var candidates := _get_candidates.handle(_current_id)
	if not candidates.needs_selection:
		return false
	if candidates.candidates.is_empty():
		_show_message(GachaText.candidates_unavailable())
		return true
	_flow.open_candidates(candidates.candidates, notice)
	return true


func _on_candidate_decided(candidate_id: String) -> void:
	await _begin_draw(candidate_id)


## 操作の開始（新しい冪等キー）。
func _begin_draw(candidate_id: String) -> void:
	_op = Op.DRAW
	_op_candidate = candidate_id
	_draw_key = IdempotencyKey.generate()
	await _run_draw()


func _run_draw() -> void:
	_clear_message()
	_set_busy(true)
	var result := await _draw.handle(_current_id, _op_count, _op_candidate, _draw_key)
	if not is_inside_tree():
		return
	_set_busy(false)
	last_draw = GachaDrawRecord.build(result)
	if not result.ok:
		if result.applied:
			_op = Op.LOCKED
			_redraw()
			_show_message(GachaText.result_unavailable())
			return
		await _on_draw_failed(result.error)
		return
	_op = Op.NONE
	_draw_key = ""
	_relogged_in = false
	# 保持は UseCase が更新済み。結果の裏で、日次・ステップ・所持の表示を揃える（閉じても作り直さない）
	_redraw()
	_flow.open_result(_build_prize_views.handle(result.prizes), result.next_step)


## 失敗（error_code で分ける）。画面は操作できる状態に戻す。
func _on_draw_failed(error: AppError) -> void:
	_last_error = error
	if error.kind == AppError.Kind.SESSION_EXPIRED:
		await _expire_to_title(error)
		return
	var category := GachaError.classify(error)
	if category == GachaError.Category.DAY_CHANGED:
		await _on_day_changed()
		return
	if GachaError.removes_from_list(category):
		_remove_gacha.handle(_current_id)
		_show_message(GachaText.error_text(error))
		_show_list()
		return
	# 候補を開けないとき（ローカルで選択を組み立てられない）は、選択を促さず「候補を表示できません」を出す（1-7）
	if category == GachaError.Category.CANDIDATE_REQUIRED:
		if not await _open_candidates_if_needed(""):
			_show_message(GachaText.candidates_unavailable())
		return
	if category == GachaError.Category.CANDIDATE_INVALID:
		if not await _open_candidates_if_needed(GachaText.error_text(error)):
			_show_message(GachaText.candidates_unavailable())
		return
	# 日次の上限・足りない・引けない・汎用: 保持の値のまま詳細を出し直し、文を出す
	_redraw()
	_show_error(error)


## 1700: この画面のまま再ログイン。再ログインの直後の draw がまた 1700 なら、重ねずに案内だけ出す。
func _on_day_changed() -> void:
	if _relogged_in:
		_op = Op.NONE
		_show_message(GachaText.relogin_limit())
		return
	_op = Op.RELOGIN
	_login_key = IdempotencyKey.generate()
	await _run_relogin()


func _run_relogin() -> void:
	_show_message(GachaText.day_changed())
	_set_busy(true)
	var result := await _login.handle(_login_key)
	if not is_inside_tree():
		return
	_set_busy(false)
	if not result.ok:
		_last_error = result.error
		if result.error.kind == AppError.Kind.SESSION_EXPIRED:
			await _expire_to_title(result.error)
			return
		_show_error(result.error)
		return
	_op = Op.NONE
	_login_key = ""
	_relogged_in = true
	# 保持が置き換わった。一覧・詳細を作り直す（引き直しは自動でしない。開催が終わったガチャは詳細から一覧へ戻る）
	_redraw()
	_show_message(GachaText.relogin_done())


## 「再試行」。キーは can_reuse に従う（通信断・409・503 などは同じ、BUSINESS は新しい）。
func _on_retry_pressed() -> void:
	if _busy or _flow.is_leaving or _last_error == null:
		return
	var reuse := IdempotencyKey.can_reuse(_last_error.kind)
	match _op:
		Op.DRAW:
			if not reuse:
				_draw_key = IdempotencyKey.generate()
			await _run_draw()
		Op.RELOGIN:
			if not reuse:
				_login_key = IdempotencyKey.generate()
			await _run_relogin()


# --- 文・エラー ---


func _show_message(text: String) -> void:
	ErrorView.hide_retry(_retry_button)
	_message_label.text = text
	_message_label.visible = text != ""


func _clear_message() -> void:
	_show_message("")


## 失敗の文。再試行できる失敗（通信断・409・503・汎用の BUSINESS）だけ「再試行」を出す（ErrorView。429 は待ち付き）。
func _show_error(error: AppError) -> void:
	_message_label.visible = true
	if GachaText.can_retry(error) and _op != Op.NONE:
		ErrorView.show_error(_message_label, _retry_button, error)
		return
	ErrorView.invalidate(_retry_button)
	_message_label.text = GachaText.error_text(error)
	_retry_button.visible = false
	ErrorView.announce(error, _message_label)


## SESSION_EXPIRED: 重ねた部品を先に閉じてから文を出し、session_notice_sec 秒後にタイトルへ（再入は防ぐ）。
func _expire_to_title(error: AppError) -> void:
	if _flow.is_leaving:
		return
	_flow.close_all()
	_flow.is_leaving = true
	_clear_message()
	_status_label.text = ErrorMessages.text(error)
	_apply_view(View.ERROR)
	await get_tree().create_timer(session_notice_sec).timeout
	if not is_inside_tree():
		return
	_router.goto_title()


# --- 録画ドライバー・テスト用の読み取り ---


func current_view() -> View:
	return _view


func is_busy() -> bool:
	return _busy


func current_overlay() -> GachaOverlayFlow.Overlay:
	return _flow.overlay_kind


## 端末の安全領域を Margin の余白に足す（モバイルのみ。デスクトップは基本の余白だけ）。
func _apply_safe_area() -> void:
	var margins := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if SafeAreaMargins.is_safe_area_platform(OS.get_name()):
		margins = SafeAreaMargins.to_viewport(
			DisplayServer.get_display_safe_area(),
			DisplayServer.window_get_size(),
			get_viewport().get_visible_rect().size
		)
	_margin.add_theme_constant_override("margin_left", BASE_MARGIN_SIDE + int(margins["left"]))
	_margin.add_theme_constant_override("margin_right", BASE_MARGIN_SIDE + int(margins["right"]))
	_margin.add_theme_constant_override("margin_top", BASE_MARGIN_VERTICAL + int(margins["top"]))
	_margin.add_theme_constant_override(
		"margin_bottom", BASE_MARGIN_VERTICAL + int(margins["bottom"])
	)
