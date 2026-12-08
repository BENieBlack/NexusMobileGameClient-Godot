## EnsureNotificationBadgeUseCase.refresh_after_resume（画面復帰の再開での未読の点の確認）のテスト
## （client_design.md 5-5 (ii)・8-1）。偽の API・本物のメモリ保持。
## handle() の既存の振る舞いは notification_use_cases_test.gd。
extends GdUnitTestSuite

var _api: FakeNotificationRepositories.FakeApi
var _memory: LocalNotificationUnreadRepository
var _use_case: EnsureNotificationBadgeUseCase
var _updated: Array[int] = [0]


func before_test() -> void:
	_api = FakeNotificationRepositories.FakeApi.new()
	_memory = LocalNotificationUnreadRepository.new()
	_use_case = EnsureNotificationBadgeUseCase.new(_api, _memory)
	_updated = [0]
	_use_case.badge_updated.connect(func() -> void: _updated[0] += 1)


func _failure() -> AppError:
	return AppError.new(AppError.Kind.NETWORK, "x")


## 前提: has_fetched が真（ホームで取得済み）。操作: 再開用メソッド。
## 期待: only_unread: true で 1 回だけ通信し、メモリを応答の値にして badge_updated を出す。
func test_refresh_fetches_even_when_already_fetched() -> void:
	_memory.set_unread_count(0)
	_memory.set_has_fetched(true)
	_api.list_result = FetchNotificationListResult.new(null, [], 4)
	await _use_case.refresh_after_resume()
	assert_array(_api.list_calls).is_equal([true])
	assert_int(_memory.unread_count()).is_equal(4)
	assert_bool(_memory.has_fetched()).is_true()
	assert_bool(_memory.is_fetching()).is_false()
	assert_int(_updated[0]).is_equal(1)


## 前提: 取得前（has_fetched が偽）。期待: 成功したら has_fetched も立つ。
func test_refresh_sets_has_fetched_when_not_fetched() -> void:
	_api.list_result = FetchNotificationListResult.new(null, [], 2)
	await _use_case.refresh_after_resume()
	assert_bool(_memory.has_fetched()).is_true()
	assert_int(_memory.unread_count()).is_equal(2)


## 前提: 通信中（Ensure・前の再開）。操作: 再開用メソッドを重ねて呼ぶ。期待: 通信は 1 本。
func test_refresh_does_not_send_while_fetching() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 2)
	_use_case.refresh_after_resume()
	_use_case.refresh_after_resume()
	_use_case.handle()
	assert_array(_api.list_calls).is_equal([true])
	_api.release()
	await get_tree().process_frame
	assert_int(_memory.unread_count()).is_equal(2)
	assert_int(_updated[0]).is_equal(1)


## 前提: 失敗（通信失敗・409 の競合）。期待: どちらも黙って捨てる（点も has_fetched も変えず、
## badge_updated も出さない。繰り返さない）。
func test_refresh_failure_is_silent() -> void:
	_memory.set_unread_count(3)
	_memory.set_has_fetched(true)
	for kind: AppError.Kind in [AppError.Kind.NETWORK, AppError.Kind.CONFLICT]:
		_api.list_result = FetchNotificationListResult.new(AppError.new(kind, "x"))
		await _use_case.refresh_after_resume()
		assert_int(_memory.unread_count()).is_equal(3)
		assert_bool(_memory.is_fetching()).is_false()
	assert_array(_api.list_calls).is_equal([true, true])
	assert_int(_updated[0]).is_equal(0)


## 前提: 応答の unread_count が分からない（-1）。期待: メモリを更新せず、badge_updated も出さない。
func test_refresh_unknown_unread_count_does_not_update() -> void:
	_memory.set_unread_count(3)
	_memory.set_has_fetched(true)
	_api.list_result = FetchNotificationListResult.new(null, [], -1)
	await _use_case.refresh_after_resume()
	assert_int(_memory.unread_count()).is_equal(3)
	assert_int(_updated[0]).is_equal(0)


## 前提: 通信中に clear()（再開中の stop()・セッション切れ）。期待: 応答を捨てる（書かず、badge_updated も出さない）。
func test_refresh_discards_after_clear() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 4)
	_use_case.refresh_after_resume()
	_memory.clear()
	_api.release()
	await get_tree().process_frame
	assert_int(_memory.unread_count()).is_equal(-1)
	assert_bool(_memory.has_fetched()).is_false()
	assert_int(_updated[0]).is_equal(0)


## 前提: 通信中にトーストを受けた（受信の印）。応答は 0。期待: max(応答, 1) で点が残り、印が下りる。
func test_refresh_keeps_one_when_received_hint_is_set() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 0)
	_use_case.refresh_after_resume()
	MarkNotificationReceivedUseCase.new(_memory).handle()
	_api.release()
	await get_tree().process_frame
	assert_int(_memory.unread_count()).is_equal(1)
	assert_bool(_memory.received_hint()).is_false()


## 前提: 再開の通信中に画面で既読にした（メモリ 0）。そのあと再開の古い応答（3）が着く。
## 期待: メモリは応答の値（3）になる（点が戻りうるが許容した挙動。設計 5-5 (ii)）。
func test_refresh_stale_response_overwrites_memory() -> void:
	_api.hold = true
	_api.list_result = FetchNotificationListResult.new(null, [], 3)
	_memory.set_has_fetched(true)
	_use_case.refresh_after_resume()
	_memory.set_unread_count(0)
	_api.release()
	await get_tree().process_frame
	assert_int(_memory.unread_count()).is_equal(3)
	assert_int(_updated[0]).is_equal(1)


## 前提: has_fetched が真。操作: handle()。期待: 従来どおり通信しない（再開用メソッドの追加で変わらない）。
func test_handle_still_skips_when_fetched() -> void:
	_memory.set_has_fetched(true)
	await _use_case.handle()
	assert_array(_api.list_calls).is_empty()
