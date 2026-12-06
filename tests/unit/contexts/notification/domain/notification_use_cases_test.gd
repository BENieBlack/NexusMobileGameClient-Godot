## 通知の UseCase の単体テスト（偽の API・本物のメモリ保持。client_design.md 5-2・8-1）。
extends GdUnitTestSuite

var _api: FakeNotificationRepositories.FakeApi
var _memory: LocalNotificationUnreadRepository


func before_test() -> void:
	_api = FakeNotificationRepositories.FakeApi.new()
	_memory = LocalNotificationUnreadRepository.new()


func _failure() -> AppError:
	return AppError.new(AppError.Kind.NETWORK, "x")


# --- FetchNotificationListUseCase ---


## 前提: 成功（2 件・未読 5）。期待: only_unread なしで 1 回呼び、メモリの未読数と has_fetched が更新される。
func test_fetch_list_success_updates_memory() -> void:
	_api.list_result = FetchNotificationListResult.new(
		null, FakeNotificationRepositories.items([1, 2]), 5
	)
	_memory.set_received_hint(true)
	var result := await FetchNotificationListUseCase.new(_api, _memory).handle()

	assert_bool(result.ok).is_true()
	assert_array(_api.list_calls).is_equal([false])
	assert_int(_memory.unread_count()).is_equal(5)
	assert_bool(_memory.has_fetched()).is_true()
	assert_bool(_memory.received_hint()).is_false()


## 前提: 失敗。期待: error をそのまま返し、メモリは触らない。
func test_fetch_list_failure_keeps_memory() -> void:
	_api.list_result = FetchNotificationListResult.new(_failure())
	var result := await FetchNotificationListUseCase.new(_api, _memory).handle()

	assert_bool(result.ok).is_false()
	assert_int(_memory.unread_count()).is_equal(-1)
	assert_bool(_memory.has_fetched()).is_false()


## 前提: 成功だが unread_count が分からない（-1）。期待: メモリを更新しない。
func test_fetch_list_unknown_unread_count_keeps_memory() -> void:
	_memory.set_unread_count(3)
	_api.list_result = FetchNotificationListResult.new(null, [], -1)
	var result := await FetchNotificationListUseCase.new(_api, _memory).handle()

	assert_bool(result.ok).is_true()
	assert_int(_memory.unread_count()).is_equal(3)
	assert_bool(_memory.has_fetched()).is_false()


## 前提: 通信中に clear()（セッション切れ）。期待: 古い応答はメモリに入らない。
func test_fetch_list_discards_response_after_clear() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 7)
	var use_case := FetchNotificationListUseCase.new(_api, _memory)
	use_case.handle()
	_memory.clear()
	_api.release()
	await get_tree().process_frame

	assert_int(_memory.unread_count()).is_equal(-1)
	assert_bool(_memory.has_fetched()).is_false()


# --- ReadNotificationUseCase / ReadAllNotificationsUseCase ---


## 前提: 成功（unread 2）。期待: ID とキーを API へ渡し、メモリを応答の値にする。
func test_read_passes_key_and_updates_memory() -> void:
	_api.read_result = ReadNotificationResult.new(null, 2)
	var result := await ReadNotificationUseCase.new(_api, _memory).handle(9, "key-1")

	assert_bool(result.ok).is_true()
	assert_array(_api.read_calls).is_equal([[9, "key-1"]])
	assert_int(_memory.unread_count()).is_equal(2)
	assert_bool(_memory.has_fetched()).is_true()


## 前提: read が失敗・unread が -1・clear 後の応答。期待: いずれもメモリを更新しない。
func test_read_does_not_update_on_failure_unknown_or_old_generation() -> void:
	_memory.set_unread_count(4)
	_api.read_result = ReadNotificationResult.new(_failure())
	var failed := await ReadNotificationUseCase.new(_api, _memory).handle(1, "k")
	assert_bool(failed.ok).is_false()
	assert_int(_memory.unread_count()).is_equal(4)

	_api.read_result = ReadNotificationResult.new(null, -1)
	await ReadNotificationUseCase.new(_api, _memory).handle(1, "k")
	assert_int(_memory.unread_count()).is_equal(4)

	_api.hold = true
	_api.read_result = ReadNotificationResult.new(null, 0)
	ReadNotificationUseCase.new(_api, _memory).handle(1, "k")
	_memory.clear()
	_api.release()
	await get_tree().process_frame
	assert_int(_memory.unread_count()).is_equal(-1)


## 前提: すべて既読の成功・失敗・clear 後。期待: キーを渡し、成功だけメモリが更新される。
func test_read_all() -> void:
	_api.read_all_result = ReadAllNotificationsResult.new(null, 0)
	_memory.set_unread_count(6)
	var result := await ReadAllNotificationsUseCase.new(_api, _memory).handle("key-2")
	assert_bool(result.ok).is_true()
	assert_array(_api.read_all_calls).is_equal(["key-2"])
	assert_int(_memory.unread_count()).is_equal(0)

	_memory.set_unread_count(6)
	_api.read_all_result = ReadAllNotificationsResult.new(_failure())
	await ReadAllNotificationsUseCase.new(_api, _memory).handle("key-3")
	assert_int(_memory.unread_count()).is_equal(6)

	_api.hold = true
	_api.read_all_result = ReadAllNotificationsResult.new(null, 0)
	ReadAllNotificationsUseCase.new(_api, _memory).handle("key-4")
	_memory.clear()
	_api.release()
	await get_tree().process_frame
	assert_int(_memory.unread_count()).is_equal(-1)


# --- HasUnreadNotificationUseCase ---


## 前提: 未読数が -1・0・1・5。期待: 1 以上だけ true（通信しない）。
func test_has_unread() -> void:
	var use_case := HasUnreadNotificationUseCase.new(_memory)
	assert_bool(use_case.handle()).is_false()
	_memory.set_unread_count(0)
	assert_bool(use_case.handle()).is_false()
	_memory.set_unread_count(1)
	assert_bool(use_case.handle()).is_true()
	_memory.set_unread_count(5)
	assert_bool(use_case.handle()).is_true()


# --- MarkNotificationReceivedUseCase ---


## 前提: 未読数 -1・0 → 1、1 以上はそのまま。
func test_mark_received_raises_to_one() -> void:
	var use_case := MarkNotificationReceivedUseCase.new(_memory)
	use_case.handle()
	assert_int(_memory.unread_count()).is_equal(1)
	_memory.set_unread_count(0)
	use_case.handle()
	assert_int(_memory.unread_count()).is_equal(1)
	_memory.set_unread_count(8)
	use_case.handle()
	assert_int(_memory.unread_count()).is_equal(8)


## 前提: has_fetched が偽・通信中・取得済みで通信中でない。期待: 前 2 つは受信の印が立ち、最後は立たない。
func test_mark_received_sets_hint_only_before_fetch_or_while_fetching() -> void:
	var use_case := MarkNotificationReceivedUseCase.new(_memory)
	use_case.handle()
	assert_bool(_memory.received_hint()).is_true()

	_memory.clear()
	_memory.set_has_fetched(true)
	_memory.set_is_fetching(true)
	use_case.handle()
	assert_bool(_memory.received_hint()).is_true()

	_memory.clear()
	_memory.set_has_fetched(true)
	use_case.handle()
	assert_bool(_memory.received_hint()).is_false()


# --- EnsureNotificationBadgeUseCase ---


func _ensure() -> EnsureNotificationBadgeUseCase:
	return EnsureNotificationBadgeUseCase.new(_api, _memory)


## 前提: 取得前。期待: only_unread: true で 1 回呼び、メモリに入れて has_fetched を立て、badge_updated が出る。
func test_ensure_fetches_once_with_only_unread() -> void:
	_api.list_result = FetchNotificationListResult.new(null, [], 3)
	var use_case := _ensure()
	var updated := [0]
	use_case.badge_updated.connect(func() -> void: updated[0] += 1)
	await use_case.handle()

	assert_array(_api.list_calls).is_equal([true])
	assert_int(_memory.unread_count()).is_equal(3)
	assert_bool(_memory.has_fetched()).is_true()
	assert_bool(_memory.is_fetching()).is_false()
	assert_int(updated[0]).is_equal(1)


## 前提: has_fetched が真。期待: 通信しない。
func test_ensure_skips_when_already_fetched() -> void:
	_memory.set_has_fetched(true)
	await _ensure().handle()
	assert_array(_api.list_calls).is_empty()


## 前提: 通信中に 2 回目を呼ぶ。期待: 通信は 1 本。
func test_ensure_does_not_send_twice_while_fetching() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 2)
	var use_case := _ensure()
	use_case.handle()
	use_case.handle()
	assert_array(_api.list_calls).is_equal([true])
	assert_bool(_memory.is_fetching()).is_true()
	_api.release()
	await get_tree().process_frame
	assert_bool(_memory.has_fetched()).is_true()


## 前提: 失敗。期待: is_fetching が戻り、has_fetched は立たず、badge_updated は出ない。再び呼べる。
func test_ensure_failure_allows_retry_and_emits_nothing() -> void:
	_api.list_result = FetchNotificationListResult.new(_failure())
	var use_case := _ensure()
	var updated := [0]
	use_case.badge_updated.connect(func() -> void: updated[0] += 1)
	await use_case.handle()

	assert_bool(_memory.is_fetching()).is_false()
	assert_bool(_memory.has_fetched()).is_false()
	assert_int(updated[0]).is_equal(0)
	await use_case.handle()
	assert_array(_api.list_calls).is_equal([true, true])


## 前提: Ensure の通信中に画面の list が先に成功した（has_fetched が真）。期待: Ensure の古い応答は捨てる。
func test_ensure_discards_when_screen_response_arrived_first() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 9)
	var use_case := _ensure()
	var updated := [0]
	use_case.badge_updated.connect(func() -> void: updated[0] += 1)
	use_case.handle()
	_memory.set_unread_count(1)
	_memory.set_has_fetched(true)
	_api.release()
	await get_tree().process_frame

	assert_int(_memory.unread_count()).is_equal(1)
	assert_bool(_memory.is_fetching()).is_false()
	# 捨てたときも通知する（点を付け直すため）
	assert_int(updated[0]).is_equal(1)


## 前提: 通信中に clear()（セッション切れ）。期待: 古い応答は書かず、badge_updated も出ない。
func test_ensure_discards_after_clear() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 4)
	var use_case := _ensure()
	var updated := [0]
	use_case.badge_updated.connect(func() -> void: updated[0] += 1)
	use_case.handle()
	_memory.clear()
	_api.release()
	await get_tree().process_frame

	assert_int(_memory.unread_count()).is_equal(-1)
	assert_bool(_memory.has_fetched()).is_false()
	assert_int(updated[0]).is_equal(0)
	# clear() が is_fetching も戻すので、次の呼び出しで取り直せる
	assert_bool(_memory.is_fetching()).is_false()


## 前提: 通信中にトーストを受けた（受信の印）。応答は 0。期待: max(応答, 1) で点が残り、印が下りる。
func test_ensure_keeps_one_when_received_hint_is_set() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 0)
	var use_case := _ensure()
	use_case.handle()
	MarkNotificationReceivedUseCase.new(_memory).handle()
	_api.release()
	await get_tree().process_frame

	assert_int(_memory.unread_count()).is_equal(1)
	assert_bool(_memory.received_hint()).is_false()
	assert_bool(_memory.has_fetched()).is_true()


## 前提: 応答の unread_count が分からない（-1）。期待: メモリを更新せず、has_fetched も立てない。
func test_ensure_unknown_unread_count_does_not_update() -> void:
	_api.list_result = FetchNotificationListResult.new(null, [], -1)
	await _ensure().handle()
	assert_int(_memory.unread_count()).is_equal(-1)
	assert_bool(_memory.has_fetched()).is_false()
	assert_bool(_memory.is_fetching()).is_false()


## 前提: clear() の呼び出し。期待: 状態が初期値に戻り、世代が進む。
func test_clear_resets_state_and_bumps_generation() -> void:
	_memory.set_unread_count(3)
	_memory.set_has_fetched(true)
	_memory.set_is_fetching(true)
	_memory.set_received_hint(true)
	var before := _memory.generation()
	_memory.clear()
	assert_int(_memory.unread_count()).is_equal(-1)
	assert_bool(_memory.has_fetched()).is_false()
	assert_bool(_memory.is_fetching()).is_false()
	assert_bool(_memory.received_hint()).is_false()
	assert_int(_memory.generation()).is_equal(before + 1)
