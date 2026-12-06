## トーストで個人宛の通知を受けたとき「未読あり」にする UseCase（AppContext が EventBus の購読から呼ぶ。5-3）。
##
## 流れ（handle）:
##   - unread_count が 0・-1 なら 1 にする（1 以上はそのまま。正確な数は分からないので数え直さない）
##   - has_fetched が偽、または is_fetching が真のときは、受信の印も立てる（Ensure が応答を書き込むとき
##     max(応答, 1) にして下ろす。サーバーが数えたあとに作られた通知で点が消えるのを防ぐ。5-2 R2）
class_name MarkNotificationReceivedUseCase
extends RefCounted

var _unread: NotificationUnreadRepository


func _init(unread: NotificationUnreadRepository) -> void:
	_unread = unread


func handle() -> void:
	if _unread.unread_count() < 1:
		_unread.set_unread_count(1)
	if not _unread.has_fetched() or _unread.is_fetching():
		_unread.set_received_hint(true)
