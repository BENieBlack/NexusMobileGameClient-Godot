## 通知 API 3 本の呼び出し（NotificationRepository の実装。client_design.md 4-1）。
##
## 流れ（すべて POST・認証必須。Authorization・401 の refresh は ApiClient が行う）:
##   list      /notification/list      本文は {}、only_unread が真のときだけ {"only_unread": true}。冪等キーなし
##   read      /notification/read      本文 trx_notification_id。冪等キーあり。unread_count だけ使う
##   read_all  /notification/read_all  本文 {}。冪等キーあり。unread_count だけ使う
## list に冪等キーを付けない理由: 付けると 2xx の応答が 24 時間保存され、同じキーの再送に古い一覧・
##   古い unread_count が返るため（ApiClient は options.idempotency_key があるときだけヘッダーを付ける）。
## 失敗は ApiResult.to_app_error() で返す。
class_name NotificationApiHttpRepository
extends NotificationRepository

var _api_client: ApiClient


func _init(api_client: ApiClient) -> void:
	_api_client = api_client


func list(only_unread: bool) -> FetchNotificationListResult:
	var body := {}
	if only_unread:
		body["only_unread"] = true
	var api_result := await _api_client.request("POST", "/notification/list", body)
	if not api_result.ok:
		return FetchNotificationListResult.new(api_result.to_app_error())
	return NotificationListResponse.from_dict(api_result.data).to_domain()


func read(trx_notification_id: int, idempotency_key: String) -> ReadNotificationResult:
	var api_result := await _api_client.request(
		"POST",
		"/notification/read",
		{"trx_notification_id": trx_notification_id},
		{"idempotency_key": idempotency_key}
	)
	if not api_result.ok:
		return ReadNotificationResult.new(api_result.to_app_error())
	return ReadNotificationResult.new(
		null, NotificationListResponse.unread_count_of(api_result.data)
	)


func read_all(idempotency_key: String) -> ReadAllNotificationsResult:
	var api_result := await _api_client.request(
		"POST", "/notification/read_all", {}, {"idempotency_key": idempotency_key}
	)
	if not api_result.ok:
		return ReadAllNotificationsResult.new(api_result.to_app_error())
	return ReadAllNotificationsResult.new(
		null, NotificationListResponse.unread_count_of(api_result.data)
	)
