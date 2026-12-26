## HomePresenter（ホーム画面。client_design.md 1-3 の状態表・3-4）の単体テスト: 導線ボタンの遷移・お知らせの点。
## 共通の準備・補助は HomePresenterSuite（home_presenter_suite.gd）。
extends HomePresenterSuite


## 前提: ルーターを渡したホーム。期待: ログインボーナスのボタンが出ていて（幅・高さが潰れない）、
## 押すと FROM_HOME の画面へ 1 回だけ遷移する（連打しても 1 回）。
func test_login_bonus_button_goes_to_from_home_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		router
	)
	add_child(auto_free(screen))
	for i in range(3):
		await get_tree().process_frame
	var button := screen.get_node(LOGIN_BONUS_BUTTON) as Button
	# 文字は無く、読み上げ用の名前がある。押す領域は潰れない
	assert_str(button.accessibility_name).is_equal("ログインボーナス")
	assert_bool(button.is_visible_in_tree()).is_true()
	assert_float(button.size.x).is_greater_equal(144.0)
	assert_float(button.size.y).is_greater_equal(144.0)
	# メールと同じ列（右）で、メールの上。バッジは付けない
	var mail := screen.get_node(MAIL_BUTTON) as Button
	assert_float(button.global_position.x).is_equal_approx(mail.global_position.x, 0.5)
	assert_float(button.global_position.y).is_less(mail.global_position.y)
	assert_object(button.get_node_or_null("Badge")).is_null()
	button.pressed.emit()
	button.pressed.emit()
	assert_array(router.calls).is_equal(["login_bonus_from_home"])


func _show_home_with_router(
	router: Object, has_unread: HasUnreadInformationUseCase = null
) -> HomePresenter:
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		router,
		has_unread
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


## 前提: ルーターの偽物を渡して表示。操作: メールのボタンを 2 回押す。期待: ルーターの呼び出しは ["mailbox"] の 1 回だけ。
func test_mail_button_goes_to_mailbox_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var mail := screen.get_node(MAIL_BUTTON) as Button
	mail.pressed.emit()
	mail.pressed.emit()
	assert_array(router.calls).is_equal(["mailbox"])


## 前提: メールを押したあと。期待: ログインボーナスを押しても遷移は増えない（_is_leaving を共有）。逆の順でも同じ。
func test_mail_and_login_bonus_share_leaving_flag() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var mail := screen.get_node(MAIL_BUTTON) as Button
	var bonus := screen.get_node(LOGIN_BONUS_BUTTON) as Button
	mail.pressed.emit()
	bonus.pressed.emit()
	assert_array(router.calls).is_equal(["mailbox"])

	var other_router := ScreenTestDoubles.FakeRouter.new()
	var other := await _show_home_with_router(other_router)
	(other.get_node(LOGIN_BONUS_BUTTON) as Button).pressed.emit()
	(other.get_node(MAIL_BUTTON) as Button).pressed.emit()
	assert_array(other_router.calls).is_equal(["login_bonus_from_home"])


## 前提: ルーターの偽物を渡して表示。操作: お知らせのボタンを 2 回押す。
## 期待: ルーターの呼び出しは ["information"] の 1 回だけ（連打しても 1 回）。
func test_notice_button_goes_to_information_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var notice := screen.get_node(NOTICE_BUTTON) as Button
	notice.pressed.emit()
	notice.pressed.emit()
	assert_array(router.calls).is_equal(["information"])


## 前提: ルーターの偽物を渡して表示。操作: 設定のボタンを 2 回押す。
## 期待: ルーターの呼び出しは ["settings"] の 1 回だけ（連打しても 1 回）。ルーターなしでも落ちない。
func test_settings_button_goes_to_settings_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var button := screen.get_node(SETTINGS_BUTTON) as Button
	button.pressed.emit()
	button.pressed.emit()
	assert_array(router.calls).is_equal(["settings"])
	var other := await _show_home()
	(other.get_node(SETTINGS_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(other)).is_true()


## 前提: 5 つの導線ボタンのどれかを先に押す。期待: 2 つ目以降は遷移しない（_is_leaving を 5 つで共有）。
func test_nav_buttons_share_leaving_flag() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var paths := [NOTICE_BUTTON, MAIL_BUTTON, LOGIN_BONUS_BUTTON, NOTIFICATION_BUTTON, GACHA_BUTTON]
	var expected := ["information", "mailbox", "login_bonus_from_home", "notification", "gacha"]
	for first in range(5):
		var router := ScreenTestDoubles.FakeRouter.new()
		var screen := await _show_home_with_router(router)
		for i in range(5):
			var path: String = paths[(first + i) % 5]
			(screen.get_node(path) as Button).pressed.emit()
		assert_array(router.calls).is_equal([expected[first]])


## 前提: ルーターの偽物を渡して表示。操作: 通知のボタンを 2 回押す。
## 期待: ルーターの呼び出しは ["notification"] の 1 回だけ。ルーターなしでも落ちない。
func test_notification_button_goes_to_notification_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var button := screen.get_node(NOTIFICATION_BUTTON) as Button
	button.pressed.emit()
	button.pressed.emit()
	assert_array(router.calls).is_equal(["notification"])
	var other := await _show_home()
	(other.get_node(NOTIFICATION_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(other)).is_true()


## 前提: ルーターの偽物を渡して表示。操作: ガチャのボタンを 2 回押す。
## 期待: ルーターの呼び出しは ["gacha"] の 1 回だけ（連打しても 1 回）。ルーターなしでも落ちない。
func test_gacha_button_goes_to_gacha_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var button := screen.get_node(GACHA_BUTTON) as Button
	assert_bool(button.is_visible_in_tree()).is_true()
	button.pressed.emit()
	button.pressed.emit()
	assert_array(router.calls).is_equal(["gacha"])
	var other := await _show_home()
	(other.get_node(GACHA_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(other)).is_true()


## 前提: ルーターを渡さない。期待: お知らせを押しても落ちない。
func test_notice_button_without_router_is_safe() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	(screen.get_node(NOTICE_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(screen)).is_true()


## 前提: login の一覧（メモリ）と端末の既読。期待: 未読があれば reload() で NoticeBadge が出る（赤い丸・子は 0 件＝数字なし）、
## 全部既読にして reload() すると非表示。HasUnread を渡さない（null）ときは触らない（既定の非表示のまま）。
func test_notice_badge_follows_unread() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalInformationRepository.new()
	var read := FakeInformationRepositories.FakeRead.new()
	memory.replace([FakeInformationRepositories.item(1)])
	var screen := await _show_home_with_router(null, HasUnreadInformationUseCase.new(memory, read))
	var badge := screen.get_node(NOTICE_BUTTON + "/NoticeBadge") as Control
	assert_bool(badge.visible).is_true()
	assert_int(badge.get_child_count()).is_equal(0)
	assert_str((screen.get_node(NOTICE_BUTTON) as Button).accessibility_name).is_equal("お知らせ（未読あり）")
	read.mark_read(1)
	screen.reload()
	assert_bool(badge.visible).is_false()
	assert_str((screen.get_node(NOTICE_BUTTON) as Button).accessibility_name).is_equal("お知らせ")
	memory.replace([FakeInformationRepositories.item(1), FakeInformationRepositories.item(2)])
	screen.reload()
	assert_bool(badge.visible).is_true()
	# 一覧が空なら出ない
	memory.clear()
	screen.reload()
	assert_bool(badge.visible).is_false()
	var untouched := await _show_home_with_router(null)
	var untouched_badge := untouched.get_node(NOTICE_BUTTON + "/NoticeBadge") as Control
	assert_bool(untouched_badge.visible).is_false()


## 前提: ルーターを渡さない。期待: メールを押しても落ちない。
func test_mail_button_without_router_is_safe() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	(screen.get_node(MAIL_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(screen)).is_true()


## 前提: ルーターを渡さない（既存の呼び出し）。期待: ボタンを押しても落ちない。
func test_login_bonus_button_without_router_is_safe() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	(screen.get_node(LOGIN_BONUS_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(screen)).is_true()


## SceneRouter の定数: FROM_HOME のシーンが実在し、LOGIN_BONUS_SCENE と別で、entry が FROM_HOME。
func test_scene_router_from_home_scene_exists_with_entry() -> void:
	var router_script: GDScript = load("res://app/scene_router.gd")
	var path: String = router_script.get_script_constant_map()["LOGIN_BONUS_FROM_HOME_SCENE"]
	assert_bool(ResourceLoader.exists(path)).is_true()
	assert_str(path).is_not_equal(router_script.get_script_constant_map()["LOGIN_BONUS_SCENE"])
	var scene: LoginBonusPresenter = auto_free(load(path).instantiate())
	assert_int(scene.entry).is_equal(LoginBonusPresenter.Entry.FROM_HOME)
	var base: LoginBonusPresenter = auto_free(
		load(router_script.get_script_constant_map()["LOGIN_BONUS_SCENE"]).instantiate()
	)
	assert_int(base.entry).is_equal(LoginBonusPresenter.Entry.FROM_LOGIN)
