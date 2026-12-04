## MailboxListResponse の単体テスト（サーバー api.md 4.3 の形の固定入力。client_design.md 4-3・8-1）。
## null・空・D6（unread_counts が []）・数量 0 の除外・未知の項目・真偽値の揺れを確かめる。
extends GdUnitTestSuite


func _row(extra: Dictionary = {}) -> Dictionary:
	var row := {
		"trx_mailbox_id": 11.0,
		"mst_mailbox_id": "rec_mail_unread",
		"title": "お知らせ",
		"body": "本文",
		"category": "system",
		"category_label": "システム",
		"priority": "normal",
		"priority_label": "通常",
		"priority_color": "#F44336",
		"category_icon": "📢",
		"sender_type_label": "システム運営",
		"sender_name": null,
		"is_opened": false,
		"is_unread": true,
		"is_received": false,
		"is_protected": false,
		"is_expired": false,
		"has_content": true,
		"expires_at": "2026-01-03 18:30:00",
		"read_at": null,
		"received_at": null,
		"created_at": "2026-12-04 18:30:00",
		"content_list":
		[
			{
				"content_type": "gold",
				"content_mst_id": "gold",
				"content_type_label": "ゴールド",
				"amount": 30,
				"rarity": null,
				"is_highlight": false,
			}
		],
		"unknown_field": {"x": 1},
	}
	row.merge(extra, true)
	return row


## 前提: 正常な 1 通。期待: 項目が読め、ID は int、null は空文字、未知の項目は無視される。
func test_parses_normal_row() -> void:
	var list := (
		MailboxListResponse
		. from_dict({"mailbox_list": [_row()], "unread_counts": {"system": 1}, "total_unread": 1})
		. to_domain()
	)

	assert_int(list.mails.size()).is_equal(1)
	var mail := list.mails[0]
	assert_int(mail.trx_mailbox_id).is_equal(11)
	assert_str(mail.title).is_equal("お知らせ")
	assert_str(mail.sender_name).is_empty()
	assert_str(mail.read_at).is_empty()
	assert_bool(mail.is_unread).is_true()
	assert_str(mail.priority_color).is_equal("#F44336")
	assert_int(mail.contents.size()).is_equal(1)
	assert_int(mail.contents[0].amount).is_equal(30)
	assert_str(mail.contents[0].rarity).is_empty()
	assert_int(list.total_unread).is_equal(1)
	assert_int(list.unread_count_of("system")).is_equal(1)
	assert_int(list.unread_count_of("reward")).is_equal(0)


## 前提: mailbox_list が空・null・キー無し・配列でない。期待: どれも 0 件（落ちない）。
func test_mailbox_list_empty_variants() -> void:
	for data: Dictionary in [
		{"mailbox_list": []},
		{"mailbox_list": null},
		{},
	]:
		assert_int(MailboxListResponse.from_dict(data).to_domain().mails.size()).is_equal(0)


## 前提: D6。unread_counts が [] （0 件）と、オブジェクト、null、欠落。
## 期待: どれも落ちず辞書になる（[] は空の辞書）。値が数値でないキーは 0。
func test_unread_counts_d6() -> void:
	var empty_array := MailboxListResponse.from_dict({"unread_counts": [], "total_unread": 0})
	assert_dict(empty_array.unread_counts).is_empty()
	var filled := MailboxListResponse.from_dict({"unread_counts": {"system": 2.0, "reward": "x"}})
	assert_int(filled.unread_counts["system"]).is_equal(2)
	assert_int(filled.unread_counts["reward"]).is_equal(0)
	assert_dict(MailboxListResponse.from_dict({"unread_counts": null}).unread_counts).is_empty()
	assert_dict(MailboxListResponse.from_dict({}).unread_counts).is_empty()
	assert_int(MailboxListResponse.from_dict({"total_unread": "x"}).total_unread).is_equal(0)


## 前提: 辞書でない行・trx_mailbox_id が無い・数値でない行が混ざる。期待: その行だけ捨てて他は読む。
func test_bad_rows_are_dropped() -> void:
	var no_id := _row()
	no_id.erase("trx_mailbox_id")
	var list := (
		MailboxListResponse
		. from_dict(
			{
				"mailbox_list":
				["x", no_id, _row({"trx_mailbox_id": "abc"}), _row({"trx_mailbox_id": 5})]
			}
		)
		. to_domain()
	)
	assert_int(list.mails.size()).is_equal(1)
	assert_int(list.mails[0].trx_mailbox_id).is_equal(5)


## 前提: category・priority_*・sender_*・expires_at などが null。期待: 空文字になる。
func test_null_fields_become_empty() -> void:
	var mail := (
		MailboxListResponse
		. from_dict(
			{
				"mailbox_list":
				[
					_row(
						{
							"category": null,
							"category_label": null,
							"priority": null,
							"priority_label": null,
							"priority_color": null,
							"sender_type_label": null,
							"expires_at": null,
							"title": null,
							"body": null,
						}
					)
				]
			}
		)
		. to_domain()
		. mails[0]
	)
	assert_str(mail.category).is_empty()
	assert_str(mail.priority_color).is_empty()
	assert_str(mail.expires_at).is_empty()
	assert_str(mail.title).is_empty()


## 前提: 真偽値が 0/1・null・文字列で来る。期待: true か 0 以外の数だけ真。is_unread が欠けたら偽。
func test_bool_variants() -> void:
	var mail := (
		MailboxListResponse
		. from_dict(
			{
				"mailbox_list":
				[
					_row(
						{
							"is_unread": 1,
							"is_received": null,
							"is_protected": "true",
							"is_expired": 0,
						}
					)
				]
			}
		)
		. to_domain()
		. mails[0]
	)
	assert_bool(mail.is_unread).is_true()
	assert_bool(mail.is_received).is_false()
	assert_bool(mail.is_protected).is_false()
	assert_bool(mail.is_expired).is_false()
	var missing := _row()
	missing.erase("is_unread")
	var missing_mail := (
		MailboxListResponse.from_dict({"mailbox_list": [missing]}).to_domain().mails[0]
	)
	assert_bool(missing_mail.is_unread).is_false()


## 前提: content_list が無い・null・辞書でない行を含む。期待: 空 / 辞書でない行だけ捨てる。
func test_content_list_variants() -> void:
	var no_key := _row()
	no_key.erase("content_list")
	var mails := (
		MailboxListResponse
		. from_dict(
			{"mailbox_list": [no_key, _row({"content_list": null}), _row({"content_list": ["x"]})]}
		)
		. to_domain()
		. mails
	)
	for mail in mails:
		assert_bool(mail.has_contents()).is_false()


## 前提: 数量 0 の添付、未知の content_type、rarity あり。
## 期待: 数量 0 は除かれる。全部 0 のメールは contents が空（has_content が真でも添付なし）。
## 未知の種別でも落ちず、付与量の amount がそのまま入る。
func test_zero_amount_removed_and_unknown_type_kept() -> void:
	var mails := (
		MailboxListResponse
		. from_dict(
			{
				"mailbox_list":
				[
					_row(
						{
							"has_content": true,
							"content_list":
							[{"content_type": "gold", "content_mst_id": "gold", "amount": 0}],
						}
					),
					_row(
						{
							"trx_mailbox_id": 2,
							"content_list":
							[
								{"content_type": "gold", "content_mst_id": "gold", "amount": 0},
								{
									"content_type": "new_type",
									"content_mst_id": 7,
									"amount": 3,
									"rarity": "SR",
									"is_highlight": true,
								},
							],
						}
					),
				]
			}
		)
		. to_domain()
		. mails
	)
	assert_bool(mails[0].has_contents()).is_false()
	assert_int(mails[1].contents.size()).is_equal(1)
	assert_str(mails[1].contents[0].content_type).is_equal("new_type")
	assert_str(mails[1].contents[0].content_mst_id).is_equal("7")
	assert_str(mails[1].contents[0].rarity).is_equal("SR")
	assert_bool(mails[1].contents[0].is_highlight).is_true()
