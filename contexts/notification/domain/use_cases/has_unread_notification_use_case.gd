## 未読の通知があるか（ホームの点が呼ぶ公開 UseCase。通信しない。数は返さない。client_design.md 5-1）。
##
## メモリの unread_count が 1 以上なら true。-1（分からない）・0 は false。
class_name HasUnreadNotificationUseCase
extends RefCounted

var _unread: NotificationUnreadRepository


func _init(unread: NotificationUnreadRepository) -> void:
	_unread = unread


func handle() -> bool:
	return _unread.unread_count() >= 1
