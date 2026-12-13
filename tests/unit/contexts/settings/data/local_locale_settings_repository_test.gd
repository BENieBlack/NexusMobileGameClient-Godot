## LocalLocaleSettingsRepository の単体テスト（user:// の下のテスト専用ディレクトリを使い、終わったら消す。
## client_design.md 2-3・5-4）。
extends GdUnitTestSuite

const WORK_DIR := "user://test_locale_settings/"


func before_test() -> void:
	_remove_dir()


func after_test() -> void:
	_remove_dir()


## 前提: 何も保存していない。操作: 生成。期待: 未保存（空文字）。
func test_starts_empty() -> void:
	var repository := LocalLocaleSettingsRepository.new(WORK_DIR)
	assert_str(repository.saved_locale()).is_empty()


## 前提: save_locale で保存。操作: 別インスタンスで読み直す（アプリの再起動）。期待: 値が残っている。
func test_locale_persists_across_instances() -> void:
	LocalLocaleSettingsRepository.new(WORK_DIR).save_locale("en")
	var restarted := LocalLocaleSettingsRepository.new(WORK_DIR)
	assert_str(restarted.saved_locale()).is_equal("en")


## 前提: 保存済みの値を別の値で上書きする。期待: 最新の値が残る。
func test_save_locale_overwrites_previous_value() -> void:
	var repository := LocalLocaleSettingsRepository.new(WORK_DIR)
	repository.save_locale("en")
	repository.save_locale("ja")
	assert_str(LocalLocaleSettingsRepository.new(WORK_DIR).saved_locale()).is_equal("ja")


## 前提: 設定ファイルが壊れた内容。操作: 生成。期待: 例外にならず、未保存扱い（空）。
func test_corrupted_file_is_treated_as_unset() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(WORK_DIR))
	var file := FileAccess.open(
		WORK_DIR + LocalLocaleSettingsRepository.SETTINGS_FILE, FileAccess.WRITE
	)
	file.store_string("not json")
	file.close()
	assert_str(LocalLocaleSettingsRepository.new(WORK_DIR).saved_locale()).is_empty()


func _remove_dir() -> void:
	var absolute := ProjectSettings.globalize_path(WORK_DIR)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for file_name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(file_name))
	DirAccess.remove_absolute(absolute)
