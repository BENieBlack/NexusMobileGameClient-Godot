## notification の組み立て（通知の一覧・未読・リアルタイム通知。client_design.md 2-4）。
##
## 注意:
##   - ファイルは使わない。未読の状態はメモリだけ。他コンテキストの UseCase は、リアルタイムの
##     StartRealtimeUseCase が player・auth の公開 UseCase（ID・トークン）を使うだけ
##   - ReverbClient（WebSocket）は ApiClient と同じく AppContext の子 Node
##     （build の中で shared.parent に add_child する）。
##     接続はここでは始めない（StartRealtimeUseCase がタイトルの完了時に始める）
class_name NotificationModule
extends RefCounted

var _notification_unread_repository: NotificationUnreadRepository
var _fetch_notification_list_use_case: FetchNotificationListUseCase
var _read_notification_use_case: ReadNotificationUseCase
var _read_all_notifications_use_case: ReadAllNotificationsUseCase
var _has_unread_notification_use_case: HasUnreadNotificationUseCase
var _ensure_notification_badge_use_case: EnsureNotificationBadgeUseCase
var _mark_notification_received_use_case: MarkNotificationReceivedUseCase
var _reverb_client: ReverbClient
var _notification_realtime_repository: NotificationRealtimeRepository
var _start_realtime_use_case: StartRealtimeUseCase


func build(shared: ModuleShared) -> void:
	var notification_api := NotificationApiRepository.new(shared.api_client)
	_notification_unread_repository = LocalNotificationUnreadRepository.new()
	_fetch_notification_list_use_case = FetchNotificationListUseCase.new(
		notification_api, _notification_unread_repository
	)
	_read_notification_use_case = ReadNotificationUseCase.new(
		notification_api, _notification_unread_repository
	)
	_read_all_notifications_use_case = ReadAllNotificationsUseCase.new(
		notification_api, _notification_unread_repository
	)
	_has_unread_notification_use_case = HasUnreadNotificationUseCase.new(
		_notification_unread_repository
	)
	_ensure_notification_badge_use_case = EnsureNotificationBadgeUseCase.new(
		notification_api, _notification_unread_repository
	)
	_mark_notification_received_use_case = MarkNotificationReceivedUseCase.new(
		_notification_unread_repository
	)
	_reverb_client = ReverbClient.new()
	shared.parent.add_child(_reverb_client)
	_notification_realtime_repository = NotificationRealtimeApiRepository.new(
		_reverb_client, ApiConfig.reverb_endpoint()
	)
	_start_realtime_use_case = StartRealtimeUseCase.new(
		_notification_realtime_repository,
		shared.player.get_player_id_use_case(),
		shared.auth.get_access_token_use_case()
	)


## セッションが無効になった。未読の状態（メモリ）を空にし、無効なトークンで再接続を繰り返さないよう購読を止める。
func clear_session() -> void:
	_notification_unread_repository.clear()
	_notification_realtime_repository.stop()


## 画面復帰の再開の前に、Reverb のチャンネル認証へ最新のアクセストークンを渡す。
func update_realtime_access_token(access_token: String) -> void:
	_notification_realtime_repository.update_access_token(access_token)


## 個人宛の通知を受けた。メモリの未読を「あり」にする。
func mark_received() -> void:
	_mark_notification_received_use_case.handle()


## ReverbClient（AppContext が、そのシグナルを EventBus へ中継するために受け取る）。
func reverb_client() -> ReverbClient:
	return _reverb_client


## POST /notification/list で通知の一覧を取る（画面用。冪等キーなし）。
func fetch_notification_list_use_case() -> FetchNotificationListUseCase:
	return _fetch_notification_list_use_case


## 通知を 1 件既読にする（冪等キーは presenter が渡す）。
func read_notification_use_case() -> ReadNotificationUseCase:
	return _read_notification_use_case


## 通知をすべて既読にする（冪等キーは presenter が渡す）。
func read_all_notifications_use_case() -> ReadAllNotificationsUseCase:
	return _read_all_notifications_use_case


## 未読の通知があるか（ホームの点。通信しない）。
func has_unread_notification_use_case() -> HasUnreadNotificationUseCase:
	return _has_unread_notification_use_case


## ホームを最初に開いたとき、未読の点のために未読数を 1 回だけ取る（badge_updated シグナルを持つ）。
func ensure_notification_badge_use_case() -> EnsureNotificationBadgeUseCase:
	return _ensure_notification_badge_use_case


## リアルタイム通知（Reverb）の購読を始める（タイトルの完了時に 1 回。接続先は組み立て時に ApiConfig から渡してある）。
func start_realtime_use_case() -> StartRealtimeUseCase:
	return _start_realtime_use_case


## 通知の未読の状態（メモリ）の窓口。e2e ドライバーが is_fetching を読む（製品の画面は使わない）。
func debug_notification_unread_repository() -> NotificationUnreadRepository:
	return _notification_unread_repository
