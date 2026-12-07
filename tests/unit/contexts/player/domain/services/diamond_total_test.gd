## DiamondTotal と CoinAmount の単体テスト（home-player-info 4 節。free-diamond-item 2 節で暫定項を削除）。
## 入力は型付きの行（S5b）。応答の辞書の形（旧キー・null）は UpdatedResourcesResponse を通して確かめる。
extends GdUnitTestSuite


func _items(rows: Array) -> Array[TrxItem]:
	return UpdatedResourcesResponse.from_variant({"trx_item_list": rows}).items


func _diamond(row: Variant) -> TrxDiamond:
	return UpdatedResourcesResponse.from_variant({"trx_diamond": row}).diamond


func _wallets(rows: Array) -> Array[TrxWallet]:
	return UpdatedResourcesResponse.from_variant({"trx_wallet_list": rows}).wallets


## 前提: 有償 30・free_diamond 50。期待: 80（有償 + 無償の 2 経路だけ）。
func test_sums_paid_and_free_diamond_item() -> void:
	var items: Array[TrxItem] = [TrxItem.new("free_diamond", 50, 0)]
	assert_int(DiamondTotal.calculate(TrxDiamond.new("Apple", 30), items)).is_equal(80)


## 前提: diamond が無い（null）・free_diamond 50。期待: 50（有償 0 で無償だけ出る）。
func test_diamond_null_shows_item_only() -> void:
	var items: Array[TrxItem] = [TrxItem.new("free_diamond", 50)]
	assert_int(DiamondTotal.calculate(null, items)).is_equal(50)


## 前提: diamond だけ（free_diamond の行なし）。期待: 有償だけ。
func test_paid_only_without_free_diamond_row() -> void:
	assert_int(DiamondTotal.calculate(TrxDiamond.new("Apple", 12), [])).is_equal(12)


## 前提: 応答の trx_diamond に旧キー free_amount 100 が付いている（旧サーバー・誤配信）。
## 期待: 足さない（有償 7 のまま）。無償を trx_item に集約したので、二重に数える回帰を防ぐ（変換が読まない）。
func test_ignores_legacy_free_amount_key() -> void:
	var diamond := _diamond({"paid_amount": 7, "free_amount": 100, "platform": "Apple"})
	assert_int(DiamondTotal.calculate(diamond, [])).is_equal(7)
	var items: Array[TrxItem] = [TrxItem.new("free_diamond", 5)]
	assert_int(DiamondTotal.calculate(diamond, items)).is_equal(12)


## 前提: free_diamond の行が free_amount 0 で残っている（使い切った後）。期待: 0 加算（有償だけ）。
func test_free_diamond_row_with_zero_amount() -> void:
	var items: Array[TrxItem] = [TrxItem.new("free_diamond", 0)]
	assert_int(DiamondTotal.calculate(TrxDiamond.new("Apple", 30), items)).is_equal(30)
	assert_int(DiamondTotal.calculate(null, items)).is_equal(0)


## 前提: trx_item の paid_amount と他の mst_item_id の行。期待: 足さない（paid_amount と別アイテムは無視）。
func test_does_not_add_item_paid_amount_or_other_items() -> void:
	var items: Array[TrxItem] = [TrxItem.new("free_diamond", 5, 999), TrxItem.new("gold", 777)]
	assert_int(DiamondTotal.calculate(TrxDiamond.new("Apple", 10), items)).is_equal(15)


## 前提: 空・行なし。期待: 0。
func test_empty_is_zero() -> void:
	assert_int(DiamondTotal.calculate(null, [])).is_equal(0)


## 前提: 削除行。期待: diamond・free_diamond とも除く。削除でない行は足す。
func test_deleted_rows_are_excluded() -> void:
	var diamond := TrxDiamond.new("Apple", 20, true)
	var items: Array[TrxItem] = [
		TrxItem.new("free_diamond", 40, 0, true), TrxItem.new("free_diamond", 3, 0, false)
	]
	assert_int(DiamondTotal.calculate(diamond, items)).is_equal(3)


## 前提: 応答の数量が null・float。期待: 落ちずに 0 扱い・float は整数（変換の段階で直る）。
func test_null_and_float_amounts_from_response() -> void:
	var items := _items([{"mst_item_id": "free_diamond", "free_amount": null}])
	(
		assert_int(
			DiamondTotal.calculate(_diamond({"platform": "Apple", "paid_amount": null}), items)
		)
		. is_equal(0)
	)
	var floats := _items([{"mst_item_id": "free_diamond", "free_amount": 3.0}])
	(
		assert_int(
			DiamondTotal.calculate(_diamond({"platform": "Apple", "paid_amount": 20.0}), floats)
		)
		. is_equal(23)
	)


## Coin: coin の行の free_amount だけ。paid_amount は足さない・他の行は見ない・行なしは 0・削除行は除く。
func test_coin_amount() -> void:
	var wallet: Array[TrxWallet] = [
		TrxWallet.new("coin", 1000, 50),
		TrxWallet.new("gold", 5),
		TrxWallet.new("coin", 9, 0, true),
	]
	assert_int(CoinAmount.calculate(wallet)).is_equal(1000)
	assert_int(CoinAmount.calculate([])).is_equal(0)
	(
		assert_int(CoinAmount.calculate(_wallets([{"mst_item_id": "gold", "free_amount": 1}])))
		. is_equal(0)
	)
	(
		assert_int(CoinAmount.calculate(_wallets([{"mst_item_id": "coin", "free_amount": 1000.0}])))
		. is_equal(1000)
	)
