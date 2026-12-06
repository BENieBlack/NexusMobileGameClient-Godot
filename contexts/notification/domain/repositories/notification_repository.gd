## 通知 API 3 本の契約（architecture.md 7 節）。
##
## 実装: contexts/notification/data/repositories/notification_api_http_repository.gd。
## 注意: ファイル名を notification_repository.gd（クラス名 NotificationRepository）にしたのは、依存チェックが
##   *_api_repository.gd を data 層にしか置けないため（設計 md の 3-2 に反映済み。mailbox と同じ付け方）。
## 冪等キー: list は付けない（付けると 2xx の応答が 24 時間保存され、古い一覧・古い unread_count が返る）。
##   read・read_all は付ける。
## 失敗は例外にせず、結果の error（AppError）で返す。
class_name NotificationRepository
extends RefCounted


## POST /notification/list。only_unread が真なら本文は {"only_unread": true}、偽なら {}。
func list(_only_unread: bool) -> FetchNotificationListResult:
	push_error("未実装: NotificationRepository.list")
	return null


## POST /notification/read。
func read(_trx_notification_id: int, _idempotency_key: String) -> ReadNotificationResult:
	push_error("未実装: NotificationRepository.read")
	return null


## POST /notification/read_all。
func read_all(_idempotency_key: String) -> ReadAllNotificationsResult:
	push_error("未実装: NotificationRepository.read_all")
	return null
