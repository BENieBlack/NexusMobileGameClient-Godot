## E2eInformationDriver（お知らせ画面の e2e 操作。client_design.md 7-2）の単体テスト。
##
## 目的: 実画面で「タブのクリックが届いているのに状態の行が切り替わる前の値で出る・静止画が切り替わる前の画面」に
## なった不具合の再発を防ぐ。presenter のテストは pressed を直接 emit するので、クリックが数フレームかけて届く
## 実際の流れ（移動 → 押下 → 解放）と、ドライバーが「いつ次へ進むか」を確かめられない。ここでは本物のマウスイベントを
## SubViewport に送るクリックを使い、ドライバーを 1 フレームずつ進める。
extends GdUnitTestSuite

const SCENE := "res://contexts/information/presentation/information/information.tscn"

var _host: SubViewport
var _clicking: bool = false


func _show(items: Array[InformationItem]) -> InformationPresenter:
	var memory := LocalInformationRepository.new()
	var read := FakeInformationRepositories.FakeRead.new()
	var list_api := FakeInformationRepositories.FakeList.new()
	list_api.result = FetchInformationListResult.new(null, items)
	memory.replace(items)
	_host = SubViewport.new()
	_host.size = Vector2i(1080, 1920)
	add_child(auto_free(_host))
	var screen: InformationPresenter = load(SCENE).instantiate()
	screen.setup(
		GetInformationListUseCase.new(memory, read),
		FetchInformationListUseCase.new(list_api, memory, read),
		FetchInformationBodyUseCase.new(FakeInformationRepositories.FakeBody.new()),
		MarkInformationReadUseCase.new(read),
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


func _items() -> Array[InformationItem]:
	var items: Array[InformationItem] = []
	items.append(FakeInformationRepositories.item(1, "important"))
	items.append(FakeInformationRepositories.item(2, "event"))
	items.append(FakeInformationRepositories.item(3, "event"))
	items.append(FakeInformationRepositories.item(4, "maintenance"))
	return items


func _driver(args: Dictionary) -> E2eInformationDriver:
	return E2eInformationDriver.new(
		E2eInformationPlan.parse(args),
		0.0,
		func(p: Vector2) -> void: _click(p),
		func() -> bool: return _clicking
	)


## 前提: 既定の「重要」で開いた画面に、--e2e-information-tab=event のドライバー。本物のクリックを送る。
## 操作: 1 フレームを 1 秒として進める（クリックが届く 6 フレームより前に待ち時間が尽きる状況にする）。
## 期待: 選択中のタブが event に変わる。ドライバーが「全部済んだ」と返すのは
## 変わったあと（クリックが届く前に終わらない）。変わる前に終わると、状態の行・静止画が古い値になる。
func test_tab_step_finishes_only_after_the_tab_changed() -> void:
	var screen := await _show(_items())
	assert_str(screen.current_category()).is_equal("important")
	var driver := _driver({"e2e-open-information": true, "e2e-information-tab": "event"})
	var finished := false
	for i in range(200):
		finished = driver.drive(screen, 1.0)
		if finished:
			break
		await get_tree().process_frame
	assert_bool(finished).is_true()
	assert_str(screen.current_category()).is_equal("event")
	assert_array(screen.displayed_titles()).is_equal(["t2", "t3"])


## 前提: 静止画の判定（shot_info）。期待: クリックの送信中と、操作の直後（SHOT_SETTLE 未満）は撮らない。
func test_shot_info_waits_for_the_click_to_settle() -> void:
	var screen := await _show(_items())
	var driver := _driver({"e2e-open-information": true, "e2e-information-tab": "maintenance"})
	# 取り直しが済んだ直後の最初のフレーム（_since が小さい）では撮らない
	driver.drive(screen, 0.1)
	assert_array(driver.shot_info(screen)).is_empty()
	driver.drive(screen, E2eInformationDriver.SHOT_SETTLE + 0.1)
	assert_int(driver.shot_info(screen).size()).is_equal(2)
	_clicking = true
	assert_array(driver.shot_info(screen)).is_empty()
	_clicking = false


## 前提: 実際のマウスイベント（本物のクリック）でタブのボタンを押す。期待: タブが切り替わり、その行だけが出る
## （presenter のテストは pressed を直接 emit するので、実際の入力経路はここで確かめる）。
func test_real_mouse_click_switches_tab() -> void:
	var screen := await _show(_items())
	var tabs := screen.get_node("Margin/Root/CategoryScroll/CategoryTabs")
	var button := tabs.get_child(InformationText.TAB_CODES.find("maintenance")) as Button
	await _click(button.get_global_rect().get_center())
	await get_tree().process_frame
	assert_str(screen.current_category()).is_equal("maintenance")
	assert_array(screen.displayed_titles()).is_equal(["t4"])
