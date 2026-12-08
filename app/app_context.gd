# gdlint: disable=max-public-methods
## 依存の組み立て（合成ルート。architecture.md 3 節 app、client_design.md 2-1）。
##
## 目的: ApiClient と各モジュール（app/modules/。コンテキストごとの組み立て）を生成して結ぶ唯一の場所。
##       presenter（第 3 段）は
##       オートロード名 AppContext の取得メソッド（login_use_case() など）で UseCase だけを受け取る。
##       また、ApiClient の 2 つのシグナルを EventBus へ中継し、EventBus の受け手を登録する。
## 注意:
##   - 取得メソッドは各モジュールの取得メソッドへの 1 行の委譲（presenter の呼び出しは変えない。説明は各モジュール側）
##   - 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの。合成ルートは UseCase の取得メソッドが増えるのが本来の姿
##   - オートロード用のスクリプトなので class_name を付けない（付けるとオートロード名と衝突する。依存チェック L1）。
##     project.godot の [autoload] に 2 番目（EventBus の次）で登録している。テストは
##     load("res://app/app_context.gd").new() で別の Node として生成し、add_child する
##     （storage_root を差し替えて実機の user:// に触れない）。
##   - _ready では他のオートロードを呼ばない。EventBus は購読の登録（connect）と、ApiClient のシグナルを
##     EventBus のシグナルへつなぐことだけ。通信・遷移・Toast は呼ばない（起動順序に依存しないため）
## 組み立ての流れ（_ready）:
##   1. 保存の窓口を作る（トークン = LocalAuthTokenRepository、マスター = LocalMasterStorageRepository）
##   2. ApiClient を 1 つ作って add_child し、configure(トークンの供給元, マスターハッシュの供給元) する
##      （マスターの保存実装は MasterHashProvider を兼ねるので、同じ 1 つを渡す = 状態の持ち主は 1 つ）
##   3. モジュールを順に作る（core → master_data → auth → player → information → login → mailbox →
##      notification → agreement。
##      後のモジュールは先のモジュールの公開 UseCase・Repository を shared 経由で使う）
##   4. ApiClient・ReverbClient のシグナルを EventBus へ中継し、EventBus の受け手を登録する（下記）
## 受け手（architecture.md 5 節 8）:
##   - EventBus.session_expired        → auth（トークン）・player（所持データ）・login（ログインボーナス）・
##                                        information（メモリの一覧）・notification（メモリの未読の状態）を空にする。
##                                        端末の既読（ファイル）は消さない。
##                                        master_data は受けない（マスターは端末のもので、アカウントに依存しない）
##   - EventBus.master_update_required → master_data が CheckMasterDataUseCase を裏で呼ぶ（待たない。
##                                        実行中の重複は UseCase が 1 本にまとめる）
##   - EventBus.notification_received  → notification が MarkNotificationReceivedUseCase を呼ぶ（未読あり）
## 中継（ReverbClient → EventBus。設計 2-3）:
##   - ReverbClient.notification_arrived       → EventBus.toast_requested → notification_received の順
##                                                （個人宛。トーストを出してから未読を立てる）
##   - ReverbClient.guild_notification_arrived → EventBus.toast_requested だけ（ギルド宛は未読にしない）
##   - ReverbClient.resumed                    → 最新のアクセストークンを渡し、未読の点の確認（再開用）を await せず呼ぶ
##                                                （画面復帰での再開。設計 5-5。トークンが保存先に無ければ渡さない）
##   ReverbClient は ApiClient と同じく子 Node。接続は StartRealtimeUseCase（タイトルの完了時）が始め、
##   切断は session_expired の受け手（_on_session_expired）が行う。_ready では接続も切断もしない
## テスト: storage_root を add_child の前に差し替えると、保存先（トークン・device_id・マスター）を
##   実機の user:// から外せる。
extends Node

## 保存先のルート。既定は実機の user://。add_child の前に差し替えられる（テスト・検証用）
var storage_root: String = "user://"

var _shared: ModuleShared
var _api_client: ApiClient
var _core_module: CoreModule
var _master_data_module: MasterDataModule
var _auth_module: AuthModule
var _player_module: PlayerModule
var _information_module: InformationModule
var _login_module: LoginModule
var _mailbox_module: MailboxModule
var _notification_module: NotificationModule
var _agreement_module: AgreementModule


func _ready() -> void:
	_build()
	_register_event_bus()


func _exit_tree() -> void:
	# EventBus はオートロードで長生きするので、受け手の登録を外す（解放済みの自分を呼ばせない）
	if EventBus.session_expired.is_connected(_on_session_expired):
		EventBus.session_expired.disconnect(_on_session_expired)
	if EventBus.master_update_required.is_connected(_on_master_update_required):
		EventBus.master_update_required.disconnect(_on_master_update_required)
	if EventBus.notification_received.is_connected(_on_notification_received):
		EventBus.notification_received.disconnect(_on_notification_received)
	# SQLite の接続を閉じる（開いたままにしない）
	if _shared != null and _shared.master_database != null:
		_shared.master_database.close_all()


# --- 取得メソッド（presenter が UseCase を受け取る窓口。各モジュールへの委譲） ---


func api_client() -> ApiClient:
	return _api_client


func get_background_moon_use_case() -> GetBackgroundMoonUseCase:
	return _core_module.get_background_moon_use_case()


func check_master_data_use_case() -> CheckMasterDataUseCase:
	return _master_data_module.check_master_data_use_case()


func mst_unit_repository() -> MstUnitRepository:
	return _master_data_module.mst_unit_repository()


func mst_equipment_repository() -> MstEquipmentRepository:
	return _master_data_module.mst_equipment_repository()


func mst_gacha_repository() -> MstGachaRepository:
	return _master_data_module.mst_gacha_repository()


func mst_player_level_repository() -> MstPlayerLevelRepository:
	return _master_data_module.mst_player_level_repository()


func mst_config_repository() -> MstConfigRepository:
	return _master_data_module.mst_config_repository()


func mst_item_repository() -> MstItemRepository:
	return _master_data_module.mst_item_repository()


func authenticate_use_case() -> AuthenticateUseCase:
	return _auth_module.authenticate_use_case()


func clear_auth_session_use_case() -> ClearAuthSessionUseCase:
	return _auth_module.clear_auth_session_use_case()


func get_access_token_use_case() -> GetAccessTokenUseCase:
	return _auth_module.get_access_token_use_case()


func apply_login_data_use_case() -> ApplyLoginDataUseCase:
	return _player_module.apply_login_data_use_case()


func get_player_id_use_case() -> GetPlayerIdUseCase:
	return _player_module.get_player_id_use_case()


func get_home_summary_use_case() -> GetHomeSummaryUseCase:
	return _player_module.get_home_summary_use_case()


func get_stamina_display_use_case() -> GetStaminaDisplayUseCase:
	return _player_module.get_stamina_display_use_case()


func apply_updated_resources_use_case() -> ApplyUpdatedResourcesUseCase:
	return _player_module.apply_updated_resources_use_case()


func login_use_case() -> LoginUseCase:
	return _login_module.login_use_case()


func get_login_bonuses_use_case() -> GetLoginBonusesUseCase:
	return _login_module.get_login_bonuses_use_case()


func get_login_bonus_displays_use_case() -> GetLoginBonusDisplaysUseCase:
	return _login_module.get_login_bonus_displays_use_case()


func prepare_login_bonus_master_use_case() -> PrepareLoginBonusMasterUseCase:
	return _login_module.prepare_login_bonus_master_use_case()


func fetch_login_bonus_calendars_use_case() -> FetchLoginBonusCalendarsUseCase:
	return _login_module.fetch_login_bonus_calendars_use_case()


func receive_vip_login_bonus_use_case() -> ReceiveVipLoginBonusUseCase:
	return _login_module.receive_vip_login_bonus_use_case()


func get_login_bonus_screen_use_case() -> GetLoginBonusScreenUseCase:
	return _login_module.get_login_bonus_screen_use_case()


func fetch_mail_list_use_case() -> FetchMailListUseCase:
	return _mailbox_module.fetch_mail_list_use_case()


func open_mail_use_case() -> OpenMailUseCase:
	return _mailbox_module.open_mail_use_case()


func receive_mail_use_case() -> ReceiveMailUseCase:
	return _mailbox_module.receive_mail_use_case()


func receive_all_mail_use_case() -> ReceiveAllMailUseCase:
	return _mailbox_module.receive_all_mail_use_case()


func lock_mail_use_case() -> LockMailUseCase:
	return _mailbox_module.lock_mail_use_case()


func mail_content_view_builder() -> MailContentViewBuilder:
	return _mailbox_module.mail_content_view_builder()


func apply_login_information_use_case() -> ApplyLoginInformationUseCase:
	return _information_module.apply_login_information_use_case()


func fetch_information_list_use_case() -> FetchInformationListUseCase:
	return _information_module.fetch_information_list_use_case()


func get_information_list_use_case() -> GetInformationListUseCase:
	return _information_module.get_information_list_use_case()


func has_unread_information_use_case() -> HasUnreadInformationUseCase:
	return _information_module.has_unread_information_use_case()


func fetch_information_body_use_case() -> FetchInformationBodyUseCase:
	return _information_module.fetch_information_body_use_case()


func mark_information_read_use_case() -> MarkInformationReadUseCase:
	return _information_module.mark_information_read_use_case()


func fetch_notification_list_use_case() -> FetchNotificationListUseCase:
	return _notification_module.fetch_notification_list_use_case()


func read_notification_use_case() -> ReadNotificationUseCase:
	return _notification_module.read_notification_use_case()


func read_all_notifications_use_case() -> ReadAllNotificationsUseCase:
	return _notification_module.read_all_notifications_use_case()


func has_unread_notification_use_case() -> HasUnreadNotificationUseCase:
	return _notification_module.has_unread_notification_use_case()


func ensure_notification_badge_use_case() -> EnsureNotificationBadgeUseCase:
	return _notification_module.ensure_notification_badge_use_case()


func start_realtime_use_case() -> StartRealtimeUseCase:
	return _notification_module.start_realtime_use_case()


func fetch_pending_agreements_use_case() -> FetchPendingAgreementsUseCase:
	return _agreement_module.fetch_pending_agreements_use_case()


func consent_agreement_use_case() -> ConsentAgreementUseCase:
	return _agreement_module.consent_agreement_use_case()


func fetch_agreement_document_use_case() -> FetchAgreementDocumentUseCase:
	return _agreement_module.fetch_agreement_document_use_case()


# --- デバッグ・e2e 用（製品の画面は使わない。debug/ と tests/ だけが呼ぶ） ---


func debug_auth_token_repository() -> LocalAuthTokenRepository:
	return _auth_module.debug_auth_token_repository()


func debug_clock() -> SystemClock:
	return _core_module.clock()


func debug_moon_override() -> MoonOverride:
	return _core_module.moon_override()


func debug_notification_unread_repository() -> NotificationUnreadRepository:
	return _notification_module.debug_notification_unread_repository()


func debug_information_read_repository() -> InformationReadRepository:
	return _information_module.debug_information_read_repository()


func debug_player_state() -> PlayerState:
	return _player_module.debug_player_state()


# --- 組み立て ---


## 共有の依存を作り、モジュールを順に作る。_ready から 1 回だけ呼ぶ。
## 順序は依存の向き（モジュールの並びは上の組み立ての流れ 3 のとおり）。
func _build() -> void:
	var shared := ModuleShared.new()
	_shared = shared
	shared.parent = self
	shared.root = storage_root if storage_root.ends_with("/") else storage_root + "/"

	# --- 1. 保存の窓口 ---
	shared.auth_token_repository = LocalAuthTokenRepository.new(shared.root)
	shared.master_database = MasterDatabase.new()
	shared.master_storage = LocalMasterStorageRepository.new(
		shared.master_database, shared.root + "master/", shared.root + "master_state.json"
	)
	# 保存済みの更新 DB（無ければ同梱 DB）を開く。開けなくても起動は続ける（マスターを使う画面だけ空になる）
	if not shared.master_storage.initialize():
		push_warning("マスターデータの DB を開けませんでした")

	# 時計・背景の月（core。他のモジュールが時計を使う）
	_core_module = CoreModule.new()
	_core_module.build(shared)
	shared.clock = _core_module.clock()

	# --- 2. ApiClient ---
	_api_client = ApiClient.new()
	add_child(_api_client)
	_api_client.configure(shared.auth_token_repository, shared.master_storage)
	shared.api_client = _api_client

	# --- 3. モジュール（依存の向きの順。後のモジュールは先のモジュールの公開 UseCase を使う） ---
	_master_data_module = MasterDataModule.new()
	_master_data_module.build(shared)
	shared.master_data = _master_data_module
	_auth_module = AuthModule.new()
	_auth_module.build(shared)
	shared.auth = _auth_module
	_player_module = PlayerModule.new()
	_player_module.build(shared)
	shared.player = _player_module
	# information は login が公開 UseCase を呼ぶので、login より前に作る
	_information_module = InformationModule.new()
	_information_module.build(shared)
	shared.information = _information_module
	_login_module = LoginModule.new()
	_login_module.build(shared)
	_mailbox_module = MailboxModule.new()
	_mailbox_module.build(shared)
	_notification_module = NotificationModule.new()
	_notification_module.build(shared)
	_agreement_module = AgreementModule.new()
	_agreement_module.build(shared)


## ApiClient・ReverbClient のシグナルを EventBus へ中継し、EventBus の受け手を登録する。
## 中継する理由: data 層（ApiClient・ReverbClient）はオートロード名を参照できない（依存チェック A1）ので、
## 自分のシグナルを出すだけにし、EventBus に載せ替えるのはここ（app）の役目。
func _register_event_bus() -> void:
	var reverb_client := _notification_module.reverb_client()
	_api_client.session_expired.connect(EventBus.session_expired.emit)
	_api_client.master_update_required.connect(EventBus.master_update_required.emit)
	EventBus.session_expired.connect(_on_session_expired)
	EventBus.master_update_required.connect(_on_master_update_required)
	EventBus.notification_received.connect(_on_notification_received)
	reverb_client.notification_arrived.connect(_on_notification_arrived)
	reverb_client.guild_notification_arrived.connect(EventBus.toast_requested.emit)
	reverb_client.resumed.connect(_on_reverb_resumed)


## セッションが無効になった。トークン・所持データ・ログインボーナス・お知らせの一覧・通知の未読（メモリ）を空にし、
## 通知の購読を止める。端末の既読（ファイル）は消さない（お知らせは全員共通で、既読は端末の持ち物）。
## master_hash と deploy_id（master_data の持ち物）は消さない。
func _on_session_expired() -> void:
	_auth_module.clear_session()
	_player_module.clear_session()
	_login_module.clear_session()
	_information_module.clear_session()
	_notification_module.clear_session()


## 個人宛の通知が届いた。トーストを出してから、未読ありの通知（notification_received）を出す
## （トースト → 未読の順。ギルド宛は toast_requested だけで、ここを通らない）。
func _on_notification_arrived(title: String, body: String, type: String) -> void:
	EventBus.toast_requested.emit(title, body, type)
	EventBus.notification_received.emit(type)


## Reverb が画面復帰で再開を始めた。最新のアクセストークンを渡してから（接続後の認証より前に同期で届く）、
## 未読の点を確認する（await しない。失敗は UseCase が黙って捨てる）。トークンが無い（session_expired 後）ときは渡さない
func _on_reverb_resumed() -> void:
	var access_token := get_access_token_use_case().handle()
	if access_token != "":
		_notification_module.update_realtime_access_token(access_token)
	ensure_notification_badge_use_case().refresh_after_resume()


## トーストで個人宛の通知を受けた。メモリの未読を「あり」にする（ホームの点は HomePresenter が付け直す）。
func _on_notification_received(_type: String) -> void:
	_notification_module.mark_received()


## サーバーのマスターが更新された。master_data の同期を裏で 1 本だけ走らせる（待たない）。
## 実行中の重複は CheckMasterDataUseCase が IN_PROGRESS で断り、終了後に 1 回だけ再実行する。
func _on_master_update_required() -> void:
	_master_data_module.check_master_data_use_case().handle()
