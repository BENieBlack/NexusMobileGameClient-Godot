# gdlint: disable=max-public-methods
## スタミナのポップアップ（home-player-info 10-2a・H-U13）のテスト。重ね表示は OverlayHost（HINT）に載っている。
## UseCase には本物を使い、Repository と時計だけ偽物にする（時計は固定）。
## 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの。
## 翻訳移行（client-localization client_design.md 6 節 PR10）: HomeText が返す文言を日本語のリテラルのまま
## 比較する（presenter レベルのテストの既存方針を維持）。ロケールはテスト間で共有されるエンジンの状態なので、
## before_test で ja に固定し、after_test で元に戻す（home_presenter_suite.gd と同じ考え方）。
extends GdUnitTestSuite

const HOME_SCENE := "res://contexts/player/presentation/home/home.tscn"
const LAST_AT := "2027-01-15 08:00:00"
const TOP := "Margin/Root/TopBar/Row/"
const STAMINA_BOX := TOP + "StaminaBox"
const TAP := STAMINA_BOX + "/StaminaValueArea/StaminaTapButton"
const ICON_TAP := STAMINA_BOX + "/StaminaIconArea/StaminaIconTapButton"
const PLUS := STAMINA_BOX + "/StaminaPlusButton"
const LAYER := "StaminaPopupLayer"
const POPUP := LAYER + "/StaminaPopup"
const REMAIN := POPUP + "/StaminaRemainLabel"
const NAV := "Margin/Root/Middle/"
const MAIL_BUTTON := NAV + "RightNav/MailButton"

var _clock: FakeMstRepositories.FixedClock
var _levels: FakeMstRepositories.Level
var _config: FakeMstRepositories.Config
var _repository: LocalPlayerRepository
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_clock = FakeMstRepositories.FixedClock.new()
	_clock.now = ServerDatetime.parse_to_unix(LAST_AT)
	_levels = FakeMstRepositories.Level.new()
	_levels.rows[1] = 50
	_config = FakeMstRepositories.Config.new()
	_config.put_int("stamina_recovery_interval_seconds", "300")
	_repository = LocalPlayerRepository.new()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _login(sys_player: Dictionary, lists: Dictionary) -> void:
	var body := lists.duplicate()
	body["sys_player"] = sys_player
	body["trx_diamond"] = {}
	_repository.replace(PlayerFixtures.state(body))


func _stamina(current: int) -> Dictionary:
	return {
		"trx_stamina_list":
		[
			{
				"type": "normal",
				"current_stamina": current,
				"last_recovery_at": LAST_AT,
				"recovery_rate_multiplier": "1.00",
			}
		]
	}


func _text(screen: Node, path: String) -> String:
	return (screen.get_node(path) as Label).text


## OverlayHost（StaminaPopupLayer）が持つ自動で閉じるタイマー（5 秒・1 回きり）。
func _popup_timer(screen: Node) -> Timer:
	return (screen.get_node(LAYER) as Node).find_children("*", "Timer", false, false)[0] as Timer


func _touch_event(pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.pressed = pressed
	return event


func _show_home() -> HomePresenter:
	return await _show_home_with_router(null)


func _show_home_with_router(router: Object) -> HomePresenter:
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		router
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


func _popup_visible(screen: Node) -> bool:
	return (screen.get_node(LAYER) as Control).visible


## ポップアップを値側 StaminaTapButton の押下で開き、その文を返す。
func _open_popup(screen: Node) -> String:
	(screen.get_node(TAP) as Button).pressed.emit()
	return _text(screen, REMAIN)


## 前提: 回復中（42 / 50）。期待: 最初は見えず・ラベルは空のまま（デフォルト非表示）。押すと開き、StaminaBox の下に置かれ、
## 文は「次の回復まで mm:ss」。最上段（TopBar）の中に残り時間のラベルは無い。
func test_popup_is_hidden_by_default_and_opens_below_stamina() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	assert_bool(_popup_visible(screen)).is_false()
	assert_str(_text(screen, REMAIN)).is_equal("")
	var top_bar := screen.get_node("Margin/Root/TopBar") as Node
	assert_object(top_bar.find_child("StaminaRemainLabel", true, false)).is_null()
	assert_str(_open_popup(screen)).is_equal("次の回復まで 03:20")
	assert_bool(_popup_visible(screen)).is_true()
	assert_bool(_popup_timer(screen).is_stopped()).is_false()
	var box := (screen.get_node(STAMINA_BOX) as Control).get_global_rect()
	var popup := (screen.get_node(POPUP) as Control).get_global_rect()
	assert_float(popup.position.x).is_equal_approx(box.position.x, 0.5)
	assert_float(popup.position.y).is_equal_approx(box.end.y + HomePresenter.POPUP_GAP, 0.5)


## 前提: 状態ごと（満タン・最大値不明）。期待: それぞれの文で開く。
func test_popup_texts_by_state() -> void:
	_login({"my_id": "a", "level": 1}, _stamina(50))
	var full := await _show_home()
	assert_str(_open_popup(full)).is_equal("スタミナは満タンです")
	_levels.rows.clear()
	_clock.now += 100000
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var unknown_max := await _show_home()
	assert_str(_open_popup(unknown_max)).is_equal("回復までの時間は表示できません")


## 前提: スタミナの行が無い・未ログイン。期待: 押しても開かない。
func test_popup_does_not_open_without_stamina_row() -> void:
	_login({"my_id": "a", "level": 1}, {})
	var screen := await _show_home()
	_open_popup(screen)
	assert_bool(_popup_visible(screen)).is_false()
	assert_bool(_popup_timer(screen).is_stopped()).is_true()
	_repository = LocalPlayerRepository.new()
	var logged_out := await _show_home()
	_open_popup(logged_out)
	assert_bool(_popup_visible(logged_out)).is_false()


## 前提: 開いている。期待: レイヤーのタップ（左ボタンの押下）で閉じてタイマーも止まる。右ボタン・解放では閉じない。
func test_popup_closes_on_layer_tap() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_open_popup(screen)
	var layer := screen.get_node(LAYER) as Control
	layer.gui_input.emit(_mouse_event(MOUSE_BUTTON_RIGHT, true))
	assert_bool(_popup_visible(screen)).is_true()
	layer.gui_input.emit(_mouse_event(MOUSE_BUTTON_LEFT, false))
	assert_bool(_popup_visible(screen)).is_true()
	layer.gui_input.emit(_mouse_event(MOUSE_BUTTON_LEFT, true))
	assert_bool(_popup_visible(screen)).is_false()
	assert_bool(_popup_timer(screen).is_stopped()).is_true()


func _mouse_event(button: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


## 前提: 開いている。期待: タッチの押下で閉じる（離した・エミュレートされたマウスでは閉じない）。
func test_popup_closes_on_touch_and_ignores_emulated_mouse() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_open_popup(screen)
	var layer := screen.get_node(LAYER) as Control
	var emulated := _mouse_event(MOUSE_BUTTON_LEFT, true)
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	layer.gui_input.emit(emulated)
	assert_bool(_popup_visible(screen)).is_true()
	layer.gui_input.emit(_touch_event(false))
	assert_bool(_popup_visible(screen)).is_true()
	layer.gui_input.emit(_touch_event(true))
	assert_bool(_popup_visible(screen)).is_false()
	assert_bool(_popup_timer(screen).is_stopped()).is_true()


## 前提: 開いている。期待: 戻る操作（OverlayHost.handle_back_request）は処理しない（画面の戻るへ流す）。開いたままになる。
func test_popup_does_not_handle_back_request() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_open_popup(screen)
	assert_bool((screen.get_node(LAYER) as OverlayHost).handle_back_request()).is_false()
	assert_bool(_popup_visible(screen)).is_true()


## 前提: 開いていて、遷移中（メールを押した）になる。期待: ホストの is_leaving が連動し、5 秒の自動は保留されて閉じず、遷移中が解けると閉じる。
func test_popup_host_follows_leaving() -> void:
	_login({"my_id": "A", "level": 1}, _stamina(42))
	var screen := await _show_home_with_router(ScreenTestDoubles.FakeRouter.new())
	var host := screen.get_node(LAYER) as OverlayHost
	assert_bool(host.is_leaving).is_false()
	_open_popup(screen)
	(screen.get_node(MAIL_BUTTON) as Button).pressed.emit()
	assert_bool(host.is_leaving).is_true()
	# 遷移中に 5 秒が切れても閉じない（保留）
	_popup_timer(screen).timeout.emit()
	assert_bool(_popup_visible(screen)).is_true()
	# 遷移中が解けると、保留していた自動で閉じる
	host.is_leaving = false
	assert_bool(_popup_visible(screen)).is_false()


## 前提: 開いている。期待: 開いている間も StaminaTimer が動き続け、tick で文が更新される。
func test_stamina_timer_keeps_running_while_popup_open() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_open_popup(screen)
	var timer := screen.get_node("StaminaTimer") as Timer
	assert_bool(timer.is_stopped()).is_false()
	_clock.now += 1
	timer.timeout.emit()
	assert_str(_text(screen, REMAIN)).is_equal("次の回復まで 03:19")
	assert_bool(timer.is_stopped()).is_false()
	assert_bool(_popup_visible(screen)).is_true()


## 前提: 開いている。期待: 5 秒の自動（OverlayHost 内部の Timer）で閉じる。タイマーは 5 秒・1 回きり。
func test_popup_closes_on_auto_timer() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_open_popup(screen)
	var timer := _popup_timer(screen)
	assert_float(timer.wait_time).is_equal(5.0)
	assert_bool(timer.one_shot).is_true()
	timer.timeout.emit()
	assert_bool(_popup_visible(screen)).is_false()


## 前提: 開いている。期待: 開いている間は StaminaTapButton・StaminaIconTapButton の押下
## （_on_stamina_pressed）を呼んでも何も起きない（開く専用。閉じない）。
func test_stamina_pressed_is_open_only() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_open_popup(screen)
	(screen.get_node(TAP) as Button).pressed.emit()
	assert_bool(_popup_visible(screen)).is_true()


## 前提: 開いている。期待: 全面のレイヤーが導線より前面にあり、タップを受ける（STOP。背面に通さない）。
## ポップアップ本体はタップを受けずレイヤーへ通す。レイヤーが閉じたタップで導線は押されず（_is_leaving は立たず）、
## 閉じたあとは導線が通常どおり動く。
func test_popup_layer_blocks_taps_to_nav_buttons() -> void:
	_login({"my_id": "A", "level": 1}, _stamina(42))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	_open_popup(screen)
	var layer := screen.get_node(LAYER) as Control
	assert_int(layer.mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)
	assert_int((screen.get_node(POPUP) as Control).mouse_filter).is_equal(
		Control.MOUSE_FILTER_IGNORE
	)
	assert_bool(layer.get_index() > screen.get_node("Margin").get_index()).is_true()
	layer.gui_input.emit(_mouse_event(MOUSE_BUTTON_LEFT, true))
	assert_array(router.calls).is_empty()
	(screen.get_node(MAIL_BUTTON) as Button).pressed.emit()
	assert_array(router.calls).is_equal(["mailbox"])


## 前提: 開いている。期待: StaminaTimer の更新（refresh_stamina）で毎秒文が変わる。
func test_popup_updates_every_second_while_open() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	assert_str(_open_popup(screen)).is_equal("次の回復まで 03:20")
	_clock.now += 1
	screen.refresh_stamina()
	assert_str(_text(screen, REMAIN)).is_equal("次の回復まで 03:19")
	_clock.now += 2
	screen.refresh_stamina()
	assert_str(_text(screen, REMAIN)).is_equal("次の回復まで 03:17")


## 前提: 開いたまま最大値に達する。期待: 文が「満タンです」に替わり、StaminaTimer は止まる。
func test_popup_switches_to_full_when_max_reached() -> void:
	_login({"my_id": "a", "level": 1}, _stamina(49))
	var screen := await _show_home()
	assert_str(_open_popup(screen)).is_equal("次の回復まで 05:00")
	_clock.now += 300
	screen.refresh_stamina()
	assert_str(_text(screen, REMAIN)).is_equal("スタミナは満タンです")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_true()


## 前提: 閉じている。期待: refresh_stamina() でポップアップのラベルを更新しない（開くまで空。閉じたあとも直前の文のまま）。
func test_popup_label_not_updated_while_hidden() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_clock.now += 10
	screen.refresh_stamina()
	assert_str(_text(screen, REMAIN)).is_equal("")
	_open_popup(screen)
	assert_str(_text(screen, REMAIN)).is_equal("次の回復まで 03:10")
	_popup_timer(screen).timeout.emit()
	_clock.now += 10
	screen.refresh_stamina()
	assert_str(_text(screen, REMAIN)).is_equal("次の回復まで 03:10")


## 前提: 開いている間にスタミナの行が無くなる（再ログインで置き換わるなど）。期待: reload() の中の refresh_stamina() で閉じる。
func test_popup_closes_when_stamina_row_disappears() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	_open_popup(screen)
	_login({"my_id": "a", "level": 1}, {})
	screen.reload()
	assert_bool(_popup_visible(screen)).is_false()
	assert_bool(_popup_timer(screen).is_stopped()).is_true()


## 前提: 一度開いて閉じ、再び開く。期待: 5 秒から数え直す（残りが 5 秒近くに戻る）。
func test_popup_reopen_restarts_five_seconds() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	var timer := _popup_timer(screen)
	_open_popup(screen)
	timer.timeout.emit()
	assert_bool(_popup_visible(screen)).is_false()
	_open_popup(screen)
	assert_bool(_popup_visible(screen)).is_true()
	assert_float(timer.time_left).is_greater(4.0)


## 前提: 遷移中（メールを押した後）。期待: スタミナを押しても開かない。
func test_popup_does_not_open_while_leaving() -> void:
	_login({"my_id": "A", "level": 1}, _stamina(42))
	var screen := await _show_home_with_router(ScreenTestDoubles.FakeRouter.new())
	(screen.get_node(MAIL_BUTTON) as Button).pressed.emit()
	_open_popup(screen)
	assert_bool(_popup_visible(screen)).is_false()


## 前提: 回復中（42 / 50）。期待: アイコン側（StaminaIconTapButton）の押下でも値側と同じ文で開く。
## 「+」（StaminaPlusButton）は押しても（pressed を出しても）開かない。
func test_icon_side_opens_popup_but_plus_does_not() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	(screen.get_node(PLUS) as Button).pressed.emit()
	assert_bool(_popup_visible(screen)).is_false()
	(screen.get_node(ICON_TAP) as Button).pressed.emit()
	assert_bool(_popup_visible(screen)).is_true()
	assert_str(_text(screen, REMAIN)).is_equal("次の回復まで 03:20")
