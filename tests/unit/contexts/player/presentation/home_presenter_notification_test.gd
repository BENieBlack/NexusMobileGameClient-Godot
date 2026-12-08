## HomePresenter（ホーム画面。client_design.md 1-3 の状態表・3-4）の単体テスト: 通知の点。
## 共通の準備・補助は HomePresenterSuite（home_presenter_suite.gd）。
extends HomePresenterSuite


## 通知の点の検査用に、メモリ・偽の API・Ensure を束ねて通知つきのホームを出す。
func _show_home_with_notification(
	memory: LocalNotificationUnreadRepository, api: FakeNotificationRepositories.FakeApi
) -> HomePresenter:
	return await _show_home_with_shared(memory, EnsureNotificationBadgeUseCase.new(api, memory))


func _notification_badge(screen: Node) -> Control:
	return screen.get_node(NOTIFICATION_BUTTON + "/NotificationBadge") as Control


## 前提: 通知の UseCase を渡さない（既存の setup の呼び方）。期待: 点は出ず、Ensure も呼ばれない（通信しない）。
func test_notification_badge_untouched_without_use_cases() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	assert_bool(_notification_badge(screen).visible).is_false()
	assert_str((screen.get_node(NOTIFICATION_BUTTON) as Button).accessibility_name).is_equal("通知")


## 前提: メモリの未読が 1 以上で取得済み。期待: 開いたとき点が出て読み上げ名が「未読あり」、Ensure は通信しない。
## 未読 0 にして reload() すると消える（子は 0 件＝数字なし）。
func test_notification_badge_follows_memory_without_fetching() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	memory.set_unread_count(2)
	memory.set_has_fetched(true)
	var api := FakeNotificationRepositories.FakeApi.new()
	var screen := await _show_home_with_notification(memory, api)
	var badge := _notification_badge(screen)
	assert_bool(badge.visible).is_true()
	assert_int(badge.get_child_count()).is_equal(0)
	assert_str((screen.get_node(NOTIFICATION_BUTTON) as Button).accessibility_name).is_equal(
		"通知（未読あり）"
	)
	assert_array(api.list_calls).is_empty()
	memory.set_unread_count(0)
	screen.reload()
	assert_bool(badge.visible).is_false()
	assert_str((screen.get_node(NOTIFICATION_BUTTON) as Button).accessibility_name).is_equal("通知")


## 前提: 未取得で開く。期待: Ensure が only_unread: true で 1 回だけ呼ばれ、応答後（badge_updated）に点が付く。
## reload() を繰り返しても通信は増えない（Ensure は _ready の 1 回だけ）。
func test_ensure_called_once_and_badge_set_after_response() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	var api := FakeNotificationRepositories.FakeApi.new()
	api.hold = true
	api.list_result = FetchNotificationListResult.new(null, [], 3)
	var screen := await _show_home_with_notification(memory, api)
	assert_array(api.list_calls).is_equal([true])
	assert_bool(_notification_badge(screen).visible).is_false()
	screen.reload()
	screen.reload()
	assert_array(api.list_calls).is_equal([true])
	api.release()
	await get_tree().process_frame
	assert_bool(_notification_badge(screen).visible).is_true()
	assert_array(api.list_calls).is_equal([true])


## 前提: Ensure の通信中にホームが作り直された（古いホームは解放）。期待: 応答後、新しいホームに点が付く
## （新しいホームの Ensure は通信中で何もしないが、badge_updated を購読している）。
func test_recreated_home_gets_badge_from_pending_ensure() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	var api := FakeNotificationRepositories.FakeApi.new()
	api.hold = true
	api.list_result = FetchNotificationListResult.new(null, [], 1)
	var ensure := EnsureNotificationBadgeUseCase.new(api, memory)
	var first := await _show_home_with_shared(memory, ensure)
	first.get_parent().remove_child(first)
	first.free()
	var second := await _show_home_with_shared(memory, ensure)
	assert_array(api.list_calls).is_equal([true])
	api.release()
	await get_tree().process_frame
	assert_bool(_notification_badge(second).visible).is_true()


func _show_home_with_shared(
	memory: LocalNotificationUnreadRepository, ensure: EnsureNotificationBadgeUseCase
) -> HomePresenter:
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		null,
		null,
		HasUnreadNotificationUseCase.new(memory),
		ensure
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


## 前提: ホームを開いている間にトーストの受信（EventBus.notification_received）。メモリが先に更新された場合は点が付く。
## 期待: 受信で点を付け直す（購読の順に依存しない: メモリを更新してから emit する形）。
## ホームを離れたあと（_exit_tree）は購読が切れ、点も購読も残らない。
func test_notification_received_refreshes_badge_and_exit_disconnects() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	memory.set_has_fetched(true)
	memory.set_unread_count(0)
	var api := FakeNotificationRepositories.FakeApi.new()
	var screen := await _show_home_with_notification(memory, api)
	assert_bool(_notification_badge(screen).visible).is_false()
	memory.set_unread_count(1)
	EventBus.notification_received.emit("friend_apply_received")
	assert_bool(_notification_badge(screen).visible).is_true()
	var count := EventBus.notification_received.get_connections().size()
	screen.get_parent().remove_child(screen)
	assert_int(EventBus.notification_received.get_connections().size()).is_equal(count - 1)
	screen.free()
