## InformationItem.from_dict / parse_list の単体テスト（client_design.md 4-4 の表）。
extends GdUnitTestSuite


func _full() -> Dictionary:
	return {
		"sys_information_id": 12.0,
		"title": "タイトル",
		"category": "event",
		"url": "/information/12.html",
		"start_at": "2026-12-05 03:00:00",
		"end_at": null,
		"display_order": 5,
	}


## 前提: 全項目が揃った辞書（ID は JSON 由来の float）。期待: int の ID と文字列が入る。end_at・display_order は読まない。
func test_from_dict_reads_fields() -> void:
	var item := InformationItem.from_dict(_full())
	assert_object(item).is_not_null()
	assert_int(item.id).is_equal(12)
	assert_str(item.title).is_equal("タイトル")
	assert_str(item.category).is_equal("event")
	assert_str(item.url).is_equal("/information/12.html")
	assert_str(item.start_at).is_equal("2026-12-05 03:00:00")


## 前提: ID が無い・null・文字列・真偽値・配列。期待: null（行ごと捨てる）。
func test_from_dict_without_numeric_id_is_null() -> void:
	for bad: Variant in [null, "1", true, [1]]:
		var d := _full()
		d["sys_information_id"] = bad
		assert_object(InformationItem.from_dict(d)).is_null()
	var d2 := _full()
	d2.erase("sys_information_id")
	assert_object(InformationItem.from_dict(d2)).is_null()


## 前提: title・category・url・start_at が null・欠落・数値。期待: 空文字（落ちない）。
func test_from_dict_null_missing_and_wrong_types_are_empty() -> void:
	var d := {"sys_information_id": 1, "title": null, "category": 5, "url": [], "start_at": {}}
	var item := InformationItem.from_dict(d)
	assert_str(item.title).is_empty()
	assert_str(item.category).is_empty()
	assert_str(item.url).is_empty()
	assert_str(item.start_at).is_empty()
	var only_id := InformationItem.from_dict({"sys_information_id": 2})
	assert_str(only_id.title).is_empty()
	assert_str(only_id.start_at).is_empty()


## 前提: 未知の category。期待: そのまま持つ。published_at は読まない（start_at が空のまま）。
func test_from_dict_keeps_unknown_category_and_ignores_published_at() -> void:
	var item := InformationItem.from_dict(
		{"sys_information_id": 1, "category": "novel", "published_at": "2026-01-01 00:00:00"}
	)
	assert_str(item.category).is_equal("novel")
	assert_str(item.start_at).is_empty()


## 前提: 辞書でない要素・ID が無い行・重複 ID を含む配列。期待: 読める行だけ、順序のまま、重複は最初の 1 件。
func test_parse_list_drops_bad_rows_and_dedups_keeping_order() -> void:
	var rows: Array = [
		{"sys_information_id": 3, "title": "a"},
		"x",
		{"title": "no id"},
		{"sys_information_id": 1, "title": "b"},
		{"sys_information_id": 3, "title": "dup"},
		null,
	]
	var items := InformationItem.parse_list(rows)
	assert_int(items.size()).is_equal(2)
	assert_int(items[0].id).is_equal(3)
	assert_str(items[0].title).is_equal("a")
	assert_int(items[1].id).is_equal(1)


## 前提: 空配列。期待: 空。
func test_parse_list_empty() -> void:
	assert_array(InformationItem.parse_list([])).is_empty()
