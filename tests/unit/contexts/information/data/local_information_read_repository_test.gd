## LocalInformationReadRepository の単体テスト（user:// の下のテスト専用ディレクトリを使い、終わったら消す）。
extends GdUnitTestSuite

const WORK_DIR := "user://test_information_read/"
const FILE := WORK_DIR + "information_read.json"


func before_test() -> void:
	_remove_dir()


func after_test() -> void:
	_remove_dir()


func _write_file(text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(WORK_DIR))
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _read_file() -> String:
	return FileAccess.get_file_as_string(FILE)


func _ids(values: Array[int]) -> Array[int]:
	return values


## 前提: ファイルが無い。期待: すべて未読（空）。
func test_missing_file_is_empty() -> void:
	var repository := LocalInformationReadRepository.new(WORK_DIR)
	assert_array(repository.read_ids()).is_empty()
	assert_bool(repository.is_read(1)).is_false()


## 前提: mark_read。操作: 別インスタンスで読み直す（アプリの再起動）。期待: 既読が残る。
func test_mark_read_persists_across_instances() -> void:
	var repository := LocalInformationReadRepository.new(WORK_DIR)
	repository.mark_read(5)
	assert_bool(repository.is_read(5)).is_true()

	var restarted := LocalInformationReadRepository.new(WORK_DIR)
	assert_bool(restarted.is_read(5)).is_true()
	assert_bool(restarted.is_read(6)).is_false()


## 前提: 順不同・重複で mark_read。期待: ファイルは {"version":1,"read_ids":[...]} で、昇順・重複なし。
func test_file_format_is_sorted_and_unique() -> void:
	var repository := LocalInformationReadRepository.new(WORK_DIR)
	for id in [30, 10, 20, 10]:
		repository.mark_read(id)
	var parsed: Dictionary = JSON.parse_string(_read_file())
	assert_int(int(parsed["version"])).is_equal(1)
	assert_array(parsed["read_ids"]).contains_exactly([10.0, 20.0, 30.0])
	assert_array(repository.read_ids()).contains_exactly([10, 20, 30])


## 前提: 壊れたファイル 4 種（JSON でない・辞書でない・read_ids が配列でない・version 違い）。
## 期待: 落ちず空として扱い、ファイルは消さない（内容もそのまま）。
func test_corrupted_files_are_empty_and_kept() -> void:
	for text in [
		"{not json",
		"[1, 2, 3]",
		'{"version": 1, "read_ids": "x"}',
		'{"version": 2, "read_ids": [1, 2]}',
		'{"read_ids": [1, 2]}',
	]:
		_write_file(text)
		var repository := LocalInformationReadRepository.new(WORK_DIR)
		assert_array(repository.read_ids()).is_empty()
		assert_bool(FileAccess.file_exists(FILE)).is_true()
		assert_str(_read_file()).is_equal(text)


## 前提: 壊れたファイルのあとに mark_read。期待: 上書きされ、次の起動で読める。
func test_corrupted_file_is_overwritten_on_next_write() -> void:
	_write_file("{not json")
	var repository := LocalInformationReadRepository.new(WORK_DIR)
	repository.mark_read(3)
	assert_bool(LocalInformationReadRepository.new(WORK_DIR).is_read(3)).is_true()


## 前提: read_ids に数値でない・負数・整数でない要素が混ざる。期待: その要素だけ捨て、他は生きる。
func test_bad_elements_are_dropped_others_survive() -> void:
	_write_file('{"version": 1, "read_ids": [1, "a", -2, null, 2.5, 3, true]}')
	var repository := LocalInformationReadRepository.new(WORK_DIR)
	assert_array(repository.read_ids()).contains_exactly([1, 3])


## 前提: 既読 1・2・3。操作: retain_only([2, 3, 9])。期待: 1 が捨てられ、ファイルにも反映（再起動後も）。
func test_retain_only_drops_unlisted_ids() -> void:
	var repository := LocalInformationReadRepository.new(WORK_DIR)
	for id in [1, 2, 3]:
		repository.mark_read(id)
	repository.retain_only(_ids([2, 3, 9]))
	assert_array(repository.read_ids()).contains_exactly([2, 3])
	assert_array(LocalInformationReadRepository.new(WORK_DIR).read_ids()).contains_exactly([2, 3])


## 前提: 変更のない mark_read（既読済み）と retain_only。期待: ファイルを書き直さない（ファイルを壊して確かめる）。
func test_no_change_does_not_write() -> void:
	var repository := LocalInformationReadRepository.new(WORK_DIR)
	repository.mark_read(1)
	_write_file("SENTINEL")

	repository.mark_read(1)
	repository.retain_only(_ids([1, 2]))
	assert_str(_read_file()).is_equal("SENTINEL")

	repository.retain_only(_ids([2]))
	assert_str(_read_file()).is_not_equal("SENTINEL")


## 前提: 書けない保存先（ファイルの下のディレクトリ）。期待: 落ちず、メモリには効く（この起動中は既読）。
func test_write_failure_keeps_memory() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(WORK_DIR))
	var blocker := WORK_DIR + "blocker"
	var file := FileAccess.open(blocker, FileAccess.WRITE)
	file.store_string("x")
	file.close()

	var repository := LocalInformationReadRepository.new(blocker + "/sub/")
	repository.mark_read(4)
	assert_bool(repository.is_read(4)).is_true()
	assert_bool(LocalInformationReadRepository.new(blocker + "/sub/").is_read(4)).is_false()


func _remove_dir() -> void:
	var absolute := ProjectSettings.globalize_path(WORK_DIR)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute + "/" + name)
	DirAccess.remove_absolute(absolute)
