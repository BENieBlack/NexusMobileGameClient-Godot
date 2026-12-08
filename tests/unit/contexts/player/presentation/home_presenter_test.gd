## HomePresenter（ホーム画面。client_design.md 1-3 の状態表・3-4）の単体テスト: スタミナ・通貨の表示と再計算。
## 共通の準備・補助は HomePresenterSuite（home_presenter_suite.gd）。
extends HomePresenterSuite


## 前提: 全項目が揃った新規ユーザー（スタミナ 50 / 50・コイン 1000・ダイヤ 50）。期待: 設計 8-3 のケース 1 の表示。
func test_shows_full_player() -> void:
	var lists := _stamina(50)
	lists["trx_wallet_list"] = [{"mst_item_id": "coin", "free_amount": 1000}]
	lists["trx_item_list"] = [{"mst_item_id": "free_diamond", "free_amount": 50}]
	_login({"my_id": "ABCD1234", "name": "taro", "level": 1}, lists)
	var screen := await _show_home()
	assert_str(_text(screen, LEVEL)).is_equal("Lv.1")
	assert_str(_text(screen, STAMINA)).is_equal("50 / 50")
	assert_str(_open_popup(screen)).is_equal("スタミナは満タンです")
	assert_str(_text(screen, COIN)).is_equal("1,000")
	assert_str(_text(screen, DIAMOND)).is_equal("50")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_true()


## 前提: 未ログイン。期待: レベル・スタミナ・コイン・ダイヤは「-」。タイマーは止まる（名前・ID の枠は無い）。
func test_not_logged_in() -> void:
	var screen := await _show_home()
	for path in [LEVEL, STAMINA, COIN, DIAMOND]:
		assert_str(_text(screen, path)).is_equal("-")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_true()


## 前提: level なし・Coin 行なし。期待: 「Lv.-」・コイン 0。
func test_level_missing_no_coin_row() -> void:
	_login({"my_id": "a", "name": null}, {})
	var screen := await _show_home()
	assert_str(_text(screen, LEVEL)).is_equal("Lv.-")
	assert_str(_text(screen, COIN)).is_equal("0")
	assert_str(_text(screen, DIAMOND)).is_equal("0")
	assert_str(_text(screen, STAMINA)).is_equal("-")


## 前提: 起点から 100 秒経過・42 / 50。期待: 「42 / 50」と、ポップアップを開くと残り 200 秒（「次の回復まで 03:20」）。タイマーが動く。
func test_recovering_shows_remaining_time_and_runs_timer() -> void:
	_clock.now += 100
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	assert_str(_text(screen, STAMINA)).is_equal("42 / 50")
	assert_str(_open_popup(screen)).is_equal("次の回復まで 03:20")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_false()


## 前提: 回復中に時間が進み、最大値に達する。期待: tick で増え、50 / 50 で満タンの文に替わってタイマーが止まる。
func test_tick_updates_and_stops_at_max() -> void:
	_login({"my_id": "a", "level": 1}, _stamina(49))
	var screen := await _show_home()
	_clock.now += 300
	screen.refresh_stamina()
	assert_str(_text(screen, STAMINA)).is_equal("50 / 50")
	assert_str(_open_popup(screen)).is_equal("スタミナは満タンです")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_true()


## 前提: 現在値 55 > 最大 50。期待: 「55 / 50」（丸めない）で、残り時間なし・タイマー停止。
func test_over_max() -> void:
	_clock.now += 100000
	_login({"my_id": "a", "level": 1}, _stamina(55))
	var screen := await _show_home()
	assert_str(_text(screen, STAMINA)).is_equal("55 / 50")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_true()


## 前提: 最大値が分からない（mst_player_level なし）。期待: 「42 / --」・回復なし・タイマー停止。
func test_max_unknown() -> void:
	_levels.rows.clear()
	_clock.now += 100000
	_login({"my_id": "a", "level": 1, "name": "x"}, _stamina(42))
	var screen := await _show_home()
	assert_str(_text(screen, STAMINA)).is_equal("42 / --")
	assert_str(_open_popup(screen)).is_equal("回復までの時間は表示できません")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_true()


## 前提: 回復間隔が分からない（mst_config なし）。期待: 「42 / 50」のまま増えない・残り時間なし。
func test_interval_unknown() -> void:
	_config.rows.clear()
	_clock.now += 100000
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	assert_str(_text(screen, STAMINA)).is_equal("42 / 50")
	assert_str(_open_popup(screen)).is_equal("回復までの時間は表示できません")


## 前提: 最大値が分からない状態で開き、その後マスターが更新される（master_data_loaded）。
## 期待: 通知で表示値を作り直し、「42 / 50」になって回復が動き出す。
func test_master_update_reloads() -> void:
	var holder := CheckMasterDataUseCaseHolder.new()
	_levels.rows.clear()
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home(holder.master_data_loaded)
	assert_str(_text(screen, STAMINA)).is_equal("42 / --")
	_levels.rows[1] = 50
	holder.master_data_loaded.emit()
	assert_str(_text(screen, STAMINA)).is_equal("42 / 50")
	assert_bool((screen.get_node("StaminaTimer") as Timer).is_stopped()).is_false()


## 前提: ホームを閉じる（ツリーから外れる）。期待: タイマーとポップアップのタイマーが止まり、master_data_loaded の購読が外れる。
func test_exit_tree_cleans_up() -> void:
	var holder := CheckMasterDataUseCaseHolder.new()
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home(holder.master_data_loaded)
	var timer := screen.get_node("StaminaTimer") as Timer
	var popup_timer := _popup_timer(screen)
	_open_popup(screen)
	assert_bool(timer.is_stopped()).is_false()
	assert_bool(popup_timer.is_stopped()).is_false()
	remove_child(screen)
	assert_bool(timer.is_stopped()).is_true()
	assert_bool(popup_timer.is_stopped()).is_true()
	assert_int(holder.master_data_loaded.get_connections().size()).is_equal(0)
	screen.free()


## 復帰通知（RESUMED / FOCUS_IN）。期待: 経過した分をその場で一度に反映する。
func test_resume_recalculates_immediately() -> void:
	_login({"my_id": "a", "level": 1}, _stamina(40))
	var screen := await _show_home()
	_clock.now += 300 * 3
	screen.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_str(_text(screen, STAMINA)).is_equal("43 / 50")
	_clock.now += 300
	screen.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_str(_text(screen, STAMINA)).is_equal("44 / 50")


## 前提: 通貨が表示の最大値を超える。期待: 画面は「999,999,999+」「999,999+」（頭打ち）。値の合算は変わらない
## （HomeSummary は実際の値のまま。表示だけ頭打ち）。
func test_currency_is_capped_on_screen() -> void:
	var lists := _stamina(50)
	lists["trx_wallet_list"] = [{"mst_item_id": "coin", "free_amount": 1_500_000_000}]
	lists["trx_item_list"] = [{"mst_item_id": "free_diamond", "free_amount": 2_000_000}]
	_login({"my_id": "a", "level": 1}, lists)
	var screen := await _show_home()
	assert_str(_text(screen, COIN)).is_equal("999,999,999+")
	assert_str(_text(screen, DIAMOND)).is_equal("999,999+")
	var summary := GetHomeSummaryUseCase.new(_repository, _levels, _config).handle()
	assert_int(summary.coin).is_equal(1_500_000_000)
	assert_int(summary.diamond_total).is_equal(2_000_000)


## master_data_loaded と同じ形のシグナルを持つだけの入れ物（CheckMasterDataUseCase を組み立てずに済ませる）。
class CheckMasterDataUseCaseHolder:
	extends RefCounted
	signal master_data_loaded
