## GachaPresenter（gacha client_design.md 1-1・1-4〜1-6）の単体テスト: 一覧・詳細・引けない理由・排出率・戻る。
## 共通の準備・補助は GachaPresenterSuite。
extends GachaPresenterSuite


## 前提: マスターの並びが g_low・g_high（get_all の順）で、保持は逆順の 2 件。操作: 画面を開く。
## 期待: 通信せず（draw・login なし）、マスターの並び（sort_desc 降順）で行が出る。上限のある行にだけ「本日 N / M 回」。
func test_list_follows_master_order_and_shows_daily() -> void:
	_mst.rows = [
		FakeGachaRepositories.mst_gacha("g_high", 10), FakeGachaRepositories.mst_gacha("g_low")
	]
	_state.replace_all([TrxGacha.new("g_low"), TrxGacha.new("g_high", 1, 4)], "")
	var screen := await _show()
	var rows := _rows(screen)
	assert_int(rows.size()).is_equal(2)
	assert_str((rows[0] as GachaRow).mst_gacha_id).is_equal("g_high")
	assert_str((rows[1] as GachaRow).mst_gacha_id).is_equal("g_low")
	assert_str((rows[0].get_node("Margin/VBox/DailyLabel") as Label).text).is_equal("本日 4 / 10 回")
	assert_bool((rows[1].get_node("Margin/VBox/DailyLabel") as Label).visible).is_false()
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.LIST)
	assert_array(_api.calls).is_empty()
	assert_array(_login.keys).is_empty()


## 前提: 保持が空（開催中のガチャなし）。操作: 画面を開く。期待: 「開催中のガチャはありません」だけが出る。
func test_empty_shows_empty_box() -> void:
	_state.replace_all([], "")
	var screen := await _show()
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.EMPTY)
	assert_bool((_node(screen, EMPTY_BOX) as Control).visible).is_true()
	assert_str(_text(screen, EMPTY_LABEL)).is_equal("開催中のガチャはありません")
	assert_bool((_node(screen, ROW_LIST).get_parent() as Control).visible).is_false()


## 前提: 一覧。操作: 行をタップ。期待: 詳細に切り替わり（一覧は隠れる）、タイトル・「1 回」「10 回」と消費、所持ダイヤが出る。
## 所持 500 で 1 回（150）は押せ、10 回（1500）は足りないので押せない。
func test_row_opens_detail_with_costs() -> void:
	var screen := await _show_detail()
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.DETAIL)
	assert_bool((_node(screen, DETAIL_AREA) as Control).visible).is_true()
	assert_str(_text(screen, DETAIL + "DetailTitle")).is_equal("title_g1")
	assert_str((_node(screen, DRAW1) as Button).text).is_equal("1 回\nダイヤ ×150")
	assert_str((_node(screen, DRAW10) as Button).text).is_equal("10 回\nダイヤ ×1500")
	assert_bool(_is_disabled(screen, DRAW1)).is_false()
	assert_bool(_is_disabled(screen, DRAW10)).is_true()
	assert_str(_text(screen, SHORTAGE)).is_equal("ダイヤが足りません")
	assert_str(_text(screen, DIAMOND)).is_equal("ダイヤ 500")


## 前提: 日次の上限 10 で 9 回引き済み、所持 100。操作: 詳細を開く。
## 期待: 理由の優先順位（日次の上限 > 足りない）で、10 連は「本日の上限に達しています」。1 回は上限内（9 + 1）だが所持が足りない。
## 表示は優先の高い理由 1 つ（上限）で、どちらのボタンも押せない。
func test_block_reason_priority_daily_limit_over_shortage() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 10)]
	_state.replace_all([TrxGacha.new("g1", 1, 9)], "")
	_set_diamond(100)
	var screen := await _show_detail()
	assert_str(_text(screen, DAILY)).is_equal("本日 9 / 10 回")
	assert_bool(_is_disabled(screen, DRAW1)).is_true()
	assert_bool(_is_disabled(screen, DRAW10)).is_true()
	assert_str(_text(screen, SHORTAGE)).is_equal("本日の上限に達しています")


## 前提: 上限なし・所持 100（1 回も足りない）。期待: 理由は「ダイヤが足りません」。item の消費ならアイテムの文言。
func test_block_reason_shortage_text_by_cost_type() -> void:
	_set_diamond(100)
	var screen := await _show_detail()
	assert_str(_text(screen, SHORTAGE)).is_equal("ダイヤが足りません")
	_detail.cost_result = GachaMasterRowsResult.of_costs(
		[FakeGachaRepositories.cost("c1", 1, "item", 1, "ticket")]
	)
	var other := await _show_detail()
	assert_str(_text(other, SHORTAGE)).is_equal("アイテムが足りません")
	assert_str((_node(other, DRAW1) as Button).text).contains("アイテム (ID:ticket) ×1")


## 前提: 消費のマスターが読めない。期待: 引くボタンは出ず、「ガチャの情報を読み込めませんでした」（再試行なし）。
func test_unreadable_cost_master_shows_notice_without_draw_buttons() -> void:
	_detail.cost_result = GachaMasterRowsResult.unreadable()
	var screen := await _show_detail()
	assert_bool((_node(screen, DRAW1) as Button).visible).is_false()
	assert_bool((_node(screen, DRAW10) as Button).visible).is_false()
	assert_str(_text(screen, SHORTAGE)).is_equal("ガチャの情報を読み込めませんでした")
	assert_bool((_node(screen, RETRY) as Button).visible).is_false()


## 前提: 排出率が 300・1250（1/10000）。操作: 「排出率」。
## 期待: 部品が開き、% は換算した値（3%・12.5%）で降順のまま。景品の一覧は出ない。「閉じる」で閉じる。
func test_rates_overlay_shows_percentages() -> void:
	var screen := await _show_detail()
	await _press(screen, RATES_BUTTON)
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.RATES)
	var rates: GachaRates = _node(screen, RATES)
	assert_array(rates.percent_texts()).is_equal(["3%", "12.5%"])
	await _press(screen, RATES + "/VBox/CloseButton")
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)


## 前提: 排出率が読めない。期待: 「排出率」のボタンが無効で「排出率を表示できません」になり、押しても部品は開かない。
func test_rates_unavailable_disables_button() -> void:
	_detail.rate_result = GachaMasterRowsResult.unreadable()
	var screen := await _show_detail()
	assert_bool(_is_disabled(screen, RATES_BUTTON)).is_true()
	assert_str((_node(screen, RATES_BUTTON) as Button).text).is_equal("排出率を表示できません")
	screen._on_rates_pressed()
	assert_int(screen.current_overlay()).is_equal(GachaOverlayFlow.Overlay.NONE)


## 前提: 詳細を開いている。操作: 「一覧へ」・「戻る」・Android の戻る操作。
## 期待: 詳細では一覧へ戻る（ホームへは行かない）。一覧では「戻る」でホームへ 1 回だけ（連打しても 1 回）。
func test_back_navigation() -> void:
	var screen := await _show_detail()
	await _press(screen, TO_LIST)
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.LIST)
	_rows(screen)[0].pressed.emit()
	await get_tree().process_frame
	screen.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_int(screen.current_view()).is_equal(GachaPresenter.View.LIST)
	assert_array(_router.calls).is_empty()
	await _press(screen, BACK)
	await _press(screen, BACK)
	assert_array(_router.calls).is_equal(["home"])
