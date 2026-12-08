## EventBusBridge（EventBus の中継と受け手）の単体テスト（client_design.md 2-3）。
##
## 実際の中継の振る舞い（順序・ギルド宛・再開・session_expired）は app_context_test.gd が AppContext 経由で確かめる。
## ここでは、部品としての登録・解除（connect_all / disconnect_all）を確かめる。
## 保存先（storage_root）はテスト専用ディレクトリに向ける。
extends GdUnitTestSuite

const WORK_DIR := "user://test_event_bus_bridge/"
const APP_CONTEXT_PATH := "res://app/app_context.gd"

var _context: Node
var _spy: SpyCheckMasterData


func before_test() -> void:
	_remove_dir(WORK_DIR)
	_context = auto_free(load(APP_CONTEXT_PATH).new())
	_context.storage_root = WORK_DIR
	add_child(_context)
	_spy = SpyCheckMasterData.new()
	_context._master_data_module._check_master_data_use_case = _spy


func after_test() -> void:
	_remove_dir(WORK_DIR)


## 前提: AppContext の _ready で connect_all 済み。操作: EventBus.master_update_required を出す。
## 期待: master_data の同期が 1 回呼ばれる。
func test_connect_all_registers_receivers() -> void:
	EventBus.master_update_required.emit()
	assert_int(_spy.calls).is_equal(1)


## 前提: disconnect_all を呼ぶ。操作: EventBus に emit。期待: 受け手は呼ばれない。2 回呼んでもエラーにならない。
func test_disconnect_all_removes_receivers() -> void:
	_context._event_bus_bridge.disconnect_all()
	_context._event_bus_bridge.disconnect_all()
	EventBus.master_update_required.emit()
	assert_int(_spy.calls).is_equal(0)


## 前提: disconnect_all を呼ぶ。操作: session_expired・notification_received を出す。
## 期待: 受け手は呼ばれず、未読は立たず、トークンも消えない。
func test_disconnect_all_removes_session_and_notification_receivers() -> void:
	_context.debug_auth_token_repository().save_tokens("tok", "ref")
	_context._event_bus_bridge.disconnect_all()

	EventBus.session_expired.emit()
	EventBus.notification_received.emit("friend_apply_received")

	assert_str(_context.get_access_token_use_case().handle()).is_equal("tok")
	assert_bool(_context.has_unread_notification_use_case().handle()).is_false()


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
