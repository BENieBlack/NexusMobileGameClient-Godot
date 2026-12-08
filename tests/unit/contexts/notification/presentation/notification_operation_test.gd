## NotificationOperation（既読の操作の保持と再送のキー。client_design.md 4-2）の単体テスト。
## UseCase を呼ばない範囲（begin・prepare_retry・clear）だけを見る。
extends GdUnitTestSuite


func _operation() -> NotificationOperation:
	return NotificationOperation.new(null, null)


## 期待: begin で保持し、kind・id・key が取れる。clear で保持がなくなる。
func test_begin_and_clear() -> void:
	var op := _operation()
	assert_bool(op.has_pending()).is_false()
	op.begin(NotificationOperation.OP_READ, 5)
	assert_bool(op.has_pending()).is_true()
	assert_str(op.kind()).is_equal(NotificationOperation.OP_READ)
	assert_int(op.id()).is_equal(5)
	assert_str(op.key()).is_not_empty()
	op.clear()
	assert_bool(op.has_pending()).is_false()


## 期待: 再利用できる失敗（通信・タイムアウトなど）なら同じキー。
func test_retry_keeps_key_when_reusable() -> void:
	var op := _operation()
	op.begin(NotificationOperation.OP_READ_ALL, 0)
	var key := op.key()
	op.prepare_retry(AppError.Kind.NETWORK)
	assert_str(op.key()).is_equal(key)


## 期待: 再利用できない失敗（業務エラー）なら新しいキー。
func test_retry_renews_key_when_not_reusable() -> void:
	var op := _operation()
	op.begin(NotificationOperation.OP_READ_ALL, 0)
	var key := op.key()
	op.prepare_retry(AppError.Kind.BUSINESS)
	assert_str(op.key()).is_not_equal(key)
