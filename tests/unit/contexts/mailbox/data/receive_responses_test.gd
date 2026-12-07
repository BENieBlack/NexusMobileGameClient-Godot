## ReceiveMailResponse・ReceiveAllMailResponse の単体テスト（client_design.md 4-3・8-1）。
## D7（updated_resources が []）・キーごと欠ける添付の一覧・id が数値で来ても文字列になること。
extends GdUnitTestSuite


## 前提: 単体の応答（updated_resources がオブジェクト）。期待: 添付が MailContent になり id は文字列、
## updated_resources は UpdatedResources（スタミナの行だけ「ある」）に変換される。
func test_receive_parses_contents_and_resources() -> void:
	var result := (
		ReceiveMailResponse
		. from_dict(
			{
				"trx_mailbox_id": 1,
				"is_received": true,
				"received_content_list": [{"type": "item", "id": 100, "amount": 10.0}],
				"updated_resources": {"trx_stamina_list": [{"type": "recovery", "amount": 5}]},
			}
		)
		. to_domain()
	)
	assert_bool(result.ok).is_true()
	assert_int(result.contents.size()).is_equal(1)
	assert_str(result.contents[0].content_mst_id).is_equal("100")
	assert_int(result.contents[0].amount).is_equal(10)
	assert_bool(result.updated_resources.has_staminas).is_true()
	assert_str(result.updated_resources.staminas[0].type).is_equal("recovery")
	assert_bool(result.updated_resources.has_items).is_false()
	assert_bool(result.updated_resources.has_wallets).is_false()
	assert_bool(result.updated_resources.has_diamond()).is_false()


## 前提: D7。updated_resources が []・null・欠落、received_content_list が []・null・欠落。
## 期待: どれも何も持たない UpdatedResources（現状維持）・空の添付で落ちない。
func test_receive_empty_variants() -> void:
	for data: Dictionary in [
		{"updated_resources": [], "received_content_list": []},
		{"updated_resources": null, "received_content_list": null},
		{},
	]:
		var result := ReceiveMailResponse.from_dict(data).to_domain()
		_assert_nothing(result.updated_resources)
		assert_int(result.contents.size()).is_equal(0)


## 前提: 一括の応答。期待: total_count・delivery_content_list（同じ種別・ID が並ぶまま）・updated_resources を読む。
func test_receive_all_parses() -> void:
	var result := (
		ReceiveAllMailResponse
		. from_dict(
			{
				"total_count": 3.0,
				"skipped_count": 1,
				"received_trx_mailbox_id_list": [1, 2, 3],
				"delivery_content_list":
				[
					{"type": "gold", "id": "gold", "amount": 5},
					{"type": "gold", "id": "gold", "amount": 7},
					"x",
				],
				"updated_resources": {"trx_item_list": []},
			}
		)
		. to_domain()
	)
	assert_int(result.total_count).is_equal(3)
	assert_int(result.contents.size()).is_equal(2)
	assert_int(result.contents[1].amount).is_equal(7)
	# 空の配列でもキーはある（上書きの意味は ApplyUpdatedResourcesUseCase のテストで確かめる）
	assert_bool(result.updated_resources.has_items).is_true()
	assert_int(result.updated_resources.items.size()).is_equal(0)


## 前提: delivery_content_list がキーごと無い（添付が 1 件も無い）・updated_resources が []。
## 期待: 空で落ちない。total_count が数値でなければ 0。
func test_receive_all_missing_keys() -> void:
	var result := (
		ReceiveAllMailResponse.from_dict({"total_count": "x", "updated_resources": []}).to_domain()
	)
	assert_int(result.total_count).is_equal(0)
	assert_int(result.contents.size()).is_equal(0)
	_assert_nothing(result.updated_resources)


## 何も持たない UpdatedResources（4 種とも「無い」）か。
func _assert_nothing(resources: UpdatedResources) -> void:
	assert_bool(resources.has_items).is_false()
	assert_bool(resources.has_wallets).is_false()
	assert_bool(resources.has_staminas).is_false()
	assert_bool(resources.has_diamond()).is_false()
