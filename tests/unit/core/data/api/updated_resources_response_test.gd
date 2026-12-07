## UpdatedResourcesResponse（updated_resources の辞書 → UpdatedResources）の単体テスト（S5a。設計 2-2）。
## 規則 D3（null と欠落を同じに扱う）と「キーがあれば上書き・無ければ現状維持」の「あるか」の境界を確かめる。
extends GdUnitTestSuite


## 前提: 辞書でない入力（null・[]・文字列・数値）。期待: 何も持たない（現状維持）。
func test_non_dictionary_input_has_nothing() -> void:
	for raw: Variant in [null, [], "x", 5, true]:
		var updated := UpdatedResourcesResponse.from_variant(raw)
		_assert_nothing(updated)


## 前提: {}（キー全部なし）。期待: 何も持たない。
func test_empty_dictionary_has_nothing() -> void:
	_assert_nothing(UpdatedResourcesResponse.from_variant({}))


## 前提: 4 種すべてに行がある。期待: 行の項目が型どおりに読める（float の数量は整数、is_delete は真偽値）。
func test_all_four_kinds_are_converted() -> void:
	var updated := (
		UpdatedResourcesResponse
		. from_variant(
			{
				"trx_item_list": [{"mst_item_id": "potion", "free_amount": 3.0, "paid_amount": 1}],
				"trx_wallet_list": [{"mst_item_id": "coin", "free_amount": 1500, "is_delete": 1}],
				"trx_stamina_list":
				[
					{
						"type": "normal",
						"current_stamina": 40,
						"recovery_rate_multiplier": "1.50",
						"last_recovery_at": "2026-11-14 02:03:19",
						"is_delete": false,
					}
				],
				"trx_diamond": {"platform": "Apple", "paid_amount": 70.0, "free_amount": 9},
			}
		)
	)
	assert_bool(updated.has_items).is_true()
	assert_str(updated.items[0].mst_item_id).is_equal("potion")
	assert_int(updated.items[0].free_amount).is_equal(3)
	assert_int(updated.items[0].paid_amount).is_equal(1)
	assert_bool(updated.items[0].is_delete).is_false()
	assert_bool(updated.has_wallets).is_true()
	assert_int(updated.wallets[0].free_amount).is_equal(1500)
	assert_bool(updated.wallets[0].is_delete).is_true()
	assert_bool(updated.has_staminas).is_true()
	assert_str(updated.staminas[0].type).is_equal("normal")
	assert_int(updated.staminas[0].current_stamina).is_equal(40)
	assert_str(updated.staminas[0].recovery_rate_multiplier).is_equal("1.50")
	assert_str(updated.staminas[0].last_recovery_at).is_equal("2026-11-14 02:03:19")
	assert_bool(updated.has_diamond()).is_true()
	assert_str(updated.diamond.platform).is_equal("Apple")
	assert_int(updated.diamond.paid_amount).is_equal(70)


## 前提: 一部の種別だけ来る。期待: 来た種別だけ「ある」（来なかった種別は現状維持の側）。
func test_only_present_kinds_are_marked() -> void:
	var updated := UpdatedResourcesResponse.from_variant(
		{"trx_wallet_list": [{"mst_item_id": "gold", "free_amount": 1}]}
	)
	assert_bool(updated.has_wallets).is_true()
	assert_bool(updated.has_items).is_false()
	assert_bool(updated.has_staminas).is_false()
	assert_bool(updated.has_diamond()).is_false()


## 前提: 一覧のキーはあるが空の配列。期待: 「ある」が行は無い。
func test_empty_list_is_present_without_rows() -> void:
	var updated := UpdatedResourcesResponse.from_variant({"trx_item_list": []})
	assert_bool(updated.has_items).is_true()
	assert_int(updated.items.size()).is_equal(0)


## 前提: 各キーが null・型違い（配列のはずが辞書・文字列・数値、辞書のはずが配列）。期待: 何も持たない。
func test_null_and_wrong_types_have_nothing() -> void:
	for body: Dictionary in [
		{
			"trx_item_list": null,
			"trx_wallet_list": null,
			"trx_stamina_list": null,
			"trx_diamond": null
		},
		{
			"trx_item_list": {"a": 1},
			"trx_wallet_list": "x",
			"trx_stamina_list": 5,
			"trx_diamond": [1]
		},
		{"trx_diamond": {}},
		{"trx_diamond": []},
	]:
		_assert_nothing(UpdatedResourcesResponse.from_variant(body))


## 前提: 辞書でない行・主キーが空・null・無い行。期待: 捨てる（キーはある）。数値の主キーは文字列にする。
func test_invalid_rows_are_dropped() -> void:
	var updated := (
		UpdatedResourcesResponse
		. from_variant(
			{
				"trx_item_list":
				[
					{"amount": 9},
					"str",
					null,
					{"mst_item_id": ""},
					{"mst_item_id": null},
					{"mst_item_id": 7}
				],
				"trx_stamina_list": [{"current_stamina": 1}, {"type": "normal"}],
			}
		)
	)
	assert_bool(updated.has_items).is_true()
	assert_int(updated.items.size()).is_equal(1)
	assert_str(updated.items[0].mst_item_id).is_equal("7")
	assert_int(updated.staminas.size()).is_equal(1)


## 前提: 項目の型違い・欠落（数量が文字列・null、倍率が null・数値、時刻が数値）。
## 期待: 数量は 0、倍率は数値なら文字列・読めなければ空、時刻は文字列のときだけ。例外にしない。
func test_field_type_mismatches_fall_back() -> void:
	var updated := (
		UpdatedResourcesResponse
		. from_variant(
			{
				"trx_item_list": [{"mst_item_id": "a", "free_amount": "5", "paid_amount": null}],
				"trx_stamina_list":
				[
					{"type": "normal", "recovery_rate_multiplier": 2, "last_recovery_at": 123},
					{"type": "raid", "recovery_rate_multiplier": null},
				],
			}
		)
	)
	assert_int(updated.items[0].free_amount).is_equal(0)
	assert_int(updated.items[0].paid_amount).is_equal(0)
	assert_str(updated.staminas[0].recovery_rate_multiplier).is_equal("2")
	assert_str(updated.staminas[0].last_recovery_at).is_equal("")
	assert_str(updated.staminas[1].recovery_rate_multiplier).is_equal("")


## 前提: unit・equipment・sys_player・未知のキー。期待: 読まない（持たない）。
func test_other_keys_are_ignored() -> void:
	_assert_nothing(
		UpdatedResourcesResponse.from_variant(
			{"trx_unit_list": [{"x": 1}], "trx_equipment_list": [], "sys_player": {}, "unknown": 1}
		)
	)


func _assert_nothing(updated: UpdatedResources) -> void:
	assert_bool(updated.has_items).is_false()
	assert_bool(updated.has_wallets).is_false()
	assert_bool(updated.has_staminas).is_false()
	assert_bool(updated.has_diamond()).is_false()
	assert_int(updated.items.size() + updated.wallets.size() + updated.staminas.size()).is_equal(0)
