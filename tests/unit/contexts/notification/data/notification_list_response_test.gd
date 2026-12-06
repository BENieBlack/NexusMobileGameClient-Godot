## NotificationListResponse（POST /notification/list の応答の型。client_design.md 4-4・8-1）の単体テスト。
extends GdUnitTestSuite


## 前提: 正常な応答（2 件・未読 1）。期待: 順序のまま items、unread_count が int で読める。
func test_reads_items_and_unread_count() -> void:
	var response := (
		NotificationListResponse
		. from_dict(
			{
				"notification_list":
				[
					{"trx_notification_id": 2, "title": "b"},
					{"trx_notification_id": 1, "title": "a", "is_read": 1},
				],
				"unread_count": 1.0,
			}
		)
	)
	assert_int(response.items.size()).is_equal(2)
	assert_int(response.items[0].id).is_equal(2)
	assert_bool(response.items[1].is_read).is_true()
	assert_int(response.unread_count).is_equal(1)


## 前提: notification_list が無い・null・配列でない。期待: 空（落ちない）。
func test_missing_null_or_non_array_list_is_empty() -> void:
	assert_array(NotificationListResponse.from_dict({}).items).is_empty()
	assert_array(NotificationListResponse.from_dict({"notification_list": null}).items).is_empty()
	assert_array(NotificationListResponse.from_dict({"notification_list": "x"}).items).is_empty()


## 前提: unread_count が無い・null・文字列・負。期待: -1（分からない）。0 は 0。
func test_unread_count_variants() -> void:
	assert_int(NotificationListResponse.unread_count_of({})).is_equal(-1)
	assert_int(NotificationListResponse.unread_count_of({"unread_count": null})).is_equal(-1)
	assert_int(NotificationListResponse.unread_count_of({"unread_count": "3"})).is_equal(-1)
	assert_int(NotificationListResponse.unread_count_of({"unread_count": -2})).is_equal(-1)
	assert_int(NotificationListResponse.unread_count_of({"unread_count": 0})).is_equal(0)


## 前提: 辞書でない要素・重複 ID・ID の無い行。期待: その行だけ捨てる。
func test_bad_rows_are_dropped() -> void:
	var response := (
		NotificationListResponse
		. from_dict(
			{
				"notification_list":
				[
					1,
					{"trx_notification_id": 5, "title": "a"},
					{"trx_notification_id": 5, "title": "dup"},
					{"title": "no id"},
				],
				"unread_count": 1,
			}
		)
	)
	assert_int(response.items.size()).is_equal(1)
	assert_str(response.items[0].title).is_equal("a")


## 前提: to_domain。期待: 成功の結果に items と unread_count が入る。
func test_to_domain() -> void:
	var result := (
		NotificationListResponse
		. from_dict({"notification_list": [{"trx_notification_id": 1}], "unread_count": 4})
		. to_domain()
	)
	assert_bool(result.ok).is_true()
	assert_int(result.items.size()).is_equal(1)
	assert_int(result.unread_count).is_equal(4)
