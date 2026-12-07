## 行の型（TrxItem など）・TrxRowValue・UpdatedResources の単体テスト（S5a。設計 2-2）。
extends GdUnitTestSuite


## 前提: 数値・null・文字列・真偽値。期待: 数値は整数、それ以外は 0（int(null) などでエラーにしない）。
func test_to_int_reads_numbers_only() -> void:
	assert_int(TrxRowValue.to_int(3)).is_equal(3)
	assert_int(TrxRowValue.to_int(3.0)).is_equal(3)
	assert_int(TrxRowValue.to_int(2.9)).is_equal(2)
	assert_int(TrxRowValue.to_int(null)).is_equal(0)
	assert_int(TrxRowValue.to_int("5")).is_equal(0)
	assert_int(TrxRowValue.to_int(true)).is_equal(0)


## 前提: is_delete の値のいろいろ。期待: true と 0 以外の数値は削除、false・0・null・その他の型は有効
## （PlayerState.is_row_deleted と同じ判定）。
func test_is_deleted_matches_player_state_rule() -> void:
	for value: Variant in [true, 1, 1.0, 2]:
		assert_bool(TrxRowValue.is_deleted(value)).is_true()
	for value: Variant in [false, 0, 0.0, null, "1", "true", [], {}]:
		assert_bool(TrxRowValue.is_deleted(value)).is_false()
	assert_bool(PlayerState.is_row_deleted({"is_delete": 1})).is_true()
	assert_bool(PlayerState.is_row_deleted({})).is_false()


## 前提: null・文字列・数値。期待: null は空文字、ほかは文字列。
func test_to_text() -> void:
	assert_str(TrxRowValue.to_text(null)).is_equal("")
	assert_str(TrxRowValue.to_text("a")).is_equal("a")
	assert_str(TrxRowValue.to_text(5)).is_equal("5")


## 前提: 既定値の行・値つきの行。期待: 項目が持てる。to_dict は応答と同じキーの辞書。
func test_item_and_wallet_hold_fields_and_to_dict() -> void:
	var item := TrxItem.new()
	assert_str(item.mst_item_id).is_equal("")
	assert_int(item.free_amount).is_equal(0)
	assert_bool(item.is_delete).is_false()
	var wallet := TrxWallet.new("coin", 10, 2, true)
	assert_dict(wallet.to_dict()).is_equal(
		{"mst_item_id": "coin", "free_amount": 10, "paid_amount": 2, "is_delete": true}
	)
	assert_dict(TrxItem.new("potion", 1).to_dict()).is_equal(
		{"mst_item_id": "potion", "free_amount": 1, "paid_amount": 0, "is_delete": false}
	)


## 前提: スタミナとダイヤの行。期待: to_dict が応答と同じキー。ダイヤは free_amount を持たない。
func test_stamina_and_diamond_to_dict() -> void:
	(
		assert_dict(TrxStamina.new("normal", 40, "1.00", "2026-11-14 02:03:19").to_dict())
		. is_equal(
			{
				"type": "normal",
				"current_stamina": 40,
				"recovery_rate_multiplier": "1.00",
				"last_recovery_at": "2026-11-14 02:03:19",
				"is_delete": false,
			}
		)
	)
	var diamond := TrxDiamond.new("Apple", 5)
	assert_dict(diamond.to_dict()).is_equal(
		{"platform": "Apple", "paid_amount": 5, "is_delete": false}
	)
	assert_bool(diamond.to_dict().has("free_amount")).is_false()


## 前提: 何も入れない UpdatedResources。期待: 4 種とも「無い」。
func test_updated_resources_default_has_nothing() -> void:
	var updated := UpdatedResources.new()
	assert_bool(updated.has_items).is_false()
	assert_bool(updated.has_wallets).is_false()
	assert_bool(updated.has_staminas).is_false()
	assert_bool(updated.has_diamond()).is_false()


## 前提: 一覧のキーはあるが空・ダイヤを入れる。期待: 「キーがある」と「行がある」は別。ダイヤは入れれば「ある」。
func test_updated_resources_has_flags_are_independent_of_rows() -> void:
	var updated := UpdatedResources.new()
	updated.has_items = true
	assert_bool(updated.has_items).is_true()
	assert_int(updated.items.size()).is_equal(0)
	updated.diamond = TrxDiamond.new("Apple", 1)
	assert_bool(updated.has_diamond()).is_true()
