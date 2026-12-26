## LoginResponse（login 応答の取り込み）の単体テスト。null と欠落を同じに扱う規則（D3）と、
## 型付きの player（SysPlayer・所持データ 3 種・単数の trx_diamond）・ログインボーナスの変換を確かめる。
## ユニット・装備は読まない（保持をやめた。設計 2-2）。
extends GdUnitTestSuite


func _full_body() -> Dictionary:
	return {
		"sys_player":
		{
			"my_id": "abc",
			"name": "taro",
			"level": 1,
			"level_exp": 20.0,
			"vip_point": 3,
			"total_paid_amount": "0.00",
			"last_login_at": "2026-11-14 02:03:19",
		},
		"trx_unit_list": [{"trx_unit_id": "u1"}],
		"trx_item_list": [{"mst_item_id": "potion"}, {"mst_item_id": "ether"}],
		"trx_wallet_list": [{"mst_item_id": "gold"}],
		"trx_diamond": {"platform": "Apple", "paid_amount": 30},
		"trx_equipment_list": [{"trx_equipment_id": "e1"}],
		"trx_stamina_list": [{"type": "main", "recovery_rate_multiplier": "1.00"}],
		"login_bonus_list":
		[
			{
				"unique_id": "x",
				"type": "gold",
				"id": "gold",
				"amount": 5000.0,
				"expire_at": null,
				"metadata": null
			}
		],
	}


## 前提: 9 項目すべてがある応答。操作: from_dict → to_domain。
## 期待: sys_player の項目と所持データ 3 種・ダイヤの件数が型付きで取り込め、ログインボーナスの型（amount は int、null は空）も読める。
func test_full_response_is_imported() -> void:
	var result := LoginResponse.from_dict(_full_body()).to_domain()

	assert_bool(result.ok).is_true()
	var player := result.player
	assert_str(player.sys_player.my_id).is_equal("abc")
	assert_str(player.sys_player.name).is_equal("taro")
	assert_int(player.sys_player.level).is_equal(1)
	assert_int(player.sys_player.level_exp).is_equal(20)
	assert_int(player.sys_player.vip_point).is_equal(3)
	assert_int(player.sys_player.total_paid_amount).is_equal(0)
	assert_str(player.sys_player.last_login_at).is_equal("2026-11-14 02:03:19")
	assert_int(player.items.size()).is_equal(2)
	assert_str(player.items[1].mst_item_id).is_equal("ether")
	assert_int(player.wallets.size()).is_equal(1)
	assert_int(player.staminas.size()).is_equal(1)
	assert_str(player.staminas[0].recovery_rate_multiplier).is_equal("1.00")
	assert_int(player.diamond.paid_amount).is_equal(30)
	assert_int(result.login_bonuses.size()).is_equal(1)
	var bonus := result.login_bonuses[0]
	assert_str(bonus.type).is_equal("gold")
	assert_int(bonus.amount).is_equal(5000)
	assert_str(bonus.expire_at).is_empty()
	assert_dict(bonus.metadata).is_empty()
	assert_bool(bonus.has_grade()).is_false()


## 前提: 一覧のキーが null のもの・欠落しているもの・sys_player が null。操作: from_dict。
## 期待: 落ちずに、一覧は空、sys_player は既定値（level は -1）、trx_diamond は null になる（D3）。
func test_null_and_missing_are_treated_the_same() -> void:
	var response := LoginResponse.from_dict(
		{"sys_player": null, "trx_item_list": null, "login_bonus_list": null}
	)
	var player := response.player
	assert_str(player.sys_player.my_id).is_equal("")
	assert_int(player.sys_player.level).is_equal(-1)
	assert_array(player.items).is_empty()
	assert_array(player.wallets).is_empty()
	assert_array(player.staminas).is_empty()
	assert_object(player.diamond).is_null()
	assert_array(response.login_bonus_list).is_empty()


## 前提: 空の辞書（全項目が欠落）。期待: 全部空で成功の結果になる。
func test_empty_body_gives_empty_success() -> void:
	var result := LoginResponse.from_dict({}).to_domain()
	assert_bool(result.ok).is_true()
	assert_str(result.player.sys_player.my_id).is_equal("")
	assert_array(result.login_bonuses).is_empty()


## 前提: sys_player の項目が型違い（name が null・level が文字列・数量が文字列）。期待: name は空文字、level は -1、数量は 0。
## level が float（JSON の数値）なら整数になる。
func test_sys_player_wrong_types_use_defaults() -> void:
	var broken := (
		LoginResponse
		. from_dict(
			{
				"sys_player":
				{"my_id": null, "name": null, "level": "x", "vip_point": "1", "last_login_at": 5}
			}
		)
		. player
		. sys_player
	)
	assert_str(broken.my_id).is_equal("")
	assert_str(broken.name).is_equal("")
	assert_int(broken.level).is_equal(-1)
	assert_int(broken.vip_point).is_equal(0)
	assert_str(broken.last_login_at).is_equal("")
	(
		assert_int(LoginResponse.from_dict({"sys_player": {"level": 7.0}}).player.sys_player.level)
		. is_equal(7)
	)


## 前提: 主キーの無い行・辞書でない行が混ざる一覧。期待: その行は捨て、読める行だけ残る。
func test_unreadable_rows_are_dropped() -> void:
	var player := (
		LoginResponse
		. from_dict(
			{
				"trx_item_list":
				[{"free_amount": 1}, "x", null, {"mst_item_id": "a", "free_amount": 2.0}]
			}
		)
		. player
	)
	assert_int(player.items.size()).is_equal(1)
	assert_int(player.items[0].free_amount).is_equal(2)


## 前提: metadata に grade がある受取と、is_paid だけの受取、壊れた要素。操作: from_dict。
## 期待: 壊れた要素は捨て、has_grade は grade キーがあるときだけ真（表示は「あるときだけ」。0 節 l）。
func test_metadata_grade_detection() -> void:
	var body := {
		"login_bonus_list":
		[
			{"unique_id": "1", "type": "unit", "id": "u", "amount": 1, "metadata": {"grade": 3}},
			{
				"unique_id": "2",
				"type": "gold",
				"id": "g",
				"amount": 1,
				"metadata": {"is_paid": true}
			},
			"壊れた要素",
		]
	}
	var bonuses := LoginResponse.from_dict(body).login_bonus_list
	assert_int(bonuses.size()).is_equal(2)
	assert_bool(bonuses[0].has_grade()).is_true()
	assert_bool(bonuses[1].has_grade()).is_false()


## 前提: trx_diamond が null・キー無し・型違い（旧形式の配列）・空の辞書。操作: from_dict。
## 期待: どれも null（有償ダイヤの行が無い = 0 として扱える）。
func test_trx_diamond_null_missing_or_wrong_type_is_null() -> void:
	assert_object(LoginResponse.from_dict({"trx_diamond": null}).player.diamond).is_null()
	assert_object(LoginResponse.from_dict({}).player.diamond).is_null()
	assert_object(LoginResponse.from_dict({"trx_diamond": {}}).player.diamond).is_null()
	(
		assert_object(LoginResponse.from_dict({"trx_diamond": [{"paid_amount": 1}]}).player.diamond)
		. is_null()
	)


## 前提: 旧キー trx_diamond_list だけがある応答。操作: from_dict。期待: 読まない（diamond は null）。
func test_legacy_trx_diamond_list_is_not_read() -> void:
	var response := LoginResponse.from_dict({"trx_diamond_list": [{"paid_amount": 99}]})
	assert_object(response.player.diamond).is_null()


## 前提: trx_diamond がある応答。操作: to_domain。期待: 結果の player.diamond に入る。
## offset は Date ヘッダー由来なので、本文からは作られない（既定の 0・無効）。
func test_to_domain_carries_diamond_without_server_time() -> void:
	var result := LoginResponse.from_dict({"trx_diamond": {"paid_amount": 5}}).to_domain()
	assert_int(result.player.diamond.paid_amount).is_equal(5)
	assert_int(result.player.server_time_offset_seconds).is_equal(0)
	assert_bool(result.player.has_server_time).is_false()


## 前提: 新キー無しの旧応答（login_bonus_calendar・vip_login_bonus_calendar が無い）。
## 期待: login_bonus_calendars が空（両方 null）、login_bonus_list は従来どおり。
func test_old_response_without_calendar_keys_has_empty_calendars() -> void:
	var result := LoginResponse.from_dict(_full_body()).to_domain()
	assert_bool(result.login_bonus_calendars.has_any()).is_false()
	assert_int(result.login_bonuses.size()).is_equal(1)
	assert_int(result.login_bonuses[0].amount).is_equal(5000)


## 前提: 新キーがある応答（通常は有効、VIP は null）。期待: 段の進捗が載り、既存の項目は変わらない。
func test_calendar_keys_are_imported_and_existing_fields_unchanged() -> void:
	var body := _full_body()
	body["login_bonus_calendar"] = {
		"mst_login_bonus_id": "lb1",
		"last_received_day": 2,
		"is_granted_today": true,
		"is_granted_now": true,
	}
	body["vip_login_bonus_calendar"] = null
	var result := LoginResponse.from_dict(body).to_domain()
	assert_str(result.login_bonus_calendars.normal.mst_id).is_equal("lb1")
	assert_int(result.login_bonus_calendars.normal.last_day).is_equal(2)
	assert_object(result.login_bonus_calendars.vip).is_null()
	assert_str(result.player.sys_player.my_id).is_equal("abc")
	assert_int(result.login_bonuses.size()).is_equal(1)


## 前提: information_list が有る（辞書 2 件）。期待: SysInformation に直って LoginDataResult に載る。
func test_information_list_is_converted_to_sys_information() -> void:
	var body := _full_body()
	body["information_list"] = [{"sys_information_id": 1, "title": "a"}, {"sys_information_id": 2}]
	var result := LoginResponse.from_dict(body).to_domain()
	assert_int(result.information_list.size()).is_equal(2)
	assert_int(result.information_list[0].id).is_equal(1)


## 前提: information_list が無い・null・配列でない。期待: 空（既存の項目は同じように読める）。
func test_information_list_missing_null_or_wrong_type_is_empty() -> void:
	var missing := _full_body()
	var with_null := _full_body()
	with_null["information_list"] = null
	var wrong := _full_body()
	wrong["information_list"] = "x"
	for body: Dictionary in [missing, with_null, wrong]:
		var result := LoginResponse.from_dict(body).to_domain()
		assert_array(result.information_list).is_empty()
		assert_str(result.player.sys_player.my_id).is_equal("abc")
		assert_int(result.player.items.size()).is_equal(2)
		assert_int(result.login_bonuses.size()).is_equal(1)


## 前提: 辞書でない要素が混ざる。期待: 辞書の要素だけ残る。
func test_information_list_drops_non_dictionary_elements() -> void:
	var body := _full_body()
	body["information_list"] = [1, {"sys_information_id": 3}, "x", null]
	var result := LoginResponse.from_dict(body).to_domain()
	assert_int(result.information_list.size()).is_equal(1)
	assert_int(result.information_list[0].id).is_equal(3)


## 前提: ID が数値でない行・重複 ID が混ざる。期待: その行を捨て、重複は最初の 1 件だけ残る（順序は入力のまま）。
func test_information_list_drops_unreadable_and_duplicate_rows() -> void:
	var body := _full_body()
	body["information_list"] = [
		{"sys_information_id": 5, "title": "first"},
		{"title": "no id"},
		{"sys_information_id": 5, "title": "dup"},
		{"sys_information_id": 6},
	]
	var result := LoginResponse.from_dict(body).to_domain()
	assert_int(result.information_list.size()).is_equal(2)
	assert_str(result.information_list[0].title).is_equal("first")
	assert_int(result.information_list[1].id).is_equal(6)


## 前提: api.md 3.2 の例（trx_gacha_list 2 件・daily_reset_at）。操作: from_dict → to_domain。
## 期待: TrxGacha の配列と daily_reset_at が結果に載り、行ごとの daily_reset_at は空（login の行には来ない）。
func test_gacha_list_and_daily_reset_at_are_imported() -> void:
	var result := (
		LoginResponse
		. from_dict(
			{
				"trx_gacha_list":
				[
					{
						"mst_gacha_id": "gacha_001",
						"current_step": 2,
						"daily_draw_count": 1,
						"total_draw_count": 11,
						"is_delete": false
					},
					{
						"mst_gacha_id": "gacha_002",
						"current_step": 1,
						"daily_draw_count": 0,
						"total_draw_count": 0,
						"is_delete": 0
					},
				],
				"daily_reset_at": "2026-12-24T00:00:00+00:00",
				"unknown_key": {"x": 1},
			}
		)
		. to_domain()
	)
	assert_int(result.trx_gacha_list.size()).is_equal(2)
	assert_str(result.trx_gacha_list[0].mst_gacha_id).is_equal("gacha_001")
	assert_int(result.trx_gacha_list[0].current_step).is_equal(2)
	assert_int(result.trx_gacha_list[0].total_draw_count).is_equal(11)
	assert_str(result.trx_gacha_list[0].daily_reset_at).is_empty()
	assert_str(result.daily_reset_at).is_equal("2026-12-24T00:00:00+00:00")


## 前提: trx_gacha_list が無い・空・null・配列でない、daily_reset_at が欠落・null・数値。
## 操作: from_dict。期待: 一覧は空、daily_reset_at は空文字（旧サーバー・ガチャ無しの環境。D3）。既存の項目は変わらない。
func test_gacha_list_missing_empty_or_null_gives_empty() -> void:
	for body: Dictionary in [
		{},
		{"trx_gacha_list": []},
		{"trx_gacha_list": null, "daily_reset_at": null},
		{"trx_gacha_list": "x", "daily_reset_at": 5},
	]:
		var response := LoginResponse.from_dict(body)
		assert_array(response.trx_gacha_list).is_empty()
		assert_str(response.daily_reset_at).is_empty()
	var with_player := LoginResponse.from_dict({"sys_player": {"my_id": "abc"}})
	assert_str(with_player.player.sys_player.my_id).is_equal("abc")
