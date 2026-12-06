## POST /notification/read_all の結果。成功なら unread_count（読めなければ -1）、失敗は error（AppError）。
class_name ReadAllNotificationsResult
extends Result

var unread_count: int = -1


func _init(p_error: AppError = null, p_unread_count: int = -1) -> void:
	super(p_error == null, p_error)
	unread_count = p_unread_count
