## POST /notification/list の応答の型（腐敗防止層。client_design.md 4-4。項目の正はサーバーの api.md）。
##
## 取り出し（どのキーが欠けても失敗にしない）:
##   notification_list  配列。キー無し・null・配列でない → 空。行ごとの読み方は NotificationItem.parse_list
##   unread_count       数値で 0 以上なら int。キー無し・null・数値でない・負 → -1（「分からない」）
## 読まない項目: payload・read_at（NotificationItem の冒頭参照）
## unread_count の読み方は read・read_all の応答でも同じなので、unread_count_of を共用する。
class_name NotificationListResponse
extends RefCounted

var items: Array[NotificationItem] = []
var unread_count: int = -1


static func from_dict(data: Dictionary) -> NotificationListResponse:
	var response := NotificationListResponse.new()
	response.items = NotificationItem.parse_list(JsonReader.get_array(data, "notification_list"))
	response.unread_count = unread_count_of(data)
	return response


func to_domain() -> FetchNotificationListResult:
	return FetchNotificationListResult.new(null, items, unread_count)


## 応答の unread_count。読めない（無い・null・数値でない・負）ときは -1。
static func unread_count_of(data: Dictionary) -> int:
	var raw: Variant = data.get("unread_count", null)
	if not (raw is int or raw is float):
		return -1
	if raw < 0:
		return -1
	return int(raw)
