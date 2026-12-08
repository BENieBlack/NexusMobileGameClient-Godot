## リアルタイム通知の購読（NotificationRealtimeRepository の実装。client-architecture 設計 2-3）。
##
## 流れ: start / stop を ReverbClient（WebSocket の接続・認証・再接続）へ渡す。接続先（ReverbEndpoint）は
##   AppContext が ApiConfig から作って、組み立て時に渡す（旧は AppContext → presenter → Toast と渡していた）。
## 失敗: 接続の失敗は ReverbClient が再接続を試みるだけで、呼び出し側には返さない（画面の進行に影響しない）。
class_name NotificationRealtimeApiRepository
extends NotificationRealtimeRepository

var _client: ReverbClient
var _endpoint: ReverbEndpoint


func _init(client: ReverbClient, endpoint: ReverbEndpoint) -> void:
	_client = client
	_endpoint = endpoint


func start(user_id: String, access_token: String) -> void:
	_client.start(user_id, access_token, _endpoint)


func stop() -> void:
	_client.stop()


func update_access_token(access_token: String) -> void:
	_client.set_access_token(access_token)
