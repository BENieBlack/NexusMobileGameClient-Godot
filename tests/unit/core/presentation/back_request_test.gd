## 戻る操作の共有の状態（core/presentation/back_request.gd）。
## 開始されていない戻る操作には記録しない（テストや、戻る操作の外の処理に影響しないため）。
extends GdUnitTestSuite


func after_test() -> void:
	BackRequest.end(self)


func test_consume_is_ignored_outside_a_back_request() -> void:
	BackRequest.consume(self)
	assert_bool(BackRequest.is_consumed(self)).is_false()


func test_consume_is_seen_until_end() -> void:
	BackRequest.begin(self)
	assert_bool(BackRequest.is_consumed(self)).is_false()
	BackRequest.consume(self)
	assert_bool(BackRequest.is_consumed(self)).is_true()
	assert_bool(BackRequest.end(self)).is_true()
	assert_bool(BackRequest.is_consumed(self)).is_false()


func test_end_without_consume_reports_unhandled() -> void:
	BackRequest.begin(self)
	assert_bool(BackRequest.end(self)).is_false()
