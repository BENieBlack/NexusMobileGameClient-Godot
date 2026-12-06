## 通知をすべて既読にする UseCase（POST /notification/read_all。冪等キーは presenter が持つ。4-1・4-2）。
##
## 流れ（handle）: 世代を控える → NotificationRepository.read_all → 失敗なら error を返しメモリは触らない →
##   成功で、世代が同じかつ unread_count が読めたときだけ、メモリを応答の値で置き換える。
class_name ReadAllNotificationsUseCase
extends RefCounted

var _api: NotificationRepository
var _unread: NotificationUnreadRepository


func _init(api: NotificationRepository, unread: NotificationUnreadRepository) -> void:
	_api = api
	_unread = unread


func handle(idempotency_key: String) -> ReadAllNotificationsResult:
	var generation := _unread.generation()
	var result := await _api.read_all(idempotency_key)
	if not result.ok:
		return result
	if generation == _unread.generation() and result.unread_count >= 0:
		_unread.set_unread_count(result.unread_count)
		_unread.set_has_fetched(true)
		_unread.set_received_hint(false)
	return result
