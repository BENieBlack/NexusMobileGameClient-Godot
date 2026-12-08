## 通知の UseCase のテスト用の偽物（API）。呼び出しを記録し、応答を止められる。
class_name FakeNotificationRepositories
extends RefCounted


## NotificationItem を手早く作る。
static func item(id: int, is_read: bool = false) -> NotificationItem:
	return NotificationItem.new(
		id, "friend_apply_received", "t%d" % id, "b%d" % id, is_read, "2026-12-05 21:30:00"
	)


static func items(ids: Array, is_read: bool = false) -> Array[NotificationItem]:
	var out: Array[NotificationItem] = []
	for id: int in ids:
		out.append(item(id, is_read))
	return out


## 偽の通知 API。応答を決められ、hold が真の間は応答を返さずに待つ（release で再開）。
## 呼び出しは list_calls（only_unread の値）・read_calls（[id, key]）・read_all_calls（key）に積む。
class FakeApi:
	extends NotificationRepository
	signal released
	var hold: bool = false
	var list_result: FetchNotificationListResult = FetchNotificationListResult.new(null, [], 0)
	var read_result: ReadNotificationResult = ReadNotificationResult.new(null, 0)
	var read_all_result: ReadAllNotificationsResult = ReadAllNotificationsResult.new(null, 0)
	var list_calls: Array[bool] = []
	var read_calls: Array = []
	var read_all_calls: Array[String] = []

	func release() -> void:
		hold = false
		released.emit()

	func list(only_unread: bool) -> FetchNotificationListResult:
		list_calls.append(only_unread)
		var result := list_result
		if hold:
			await released
		return result

	func read(trx_notification_id: int, idempotency_key: String) -> ReadNotificationResult:
		read_calls.append([trx_notification_id, idempotency_key])
		var result := read_result
		if hold:
			await released
		return result

	func read_all(idempotency_key: String) -> ReadAllNotificationsResult:
		read_all_calls.append(idempotency_key)
		var result := read_all_result
		if hold:
			await released
		return result


## 偽のリアルタイム通知（Reverb）。start・stop の呼び出しを記録する（通信はしない）。
class FakeRealtime:
	extends NotificationRealtimeRepository
	var starts: Array = []
	var stops: int = 0
	var tokens: Array[String] = []

	func start(user_id: String, access_token: String) -> void:
		starts.append([user_id, access_token])

	func stop() -> void:
		stops += 1

	func update_access_token(access_token: String) -> void:
		tokens.append(access_token)
