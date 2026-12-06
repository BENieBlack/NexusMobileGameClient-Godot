## 通知の未読の状態の保持先（NotificationUnreadRepository の実装。メモリのみ）。
##
## 永続化しない。セッション切れ（EventBus.session_expired。AppContext が受け手）で clear() する。
class_name LocalNotificationUnreadRepository
extends NotificationUnreadRepository

var _unread_count: int = -1
var _has_fetched: bool = false
var _is_fetching: bool = false
var _generation: int = 0
var _received_hint: bool = false


func unread_count() -> int:
	return _unread_count


func set_unread_count(value: int) -> void:
	_unread_count = value


func has_fetched() -> bool:
	return _has_fetched


func set_has_fetched(value: bool) -> void:
	_has_fetched = value


func is_fetching() -> bool:
	return _is_fetching


func set_is_fetching(value: bool) -> void:
	_is_fetching = value


func generation() -> int:
	return _generation


func received_hint() -> bool:
	return _received_hint


func set_received_hint(value: bool) -> void:
	_received_hint = value


func clear() -> void:
	_unread_count = -1
	_has_fetched = false
	_is_fetching = false
	_received_hint = false
	_generation += 1
