## 想定外のエラーを Slack へ通知する入口（オートロード `QaErrorReporter`。client_design 3-2・4 節・8 節）。
##
## 目的: 判定 → スナップショット → マスク → ダイアログ → 送信 → 結果の表示を **結ぶだけ**（判断は純粋な部品に任せる）。
## 流れ:
##   1. _ready: 起動引数・webhook・ビルドの種類から ReportGate が dialog_enabled を返したときだけ activate する。
##      偽なら何もしない（Logger を登録せず、ApiClient の観測も設定せず、EventBus も購読しない。製品と同じ挙動）
##   2. 入口は 2 系統: A = EventBus.app_error_shown（ErrorView が画面に出したエラー）、
##      B = ScriptErrorLogger のキュー（push_error・実行時エラー。_process で主スレッドが取り出す）
##   3. 判定（UnexpectedErrorPolicy）→ 同じ指紋の抑制 → ダイアログが開いていれば捨てる →
##      ReportSnapshot → ReportMasker → ReportBuilder → ReportDialog を OverlayHost に載せる
##   4. 「Slack に通知」→ WebhookSender.post → 結果をダイアログに出す（頻度制限は ReportThrottle）
## 再帰しない（4-2）: qa/ は push_error・print を書かない・処理中は Logger の受付を閉じて積まれたものを捨てる・
##   投稿の失敗はダイアログの状態ラベルに出すだけ（AppError・EventBus・push_* にしない）・同じ指紋は 10 秒出さない。
## 閉じる: SESSION_EXPIRED（規則 8）・current_scene の変化・投稿中以外の戻る操作。録画用の自動操作は QaReportPress。
## class_name を付けない（L1）。製品の複製には入らない（qa/ ごと除外）。
extends Node

const DIALOG_SCENE := preload("res://qa/error_report/report_dialog.tscn")

## ダイアログの CanvasLayer の layer。Toast（100）より上（H-17。設計書の「layer 90」より優先。architecture.md 11 節の例外）
const DIALOG_LAYER := 101

## OverlayHost に登録するダイアログの名前
const PART_KIND := &"report"

## 連続して起こす確認用の失敗の間隔（ミリ秒）
const TRIGGER_INTERVAL_MSEC := 1000

## 時刻（ミリ秒）の差し替え。無効なら Time.get_ticks_msec（単調）。テストが偽の時計を入れる
var clock: Callable = Callable()
## 今の画面（current_scene）を返す Callable。無効なら get_tree().current_scene。テストが差し替える
var scene_getter: Callable = Callable()

var _decision: ReportGate.Decision = ReportGate.Decision.new()
var _logger: ScriptErrorLogger = null
var _host: OverlayHost = null
var _dialog: ReportDialog = null
var _sender: WebhookSender = null
var _throttle: ReportThrottle = null
var _webhook_url: String = ""
var _hooked_globals: bool = false
## 処理中（再入と、処理中に積まれた自己由来のログを捨てるため）
var _processing: bool = false
## 指紋 → 取り出した時刻（ミリ秒）。FINGERPRINT_SUPPRESS_SEC の間は同じ指紋を出さない
var _fingerprints: Dictionary = {}
## 直前の AppError（弱参照）。ErrorView が弾かない再表示（SERVER_ERROR など）で同じ参照が続けて来たら無視する
var _last_error_ref: WeakRef = null
## 失敗したリクエストの観測（ApiClient.failure_observer の受け皿）
var _observations := RequestObservations.new()
## 開いているダイアログの世代と、投稿する全文、開いた時点の画面
var _session: int = 0
var _text: String = ""
var _scene_id: int = 0
var _trigger: QaReportTrigger = QaReportTrigger.new()
var _plan: Array[String] = []
var _plan_next_msec: int = 0
var _plan_last_kind: String = ""
var _press: QaReportPress = null  # 録画用の自動操作（record の指定があるときだけ）
var _press_first_only: bool = false
var _press_started: bool = false


func _ready() -> void:
	var args := QaReportArgs.parse(OS.get_cmdline_args() + OS.get_cmdline_user_args())
	var webhook := ReportWebhookSource.read()
	var inputs := ReportGate.Inputs.new(
		QaBuildInfo.KIND,
		OS.is_debug_build(),
		WebhookUrl.is_valid(webhook),
		args.e2e,
		DisplayServer.get_name() == "headless",
		args.record_state
	)
	var decision := ReportGate.evaluate(inputs)
	if not decision.dialog_enabled:
		set_process(false)
		return
	activate(decision, webhook, args, true)


## 部品を組み立てて入口をつなぐ。dialog_enabled が真のときだけ呼ぶ（_ready から。テストも直接呼ぶ）。
## hook_globals: 偽なら OS.add_logger と ApiClient の観測を設定しない（テストが全体に影響を残さないため）。
func activate(
	decision: ReportGate.Decision,
	webhook_url: String,
	args: QaReportArgs = QaReportArgs.new(),
	hook_globals: bool = false
) -> void:
	_decision = decision
	_webhook_url = webhook_url
	_throttle = ReportThrottle.new(clock)
	_logger = ScriptErrorLogger.new()
	# --- 1. ダイアログ（全面の OverlayHost を載せた CanvasLayer。Toast の上） ---
	var layer := CanvasLayer.new()
	layer.layer = DIALOG_LAYER
	add_child(layer)
	_host = OverlayHost.new()
	layer.add_child(_host)
	# CanvasLayer の直下は親の Control が無い。オフセットも全面にしてビューポートいっぱいに広げる
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog = DIALOG_SCENE.instantiate()
	_host.add_child(_dialog)
	_host.register(PART_KIND, _dialog, OverlayHost.DimType.FULLSCREEN, _dialog.can_close)
	_host.closed.connect(_on_host_closed)
	_dialog.notify_requested.connect(_on_notify_requested)
	_dialog.close_requested.connect(_on_close_requested)
	# --- 2. 送信部品（偽は録画の指定のときだけ。実際の通信はしない） ---
	if decision.sender_kind == ReportGate.SenderKind.FAKE:
		_sender = WebhookSender.make_fake(args.record_state)
	elif decision.sender_kind == ReportGate.SenderKind.REAL:
		_sender = WebhookSender.new()
	if _sender != null:
		add_child(_sender)
	# --- 3. 入口をつなぐ ---
	EventBus.app_error_shown.connect(_on_app_error_shown)
	EventBus.session_expired.connect(_on_session_expired)
	if hook_globals:
		OS.add_logger(_logger)
		AppContext.api_client().failure_observer = _observations.record
		_hooked_globals = true
	if args.record_state != "" and not args.press.is_empty():
		_press = QaReportPress.new()
		_press.ops = args.press
		_press.dwell_sec = args.press_dwell_sec
		_press_first_only = args.press_first_only
	_plan = args.plan()
	_plan_next_msec = _now() + TRIGGER_INTERVAL_MSEC
	set_process(true)


func _exit_tree() -> void:
	if _hooked_globals:
		OS.remove_logger(_logger)
		AppContext.api_client().failure_observer = Callable()
		_hooked_globals = false


func _notification(what: int) -> void:
	# Android の戻る操作: ダイアログが出ていれば先に閉じる（投稿中は無視。案 A）
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _host != null:
		_host.handle_back_request()


func _process(delta: float) -> void:
	if _host == null:
		return
	# 開いている間に画面が替わったら閉じる（タイマーでの遷移など）
	if _host.is_open() and _scene_id != _scene_instance_id():
		_host.close()
	# B 系統: キューを主スレッドで 1 フレームに PER_FRAME_MAX 件まで処理する
	for item in _logger.take(ReportLimits.PER_FRAME_MAX):
		_handle_log_item(item)
	_run_triggers()
	_run_press(delta)


# --- 入口 A: AppError ---


func _on_app_error_shown(error: AppError, anchor: Variant) -> void:
	if _processing or _host == null or error == null:
		return
	# 同じ AppError の参照が続けて来たら無視（ErrorView が弾かない再表示。ErrorView の判定には頼らない）
	var same_as_last: bool = _last_error_ref != null and _last_error_ref.get_ref() == error
	_last_error_ref = weakref(error)
	if same_as_last:
		return
	if not UnexpectedErrorPolicy.is_target(ReportSource.Value.APP_ERROR, error.kind):
		return
	# 開かない条件: 起点のラベルが今の画面の中に居ること（遷移の途中・解放後は出さない。2-2）
	var scene := _scene()
	if scene == null or not _anchor_in_scene(anchor, scene):
		return
	_begin()
	var snapshot := ReportSnapshot.new()
	snapshot.source = ReportSource.Value.APP_ERROR
	snapshot.kind = String(AppError.Kind.keys()[error.kind])
	snapshot.error_code = error.error_code
	snapshot.message = error.message
	snapshot.screen = _screen_of(scene)
	snapshot.stack_trace = _stack_text()
	_observations.fill(snapshot, error.request_serial)
	var fingerprint := (
		"app|%s|%d|%d|%s|%s"
		% [
			snapshot.kind,
			snapshot.error_code,
			snapshot.http_status,
			snapshot.screen,
			snapshot.operation
		]
	)
	_present(snapshot, ErrorMessages.text(error), fingerprint, scene)
	_end()


# --- 入口 B: ログ ---


func _handle_log_item(item: Dictionary) -> void:
	if _processing:
		return
	var scene := _scene()
	if scene == null:
		return
	_begin()
	var source := int(item["source"]) as ReportSource.Value
	var file := String(item["file"])
	var line := int(item["line"])
	var snapshot := ReportSnapshot.new()
	snapshot.source = source
	snapshot.kind = "SCRIPT_ERROR" if source == ReportSource.Value.SCRIPT_ERROR else "PUSH_ERROR"
	snapshot.message = String(item["message"])
	snapshot.screen = _screen_of(scene)
	snapshot.operation = "%s %s:%d" % [String(item["function"]), file, line]
	snapshot.stack_trace = String(item["backtrace"])
	# データ不整合の手がかり（5-6）: ファイルがマスターデータ側のときだけ、取れた場所と文言を添える
	if file.contains("master_data/"):
		snapshot.inconsistency_hint = "%s:%d %s" % [file, line, snapshot.message]
	# 指紋: 発生元・場所・マスク済みの文言の先頭 80 字（値の違いで別物にしない）
	var masked_head := ReportMasker.mask_text(
		snapshot.message, ReportLiveValues.known_secrets(_webhook_url), ReportLiveValues.player_id()
	)
	var fingerprint := "log|%d|%s|%d|%s" % [source, file, line, masked_head.left(80)]
	var summary := (
		QaReportText.SUMMARY_SCRIPT_ERROR
		if source == ReportSource.Value.SCRIPT_ERROR
		else QaReportText.SUMMARY_PUSH_ERROR
	)
	_present(snapshot, summary, fingerprint, scene)
	_end()


# --- 共通: 提示 ---


## 指紋の抑制 → 開いていれば捨てる → マスク → 組み立て → ダイアログ。
## 指紋は「表示するかどうかに関わらず」取り出した時点で記録する（4-2 ⑤）。
func _present(snapshot: ReportSnapshot, summary: String, fingerprint: String, scene: Node) -> void:
	if _is_suppressed(fingerprint):
		return
	_fingerprints[fingerprint] = _now()
	if _host.is_open():
		return  # 開いている間に来たものは重ねない（Q9）
	_fill_environment(snapshot)
	var secrets := ReportLiveValues.known_secrets(_webhook_url)
	var masked := ReportMasker.mask(snapshot, secrets)
	_text = ReportBuilder.build(masked)
	var masked_summary := ReportMasker.mask_text(summary, secrets, snapshot.player_id)
	_session += 1
	_dialog.setup(masked_summary, _text, _sender != null, _throttle.remaining_seconds())
	if _host.open(PART_KIND):
		_dialog.grab_initial_focus()
		_scene_id = scene.get_instance_id()
		# 自動操作: 開くたびに先頭から。first_only なら最初の 1 つだけ（2 つ目以降は操作を空にして待つだけ）
		if _press != null:
			if _press_first_only and _press_started:
				_press.ops = []
			_press_started = true
			_press.start()


## 同じ指紋が FINGERPRINT_SUPPRESS_SEC 以内に取り出されていたか（古い記録はここで捨てる）
func _is_suppressed(fingerprint: String) -> bool:
	var now := _now()
	var window := ReportLimits.FINGERPRINT_SUPPRESS_SEC * 1000
	for key in _fingerprints.keys():
		if now - int(_fingerprints[key]) >= window:
			_fingerprints.erase(key)
	return _fingerprints.has(fingerprint)


func _fill_environment(snapshot: ReportSnapshot) -> void:
	var env := ReportEnvironment.collect()
	snapshot.app_version = env.app_version
	snapshot.build = env.build
	snapshot.godot_version = env.godot_version
	snapshot.os_name = env.os_name
	snapshot.model = env.model
	snapshot.occurred_at_utc = env.occurred_at_utc
	snapshot.player_id = ReportLiveValues.player_id()


## 処理の開始・終了。処理中は Logger の受付を閉じ、積まれた自己由来のログを捨てる（4-2 ②）
func _begin() -> void:
	_processing = true
	_logger.set_accepting(false)


func _end() -> void:
	_logger.clear()
	_logger.set_accepting(true)
	_processing = false


# --- 送信・閉じる ---


func _on_notify_requested() -> void:
	if _sender == null or _sender.is_busy() or _throttle.is_blocked() or not _host.is_open():
		return
	# 投稿の await は _begin/_end の外。待つ間に出たエンジン由来のエラーは、ダイアログが開いているので
	# _present が捨てる（受付を閉じたまま待つと、無関係なログまで取りこぼすため）
	var session := _session
	_dialog.show_posting()
	var result := await _sender.post(_webhook_url, _text)
	# 試行が終わった時点から頻度制限を数える（成功・失敗とも。ダイアログが閉じていても進める）
	_throttle.mark_finished()
	# 結果を出すのは、同じダイアログがまだ開いているときだけ（SESSION_EXPIRED で閉じたら捨てる）
	if result.accepted and session == _session and _host.is_open():
		_dialog.show_result(result.outcome, result.status, _throttle.remaining_seconds())


func _on_close_requested() -> void:
	if _dialog.can_close():
		_host.close()


func _on_host_closed(_kind: StringName) -> void:
	_dialog.on_closed()
	_session += 1


## セッション切れ: ダイアログを先に閉じる（ゲートを見ない。規則 8）。投稿中の結果は _session が変わるので捨てられる
func _on_session_expired() -> void:
	if _host != null and _host.is_open():
		_host.close()


# --- 録画用の自動操作（--qa-report-press） ---


## 開いている間だけ進める。ボタンは人が押したのと同じ経路（pressed シグナル）で押す。
## 無効・非表示のボタンは押さずに待つ（QaReportPress が判断する）
func _run_press(delta: float) -> void:
	if _press == null or not _host.is_open():
		return
	var notify_ready := _dialog.notify_button().visible and not _dialog.notify_button().disabled
	var op := _press.tick(delta, notify_ready, not _dialog.close_button().disabled)
	if op == QaReportPress.OP_NOTIFY:
		_dialog.notify_button().pressed.emit()
	elif op == QaReportPress.OP_CLOSE:
		_dialog.close_button().pressed.emit()


# --- 確認用の失敗（--qa-report-trigger） ---


## 計画の先頭を 1 秒おきに起こす。同じ種別の続きは開いたままでも起こす（開いている間は重ねない確認。R10）。
## 別の種別へ進むときは、ダイアログが閉じるまで待つ（閉じたあとに新しいものが出る確認。R5・R10）。
func _run_triggers() -> void:
	if _plan.is_empty() or _now() < _plan_next_msec:
		return
	var kind := _plan[0]
	if kind != _plan_last_kind and _plan_last_kind != "" and _host.is_open():
		return
	_plan.pop_front()
	_plan_last_kind = kind
	_plan_next_msec = _now() + TRIGGER_INTERVAL_MSEC
	_trigger.fire(kind)


# --- 部品の読み取り ---


func _now() -> int:
	return int(clock.call()) if clock.is_valid() else Time.get_ticks_msec()


func _scene() -> Node:
	if scene_getter.is_valid():
		return scene_getter.call()
	return get_tree().current_scene


func _scene_instance_id() -> int:
	var scene := _scene()
	return 0 if scene == null else scene.get_instance_id()


func _screen_of(scene: Node) -> String:
	return scene.scene_file_path if scene.scene_file_path != "" else "unknown"


func _anchor_in_scene(anchor: Variant, scene: Node) -> bool:
	if not is_instance_valid(anchor) or not (anchor is Node):
		return false
	var node := anchor as Node
	return node.is_inside_tree() and (node == scene or scene.is_ancestor_of(node))


## 呼び出し元の関数の並び（取れた形のまま。release テンプレートでは空）。qa/ 自身の行は除く
func _stack_text() -> String:
	var lines: PackedStringArray = []
	for frame in get_stack():
		var source := String(frame.get("source", ""))
		if source.begins_with(ScriptErrorLogger.SELF_PREFIX):
			continue
		lines.append("%s (%s:%d)" % [frame.get("function", ""), source, int(frame.get("line", 0))])
	return "\n".join(lines)
