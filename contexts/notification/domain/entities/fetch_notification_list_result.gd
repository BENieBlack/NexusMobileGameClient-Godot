## POST /notification/list の結果。成功なら items（サーバーの順のまま）と unread_count、失敗は error（AppError）。
##
## unread_count: 全体の未読数。サーバーの応答が読めないとき -1（「分からない」。メモリも画面も更新しない）。
class_name FetchNotificationListResult
extends Result

var items: Array[NotificationItem] = []
var unread_count: int = -1


func _init(
	p_error: AppError = null, p_items: Array[NotificationItem] = [], p_unread_count: int = -1
) -> void:
	super(p_error == null, p_error)
	items = p_items
	unread_count = p_unread_count
