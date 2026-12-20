## 画面に重ねる部品（確認・結果・本文・軽い案内など）の共通の入れ物。
##
## 目的: 排他・背面の入力遮断・暗幕の種類分け・Android の戻る操作・通信中に閉じてよいかのゲートを 1 か所に置く
##       （.claude/coding-standards.md「画面に重ねる部品」の規則 2〜6・8）。後始末（再取得・応答を捨てる・queue_free）は
##       各部品が持ち、ここは closing（閉じる直前）・closed（閉じた直後）で知らせるだけ。トーストは対象外。
## 使い方:
##   1. 画面の .tscn に OverlayHost（全面）を置き、重ねる部品をその子にする（後ろの子ほど前面。暗幕はホストが先頭に持つ）
##   2. _ready で host.register(&"detail", part, DimType.ACTION, can_close) と部品を登録する
##   3. host.open(&"detail") / host.close()。Android の戻るは _notification で
##      host.handle_back_request() を呼び、false（重ねた部品が無い、または軽い案内）のときだけ画面の「戻る」へ流す
## 注意:
##   - 部品の中の装飾は mouse_filter = IGNORE にする。依存規則 A1 により autoload・contexts は参照しない
##   - tree に入ってから開く（tree の外では open() が false）。再入: closing 中の open・close・request_close は無視する。
##     closed の受け手が open(c) を呼ぶと c は開き、外側の open(b) は false を返す
##   - 閉じるタップはタッチの押下と、実マウス左の押下を受ける。タッチ由来のエミュレートされたマウス（device が
##     DEVICE_ID_EMULATION）は無視する（二重に届いて背面へ抜けるのを防ぐ）。実機での動作は未確認
##   - 遷移中（is_leaving）に自動タイマーが切れたら保留し、is_leaving が解けたときに閉じる。ホストが tree を
##     離れている間は止め、戻ったときに最初から数え直す（許容する仕様）
##   - 部品を remove_child して戻さず、解放もしないときは、部品が見えないままホストが開いたままになる
##     （前提外。呼び出し側が close() する）
##   - ゲートの Callable の束縛先が解放済み（is_valid() が偽）なら、「閉じてよい」として扱う
class_name OverlayHost
extends Control

## 部品を開いた（切り替えで開いた場合も）
signal opened(kind: StringName)
## 部品を閉じる直前（まだ表示中）。部品の後始末の合図に使う
signal closing(kind: StringName)
## 部品を閉じた直後
signal closed(kind: StringName)

## 暗幕の型（規則 4）
enum DimType {
	## 操作を伴うもの: 暗幕あり。暗幕のタップで閉じる（通信中は閉じない）。戻る操作でも閉じる
	ACTION,
	## 長文・全面のもの: 暗幕なし。閉じるボタン（部品側から close()）と戻る操作だけで閉じる。全面タップでは閉じない
	FULLSCREEN,
	## 軽い案内: 暗幕なし。全面の透明レイヤーのタップと自動タイマーで閉じる。戻る操作は処理しない
	HINT,
}

## 暗幕の色（規則 4。mailbox の Dim と同じ）
const DIM_COLOR := Color(0, 0, 0, 0.6)

## 今開いている部品の種類。無ければ空（&""）
var current: StringName = &""
## 画面遷移中（規則 8）。真の間は部品を開かない・閉じられない（close / request_close / 戻る操作とも無視）。
## 遷移中に切れた自動タイマーは、偽に戻したときに閉じる
var is_leaving: bool = false:
	set(value):
		is_leaving = value
		if not value and _timer_expired:
			_timer_expired = false
			_on_timer_timeout()

var _entries: Dictionary = {}
var _dim: ColorRect
var _timer: Timer
## 閉じ処理の最中（closing の受け手からの close・open を無視する）
var _is_closing: bool = false
## 遷移中にタイマーが切れた（保留）
var _timer_expired: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_dim = ColorRect.new()
	_dim.color = DIM_COLOR
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.visible = false
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_timer_timeout)
	add_child(_timer)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	gui_input.connect(_on_gui_input)


## 部品を登録する（登録した部品は非表示にする）。同じ kind を登録し直すと置き換える。
## can_close: 通信中などで「今は閉じてよいか」。Callable（引数なしで bool を返す）か bool（既定は常に可）。
## auto_close_sec: 0 より大きければ、開いてからこの秒数で自動で閉じる（HINT 用）。切れたときもゲートを見て、
## 閉じてはいけない間なら同じ秒数で数え直す。
func register(
	kind: StringName,
	control: Control,
	dim_type: DimType = DimType.ACTION,
	can_close: Variant = true,
	auto_close_sec: float = 0.0
) -> void:
	assert(kind != &"", "kind は空にできない")
	if _entries.has(kind) and current == kind:
		_close_current()
	_entries[kind] = {
		"control": control,
		"dim_type": dim_type,
		"can_close": can_close,
		"auto_close_sec": auto_close_sec,
	}
	control.visible = false
	# remove_child のあと戻して free する場合も検知するため ONE_SHOT にしない。同じ Control の二重接続は避ける
	var on_exiting := _on_part_exiting.bind(kind, control)
	if not control.tree_exiting.is_connected(on_exiting):
		control.tree_exiting.connect(on_exiting)


## 部品を開く。ほかの部品が開いていれば、先にそれを閉じる（排他。closing・closed を出す）。
## 開けなかった（遷移中・tree の外・未登録・部品が解放済み・閉じ処理の最中・再入）ときは false。
func open(kind: StringName) -> bool:
	if is_leaving or _is_closing or not is_inside_tree() or not _entries.has(kind):
		return false
	if current == kind:
		return true
	if is_open():
		_close_current()
		# closing・closed の受け手が別の部品を開いていたら、再入は拒否する
		if is_open():
			return false
	var entry: Dictionary = _entries[kind]
	# 解放済みの Control は型付きの変数に代入できないので、Variant で受けて確かめる
	var part: Variant = entry["control"]
	if not is_instance_valid(part):
		return false
	var control: Control = part
	current = kind
	visible = true
	_dim.visible = entry["dim_type"] == DimType.ACTION
	control.visible = true
	_timer_expired = false
	_start_timer(entry)
	opened.emit(kind)
	return true


## 部品を閉じる（部品の「閉じる」ボタンなど、部品自身の判断で閉じるとき。ゲートは見ない）。
## 遷移中・何も開いていないときは false。
func close() -> bool:
	if is_leaving or not is_open():
		return false
	_close_current()
	return true


## ゲートを見て閉じる（暗幕のタップ・戻る操作の経路）。閉じたら true。通信中などで閉じなければ false。
func request_close() -> bool:
	if is_leaving or not is_open() or not _can_close_now():
		return false
	_close_current()
	return true


func is_open() -> bool:
	return current != &""


## 暗幕が出ているか（ACTION の部品が開いている間だけ true）。
func has_dim() -> bool:
	return _dim.visible


## 自動で閉じるタイマーが動いているか（保留中を含まない）。
func is_auto_close_pending() -> bool:
	return not _timer.is_stopped()


## 背面の操作を受けない状態か（部品が出ている・遷移中。presenter の is_input_blocked に使う。規則 3）。
func is_input_blocked() -> bool:
	return is_open() or is_leaving


## Android の戻る操作（NOTIFICATION_WM_GO_BACK_REQUEST）。処理したら true、画面の「戻る」へ流すなら false。
## - 部品が無い、または HINT（軽い案内）: 処理しない（false）
## - 部品が出ていて閉じてよい: 閉じる（true）
## - 通信中などで閉じられない部品、遷移中: 何もしない（無視。true）
func handle_back_request() -> bool:
	if not is_open():
		return false
	if _entries[current]["dim_type"] == DimType.HINT:
		return false
	request_close()
	BackRequest.consume(self)
	return true


func _enter_tree() -> void:
	# tree を離れている間に止めたタイマーを、開いたままなら最初から数え直す
	# 子の Timer はまだ tree に入っていない（start できない）ので、一呼吸おく
	if is_open() and not _timer_expired:
		call_deferred("_restart_timer")


func _restart_timer() -> void:
	if is_open() and is_inside_tree():
		_start_timer(_entries[current])


func _exit_tree() -> void:
	_timer.stop()


func _start_timer(entry: Dictionary) -> void:
	var sec: float = entry["auto_close_sec"]
	if sec > 0.0:
		_timer.start(sec)


func _close_current() -> void:
	# closing の受け手から close() / request_close() が呼ばれても、二重に閉じない
	if _is_closing:
		return
	var kind := current
	_is_closing = true
	closing.emit(kind)
	_is_closing = false
	# closing の受け手が先に閉じた・別の部品を開いたときは、二重に閉じない
	if current != kind:
		return
	_timer.stop()
	_timer_expired = false
	current = &""
	var part: Variant = _entries[kind]["control"]
	if is_instance_valid(part):
		(part as Control).visible = false
	_dim.visible = false
	visible = false
	closed.emit(kind)


func _can_close_now() -> bool:
	var gate: Variant = _entries[current]["can_close"]
	if gate is Callable:
		var callable := gate as Callable
		# 束縛先が解放済みなら call() は null を返す。永遠に閉じられなくなるので「閉じてよい」に倒す
		if not callable.is_valid():
			return true
		return bool(callable.call())
	return bool(gate)


## 全面のレイヤー（暗幕）のタップ。マウス左の押下とタッチの押下の両方を受ける（実機で閉じない可能性への備え）。
func _on_gui_input(event: InputEvent) -> void:
	if not _is_tap_press(event):
		return
	# 押下は処理したら止める（閉じてホストが隠れたあと、同じ押下が背面へ抜けないように）
	accept_event()
	if not is_open():
		return
	if _entries[current]["dim_type"] == DimType.FULLSCREEN:
		return
	request_close()


func _is_tap_press(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		# タッチ由来のエミュレートされたマウスは、タッチ側で処理するので無視する
		if mouse.device == InputEvent.DEVICE_ID_EMULATION:
			return false
		return mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return false


## 自動で閉じる時間が来た。遷移中は保留（解けたら閉じる）。ゲートが閉じていれば数え直す。
func _on_timer_timeout() -> void:
	if not is_open():
		return
	if is_leaving:
		_timer_expired = true
		return
	if _can_close_now():
		_close_current()
	else:
		_start_timer(_entries[current])


## 開いたまま部品が解放された。ホストが閉じなくなる（背面が遮断されたまま）のを防ぐ。
## 解放の最中は何もできないので、一呼吸おいて（ホスト自身が解放されていれば呼ばれない）状態を戻す。
func _on_part_exiting(kind: StringName, control: Control) -> void:
	# 解放される Control は deferred の引数に渡せない（変換に失敗する）ので、インスタンス ID で渡す
	call_deferred("_on_part_gone", kind, control.get_instance_id())


func _on_part_gone(kind: StringName, control_id: int) -> void:
	if current != kind:
		return
	# 再登録で別の部品に替わっていたら、旧部品の解放では閉じない
	var registered: Variant = _entries[kind]["control"]
	if is_instance_valid(registered) and (registered as Control).get_instance_id() != control_id:
		return
	var control := instance_from_id(control_id) as Control
	if control != null and not control.is_queued_for_deletion():
		return
	_close_current()
