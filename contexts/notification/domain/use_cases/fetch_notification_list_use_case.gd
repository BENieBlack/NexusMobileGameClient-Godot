## 通知の一覧を取る UseCase（POST /notification/list。画面用。client_design.md 4-1・4-2）。
##
## 流れ（handle）:
##   1. 通信の開始時に世代（generation）を控える
##   2. NotificationRepository.list(false)（本文 {}・冪等キーなし）
##   3. 失敗なら error をそのまま返し、メモリは触らない
##   4. 成功で、世代が同じ（セッション切れで clear() されていない）かつ unread_count が読めたときだけ、
##      メモリの未読数を応答の値で置き換え、has_fetched を立て、受信の印を下ろす
##      （画面の応答は正しい全体の数なので、受信の印より優先する。5-2 R2）
class_name FetchNotificationListUseCase
extends RefCounted

var _api: NotificationRepository
var _unread: NotificationUnreadRepository


func _init(api: NotificationRepository, unread: NotificationUnreadRepository) -> void:
	_api = api
	_unread = unread


func handle() -> FetchNotificationListResult:
	var generation := _unread.generation()
	var result := await _api.list(false)
	if not result.ok:
		return result
	if generation == _unread.generation() and result.unread_count >= 0:
		_unread.set_unread_count(result.unread_count)
		_unread.set_has_fetched(true)
		_unread.set_received_hint(false)
	return result
