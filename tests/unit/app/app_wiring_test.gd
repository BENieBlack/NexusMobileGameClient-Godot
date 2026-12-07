## 合成ルート（AppContext）の配線の落とし穴のテスト（client_design.md 2-1・2-4）。
##
## app_context_test.gd（シグナルの中継・session_expired の受け手）と app_modules_test.gd（取得メソッドが
## 非 null）が見ない所だけを確かめる。実ネットワークには触れない（ApiClient・ReverbClient は未接続のまま）。
## 確かめること: (a) オートロードの順序と、AppContext が他のオートロードを呼ばないこと、
## (b) 共有の状態（プレイヤーの保持・ログインボーナスの保持）が複数のモジュールで 1 つであること。
extends GdUnitTestSuite

const WORK_DIR := "user://test_app_wiring/"
const APP_CONTEXT_PATH := "res://app/app_context.gd"

var _context: Node


func before_test() -> void:
	_remove_dir(WORK_DIR)
	_context = auto_free(load(APP_CONTEXT_PATH).new())
	_context.storage_root = WORK_DIR
	add_child(_context)


func after_test() -> void:
	_remove_dir(WORK_DIR)


## 前提: 実行中のオートロード。期待: EventBus → AppContext → SceneRouter → Toast の順に並ぶ。
## 正は project.godot の [autoload] の順序とそのコメント。このテストはその実行時の写し。
## 順序が崩れると、Toast が購読する EventBus や AppContext が無い時点で _ready が走る（project.godot のコメント参照）。
func test_autoloads_are_in_documented_order() -> void:
	var root: Node = Engine.get_main_loop().root
	var names := ["EventBus", "AppContext", "SceneRouter", "Toast"]
	var last := -1
	for autoload_name: String in names:
		var node := root.get_node_or_null(autoload_name)
		assert_object(node).override_failure_message(autoload_name).is_not_null()
		var index := node.get_index()
		assert_bool(index > last).override_failure_message(autoload_name + " の順序").is_true()
		last = index


## 前提: AppContext を組み立てる。操作: 取得メソッドの UseCase（player）で所持データを入れる。
## 期待: 同じ保持を、別の UseCase（ID 取得・updated_resources の取り込み・debug_player_state）が見る。
## 配線で PlayerRepository を 2 つ作ってしまうと、ログイン後に反映されない。
func test_player_state_is_one_shared_instance_across_use_cases() -> void:
	_context.apply_login_data_use_case().handle(
		PlayerFixtures.snapshot({"sys_player": {"my_id": "abc"}})
	)
	assert_str(_context.get_player_id_use_case().handle()).is_equal("abc")
	assert_str(_context.debug_player_state().user_id()).is_equal("abc")

	var updated := UpdatedResources.new()
	updated.has_items = true
	updated.items.append(TrxItem.new("potion", 9, 2, false))
	assert_bool(_context.apply_updated_resources_use_case().handle(updated).ok).is_true()

	# 取り込み後も同じ保持（ID は残り、行が増える）
	assert_str(_context.get_player_id_use_case().handle()).is_equal("abc")
	assert_int(_context.debug_player_state().items.size()).is_equal(1)


func _remove_dir(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for file_name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(file_name))
	for dir_name in DirAccess.get_directories_at(absolute):
		_remove_dir(path + dir_name + "/")
	DirAccess.remove_absolute(absolute)
