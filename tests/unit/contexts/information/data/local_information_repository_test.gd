## LocalInformationRepository（メモリの一覧）の単体テスト。
extends GdUnitTestSuite


## 前提: 新規。期待: 空。replace で置き換わり、順序を保つ。clear で空に戻る。
func test_replace_list_clear() -> void:
	var repository := LocalInformationRepository.new()
	assert_array(repository.list()).is_empty()

	var items: Array[InformationItem] = [InformationItem.new(2), InformationItem.new(1)]
	repository.replace(items)
	assert_int(repository.list()[0].id).is_equal(2)
	assert_int(repository.list()[1].id).is_equal(1)

	var empty: Array[InformationItem] = []
	repository.replace(empty)
	assert_array(repository.list()).is_empty()

	repository.replace(items)
	repository.clear()
	assert_array(repository.list()).is_empty()


func test_list_returns_copy_so_caller_changes_do_not_affect_memory() -> void:
	var repository := LocalInformationRepository.new()
	var raw := {
		"sys_information_id": 1,
		"title": "a",
		"category": "event",
		"url": "/x.html",
		"start_at": "2026-12-05 00:00:00",
	}
	var item := InformationItem.from_dict(raw)
	repository.replace([item] as Array[InformationItem])
	var first := repository.list()
	first.clear()
	assert_int(repository.list().size()).is_equal(1)
