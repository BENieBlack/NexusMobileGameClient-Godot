# gdlint: disable=max-public-methods
## 依存の組み立て（合成ルート。architecture.md 3 節 app、client_design.md 2-1）。
##
## 目的: ApiClient と各モジュール（app/modules/。コンテキストごとの組み立て）を生成して結ぶ唯一の場所。
##       presenter（第 3 段）はオートロード名 AppContext の取得メソッド（login_use_case() など）で
##       UseCase だけを受け取る。
##       ApiClient・ReverbClient のシグナルの EventBus への中継と EventBus の受け手は
##       EventBusBridge（app/event_bus_bridge.gd）が持つ。
## 注意:
##   - 取得メソッドは各モジュールの取得メソッドへの 1 行の委譲（presenter の呼び出しは変えない。説明は各モジュール側）
##   - 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの。合成ルートは UseCase の取得メソッドが増えるのが本来の姿
##   - オートロード用のスクリプトなので class_name を付けない（付けるとオートロード名と衝突する。依存チェック L1）。
##     project.godot の [autoload] に 2 番目（EventBus の次）で登録している。テストは
##     load("res://app/app_context.gd").new() で別の Node として生成し、add_child する
##     （storage_root を差し替えて実機の user:// に触れない）。
##   - _ready では他のオートロードを呼ばない。EventBus は購読の登録（connect）と、ApiClient のシグナルを
##     EventBus のシグナルへつなぐことだけ（EventBusBridge）。通信・遷移・Toast は呼ばない（起動順序に依存しないため）
## 組み立ての流れ（_ready）:
##   0. 言語（ロケール）を確定させる（SettingsModule。ApiClient より前。以後の Accept-Language が
##      正しい値になる。client-localization client_design.md 2-5）
##   1. 保存の窓口を作る（トークン = LocalAuthTokenRepository、マスター = LocalMasterStorageRepository）
##   2. ApiClient を 1 つ作って add_child し、configure(トークンの供給元, マスターハッシュの供給元) する
##      （マスターの保存実装は MasterHashProvider を兼ねるので、同じ 1 つを渡す = 状態の持ち主は 1 つ）
##   3. モジュールを順に作る（core → master_data → auth → player → information → gacha → login → mailbox →
##      notification → agreement。
##      後のモジュールは先のモジュールの公開 UseCase・Repository を shared 経由で使う）
##   4. EventBusBridge を作り、中継と受け手を結ぶ
## テスト: storage_root を add_child の前に差し替えると、保存先（トークン・device_id・マスター）を
##   実機の user:// から外せる。
extends Node

## 保存先のルート。既定は実機の user://。add_child の前に差し替えられる（テスト・検証用）
var storage_root: String = "user://"

var _shared: ModuleShared
var _event_bus_bridge: EventBusBridge
var _api_client: ApiClient
var _settings_module: SettingsModule
var _core_module: CoreModule
var _master_data_module: MasterDataModule
var _auth_module: AuthModule
var _player_module: PlayerModule
var _information_module: InformationModule
var _gacha_module: GachaModule
var _login_module: LoginModule
var _mailbox_module: MailboxModule
var _notification_module: NotificationModule
var _agreement_module: AgreementModule


func _ready() -> void:
	_build()
	_event_bus_bridge = EventBusBridge.new(
		_api_client,
		_master_data_module,
		_auth_module,
		_player_module,
		_information_module,
		_gacha_module,
		_login_module,
		_notification_module
	)
	_event_bus_bridge.connect_all()


func _exit_tree() -> void:
	# EventBus はオートロードで長生きするので、受け手の登録を外す（解放済みの自分を呼ばせない）
	if _event_bus_bridge != null:
		_event_bus_bridge.disconnect_all()
	# SQLite の接続を閉じる（開いたままにしない）
	if _shared != null and _shared.master_database != null:
		_shared.master_database.close_all()


# --- 取得メソッド（presenter が UseCase を受け取る窓口。各モジュールへの委譲） ---


func api_client() -> ApiClient:
	return _api_client


func change_locale_use_case() -> ChangeLocaleUseCase:
	return _settings_module.change_locale_use_case()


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


func get_gacha_list_use_case() -> GetGachaListUseCase:
	return _gacha_module.get_gacha_list_use_case()


func get_gacha_detail_use_case() -> GetGachaDetailUseCase:
	return _gacha_module.get_gacha_detail_use_case()


func get_gacha_candidates_use_case() -> GetGachaCandidatesUseCase:
	return _gacha_module.get_gacha_candidates_use_case()


func build_gacha_prize_views_use_case() -> BuildGachaPrizeViewsUseCase:
	return _gacha_module.build_gacha_prize_views_use_case()


func draw_gacha_use_case() -> DrawGachaUseCase:
	return _gacha_module.draw_gacha_use_case()


func remove_gacha_use_case() -> RemoveGachaUseCase:
	return _gacha_module.remove_gacha_use_case()


func get_owned_amount_use_case() -> GetOwnedAmountUseCase:
	return _player_module.get_owned_amount_use_case()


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


# --- デバッグ・e2e 用（製品の画面は使わない。debug/ と qa/ と tests/ だけが呼ぶ） ---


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

	# --- 0. 言語（ロケール）。ApiClient より前に確定させる（client-localization client_design.md 2-5） ---
	_settings_module = SettingsModule.new()
	_settings_module.build(shared)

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
	# gacha も login が公開 UseCase（ApplyLoginGachaUseCase）を呼ぶので、login より前に作る
	_gacha_module = GachaModule.new()
	_gacha_module.build(shared)
	shared.gacha = _gacha_module
	_login_module = LoginModule.new()
	_login_module.build(shared)
	_mailbox_module = MailboxModule.new()
	_mailbox_module.build(shared)
	_notification_module = NotificationModule.new()
	_notification_module.build(shared)
	_agreement_module = AgreementModule.new()
	_agreement_module.build(shared)
