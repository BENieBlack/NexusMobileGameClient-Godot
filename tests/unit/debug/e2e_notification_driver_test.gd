## E2eNotificationDriver（通知画面の e2e 操作。client_design.md 7-2）の単体テスト。
##
## 目的: ドライバーの「いつ次へ進むか・どの対象を偽の失敗にするか・ホームで何を待つか」を確かめる。
## 画面の操作は本物のマウスイベントを SubViewport に送るクリックで行い、ドライバーを 1 フレームずつ進める
## （E2eInformationDriver のテストと同じ流儀）。
extends GdUnitTestSuite

const SCENE := "res://contexts/notification/presentation/notification/notification.tscn"
const FAKE_HOME_BUTTON := "Margin/Root/Middle/LeftNav/NotificationButton"

var _host: SubViewport
var _clicking: bool = false
var _clicks: Array[Vector2] = []
var _memory: LocalNotificationUnreadRepository
var _api: FakeNotificationRepositories.FakeApi


func before_test() -> void:
	_clicks.clear()
	_clicking = false
	_memory = LocalNotificationUnreadRepository.new()
	_api = FakeNotificationRepositories.FakeApi.new()


## 画面を SubViewport に出す（一覧は未読 2・既読 1 の 3 件）。
func _show() -> NotificationPresenter:
	var items: Array[NotificationItem] = [
		FakeNotificationRepositories.item(1),
		FakeNotificationRepositories.item(2),
		FakeNotificationRepositories.item(3, true),
	]
	_api.list_result = FetchNotificationListResult.new(null, items, 2)
	_api.read_result = ReadNotificationResult.new(null, 1)
	_api.read_all_result = ReadAllNotificationsResult.new(null, 0)
	_host = SubViewport.new()
	_host.size = Vector2i(1080, 1920)
	add_child(auto_free(_host))
	var screen: NotificationPresenter = load(SCENE).instantiate()
	screen.setup(
		FetchNotificationListUseCase.new(_api, _memory),
		ReadNotificationUseCase.new(_api, _memory),
		ReadAllNotificationsUseCase.new(_api, _memory),
		null
	)
	_host.add_child(screen)
	screen.size = Vector2(1080, 1920)
	for i in range(3):
		await get_tree().process_frame
	return screen


## 本物のクリックと同じ流れ（移動 → 押下 → 数フレーム → 解放）を SubViewport に送る。
func _click(position: Vector2) -> void:
	_clicking = true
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


func _driver(args: Dictionary, real_click: bool = true) -> E2eNotificationDriver:
	var click := func(p: Vector2) -> void:
		_clicks.append(p)
		if real_click:
			_click(p)
	return E2eNotificationDriver.new(
		E2eNotificationPlan.parse(args), 0.0, click, func() -> bool: return _clicking, _memory
	)


## ホームの代わりの最小のノード木（鈴のボタンだけ）。
func _fake_home() -> Control:
	var home := Control.new()
	var parent: Node = home
	for part in FAKE_HOME_BUTTON.split("/"):
		var node: Node = Button.new() if part == "NotificationButton" else Control.new()
		node.name = part
		parent.add_child(node)
		parent = node
	add_child(auto_free(home))
	return home


## 前提: 本物のクリックで「すべて既読」の操作。1 フレームを 1 秒として進める。
## 期待: 全行が既読になるまで終わらない（クリックが届く前に終わると、状態の行・静止画が古い値になる）。
func test_read_all_finishes_after_rows_are_read() -> void:
	var screen := await _show()
	var driver := _driver({"e2e-open-notification": true, "e2e-notification-read-all": true})
	var finished := false
	for i in range(200):
		finished = driver.drive(screen, 1.0)
		if finished:
			break
		await get_tree().process_frame
	assert_bool(finished).is_true()
	assert_int(screen.displayed_unread_count()).is_equal(0)
	assert_int(_api.read_all_calls.size()).is_equal(1)


## 前提: --e2e-notification-read=#1。期待: その行だけが既読になり、通信は read が 1 回。
func test_read_step_reads_the_row() -> void:
	var screen := await _show()
	var driver := _driver({"e2e-open-notification": true, "e2e-notification-read": "#1"})
	var finished := false
	for i in range(200):
		finished = driver.drive(screen, 1.0)
		if finished:
			break
		await get_tree().process_frame
	assert_bool(finished).is_true()
	assert_int(_api.read_calls.size()).is_equal(1)
	assert_bool(screen.row_of("#1").is_read).is_true()
	assert_bool(screen.row_of("#2").is_read).is_false()


## 前提: --e2e-notification-reenter。期待: 操作が済むと「戻る」を押してホームの待ちに入り、まだ終わらない。
## 鈴を押し直す（open_from_home）と状態の行の出力済みの印が下りて、次の画面で終了を返せる。
func test_reenter_waits_for_home_and_reopens() -> void:
	var screen := await _show()
	var driver := _driver({"e2e-open-notification": true, "e2e-notification-reenter": true}, false)
	assert_bool(driver.open_pending()).is_true()
	var finished := false
	for i in range(5):
		finished = driver.drive(screen, 1.0)
	assert_bool(finished).is_false()
	# 「戻る」を押した（クリックは 1 回）。ホームでの鈴の押し直しを待っている
	assert_int(_clicks.size()).is_equal(1)
	assert_bool(driver.open_pending()).is_true()
	assert_bool(driver.drive(screen, 10.0)).is_false()
	# ホームに戻った想定: 鈴を押して開き直す
	var home := _fake_home()
	assert_bool(driver.open_from_home(home, 10.0)).is_true()
	assert_int(_clicks.size()).is_equal(2)
	assert_bool(driver.open_pending()).is_false()
	# 開き直した画面: 状態の行を出し直し、待ちのあとで終了を返す
	var finished_again := false
	for i in range(5):
		finished_again = driver.drive(screen, 1.0)
	assert_bool(finished_again).is_true()


## 前提: ホームの未読の確認（Ensure）が通信中。期待: 待ち時間が過ぎても鈴は押さず、
## 上限（ENSURE_WAIT_LIMIT）を過ぎたら押す。通信が終われば（is_fetching が偽）すぐ押す。
func test_open_from_home_waits_for_ensure() -> void:
	var driver := _driver({"e2e-open-notification": true}, false)
	var home := _fake_home()
	_memory.set_is_fetching(true)
	var ready_at := E2eNotificationDriver.ACTION_DELAY
	assert_bool(driver.open_from_home(home, ready_at + 1.0)).is_false()
	assert_int(_clicks.size()).is_equal(0)
	(
		assert_bool(driver.open_from_home(home, ready_at + E2eNotificationDriver.ENSURE_WAIT_LIMIT))
		. is_true()
	)
	assert_int(_clicks.size()).is_equal(1)
	assert_bool(driver.open_pending()).is_false()


## 前提: 通信が終わっている。期待: 待ち時間（ACTION_DELAY）が過ぎるまで押さず、過ぎたら押す。
func test_open_from_home_after_delay_when_not_fetching() -> void:
	var driver := _driver({"e2e-open-notification": true}, false)
	var home := _fake_home()
	assert_bool(driver.open_from_home(home, 0.5)).is_false()
	assert_bool(driver.open_from_home(home, E2eNotificationDriver.ACTION_DELAY)).is_true()
	assert_int(_clicks.size()).is_equal(1)


## 前提: list_home の偽の失敗。期待: /notification/list は Ensure の通信中だけ失敗にし、画面の list は通す。
## 通知以外の endpoint は空。
func test_fault_kind_separates_list_home_and_list() -> void:
	var driver := _driver({"e2e-notification-fail": "503@list_home"})
	assert_bool(driver.has_fault()).is_true()
	assert_str(driver.fault_kind("/auth/login")).is_empty()
	assert_str(driver.fault_kind("/notification/list")).is_empty()
	_memory.set_is_fetching(true)
	assert_str(driver.fault_kind("/notification/list")).is_equal("503")
	assert_str(driver.fault_kind("/notification/list")).is_empty()
	var screen_driver := _driver({"e2e-notification-fail": "network@list"})
	_memory.set_is_fetching(true)
	assert_str(screen_driver.fault_kind("/notification/list")).is_empty()
	_memory.set_is_fetching(false)
	assert_str(screen_driver.fault_kind("/notification/list")).is_equal("network")


## 前提: --e2e-notification-fake-received=2。期待: 2 秒になる前は出さず、なったら notification_received を 1 回だけ出す。
func test_fake_received_emits_once() -> void:
	var driver := _driver({"e2e-notification-fake-received": "2"})
	var received: Array[String] = []
	var on_received := func(type: String) -> void: received.append(type)
	EventBus.notification_received.connect(on_received)
	driver.drive_home(1.0)
	assert_int(received.size()).is_equal(0)
	driver.drive_home(2.0)
	driver.drive_home(3.0)
	EventBus.notification_received.disconnect(on_received)
	assert_int(received.size()).is_equal(1)


## 前提: 静止画の判定。期待: 取得前・クリック送信中・操作の直後（SHOT_SETTLE 未満）は撮らない。
func test_shot_info_waits_for_the_click_to_settle() -> void:
	var screen := await _show()
	var driver := _driver({"e2e-open-notification": true, "e2e-notification-read-all": true}, false)
	driver.drive(screen, 0.1)
	assert_array(driver.shot_info(screen)).is_empty()
	driver.drive(screen, E2eNotificationDriver.SHOT_SETTLE + 0.1)
	assert_int(driver.shot_info(screen).size()).is_equal(2)
	_clicking = true
	assert_array(driver.shot_info(screen)).is_empty()
	_clicking = false


## 前提: ホームの点の可視。期待: result_suffix が ` notif_badge=on|off`（点が無いホームは off）。
func test_result_suffix_reads_home_badge() -> void:
	var driver := _driver({})
	var home := Control.new()
	add_child(auto_free(home))
	assert_str(driver.result_suffix(home)).is_equal(" notif_badge=off")
	var path := E2eNotificationDriver.HOME_BADGE.split("/")
	var parent: Node = home
	for i in range(path.size()):
		var node: Node = Control.new()
		node.name = path[i]
		parent.add_child(node)
		parent = node
	assert_str(driver.result_suffix(home)).is_equal(" notif_badge=on")
