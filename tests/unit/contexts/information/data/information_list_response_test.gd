## InformationListResponse の単体テスト（固定の JSON を入力にする。client_design.md 4-4・8-1）。
extends GdUnitTestSuite


func _row(id: int, title: String = "t") -> Dictionary:
	return {
		"sys_information_id": id,
		"title": title,
		"category": "event",
		"url": "/information/%d.html" % id,
		"start_at": "2026-12-05 00:00:00",
		"end_at": null,
		"display_order": 1,
	}


## 前提: 正常な 2 件。期待: 項目が読め、サーバーの順のまま（ID 順に並べ替えない）。
func test_normal_keeps_server_order() -> void:
	var items := (
		InformationListResponse.from_dict({"information_list": [_row(5), _row(2)]}).to_domain()
	)
	assert_int(items.size()).is_equal(2)
	assert_int(items[0].id).is_equal(5)
	assert_int(items[1].id).is_equal(2)
	assert_str(items[0].url).is_equal("/information/5.html")


## 前提: information_list が [] / null / キー無し / 配列でない。期待: すべて空（落ちない）。
func test_empty_null_missing_and_wrong_type_are_empty() -> void:
	for body: Dictionary in [
		{"information_list": []},
		{"information_list": null},
		{},
		{"information_list": "x"},
		{"information_list": {"a": 1}},
	]:
		assert_array(InformationListResponse.from_dict(body).to_domain()).is_empty()


## 前提: 辞書でない要素・ID が無い行・重複 ID。期待: 読める行だけが残り、重複は最初の 1 件。
func test_bad_rows_dropped_and_duplicates_first_wins() -> void:
	var no_id := _row(0)
	no_id.erase("sys_information_id")
	var body := {"information_list": [_row(1, "first"), 5, no_id, _row(1, "second"), _row(3)]}
	var items := InformationListResponse.from_dict(body).to_domain()
	assert_int(items.size()).is_equal(2)
	assert_str(items[0].title).is_equal("first")
	assert_int(items[1].id).is_equal(3)


## 前提: title・category・url・start_at が null・型違い。期待: 空文字で行は残る。未知の category は保たれる。
func test_field_nulls_and_unknown_category() -> void:
	var body := {
		"information_list":
		[
			{"sys_information_id": 1, "title": null, "category": null, "url": 3, "start_at": null},
			{"sys_information_id": 2, "category": "mystery"},
		]
	}
	var items := InformationListResponse.from_dict(body).to_domain()
	assert_int(items.size()).is_equal(2)
	assert_str(items[0].title).is_empty()
	assert_str(items[0].url).is_empty()
	assert_str(items[1].category).is_equal("mystery")


## 前提: published_at だけがある行。期待: 公開日は start_at から読む（published_at は読まない）。
func test_published_at_is_not_read() -> void:
	var body := {
		"information_list": [{"sys_information_id": 1, "published_at": "2026-01-01 00:00:00"}]
	}
	assert_str(InformationListResponse.from_dict(body).to_domain()[0].start_at).is_empty()
