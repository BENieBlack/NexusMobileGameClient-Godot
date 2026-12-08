# gdlint: disable=max-public-methods
## OverlayHost の単体テスト（.claude/coding-standards.md「画面に重ねる部品」の規則 2〜6・8）。
##
## 確かめること: 排他の切替、全面遮断（mouse_filter・暗幕の有無）、暗幕タップで閉じる（マウス左・タッチ・通信中は閉じない）、
## 暗幕なしの型の閉じ方、戻る操作の 3 分岐、閉じたあとの通知、部品の解放、遷移中の扱い。
## 注意: gui_input.emit のテストは accept_event() の効果（押下が背面へ抜けないこと）を検証しない。
## 実機での確認が前提（未確認）。
## 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの（規則ごとのケースが多い）。
extends GdUnitTestSuite


## ゲートの束縛先（free して Callable を無効にするための入れ物）
class GateTarget:
	extends Node

	func deny() -> bool:
		return false


const ACTION := OverlayHost.DimType.ACTION
const FULLSCREEN := OverlayHost.DimType.FULLSCREEN
const HINT := OverlayHost.DimType.HINT

var _host: OverlayHost
var _a: Control
var _b: Control
var _busy: bool = false
var _events: Array[String] = []


func before_test() -> void:
	_busy = false
	_events = []
	_host = auto_free(OverlayHost.new())
	add_child(_host)
	_a = Control.new()
	_b = Control.new()
	_host.add_child(_a)
	_host.add_child(_b)
	_host.opened.connect(func(k: StringName) -> void: _events.append("opened:%s" % k))
	_host.closing.connect(func(k: StringName) -> void: _events.append("closing:%s" % k))
	_host.closed.connect(func(k: StringName) -> void: _events.append("closed:%s" % k))


func _not_busy() -> bool:
	return not _busy


func _mouse(pressed: bool = true, button: MouseButton = MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	return e


## タッチ由来のエミュレートされたマウス押下
func _emulated_mouse() -> InputEventMouseButton:
	var e := _mouse()
	e.device = InputEvent.DEVICE_ID_EMULATION
	return e


func _timer_of(host: OverlayHost) -> Timer:
	return host.find_children("*", "Timer", false, false)[0] as Timer


func _touch(pressed: bool = true) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.pressed = pressed
	return e


## 前提: 2 つ登録。期待: 登録直後はどちらも隠れ、ホストも隠れて入力を受けない。
func test_registered_parts_start_hidden() -> void:
	_host.register(&"a", _a)
	assert_bool(_a.visible).is_false()
	assert_bool(_host.visible).is_false()
	assert_bool(_host.is_open()).is_false()
	assert_bool(_host.is_input_blocked()).is_false()


## 前提: 1 つ目が開いている。操作: 2 つ目を開く。期待: 1 つ目が隠れ、2 つ目だけ出る（排他）。通知は閉じる→開くの順。
func test_open_second_hides_first() -> void:
	_host.register(&"a", _a)
	_host.register(&"b", _b)
	_host.open(&"a")
	_events.clear()
	assert_bool(_host.open(&"b")).is_true()
	assert_bool(_a.visible).is_false()
	assert_bool(_b.visible).is_true()
	assert_str(String(_host.current)).is_equal("b")
	assert_array(_events).is_equal(["closing:a", "closed:a", "opened:b"])


## 前提: 未登録の kind。期待: 開けず false。
func test_open_unregistered_returns_false() -> void:
	assert_bool(_host.open(&"none")).is_false()
	assert_bool(_host.is_open()).is_false()


## 前提: 暗幕あり・なし。期待: どちらもホストは全面で mouse_filter STOP（背面へ通さない）。暗幕は ACTION だけ出る。
func test_blocks_input_with_and_without_dim() -> void:
	_host.register(&"a", _a, ACTION)
	_host.register(&"b", _b, FULLSCREEN)
	assert_int(_host.mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)
	_host.open(&"a")
	assert_bool(_host.visible).is_true()
	assert_bool(_host.has_dim()).is_true()
	assert_bool(_host.is_input_blocked()).is_true()
	_host.open(&"b")
	assert_bool(_host.visible).is_true()
	assert_bool(_host.has_dim()).is_false()
	assert_bool(_host.visible).is_true()
	assert_int(_host.mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)


## 前提: 操作を伴う型。操作: 暗幕をマウス左で押す / タッチで押す。期待: どちらも閉じる。
func test_action_closes_on_mouse_left_and_touch() -> void:
	_host.register(&"a", _a, ACTION)
	_host.open(&"a")
	_host.gui_input.emit(_mouse())
	assert_bool(_host.is_open()).is_false()
	_host.open(&"a")
	_host.gui_input.emit(_touch())
	assert_bool(_host.is_open()).is_false()


## 前提: 操作を伴う型。操作: 右ボタン・離す操作・タッチを離す操作。期待: 閉じない。
func test_action_ignores_non_press_and_other_buttons() -> void:
	_host.register(&"a", _a, ACTION)
	_host.open(&"a")
	_host.gui_input.emit(_mouse(true, MOUSE_BUTTON_RIGHT))
	_host.gui_input.emit(_mouse(false))
	_host.gui_input.emit(_touch(false))
	assert_bool(_host.is_open()).is_true()


## 前提: 通信中に閉じない部品（ゲートが false）。操作: 暗幕のタップ。期待: 閉じない。通信が終われば閉じる。
func test_action_does_not_close_while_busy() -> void:
	_host.register(&"a", _a, ACTION, _not_busy)
	_host.open(&"a")
	_busy = true
	_host.gui_input.emit(_mouse())
	_host.gui_input.emit(_touch())
	assert_bool(_host.is_open()).is_true()
	_busy = false
	_host.gui_input.emit(_mouse())
	assert_bool(_host.is_open()).is_false()


## 前提: ゲートを bool で渡す。期待: false なら閉じず、true なら閉じる。
func test_gate_accepts_bool() -> void:
	_host.register(&"a", _a, ACTION, false)
	_host.open(&"a")
	assert_bool(_host.request_close()).is_false()
	assert_bool(_host.is_open()).is_true()
	_host.register(&"b", _b, ACTION, true)
	_host.open(&"b")
	assert_bool(_host.request_close()).is_true()


## 前提: 暗幕なしの型（長文・全面）。操作: 全面のタップ。期待: 閉じない。close()（閉じるボタン）なら閉じる。
func test_fullscreen_does_not_close_on_tap() -> void:
	_host.register(&"a", _a, FULLSCREEN)
	_host.open(&"a")
	_host.gui_input.emit(_mouse())
	_host.gui_input.emit(_touch())
	assert_bool(_host.is_open()).is_true()
	assert_bool(_host.close()).is_true()
	assert_bool(_host.is_open()).is_false()


## 前提: 軽い案内。操作: 全面の透明レイヤーのタップ。期待: 閉じる（暗幕は出ない）。
func test_hint_closes_on_tap_without_dim() -> void:
	_host.register(&"a", _a, HINT)
	_host.open(&"a")
	assert_bool(_host.has_dim()).is_false()
	_host.gui_input.emit(_touch())
	assert_bool(_host.is_open()).is_false()


## 前提: 軽い案内に自動タイマー。期待: 開くと動き、時間が来る（timeout）と閉じる。閉じるとタイマーも止まる。
func test_hint_closes_on_timer() -> void:
	_host.register(&"a", _a, HINT, true, 5.0)
	_host.open(&"a")
	assert_bool(_host.is_auto_close_pending()).is_true()
	assert_float(_timer_of(_host).wait_time).is_equal(5.0)
	_timer_of(_host).timeout.emit()
	assert_bool(_host.is_open()).is_false()
	assert_bool(_host.is_auto_close_pending()).is_false()
	assert_array(_events).is_equal(["opened:a", "closing:a", "closed:a"])


## 前提: タイマー付きの案内を先に閉じる。期待: タイマーが止まる。次の部品はタイマーに閉じられない。
func test_timer_is_cancelled_when_closed_early() -> void:
	_host.register(&"a", _a, HINT, true, 5.0)
	_host.register(&"b", _b, FULLSCREEN)
	_host.open(&"a")
	_host.gui_input.emit(_mouse())
	assert_bool(_host.is_auto_close_pending()).is_false()
	_host.open(&"b")
	assert_bool(_host.is_auto_close_pending()).is_false()
	assert_str(String(_host.current)).is_equal("b")


## 前提: 軽い案内に can_close（通信中は false）。期待: タップもタイマーも、閉じてはいけない間は閉じない
## （タイマーは数え直す）。閉じてよくなれば閉じる。
func test_hint_respects_can_close_for_tap_and_timer() -> void:
	_host.register(&"a", _a, HINT, _not_busy, 5.0)
	_host.open(&"a")
	_busy = true
	_host.gui_input.emit(_mouse())
	# 数え直しを確かめるため、タイマーを止めてから切れたことにする
	_timer_of(_host).stop()
	_timer_of(_host).timeout.emit()
	assert_bool(_host.is_open()).is_true()
	assert_bool(_host.is_auto_close_pending()).is_true()
	_busy = false
	_timer_of(_host).timeout.emit()
	assert_bool(_host.is_open()).is_false()


## 前提: 遷移中にタイマーが切れた。期待: 閉じずに保留し、is_leaving が解けたときに閉じる（規則 8）。
func test_timer_expiry_during_leaving_is_deferred() -> void:
	_host.register(&"a", _a, HINT, true, 5.0)
	_host.open(&"a")
	_host.is_leaving = true
	_timer_of(_host).timeout.emit()
	assert_bool(_host.is_open()).is_true()
	_host.is_leaving = false
	assert_bool(_host.is_open()).is_false()


## 前提: 開いたままホストが tree を離れて戻る。期待: タイマーを数え直す（止まったまま開きっぱなしにならない）。
func test_timer_restarts_after_reentering_tree() -> void:
	_host.register(&"a", _a, HINT, true, 5.0)
	_host.open(&"a")
	remove_child(_host)
	assert_bool(_host.is_auto_close_pending()).is_false()
	add_child(_host)
	await await_millis(50)
	assert_bool(_host.is_auto_close_pending()).is_true()


## 前提: tree の外のホスト。期待: open() は false（タイマーを始めない）。
func test_open_outside_tree_returns_false() -> void:
	var host: OverlayHost = auto_free(OverlayHost.new())
	var part := Control.new()
	host.add_child(part)
	host.register(&"a", part, HINT, true, 5.0)
	assert_bool(host.open(&"a")).is_false()
	assert_bool(host.is_open()).is_false()


## 前提: タッチ由来のエミュレートされたマウス押下。期待: 閉じない。実マウスの左押下なら閉じる。
func test_emulated_mouse_is_ignored() -> void:
	_host.register(&"a", _a, ACTION)
	_host.open(&"a")
	_host.gui_input.emit(_emulated_mouse())
	assert_bool(_host.is_open()).is_true()
	_host.gui_input.emit(_mouse())
	assert_bool(_host.is_open()).is_false()


## 前提: closed の受け手が別の部品を開こうとする（再入）。期待: 拒否される。
func test_reentrant_open_from_closed_is_rejected() -> void:
	_host.register(&"a", _a)
	_host.register(&"b", _b)
	var c := Control.new()
	_host.add_child(c)
	_host.register(&"c", c)
	_host.open(&"a")
	_host.closed.connect(
		func(k: StringName) -> void:
			if k == &"a":
				_host.open(&"c")
	)
	# b を開く途中で a が閉じ、その closed の受け手が c を開く。b は開けない
	assert_bool(_host.open(&"b")).is_false()
	assert_str(String(_host.current)).is_equal("c")


## 前提: closing の受け手が close() / request_close() / open() を呼ぶ。期待: 二重に閉じず、closing は 1 回だけ。
func test_reentrant_close_in_closing_is_ignored() -> void:
	_host.register(&"a", _a)
	_host.register(&"b", _b)
	_host.open(&"a")
	_host.closing.connect(
		func(_k: StringName) -> void:
			_host.close()
			_host.request_close()
			_host.open(&"b")
	)
	_host.close()
	assert_array(_events).is_equal(["opened:a", "closing:a", "closed:a"])
	assert_bool(_host.is_open()).is_false()


## 前提: 同じ kind を別の Control で再登録し、旧 Control を free。期待: 新しい部品は閉じない。
func test_reregister_old_part_free_does_not_close_new() -> void:
	_host.register(&"a", _a)
	var fresh := Control.new()
	_host.add_child(fresh)
	_host.register(&"a", fresh)
	_host.open(&"a")
	_a.free()
	await await_millis(50)
	assert_bool(_host.is_open()).is_true()
	assert_bool(fresh.visible).is_true()


## 前提: 同じ Control を 2 回登録して開き、free。期待: 閉じる通知は 1 回だけ（二重接続しない）。
func test_register_same_control_twice_closes_once() -> void:
	_host.register(&"a", _a)
	_host.register(&"a", _a)
	# 二重に接続していないこと（部品の tree_exiting の接続はホストの 1 つだけ）
	assert_int(_a.tree_exiting.get_connections().size()).is_equal(1)
	_host.open(&"a")
	_a.free()
	await await_millis(50)
	assert_array(_events).is_equal(["opened:a", "closing:a", "closed:a"])


## 前提: ゲートの Callable の束縛先を free した。期待: 無効な Callable は「閉じてよい」として扱い、閉じられる。
func test_invalid_gate_callable_allows_close() -> void:
	var target := GateTarget.new()
	_host.register(&"a", _a, ACTION, Callable(target, "deny"))
	_host.open(&"a")
	assert_bool(_host.request_close()).is_false()
	target.free()
	assert_bool(_host.request_close()).is_true()
	assert_bool(_host.is_open()).is_false()


## 前提: remove_child で外して戻したあと free。期待: 検知して閉じる（接続が 1 回で消えない）。
func test_part_freed_after_remove_and_readd() -> void:
	_host.register(&"a", _a)
	_host.open(&"a")
	_host.remove_child(_a)
	_host.add_child(_a)
	await await_millis(50)
	assert_bool(_host.is_open()).is_true()
	_a.free()
	await await_millis(50)
	assert_bool(_host.is_open()).is_false()


## 前提: 登録した部品が解放済み。期待: open() は false で、何も開かない。
func test_open_with_freed_part_returns_false() -> void:
	_host.register(&"a", _a)
	_a.free()
	assert_bool(_host.open(&"a")).is_false()
	assert_bool(_host.is_open()).is_false()


## 前提: 戻る操作。期待: 部品なし→未処理（false。画面の戻るへ流せる）。
func test_back_without_part_is_unhandled() -> void:
	assert_bool(_host.handle_back_request()).is_false()


## 前提: 戻る操作。期待: 部品が出ていれば閉じて処理済み（true）。暗幕なしの長文の型も同じ。
func test_back_closes_open_part() -> void:
	_host.register(&"a", _a, ACTION)
	_host.register(&"b", _b, FULLSCREEN)
	_host.open(&"a")
	assert_bool(_host.handle_back_request()).is_true()
	assert_bool(_host.is_open()).is_false()
	_host.open(&"b")
	assert_bool(_host.handle_back_request()).is_true()
	assert_bool(_host.is_open()).is_false()


## 前提: 通信中に閉じない部品。操作: 戻る。期待: 処理済み（true）だが閉じない（無視。画面の戻るへ流さない）。
func test_back_is_ignored_while_busy() -> void:
	_host.register(&"a", _a, ACTION, _not_busy)
	_host.open(&"a")
	_busy = true
	assert_bool(_host.handle_back_request()).is_true()
	assert_bool(_host.is_open()).is_true()


## 前提: 軽い案内。操作: 戻る。期待: 未処理（false）で閉じない（画面の戻るへ流す）。
func test_back_is_not_handled_for_hint() -> void:
	_host.register(&"a", _a, HINT)
	_host.open(&"a")
	assert_bool(_host.handle_back_request()).is_false()
	assert_bool(_host.is_open()).is_true()


## 前提: 部品を開いて閉じる。期待: closing（まだ表示中）→ closed（隠れたあと）の順。close() は何も開いていなければ false。
func test_notifications_around_close() -> void:
	_host.register(&"a", _a)
	var visible_at_closing: Array[bool] = []
	var visible_at_closed: Array[bool] = []
	_host.closing.connect(func(_k: StringName) -> void: visible_at_closing.append(_a.visible))
	_host.closed.connect(func(_k: StringName) -> void: visible_at_closed.append(_a.visible))
	assert_bool(_host.close()).is_false()
	_host.open(&"a")
	_host.close()
	assert_array(_events).is_equal(["opened:a", "closing:a", "closed:a"])
	assert_array(visible_at_closing).is_equal([true])
	assert_array(visible_at_closed).is_equal([false])


## 前提: 開いたまま部品が free された。期待: ホストは落ちず、閉じた状態に戻る（背面の遮断が残らない）。
func test_part_freed_while_open() -> void:
	_host.register(&"a", _a)
	_host.open(&"a")
	_a.free()
	await await_millis(50)
	assert_bool(is_instance_valid(_host)).is_true()
	assert_bool(_host.is_open()).is_false()
	assert_bool(_host.visible).is_false()
	assert_bool(_host.open(&"a")).is_false()


## 前提: 開いたままホストごと free（タイマー付き）。期待: 落ちず、解放後に closing・closed の通知が走らない。
func test_host_freed_while_open() -> void:
	var host := OverlayHost.new()
	add_child(host)
	var part := Control.new()
	host.add_child(part)
	host.register(&"a", part, HINT, true, 0.05)
	host.open(&"a")
	var notified: Array[String] = []
	host.closing.connect(func(k: StringName) -> void: notified.append("closing:%s" % k))
	host.closed.connect(func(k: StringName) -> void: notified.append("closed:%s" % k))
	host.free()
	await await_millis(200)
	assert_bool(is_instance_valid(host)).is_false()
	assert_array(notified).is_empty()


## 前提: 遷移中（is_leaving）。期待: 開けない。開いている間に遷移中になると、閉じられない（close・タップ・戻る）。
func test_leaving_blocks_open_and_close() -> void:
	_host.register(&"a", _a)
	_host.is_leaving = true
	assert_bool(_host.open(&"a")).is_false()
	assert_bool(_host.is_input_blocked()).is_true()
	_host.is_leaving = false
	_host.open(&"a")
	_host.is_leaving = true
	assert_bool(_host.close()).is_false()
	assert_bool(_host.request_close()).is_false()
	_host.gui_input.emit(_mouse())
	assert_bool(_host.handle_back_request()).is_true()
	assert_bool(_host.is_open()).is_true()
	_host.is_leaving = false
	assert_bool(_host.close()).is_true()
