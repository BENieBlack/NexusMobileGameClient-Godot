## TrxGacha（trx_gacha の行。login の一覧と draw 応答で共有）の単体テスト。
## 欠落・null・型違いの既定値、is_delete の 0/1、parse_list の捨て方を確かめる。
extends GdUnitTestSuite


## 前提: 全項目がある行（is_delete は偽、daily_reset_at つき。数値は float）。操作: from_dict。
## 期待: 型付きで読め、整数は int になる。
func test_reads_all_fields() -> void:
	var row := (
		TrxGacha
		. from_dict(
			{
				"mst_gacha_id": "g1",
				"current_step": 3.0,
				"daily_draw_count": 4.0,
				"total_draw_count": 14.0,
				"is_delete": false,
				"daily_reset_at": "2026-12-24T00:00:00+00:00",
			}
		)
	)
	assert_str(row.mst_gacha_id).is_equal("g1")
	assert_int(row.current_step).is_equal(3)
	assert_int(row.daily_draw_count).is_equal(4)
	assert_int(row.total_draw_count).is_equal(14)
	assert_bool(row.is_delete).is_false()
	assert_str(row.daily_reset_at).is_equal("2026-12-24T00:00:00+00:00")


## 前提: is_delete が 0・1・true・false・欠落・null。操作: from_dict。期待: 0・false・欠落・null は偽、1・true は真。
func test_is_delete_accepts_zero_one() -> void:
	var expected := {0: false, 1: true}
	for value: int in expected:
		(
			assert_bool(TrxGacha.from_dict({"mst_gacha_id": "g", "is_delete": value}).is_delete)
			. is_equal(expected[value])
		)
	assert_bool(TrxGacha.from_dict({"mst_gacha_id": "g", "is_delete": true}).is_delete).is_true()
	assert_bool(TrxGacha.from_dict({"mst_gacha_id": "g", "is_delete": null}).is_delete).is_false()
	assert_bool(TrxGacha.from_dict({"mst_gacha_id": "g"}).is_delete).is_false()


## 前提: ID だけの行・型違いの値の行。操作: from_dict。
## 期待: current_step は 1、回数は 0、daily_reset_at は空文字。mst_gacha_id が無い・空なら null。
func test_missing_and_wrong_types_use_defaults() -> void:
	var row := TrxGacha.from_dict({"mst_gacha_id": "g"})
	assert_int(row.current_step).is_equal(1)
	assert_int(row.daily_draw_count).is_equal(0)
	assert_int(row.total_draw_count).is_equal(0)
	assert_str(row.daily_reset_at).is_empty()
	var wrong := TrxGacha.from_dict(
		{"mst_gacha_id": "g", "current_step": "2", "daily_draw_count": null, "daily_reset_at": 7}
	)
	assert_int(wrong.current_step).is_equal(1)
	assert_int(wrong.daily_draw_count).is_equal(0)
	assert_str(wrong.daily_reset_at).is_empty()
	assert_object(TrxGacha.from_dict({})).is_null()
	assert_object(TrxGacha.from_dict({"mst_gacha_id": ""})).is_null()
	assert_object(TrxGacha.from_dict({"mst_gacha_id": null})).is_null()


## 前提: 辞書でない要素・ID が空の要素・重複 ID を含む配列。操作: parse_list。
## 期待: 読める行だけが入力の順で残り、重複は最初の 1 件を残す。
func test_parse_list_drops_invalid_and_duplicates() -> void:
	var rows := (
		TrxGacha
		. parse_list(
			[
				{"mst_gacha_id": "a", "current_step": 1},
				"x",
				{"mst_gacha_id": ""},
				{"mst_gacha_id": "b"},
				{"mst_gacha_id": "a", "current_step": 9},
			]
		)
	)
	assert_int(rows.size()).is_equal(2)
	assert_str(rows[0].mst_gacha_id).is_equal("a")
	assert_int(rows[0].current_step).is_equal(1)
	assert_str(rows[1].mst_gacha_id).is_equal("b")
