## AppContext（合成ルート）の単体テスト（client_design.md 2-1、architecture.md 5 節 8）。
##
## AppContext は class_name を持たない（オートロード用）ので、load したスクリプトを Node として生成する。
## 保存先（storage_root）はテスト専用ディレクトリに向け、実機の user:// のトークン・マスターを使わない。
## 確かめること: 依存が組み立つこと、ApiClient のシグナルが EventBus に中継されること、
## session_expired の受け手が auth / player / login を空にし master_data の状態は残すこと、
## master_update_required で同期が裏で呼ばれること。
extends GdUnitTestSuite

const WORK_DIR := "user://test_app_context/"
const APP_CONTEXT_PATH := "res://app/app_context.gd"

var _context: Node


func before_test() -> void:
	_remove_dir(WORK_DIR)
	_context = _new_context()


func after_test() -> void:
	_remove_dir(WORK_DIR)


func _new_context() -> Node:
	var context: Node = auto_free(load(APP_CONTEXT_PATH).new())
	context.storage_root = WORK_DIR
	add_child(context)
	return context


## 前提: AppContext を add_child（_ready が走る）。操作: 取得メソッドを呼ぶ。
## 期待: ApiClient が子として 1 つ作られ、全 UseCase と mst の Repository が取得できる。
func test_builds_dependencies() -> void:
	assert_object(_context.api_client()).is_not_null()
	assert_object(_context.api_client().get_parent()).is_same(_context)
	assert_object(_context.check_master_data_use_case()).is_not_null()
	assert_object(_context.authenticate_use_case()).is_not_null()
	assert_object(_context.clear_auth_session_use_case()).is_not_null()
	assert_object(_context.apply_login_data_use_case()).is_not_null()
	assert_object(_context.login_use_case()).is_not_null()
	assert_object(_context.fetch_mail_list_use_case()).is_not_null()
	assert_object(_context.open_mail_use_case()).is_not_null()
	assert_object(_context.receive_mail_use_case()).is_not_null()
	assert_object(_context.receive_all_mail_use_case()).is_not_null()
	assert_object(_context.lock_mail_use_case()).is_not_null()
	assert_object(_context.fetch_pending_agreements_use_case()).is_not_null()
	assert_object(_context.consent_agreement_use_case()).is_not_null()
	assert_object(_context.fetch_agreement_document_use_case()).is_not_null()
	assert_object(_context.get_access_token_use_case()).is_not_null()
	assert_object(_context.get_player_id_use_case()).is_not_null()
	assert_object(_context.start_realtime_use_case()).is_not_null()
	assert_object(_context.get_login_bonuses_use_case()).is_not_null()
	assert_object(_context.prepare_login_bonus_master_use_case()).is_not_null()
	assert_object(_context.fetch_login_bonus_calendars_use_case()).is_not_null()
	assert_object(_context.receive_vip_login_bonus_use_case()).is_not_null()
	assert_object(_context.get_login_bonus_screen_use_case()).is_not_null()
	assert_object(_context.apply_login_information_use_case()).is_not_null()
	assert_object(_context.fetch_information_list_use_case()).is_not_null()
	assert_object(_context.get_information_list_use_case()).is_not_null()
	assert_object(_context.has_unread_information_use_case()).is_not_null()
	assert_object(_context.fetch_information_body_use_case()).is_not_null()
	assert_object(_context.mark_information_read_use_case()).is_not_null()
	assert_object(_context.fetch_notification_list_use_case()).is_not_null()
	assert_object(_context.read_notification_use_case()).is_not_null()
	assert_object(_context.read_all_notifications_use_case()).is_not_null()
	assert_object(_context.has_unread_notification_use_case()).is_not_null()
	assert_object(_context.ensure_notification_badge_use_case()).is_not_null()
	assert_object(_context.debug_notification_unread_repository()).is_not_null()
	assert_object(_context.apply_updated_resources_use_case()).is_not_null()
	assert_object(_context.mst_unit_repository()).is_not_null()
	assert_object(_context.mst_equipment_repository()).is_not_null()
	assert_object(_context.mst_gacha_repository()).is_not_null()


## 前提: ApiClient のトークン供給元に、保存済みのトークンがある（再起動の再現）。
## 期待: 同じ保存先で作り直した AppContext が、そのトークンで認証付きリクエストを組み立てられる
## （トークンの持ち主が LocalAuthTokenRepository 1 つで、ApiClient に渡っている）。
func test_token_store_is_shared_with_api_client() -> void:
	_context.debug_auth_token_repository().save_tokens("acc", "ref")
	var restarted := _new_context()
	assert_str(restarted.debug_auth_token_repository().access_token()).is_equal("acc")
	# ApiClient が参照する供給元は、AppContext の持つ Repository と同じ（_build が同じ 1 つを configure に渡す）
	assert_object(restarted.api_client()._auth_provider).is_same(
		restarted.debug_auth_token_repository()
	)
	assert_object(restarted.api_client()._master_hash_provider).is_same(
		restarted._shared.master_storage
	)


## 前提: ApiClient が session_expired を出す。期待: EventBus.session_expired に中継される
## （core/data はオートロード名を参照できないので、app が載せ替える）。
func test_relays_session_expired_to_event_bus() -> void:
	var received := [0]
	var callback := func() -> void: received[0] += 1
	EventBus.session_expired.connect(callback)
	_context.api_client().session_expired.emit()
	EventBus.session_expired.disconnect(callback)
	assert_int(received[0]).is_equal(1)


## 前提: トークン・プレイヤー・ログインボーナスを持ち、device_id も作成済み。
## 操作: ApiClient が session_expired を出す。
## 期待: トークン・所持データ・ログインボーナスが全部空になる。device_id は残る
## （別の端末として sign_up され、同じ利用者に戻れなくなるのを防ぐ）。
func test_session_expired_clears_auth_player_and_login_bonus() -> void:
	_context.debug_auth_token_repository().save_tokens("acc", "ref")
	var device_id: String = _context.debug_auth_token_repository().device_id()
	_context.apply_login_data_use_case().handle(
		PlayerFixtures.snapshot(
			{"sys_player": {"my_id": "abc"}, "trx_item_list": [{"mst_item_id": "x"}]}
		)
	)
	var bonuses: Array[LoginBonus] = [LoginBonus.new("u", "gold", "gold", 1)]
	_context._login_module._login_bonus_repository.replace(bonuses)
	assert_array(_context.get_login_bonuses_use_case().handle()).has_size(1)

	_context.api_client().session_expired.emit()

	assert_str(_context.debug_auth_token_repository().access_token()).is_empty()
	assert_str(_context.debug_auth_token_repository().refresh_token()).is_empty()
	assert_bool(_context.debug_player_state().is_empty()).is_true()
	assert_array(_context.get_login_bonuses_use_case().handle()).is_empty()
	assert_str(_context.debug_auth_token_repository().device_id()).is_equal(device_id)
	# 保存側も空（再起動しても未ログイン）
	assert_str(_new_context().debug_auth_token_repository().refresh_token()).is_empty()


## 前提: お知らせの一覧（メモリ）を持ち、端末の既読もある。操作: session_expired。
## 期待: メモリの一覧は空になるが、端末の既読は残る（再起動後も。お知らせは全員共通で既読は端末の持ち物）。
func test_session_expired_clears_information_list_but_keeps_read() -> void:
	var items: Array[SysInformation] = [SysInformation.new(1)]
	_context.apply_login_information_use_case().handle(items)
	_context.mark_information_read_use_case().handle(1)
	assert_bool(_context.has_unread_information_use_case().handle()).is_false()
	assert_int(_context.get_information_list_use_case().handle().size()).is_equal(1)

	_context.api_client().session_expired.emit()

	assert_array(_context.get_information_list_use_case().handle()).is_empty()
	assert_bool(_new_context().debug_information_read_repository().is_read(1)).is_true()


## 前提: ガチャの保持（trx_gacha_list・daily_reset_at。メモリ）を持つ。操作: session_expired（ApiClient から）。
## 期待: 保持が空になる（別のプレイヤーの状態を残さない。EventBusBridge が GachaModule.clear_session を呼ぶ）。
func test_session_expired_clears_gacha_state() -> void:
	var rows: Array[TrxGacha] = [TrxGacha.new("a", 1, 2)]
	_context._gacha_module.apply_login_gacha_use_case().handle(rows, "2026-01-01T00:00:00Z")
	var state: GachaStateRepository = _context._gacha_module._state_repository
	assert_int(state.list().size()).is_equal(1)

	_context.api_client().session_expired.emit()

	assert_array(state.list()).is_empty()
	assert_str(state.daily_reset_at()).is_empty()


## 前提: 通知の未読の状態（未読数・取得済み）を持つ。操作: session_expired。
## 期待: メモリの未読の状態が空になり（未読数 -1・has_fetched が偽）、世代が進む。
func test_session_expired_clears_notification_memory() -> void:
	var memory: NotificationUnreadRepository = _context.debug_notification_unread_repository()
	memory.set_unread_count(3)
	memory.set_has_fetched(true)
	var generation: int = memory.generation()

	_context.api_client().session_expired.emit()

	assert_int(memory.unread_count()).is_equal(-1)
	assert_bool(memory.has_fetched()).is_false()
	assert_bool(_context.has_unread_notification_use_case().handle()).is_false()
	assert_int(memory.generation()).is_equal(generation + 1)


## 前提: 未読数が 0（-1）。操作: EventBus.notification_received（トーストの受信）。
## 期待: AppContext の受け手が MarkNotificationReceivedUseCase を呼び、点が付く（未読数 1）。
func test_notification_received_marks_unread() -> void:
	assert_bool(_context.has_unread_notification_use_case().handle()).is_false()

	EventBus.notification_received.emit("friend_apply_received")

	assert_bool(_context.has_unread_notification_use_case().handle()).is_true()
	assert_int(_context.debug_notification_unread_repository().unread_count()).is_equal(1)


## 前提: ReverbClient が個人宛の通知（notification_arrived）を出す。
## 期待: EventBus に toast_requested → notification_received の順で出る（トーストを出してから未読を立てる。
## 旧 Toast の show_toast → notification_received と同じ順序）。AppContext の受け手で点も付く。
func test_relays_personal_notification_in_toast_then_received_order() -> void:
	var order: Array[String] = []
	var on_toast := func(title: String, body: String, type: String) -> void:
		order.append("toast:%s/%s/%s" % [title, body, type])
	var on_received := func(type: String) -> void: order.append("received:" + type)
	EventBus.toast_requested.connect(on_toast)
	EventBus.notification_received.connect(on_received)

	_context._notification_module.reverb_client().notification_arrived.emit(
		"t", "b", "friend_apply_received"
	)

	EventBus.toast_requested.disconnect(on_toast)
	EventBus.notification_received.disconnect(on_received)
	assert_array(order).is_equal(
		["toast:t/b/friend_apply_received", "received:friend_apply_received"]
	)
	assert_bool(_context.has_unread_notification_use_case().handle()).is_true()


## 前提: ReverbClient がギルド全員宛の通知（guild_notification_arrived）を出す。
## 期待: toast_requested だけが出る。notification_received は出ず、未読にもならない。
func test_relays_guild_notification_to_toast_only() -> void:
	var toasts: Array[String] = []
	var received: Array[String] = []
	var on_toast := func(title: String, _body: String, _type: String) -> void: toasts.append(title)
	var on_received := func(type: String) -> void: received.append(type)
	EventBus.toast_requested.connect(on_toast)
	EventBus.notification_received.connect(on_received)

	_context._notification_module.reverb_client().guild_notification_arrived.emit(
		"g", "b", "guild_level_up"
	)

	EventBus.toast_requested.disconnect(on_toast)
	EventBus.notification_received.disconnect(on_received)
	assert_array(toasts).is_equal(["g"])
	assert_array(received).is_empty()
	assert_bool(_context.has_unread_notification_use_case().handle()).is_false()


## 前提: ReverbClient は子 Node で、AppContext の _ready では接続も切断もしていない。
## 操作: session_expired（ApiClient から）。期待: 通知の購読を止める（stop。保持した ID・トークンを空にし、
## 再接続しない）。無効なトークンで再接続を繰り返さない。
func test_session_expired_stops_realtime() -> void:
	assert_object(_context._notification_module.reverb_client().get_parent()).is_same(_context)
	assert_object(_context.api_client().get_parent()).is_same(_context)
	assert_object(_context._notification_module.reverb_client()._ws).is_null()
	assert_bool(_context._notification_module.reverb_client()._reconnect.waiting).is_false()
	_context._notification_module.reverb_client()._user_id = "p1"
	_context._notification_module.reverb_client()._access_token = "tok"

	_context.api_client().session_expired.emit()

	assert_str(_context._notification_module.reverb_client()._user_id).is_empty()
	assert_str(_context._notification_module.reverb_client()._access_token).is_empty()
	assert_int(_context._notification_module.reverb_client()._reconnect.halt_reason).is_equal(
		ReverbReconnect.HaltReason.STOPPED
	)


## 前提: マスターの deploy_id を持つ端末（保存の状態を直接書く）。操作: session_expired。
## 期待: master_data の状態は消えない（マスターは端末のもので、アカウントに依存しない）。
func test_session_expired_keeps_master_state() -> void:
	var state := {"deploy_id": 9, "master_hash": "mh", "table_hashes": {}}
	var file := FileAccess.open(WORK_DIR + "master_state.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(state))
	file.close()
	var restarted := _new_context()
	assert_int(restarted._shared.master_storage.deploy_id()).is_equal(9)

	restarted.api_client().session_expired.emit()

	assert_int(restarted._shared.master_storage.deploy_id()).is_equal(9)
	assert_str(restarted._shared.master_storage.master_hash()).is_equal("mh")


## 前提: master_data の同期 UseCase を、呼ばれた回数を数える物に差し替える。
## 操作: ApiClient が master_update_required を出す。
## 期待: EventBus に中継され、master_data の受け手が同期を 1 回呼ぶ。session_expired では呼ばれない。
func test_master_update_required_triggers_sync_in_background() -> void:
	var spy := SpyCheckMasterData.new()
	_context._master_data_module._check_master_data_use_case = spy

	_context.api_client().session_expired.emit()
	assert_int(spy.calls).is_equal(0)

	_context.api_client().master_update_required.emit()
	assert_int(spy.calls).is_equal(1)


## 前提: AppContext を解放する。操作: 解放後に EventBus へ emit。
## 期待: エラーにならない（EventBus はオートロードで長生きするので、受け手の登録を外してある）。
func test_event_bus_has_no_dangling_receivers_after_free() -> void:
	var context := _new_context()
	context.free()
	EventBus.session_expired.emit()
	EventBus.master_update_required.emit()
	assert_bool(true).is_true()


## 同期 UseCase の代わり。呼ばれた回数だけ数え、通信しない。
class SpyCheckMasterData:
	extends CheckMasterDataUseCase
	var calls: int = 0

	func _init() -> void:
		super(null, null)

	func handle() -> CheckMasterDataResult:
		calls += 1
		return CheckMasterDataResult.new(CheckMasterDataResult.Status.UP_TO_DATE)


func _remove_dir(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for file_name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(file_name))
	for dir_name in DirAccess.get_directories_at(absolute):
		_remove_dir(path + dir_name + "/")
	DirAccess.remove_absolute(absolute)


## 再開用メソッドの呼び出しを数える偽の UseCase（実 ApiClient で通信を始めないための差し替え）
class SpyEnsureUseCase:
	extends EnsureNotificationBadgeUseCase
	var refresh_calls: int = 0

	func _init() -> void:
		pass

	func refresh_after_resume() -> void:
		refresh_calls += 1


## 再開用メソッドを偽に差し替える（AppContext の取得メソッドが返すモジュールの UseCase を置き換える）
func _spy_ensure() -> SpyEnsureUseCase:
	var spy := SpyEnsureUseCase.new()
	_context._notification_module._ensure_notification_badge_use_case = spy
	return spy


## 前提: 保存先にアクセストークンがある。操作: ReverbClient が resumed を出す。
## 期待: AppContext が最新のトークンを ReverbClient へ渡し、再開用メソッド（偽。通信しない）を 1 回呼ぶ。
func test_resumed_passes_latest_token_and_starts_badge_refresh() -> void:
	_context.debug_auth_token_repository().save_tokens("fresh-token", "ref")
	var spy := _spy_ensure()
	var reverb: ReverbClient = _context._notification_module.reverb_client()

	reverb.resumed.emit()

	assert_str(reverb._access_token).is_equal("fresh-token")
	assert_int(spy.refresh_calls).is_equal(1)


## 前提: 保存先にトークンが無い（session_expired 後）。操作: resumed。
## 期待: ReverbClient のトークンを変えない。再開用メソッドは呼ぶが、偽なので通信は走らない。
func test_resumed_without_token_does_not_update_reverb_token() -> void:
	var spy := _spy_ensure()
	var reverb: ReverbClient = _context._notification_module.reverb_client()
	reverb._access_token = "kept"
	assert_str(_context.get_access_token_use_case().handle()).is_empty()

	reverb.resumed.emit()

	assert_str(reverb._access_token).is_equal("kept")
	assert_int(spy.refresh_calls).is_equal(1)
