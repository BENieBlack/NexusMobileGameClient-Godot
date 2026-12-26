## app/modules/*_module.gd（コンテキストごとの組み立て。client_design.md 2-4）の単体テスト。
##
## 確かめること: 共有の依存（ModuleShared）を渡すと各モジュールが build でき、取得メソッドが非 null を返すこと。
## 組み立ての配線の回帰は app_context_test.gd と e2e が守る（ここは取得メソッドの取りこぼしと、
## AppContext の公開メソッドが残っていることだけ）。
extends GdUnitTestSuite

const WORK_DIR := "user://test_app_modules/"
const APP_CONTEXT_PATH := "res://app/app_context.gd"

# AppContext の取得メソッド（presenter・debug・tests が呼ぶ窓口。委譲を取りこぼすと落ちる）
const APP_CONTEXT_METHODS := [
	"api_client",
	"change_locale_use_case",
	"get_background_moon_use_case",
	"check_master_data_use_case",
	"mst_unit_repository",
	"mst_equipment_repository",
	"mst_gacha_repository",
	"mst_player_level_repository",
	"mst_config_repository",
	"mst_item_repository",
	"authenticate_use_case",
	"clear_auth_session_use_case",
	"get_access_token_use_case",
	"apply_login_data_use_case",
	"get_player_id_use_case",
	"get_home_summary_use_case",
	"get_stamina_display_use_case",
	"apply_updated_resources_use_case",
	"login_use_case",
	"get_login_bonuses_use_case",
	"get_login_bonus_displays_use_case",
	"prepare_login_bonus_master_use_case",
	"fetch_login_bonus_calendars_use_case",
	"receive_vip_login_bonus_use_case",
	"get_login_bonus_screen_use_case",
	"fetch_mail_list_use_case",
	"open_mail_use_case",
	"receive_mail_use_case",
	"receive_all_mail_use_case",
	"lock_mail_use_case",
	"mail_content_view_builder",
	"apply_login_information_use_case",
	"fetch_information_list_use_case",
	"get_information_list_use_case",
	"has_unread_information_use_case",
	"fetch_information_body_use_case",
	"mark_information_read_use_case",
	"fetch_notification_list_use_case",
	"read_notification_use_case",
	"read_all_notifications_use_case",
	"has_unread_notification_use_case",
	"ensure_notification_badge_use_case",
	"start_realtime_use_case",
	"fetch_pending_agreements_use_case",
	"consent_agreement_use_case",
	"fetch_agreement_document_use_case",
	"debug_auth_token_repository",
	"debug_clock",
	"debug_moon_override",
	"debug_notification_unread_repository",
	"debug_information_read_repository",
	"debug_player_state",
]

var _host: Node
var _shared: ModuleShared
var _core: CoreModule
## test_settings_module_builds_and_resolves_locale が TranslationServer のロケールを変えるので退避する
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_remove_dir(WORK_DIR)
	_host = auto_free(Node.new())
	add_child(_host)
	_shared = ModuleShared.new()
	_shared.parent = _host
	_shared.root = WORK_DIR
	_shared.auth_token_repository = LocalAuthTokenRepository.new(WORK_DIR)
	_shared.master_database = MasterDatabase.new()
	_shared.master_storage = LocalMasterStorageRepository.new(
		_shared.master_database, WORK_DIR + "master/", WORK_DIR + "master_state.json"
	)
	_core = CoreModule.new()
	_core.build(_shared)
	_shared.clock = _core.clock()
	_shared.api_client = auto_free(ApiClient.new())
	_host.add_child(_shared.api_client)
	_shared.api_client.configure(_shared.auth_token_repository, _shared.master_storage)


func after_test() -> void:
	_shared.master_database.close_all()
	_remove_dir(WORK_DIR)
	TranslationServer.set_locale(_saved_locale)


## 前提: 共有の依存（root）だけ。期待: settings が ChangeLocaleUseCase を持ち、ビルド時点で
## TranslationServer のロケールが ja/en のどちらかに確定している（ResolveInitialLocaleUseCase の適用）。
func test_settings_module_builds_and_resolves_locale() -> void:
	var module := SettingsModule.new()
	module.build(_shared)
	assert_object(module.change_locale_use_case()).is_not_null()
	assert_bool(TranslationServer.get_locale() in ["ja", "en"]).is_true()


## 前提: 共有の依存だけ。期待: core が時計・月の上書き・背景の月の UseCase を持つ。
func test_core_module_builds() -> void:
	var module := _core
	assert_object(module.clock()).is_not_null()
	assert_object(module.moon_override()).is_not_null()
	assert_object(module.get_background_moon_use_case()).is_not_null()


## 前提: core まで。期待: master_data・auth・player・information・gacha が組み立ち、取得メソッドが非 null。
func test_independent_modules_build() -> void:
	_build_through_information()
	var master_data := _shared.master_data
	assert_object(master_data.check_master_data_use_case()).is_not_null()
	assert_object(master_data.mst_unit_repository()).is_not_null()
	assert_object(master_data.mst_equipment_repository()).is_not_null()
	assert_object(master_data.mst_gacha_repository()).is_not_null()
	assert_object(master_data.mst_player_level_repository()).is_not_null()
	assert_object(master_data.mst_config_repository()).is_not_null()
	assert_object(master_data.mst_item_repository()).is_not_null()
	assert_object(master_data.mst_login_bonus_repository()).is_not_null()
	assert_object(master_data.mst_vip_login_bonus_repository()).is_not_null()
	var auth := _shared.auth
	assert_object(auth.authenticate_use_case()).is_not_null()
	assert_object(auth.clear_auth_session_use_case()).is_not_null()
	assert_object(auth.get_access_token_use_case()).is_not_null()
	assert_object(auth.debug_auth_token_repository()).is_same(_shared.auth_token_repository)
	var player := _shared.player
	assert_object(player.apply_login_data_use_case()).is_not_null()
	assert_object(player.get_player_id_use_case()).is_not_null()
	assert_object(player.get_home_summary_use_case()).is_not_null()
	assert_object(player.get_stamina_display_use_case()).is_not_null()
	assert_object(player.apply_updated_resources_use_case()).is_not_null()
	assert_object(player.debug_player_state()).is_not_null()
	var information := _shared.information
	assert_object(information.apply_login_information_use_case()).is_not_null()
	assert_object(information.fetch_information_list_use_case()).is_not_null()
	assert_object(information.get_information_list_use_case()).is_not_null()
	assert_object(information.has_unread_information_use_case()).is_not_null()
	assert_object(information.fetch_information_body_use_case()).is_not_null()
	assert_object(information.mark_information_read_use_case()).is_not_null()
	assert_object(information.debug_information_read_repository()).is_not_null()
	assert_object(player.get_owned_amount_use_case()).is_not_null()
	assert_object(master_data.mst_gacha_detail_repository()).is_not_null()
	var gacha := _shared.gacha
	assert_object(gacha.apply_login_gacha_use_case()).is_not_null()
	assert_object(gacha.draw_gacha_use_case()).is_not_null()
	assert_object(gacha.get_gacha_list_use_case()).is_not_null()
	assert_object(gacha.get_gacha_detail_use_case()).is_not_null()


## 前提: information・gacha まで作ってある。期待: login・mailbox・agreement が組み立ち、取得メソッドが非 null。
func test_dependent_modules_build() -> void:
	_build_through_information()
	var login := LoginModule.new()
	login.build(_shared)
	assert_object(login.login_use_case()).is_not_null()
	assert_object(login.get_login_bonuses_use_case()).is_not_null()
	assert_object(login.get_login_bonus_displays_use_case()).is_not_null()
	assert_object(login.prepare_login_bonus_master_use_case()).is_not_null()
	assert_object(login.fetch_login_bonus_calendars_use_case()).is_not_null()
	assert_object(login.receive_vip_login_bonus_use_case()).is_not_null()
	assert_object(login.get_login_bonus_screen_use_case()).is_not_null()
	var mailbox := MailboxModule.new()
	mailbox.build(_shared)
	assert_object(mailbox.fetch_mail_list_use_case()).is_not_null()
	assert_object(mailbox.open_mail_use_case()).is_not_null()
	assert_object(mailbox.receive_mail_use_case()).is_not_null()
	assert_object(mailbox.receive_all_mail_use_case()).is_not_null()
	assert_object(mailbox.lock_mail_use_case()).is_not_null()
	assert_object(mailbox.mail_content_view_builder()).is_not_null()
	var agreement := AgreementModule.new()
	agreement.build(_shared)
	assert_object(agreement.fetch_pending_agreements_use_case()).is_not_null()
	assert_object(agreement.consent_agreement_use_case()).is_not_null()
	assert_object(agreement.fetch_agreement_document_use_case()).is_not_null()


## 前提: information まで作ってある。期待: notification が組み立ち、ReverbClient が親（共有の parent）の子になる。
## セッション破棄で未読が空になり、通知の受信で未読が立つ。
func test_notification_module_builds_and_reacts() -> void:
	_build_through_information()
	var notification := NotificationModule.new()
	notification.build(_shared)
	assert_object(notification.fetch_notification_list_use_case()).is_not_null()
	assert_object(notification.read_notification_use_case()).is_not_null()
	assert_object(notification.read_all_notifications_use_case()).is_not_null()
	assert_object(notification.has_unread_notification_use_case()).is_not_null()
	assert_object(notification.ensure_notification_badge_use_case()).is_not_null()
	assert_object(notification.start_realtime_use_case()).is_not_null()
	assert_object(notification.reverb_client().get_parent()).is_same(_host)

	assert_bool(notification.has_unread_notification_use_case().handle()).is_false()
	notification.mark_received()
	assert_bool(notification.has_unread_notification_use_case().handle()).is_true()
	notification.clear_session()
	assert_bool(notification.has_unread_notification_use_case().handle()).is_false()


## 前提: AppContext を組み立てる（storage_root はテスト用）。期待: 公開メソッドが残り、すべて非 null を返す。
func test_app_context_keeps_public_api() -> void:
	var context: Node = auto_free(load(APP_CONTEXT_PATH).new())
	context.storage_root = WORK_DIR
	add_child(context)
	for method_name: String in APP_CONTEXT_METHODS:
		assert_bool(context.has_method(method_name)).override_failure_message(method_name).is_true()
		assert_object(context.call(method_name)).override_failure_message(method_name).is_not_null()


func _build_through_information() -> void:
	_shared.master_data = MasterDataModule.new()
	_shared.master_data.build(_shared)
	_shared.auth = AuthModule.new()
	_shared.auth.build(_shared)
	_shared.player = PlayerModule.new()
	_shared.player.build(_shared)
	_shared.information = InformationModule.new()
	_shared.information.build(_shared)
	_shared.gacha = GachaModule.new()
	_shared.gacha.build(_shared)


func _remove_dir(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for file_name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(file_name))
	for dir_name in DirAccess.get_directories_at(absolute):
		_remove_dir(path + dir_name + "/")
	DirAccess.remove_absolute(absolute)
