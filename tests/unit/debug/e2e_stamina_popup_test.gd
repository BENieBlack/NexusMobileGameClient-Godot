## E2eStaminaPopup（スタミナのポップアップの e2e 操作。home-player-info 10-8）の単体テスト。
##
## 引数の解釈・出力の書式・次の操作の決め方（純関数）と、本物のホームに本物のマウスイベント（SubViewport へ送る）で
## 操作したときの流れ（開く → 閉じる。toggle の 2 回目のクリックは前面のレイヤーが受けて閉じ、開き直さない）を確かめる。
extends GdUnitTestSuite

const HOME_SCENE := "res://contexts/player/presentation/home/home.tscn"
const LAST_AT := "2027-01-15 08:00:00"
const START := 1.5
const END := 6.0

var _host: SubViewport
var _clicking: bool = false
var _clicks: Array[Vector2] = []


func test_parse() -> void:
	assert_bool(E2eStaminaPopup.parse({})["active"]).is_false()
	var flag := E2eStaminaPopup.parse({"e2e-stamina-popup": true})
	assert_bool(flag["active"]).is_true()
	assert_str(flag["mode"]).is_equal("auto")
	assert_str(E2eStaminaPopup.parse({"e2e-stamina-popup": ""})["mode"]).is_equal("auto")
	for mode in ["auto", "outside", "toggle", "repeat"]:
		var plan := E2eStaminaPopup.parse({"e2e-stamina-popup": mode})
		assert_str(plan["mode"]).is_equal(mode)
		assert_str(plan["error"]).is_equal("")
	var bad := E2eStaminaPopup.parse({"e2e-stamina-popup": "nope"})
	assert_str(bad["error"]).is_equal("unknown-mode")


func test_format() -> void:
	assert_str(E2eStaminaPopup.format_line(true, "次の回復まで 00:12")).is_equal(
		"E2E: stamina_popup state=open text=次の回復まで 00:12"
	)
	assert_str(E2eStaminaPopup.format_line(false, "")).is_equal(
		"E2E: stamina_popup state=closed text="
	)
	assert_str(E2eStaminaPopup.format_suffix(true)).is_equal(" stamina_popup=open")
	assert_str(E2eStaminaPopup.format_suffix(false)).is_equal(" stamina_popup=closed")


func test_next_action_open_after_start() -> void:
	var open := E2eStaminaPopup.Action.OPEN
	var none := E2eStaminaPopup.Action.NONE
	assert_int(E2eStaminaPopup.next_action("auto", false, 0, 1.0, 0.0, START, END)).is_equal(none)
	assert_int(E2eStaminaPopup.next_action("auto", false, 0, 1.5, 0.0, START, END)).is_equal(open)


func test_next_action_close_by_mode() -> void:
	var none := E2eStaminaPopup.Action.NONE
	# 開いて 2.5 秒たつまでは何もしない。auto・repeat は閉じる操作をしない（5 秒の自動に任せる）
	for mode in ["auto", "outside", "toggle", "repeat"]:
		assert_int(E2eStaminaPopup.next_action(mode, true, 1, 3.0, 2.0, START, END)).is_equal(none)
	assert_int(E2eStaminaPopup.next_action("auto", true, 1, 9.0, 2.0, START, END)).is_equal(none)
	assert_int(E2eStaminaPopup.next_action("repeat", true, 1, 9.0, 2.0, START, END)).is_equal(none)
	assert_int(E2eStaminaPopup.next_action("outside", true, 1, 4.5, 2.0, START, END)).is_equal(
		E2eStaminaPopup.Action.CLOSE_OUTSIDE
	)
	assert_int(E2eStaminaPopup.next_action("toggle", true, 1, 4.5, 2.0, START, END)).is_equal(
		E2eStaminaPopup.Action.CLOSE_TOGGLE
	)


func test_next_action_reopen_only_in_repeat_before_end() -> void:
	var open := E2eStaminaPopup.Action.OPEN
	var none := E2eStaminaPopup.Action.NONE
	assert_int(E2eStaminaPopup.next_action("repeat", false, 1, 5.0, 4.0, START, END)).is_equal(open)
	assert_int(E2eStaminaPopup.next_action("repeat", false, 1, 4.2, 4.0, START, END)).is_equal(none)
	assert_int(E2eStaminaPopup.next_action("repeat", false, 1, 7.0, 6.5, START, END)).is_equal(none)
	for mode in ["auto", "outside", "toggle"]:
		assert_int(E2eStaminaPopup.next_action(mode, false, 1, 5.0, 4.0, START, END)).is_equal(none)


func _show_home(stamina_rows: Array) -> Node:
	var repository := LocalPlayerRepository.new()
	repository.replace(
		PlayerFixtures.state(
			{"sys_player": {"my_id": "a", "level": 1}, "trx_stamina_list": stamina_rows}
		)
	)
	var clock := FakeMstRepositories.FixedClock.new()
	clock.now = ServerDatetime.parse_to_unix(LAST_AT)
	var levels := FakeMstRepositories.Level.new()
	levels.rows[1] = 50
	var config := FakeMstRepositories.Config.new()
	config.put_int("stamina_recovery_interval_seconds", "300")
	_host = SubViewport.new()
	_host.size = Vector2i(1080, 1920)
	add_child(auto_free(_host))
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(repository, levels, config),
		GetStaminaDisplayUseCase.new(repository, clock)
	)
	_host.add_child(screen)
	for i in range(3):
		await get_tree().process_frame
	return screen


func _rows(current: int) -> Array:
	return [
		{
			"type": "normal",
			"current_stamina": current,
			"last_recovery_at": LAST_AT,
			"recovery_rate_multiplier": "1.00",
		}
	]


## 本物のクリック（移動 → 押下 → 数フレーム → 解放）を SubViewport に送る。
func _click(position: Vector2) -> void:
	_clicking = true
	_clicks.append(position)
	var motion := InputEventMouseMotion.new()
	motion.position = position
	_host.push_input(motion, true)
	await get_tree().process_frame
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = position
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	_host.push_input(down, true)
	for i in range(4):
		await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = position
	up.pressed = false
	_host.push_input(up, true)
	_clicking = false


func _driver(mode: String) -> E2eStaminaPopup:
	_clicks.clear()
	return E2eStaminaPopup.new(
		{"mode": mode, "error": ""},
		0.0,
		func(p: Vector2) -> void: _click(p),
		func() -> bool: return _clicking
	)


## 時刻を進めながらドライバーを回す（1 フレーム 0.1 秒）。条件が真になったら戻る。
func _run_until(
	driver: E2eStaminaPopup, screen: Node, until: Callable, from: float, to: float
) -> float:
	var t := from
	while t < to:
		t += 0.1
		driver.drive(screen, t, END, START)
		await get_tree().process_frame
		if until.call():
			break
	return t


## 前提: 回復中のホーム・toggle。期待: 開く（StaminaTapButton の押下）→ 開いている間にスタミナの位置をもう一度クリック →
## 前面のレイヤーが受けて閉じる。開き直さない（クリックは 2 回きり）。
func test_toggle_closes_via_layer_and_does_not_reopen() -> void:
	var screen := await _show_home(_rows(42))
	var layer := screen.get_node(E2eStaminaPopup.LAYER_PATH) as Control
	var driver := _driver("toggle")
	var t := await _run_until(driver, screen, func() -> bool: return layer.visible, 0.0, 5.0)
	assert_bool(layer.visible).is_true()
	# 開いたのを観測するのは次の drive
	t += 0.1
	driver.drive(screen, t, END, START)
	assert_bool(driver.is_open()).is_true()
	assert_bool(driver.is_finished(t, END)).is_false()
	t = await _run_until(driver, screen, func() -> bool: return not layer.visible, t, 9.0)
	assert_bool(layer.visible).is_false()
	for i in range(10):
		t += 0.1
		driver.drive(screen, t, END, START)
		await get_tree().process_frame
	assert_bool(layer.visible).is_false()
	assert_int(_clicks.size()).is_equal(2)
	assert_bool(driver.is_finished(t, END)).is_true()


## 前提: outside。期待: 背景（画面の中央）のクリックで閉じる。
func test_outside_closes_with_center_click() -> void:
	var screen := await _show_home(_rows(42))
	var layer := screen.get_node(E2eStaminaPopup.LAYER_PATH) as Control
	var driver := _driver("outside")
	var t := await _run_until(driver, screen, func() -> bool: return layer.visible, 0.0, 5.0)
	t = await _run_until(driver, screen, func() -> bool: return not layer.visible, t, 9.0)
	assert_bool(layer.visible).is_false()
	assert_vector(_clicks[1]).is_equal(Vector2(540, 960))
	driver.drive(screen, t + 0.1, END, START)
	assert_bool(driver.is_finished(t + 0.1, END)).is_true()


## 前提: スタミナの行なし。期待: クリックしても開かず、1 秒後に「開かなかった」として終える（待ち続けない）。
func test_gives_up_when_stamina_row_is_missing() -> void:
	var screen := await _show_home([])
	var layer := screen.get_node(E2eStaminaPopup.LAYER_PATH) as Control
	var driver := _driver("auto")
	var t := await _run_until(
		driver, screen, func() -> bool: return driver.is_finished(0.0, END), 0.0, 6.0
	)
	assert_bool(layer.visible).is_false()
	assert_bool(driver.is_finished(t, END)).is_true()
	assert_bool(driver.is_open()).is_false()
	assert_int(_clicks.size()).is_equal(1)
