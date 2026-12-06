## NotificationItem（通知 1 件。client_design.md 4-4・8-1）の単体テスト。
extends GdUnitTestSuite


## 前提: 全項目が揃った辞書（ID は float。JSON の数値）。期待: 値が読め、ID は int になる。
func test_from_dict_reads_all_fields() -> void:
	var item := (
		NotificationItem
		. from_dict(
			{
				"trx_notification_id": 12.0,
				"type": "guild_apply_accepted",
				"title": "承認",
				"body": "本文",
				"is_read": true,
				"created_at": "2026-12-05 21:30:00",
				"payload": {"x": 1},
				"read_at": "2026-12-05 22:00:00",
			}
		)
	)
	assert_int(item.id).is_equal(12)
	assert_str(item.type).is_equal("guild_apply_accepted")
	assert_str(item.title).is_equal("承認")
	assert_str(item.body).is_equal("本文")
	assert_bool(item.is_read).is_true()
	assert_str(item.created_at).is_equal("2026-12-05 21:30:00")


## 前提: ID が無い・null・文字列。期待: null（その行を捨てる）。
func test_from_dict_without_numeric_id_is_null() -> void:
	assert_object(NotificationItem.from_dict({"title": "a"})).is_null()
	assert_object(NotificationItem.from_dict({"trx_notification_id": null})).is_null()
	assert_object(NotificationItem.from_dict({"trx_notification_id": "5"})).is_null()


## 前提: ID だけ。期待: 文字列は空、is_read は偽（未読）。落ちない。
func test_from_dict_defaults_for_missing_and_null() -> void:
	var item := NotificationItem.from_dict(
		{"trx_notification_id": 1, "type": null, "title": null, "body": 5, "created_at": null}
	)
	assert_str(item.type).is_empty()
	assert_str(item.title).is_empty()
	assert_str(item.body).is_empty()
	assert_str(item.created_at).is_empty()
	assert_bool(item.is_read).is_false()


## 前提: is_read が 0・1・true・false・null・文字列。期待: 数値は 0 以外が真、bool はそのまま、他は偽。
func test_is_read_variants() -> void:
	var read := func(value: Variant) -> bool:
		return NotificationItem.from_dict({"trx_notification_id": 1, "is_read": value}).is_read
	assert_bool(read.call(1)).is_true()
	assert_bool(read.call(0)).is_false()
	assert_bool(read.call(true)).is_true()
	assert_bool(read.call(false)).is_false()
	assert_bool(read.call(null)).is_false()
	assert_bool(read.call("1")).is_false()


## 前提: 未知の type。期待: そのまま持つ。
func test_unknown_type_is_kept() -> void:
	var item := NotificationItem.from_dict({"trx_notification_id": 1, "type": "zzz"})
	assert_str(item.type).is_equal("zzz")


## 前提: payload が []・{}・無し。期待: どれでも落ちず、読まない。
func test_payload_shapes_do_not_matter() -> void:
	for payload: Variant in [[], {}, null]:
		var item := NotificationItem.from_dict({"trx_notification_id": 1, "payload": payload})
		assert_int(item.id).is_equal(1)
	assert_int(NotificationItem.from_dict({"trx_notification_id": 1}).id).is_equal(1)


## 前提: 辞書でない要素・ID の無い行・重複 ID を含む配列。期待: 読める行だけ、重複は最初の 1 件、順序は入力のまま。
func test_parse_list_drops_bad_rows_and_duplicates() -> void:
	var items := (
		NotificationItem
		. parse_list(
			[
				{"trx_notification_id": 3, "title": "first"},
				"x",
				{"title": "no id"},
				{"trx_notification_id": 3, "title": "dup"},
				{"trx_notification_id": 1, "title": "second"},
			]
		)
	)
	assert_int(items.size()).is_equal(2)
	assert_int(items[0].id).is_equal(3)
	assert_str(items[0].title).is_equal("first")
	assert_int(items[1].id).is_equal(1)
