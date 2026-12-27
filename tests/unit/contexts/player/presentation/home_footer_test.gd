## HomeFooter（ホーム画面の下のボタン 5 つ）のテスト: 並び・ガチャの遷移・ホームの無反応・準備中の表示。
## 共通の準備・補助は HomePresenterSuite（home_presenter_suite.gd）。
extends HomePresenterSuite

const TRAIN_BUTTON := FOOTER + "FooterTrainButton"
const PARTY_BUTTON := FOOTER + "FooterPartyButton"
const HOME_BUTTON := FOOTER + "FooterHomeButton"
const SHOP_BUTTON := FOOTER + "FooterShopButton"
const PREPARING_LABEL := "Margin/Root/PreparingLabel"


## 期待: 5 つのボタンが左から 育成・編成・ホーム・ガチャ・ショップ の順で、文字を持ち、
## 画面内の下側（導線の列より下）で互いに重ならず、幅がほぼ等しい（5 等分）。
func test_five_buttons_in_order() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 1920)
	add_child(auto_free(viewport))
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock)
	)
	viewport.add_child(screen)
	for i in range(3):
		await get_tree().process_frame
	var paths := [TRAIN_BUTTON, PARTY_BUTTON, HOME_BUTTON, GACHA_BUTTON, SHOP_BUTTON]
	var texts := ["育成", "編成", "ホーム", "ガチャ", "ショップ"]
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
	var previous_end := -1.0
	var nav_bottom := (screen.get_node(MAIL_BUTTON) as Control).get_global_rect().end.y
	for i in range(paths.size()):
		var button := screen.get_node(paths[i]) as Button
		assert_str(button.text).is_equal(texts[i])
		assert_object(button.icon).is_not_null()
		var rect := button.get_global_rect()
		assert_bool(bounds.encloses(rect)).is_true()
		assert_float(rect.position.x).is_greater_equal(previous_end)
		assert_float(rect.position.y).is_greater_equal(nav_bottom)
		assert_float(rect.size.x).is_equal_approx(
			(screen.get_node(paths[0]) as Control).size.x, 1.0
		)
		previous_end = rect.end.x
	# 画面の一番下に固定（ほかの導線より下で、画面の下端に近い）
	var footer := screen.get_node("Margin/Root/Footer") as Control
	assert_float(footer.get_global_rect().end.y).is_greater(float(viewport.size.y) * 0.8)
	viewport.queue_free()


## 前提: ルーターの偽物。操作: フッターのガチャを 2 回押す。期待: ["gacha"] の 1 回だけ。
## ほかの導線を先に押していたらガチャは遷移しない（_is_leaving 共有）。
func test_footer_gacha_goes_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_footer_home(router)
	var button := screen.get_node(GACHA_BUTTON) as Button
	button.pressed.emit()
	button.pressed.emit()
	assert_array(router.calls).is_equal(["gacha"])
	var other_router := ScreenTestDoubles.FakeRouter.new()
	var other := await _show_footer_home(other_router)
	(other.get_node(MAIL_BUTTON) as Button).pressed.emit()
	(other.get_node(GACHA_BUTTON) as Button).pressed.emit()
	assert_array(other_router.calls).is_equal(["mailbox"])


## 期待: ホームを押しても遷移せず（ルーターの呼び出しなし）、押せる状態のまま・準備中も出ない。
func test_footer_home_does_not_navigate() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_footer_home(router)
	var button := screen.get_node(HOME_BUTTON) as Button
	assert_bool(button.disabled).is_false()
	button.pressed.emit()
	assert_array(router.calls).is_empty()
	assert_bool((screen.get_node(PREPARING_LABEL) as Control).visible).is_false()
	# ホームを押したあとでもガチャは遷移できる（_is_leaving を立てない）
	(screen.get_node(GACHA_BUTTON) as Button).pressed.emit()
	assert_array(router.calls).is_equal(["gacha"])


## 期待: 育成・編成・ショップを押すと「準備中です」が出て、遷移しない。最初は出ていない。
func test_footer_unready_buttons_show_preparing() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	for path: String in [TRAIN_BUTTON, PARTY_BUTTON, SHOP_BUTTON]:
		var router := ScreenTestDoubles.FakeRouter.new()
		var screen := await _show_footer_home(router)
		var label := screen.get_node(PREPARING_LABEL) as Label
		assert_bool(label.visible).is_false()
		(screen.get_node(path) as Button).pressed.emit()
		assert_bool(label.visible).is_true()
		assert_str(label.text).is_equal("準備中です")
		assert_array(router.calls).is_empty()


func _show_footer_home(router: Object) -> HomePresenter:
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
