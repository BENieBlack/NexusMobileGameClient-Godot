## DrawGachaResponse（draw 応答の取り込み）の単体テスト。api.md 2.3 の例の JSON を固定の入力にして、
## next_step_info が null・trx_gacha 欠落・prize_list が空、型違いの扱い（D3）を確かめる。
extends GdUnitTestSuite

const EXAMPLE_JSON := """
{
  "prize_list": [
    {
      "content_type": "item", "content_mst_id": "potion", "content_option": null,
      "amount": 1, "rarity": 1, "is_guaranteed": false
    }
  ],
  "current_step": 1,
  "daily_draw_count": 1,
  "total_draw_count": 1,
  "has_next_step": false,
  "next_step_info": null,
  "trx_gacha": {
    "mst_gacha_id": "gacha_001", "current_step": 1, "daily_draw_count": 1,
    "total_draw_count": 1, "is_delete": false, "daily_reset_at": "2026-12-24T00:00:00+00:00"
  },
  "updated_resources": {
    "trx_item_list": [
      { "mst_item_id": "potion", "free_amount": 4, "paid_amount": 0, "is_delete": false }
    ]
  }
}
"""


func _example() -> Dictionary:
	var parsed: Variant = JSON.parse_string(EXAMPLE_JSON)
	return parsed


## 前提: api.md 2.3 の例（ステップ式でない 1 回）。操作: from_dict → to_domain。
## 期待: 景品 1 件・next_step は null・trx_gacha（daily_reset_at つき）・updated_resources の item が取り込める。
func test_api_example_is_imported() -> void:
	var result := DrawGachaResponse.from_dict(_example()).to_domain()
	assert_bool(result.ok).is_true()
	assert_int(result.prizes.size()).is_equal(1)
	var prize := result.prizes[0]
	assert_str(prize.content_type).is_equal("item")
	assert_str(prize.content_mst_id).is_equal("potion")
	assert_int(prize.amount).is_equal(1)
	assert_int(prize.rarity).is_equal(1)
	assert_bool(prize.is_guaranteed).is_false()
	assert_object(result.next_step).is_null()
	assert_str(result.trx_gacha.mst_gacha_id).is_equal("gacha_001")
	assert_str(result.trx_gacha.daily_reset_at).is_equal("2026-12-24T00:00:00+00:00")
	assert_bool(result.updated_resources.has_items).is_true()
	assert_int(result.updated_resources.items[0].free_amount).is_equal(4)


## 前提: has_next_step が真で next_step_info あり（draw_count は float で来る）。操作: from_dict。
## 期待: GachaNextStep が整数で読める。
func test_next_step_is_read_as_int() -> void:
	var data := _example()
	data["has_next_step"] = true
	data["next_step_info"] = {"step_number": 2.0, "draw_count": 10.0}
	var step := DrawGachaResponse.from_dict(data).next_step
	assert_int(step.step_number).is_equal(2)
	assert_int(step.draw_count).is_equal(10)


## 前提: has_next_step が偽なのに next_step_info が入っている（ループ無しの最終ステップ。api.md 2.3 の注）。
## 期待: next_step は null（結果に「次はステップ」を出さない）。真でも next_step_info が null・型違いなら null。
func test_next_step_requires_flag_and_valid_info() -> void:
	var data := _example()
	data["has_next_step"] = false
	data["next_step_info"] = {"step_number": 2, "draw_count": 10}
	assert_object(DrawGachaResponse.from_dict(data).next_step).is_null()
	data["has_next_step"] = true
	data["next_step_info"] = null
	assert_object(DrawGachaResponse.from_dict(data).next_step).is_null()
	data["next_step_info"] = "x"
	assert_object(DrawGachaResponse.from_dict(data).next_step).is_null()
	data["next_step_info"] = {"step_number": "2"}
	assert_object(DrawGachaResponse.from_dict(data).next_step).is_null()


## 前提: trx_gacha が欠落・null・辞書でない・ID なし。操作: from_dict。
## 期待: trx_gacha は null（状態を更新しない）。ほかの項目（景品）は読める。
func test_missing_trx_gacha_is_null_but_result_stays() -> void:
	for value: Variant in [null, "x", {}, {"mst_gacha_id": ""}]:
		var data := _example()
		data["trx_gacha"] = value
		var result := DrawGachaResponse.from_dict(data).to_domain()
		assert_object(result.trx_gacha).is_null()
		assert_int(result.prizes.size()).is_equal(1)
	var data := _example()
	data.erase("trx_gacha")
	assert_object(DrawGachaResponse.from_dict(data).trx_gacha).is_null()


## 前提: prize_list が空・欠落・null・配列でない。操作: from_dict。期待: 景品は空（UseCase が汎用の失敗にする）。
func test_empty_or_missing_prize_list_is_empty() -> void:
	for value: Variant in [[], null, "x"]:
		var data := _example()
		data["prize_list"] = value
		assert_array(DrawGachaResponse.from_dict(data).prizes).is_empty()
	var data := _example()
	data.erase("prize_list")
	assert_array(DrawGachaResponse.from_dict(data).prizes).is_empty()


## 前提: 景品の項目の欠落・型違い・数値の ID・確定の行・辞書でない要素。操作: from_dict。
## 期待: 順を保つ。amount・rarity は 0、content_mst_id は文字列化、辞書でない要素は捨てる。
func test_prize_fields_defaults_and_order() -> void:
	var data := _example()
	data["prize_list"] = [
		{
			"content_type": "unit",
			"content_mst_id": 12,
			"amount": 2.0,
			"rarity": 5.0,
			"is_guaranteed": true
		},
		"x",
		{"content_type": "equipment", "content_mst_id": "e1", "content_option": {"grade": 1}},
	]
	var prizes := DrawGachaResponse.from_dict(data).prizes
	assert_int(prizes.size()).is_equal(2)
	assert_str(prizes[0].content_mst_id).is_equal("12")
	assert_int(prizes[0].amount).is_equal(2)
	assert_int(prizes[0].rarity).is_equal(5)
	assert_bool(prizes[0].is_guaranteed).is_true()
	assert_str(prizes[1].content_type).is_equal("equipment")
	assert_int(prizes[1].amount).is_equal(0)
	assert_bool(prizes[1].is_guaranteed).is_false()


## 前提: updated_resources が欠落・null・[]、is_delete が 0/1。操作: from_dict。
## 期待: 何も持たない値（現状維持）。trx_gacha の is_delete 1 は真。
func test_updated_resources_missing_and_is_delete_int() -> void:
	for value: Variant in [null, []]:
		var data := _example()
		data["updated_resources"] = value
		var updated := DrawGachaResponse.from_dict(data).updated_resources
		assert_bool(updated.has_items).is_false()
	var data := _example()
	data.erase("updated_resources")
	assert_bool(DrawGachaResponse.from_dict(data).updated_resources.has_items).is_false()
	data["trx_gacha"]["is_delete"] = 1
	assert_bool(DrawGachaResponse.from_dict(data).trx_gacha.is_delete).is_true()


## 前提: トップレベルの daily_draw_count が trx_gacha と食い違う。操作: from_dict。
## 期待: trx_gacha の値を採る（状態の更新にトップレベルを使わない）。
func test_top_level_counts_do_not_override_trx_gacha() -> void:
	var data := _example()
	data["daily_draw_count"] = 11
	data["total_draw_count"] = 11
	var result := DrawGachaResponse.from_dict(data).to_domain()
	assert_int(result.trx_gacha.daily_draw_count).is_equal(1)
	assert_int(result.trx_gacha.total_draw_count).is_equal(1)
