## EventBus の中継と受け手（architecture.md 5 節 8、client_design.md 2-3）。AppContext が組み立ての最後に作る。
##
## 目的: ApiClient・ReverbClient のシグナルを EventBus へ載せ替え、EventBus の受け手を登録する。
##       data 層（ApiClient・ReverbClient）はオートロード名を参照できない（依存チェック A1）ので、
##       自分のシグナルを出すだけにし、EventBus に載せ替えるのはここ（app）の役目。
## 受け手:
##   - EventBus.session_expired        → auth（トークン）・player（所持データ）・login（ログインボーナス）・
##                                        information（メモリの一覧）・gacha（メモリの保持）・
##                                        notification（メモリの未読の状態と購読）を空にする。
##                                        端末の既読（ファイル）は消さない。
##                                        master_data は受けない（マスターは端末のもので、アカウントに依存しない）
##   - EventBus.master_update_required → master_data が CheckMasterDataUseCase を裏で呼ぶ（待たない。
##                                        実行中の重複は UseCase が 1 本にまとめる）
##   - EventBus.notification_received  → notification が MarkNotificationReceivedUseCase を呼ぶ（未読あり）
## 中継（ReverbClient → EventBus）:
##   - ReverbClient.notification_arrived       → EventBus.toast_requested → notification_received の順
##                                                （個人宛。トーストを出してから未読を立てる）
##   - ReverbClient.guild_notification_arrived → EventBus.toast_requested だけ（ギルド宛は未読にしない）
##   - ReverbClient.resumed                    → 最新のアクセストークンを渡し、未読の点の確認（再開用）を await せず呼ぶ
##                                                （画面復帰での再開。設計 5-5。トークンが保存先に無ければ渡さない）
## 注意:
##   - connect_all は AppContext._ready から 1 回だけ呼ぶ。接続も切断も（Reverb の）ここでは始めない
##     （接続は StartRealtimeUseCase、切断は session_expired の受け手が notification の clear_session 経由で行う）
##   - EventBus はオートロードで長生きするので、AppContext が _exit_tree で disconnect_all を呼ぶ
class_name EventBusBridge
extends RefCounted

var _api_client: ApiClient
var _master_data_module: MasterDataModule
var _auth_module: AuthModule
var _player_module: PlayerModule
var _information_module: InformationModule
var _gacha_module: GachaModule
var _login_module: LoginModule
var _notification_module: NotificationModule


func _init(
	api_client: ApiClient,
	master_data_module: MasterDataModule,
	auth_module: AuthModule,
	player_module: PlayerModule,
	information_module: InformationModule,
	gacha_module: GachaModule,
	login_module: LoginModule,
	notification_module: NotificationModule
) -> void:
	_api_client = api_client
	_master_data_module = master_data_module
	_auth_module = auth_module
	_player_module = player_module
	_information_module = information_module
	_gacha_module = gacha_module
	_login_module = login_module
	_notification_module = notification_module


## 中継を結び、EventBus の受け手を登録する。
func connect_all() -> void:
	var reverb_client := _notification_module.reverb_client()
	_api_client.session_expired.connect(EventBus.session_expired.emit)
	_api_client.master_update_required.connect(EventBus.master_update_required.emit)
	EventBus.session_expired.connect(_on_session_expired)
	EventBus.master_update_required.connect(_on_master_update_required)
	EventBus.notification_received.connect(_on_notification_received)
	reverb_client.notification_arrived.connect(_on_notification_arrived)
	reverb_client.guild_notification_arrived.connect(EventBus.toast_requested.emit)
	reverb_client.resumed.connect(_on_reverb_resumed)


## EventBus の受け手の登録を外す（解放済みの自分を呼ばせない）。
func disconnect_all() -> void:
	if EventBus.session_expired.is_connected(_on_session_expired):
		EventBus.session_expired.disconnect(_on_session_expired)
	if EventBus.master_update_required.is_connected(_on_master_update_required):
		EventBus.master_update_required.disconnect(_on_master_update_required)
	if EventBus.notification_received.is_connected(_on_notification_received):
		EventBus.notification_received.disconnect(_on_notification_received)


## セッションが無効になった。トークン・所持データ・ログインボーナス・お知らせの一覧・ガチャの保持・通知の未読（メモリ）を空にし、
## 通知の購読を止める。端末の既読（ファイル）は消さない（お知らせは全員共通で、既読は端末の持ち物）。
## master_hash と deploy_id（master_data の持ち物）は消さない。
func _on_session_expired() -> void:
	_auth_module.clear_session()
	_player_module.clear_session()
	_login_module.clear_session()
	_information_module.clear_session()
	_gacha_module.clear_session()
	_notification_module.clear_session()


## 個人宛の通知が届いた。トーストを出してから、未読ありの通知（notification_received）を出す
## （トースト → 未読の順。ギルド宛は toast_requested だけで、ここを通らない）。
func _on_notification_arrived(title: String, body: String, type: String) -> void:
	EventBus.toast_requested.emit(title, body, type)
	EventBus.notification_received.emit(type)


## Reverb が画面復帰で再開を始めた。最新のアクセストークンを渡してから（接続後の認証より前に同期で届く）、
## 未読の点を確認する（await しない。失敗は UseCase が黙って捨てる）。トークンが無い（session_expired 後）ときは渡さない
func _on_reverb_resumed() -> void:
	var access_token := _auth_module.get_access_token_use_case().handle()
	if access_token != "":
		_notification_module.update_realtime_access_token(access_token)
	_notification_module.ensure_notification_badge_use_case().refresh_after_resume()


## トーストで個人宛の通知を受けた。メモリの未読を「あり」にする（ホームの点は HomePresenter が付け直す）。
func _on_notification_received(_type: String) -> void:
	_notification_module.mark_received()


## サーバーのマスターが更新された。master_data の同期を裏で 1 本だけ走らせる（待たない）。
## 実行中の重複は CheckMasterDataUseCase が IN_PROGRESS で断り、終了後に 1 回だけ再実行する。
func _on_master_update_required() -> void:
	_master_data_module.check_master_data_use_case().handle()
