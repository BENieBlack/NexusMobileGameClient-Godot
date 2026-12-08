# gdlint: disable=max-public-methods
## HomePresenter（ホーム画面）の表示のテスト（client_design.md 1-3 の状態表・3-4）。
## 先頭の gdlint の指定は公開メソッド数の上限（20）を外すもの（ホームの画面のテストはケースが多い）。
## UseCase には本物を使い、Repository と時計だけ偽物にする（時計は固定）。
extends GdUnitTestSuite

const HOME_SCENE := "res://contexts/player/presentation/home/home.tscn"
const T0 := 1_800_000_000
const LAST_AT := "2027-01-15 08:00:00"
const TOP := "Margin/Root/TopBar/Row/"
const LEVEL := TOP + "LevelLabel"
const STAMINA := TOP + "StaminaBox/ValueRow/StaminaValueLabel"
const STAMINA_BOX := TOP + "StaminaBox"
const TAP := STAMINA_BOX + "/StaminaTapButton"
const LAYER := "StaminaPopupLayer"
const POPUP := LAYER + "/StaminaPopup"
const REMAIN := POPUP + "/StaminaRemainLabel"
const COIN := TOP + "CoinBox/CoinValueLabel"
const DIAMOND := TOP + "DiamondBox/DiamondValueLabel"
const NAV := "Margin/Root/Middle/"
const MAIL_BUTTON := NAV + "RightNav/MailButton"
const LOGIN_BONUS_BUTTON := NAV + "RightNav/LoginBonusButton"
const NOTICE_BUTTON := NAV + "LeftNav/NoticeButton"
const NOTIFICATION_BUTTON := NAV + "LeftNav/NotificationButton"

var _clock: FakeMstRepositories.FixedClock
var _levels: FakeMstRepositories.Level
var _config: FakeMstRepositories.Config
var _repository: LocalPlayerRepository
var _loaded := Signal()


func before_test() -> void:
	_clock = FakeMstRepositories.FixedClock.new()
	_clock.now = ServerDatetime.parse_to_unix(LAST_AT)
	_levels = FakeMstRepositories.Level.new()
	_levels.rows[1] = 50
	_config = FakeMstRepositories.Config.new()
	_config.put_int("stamina_recovery_interval_seconds", "300")
	_repository = LocalPlayerRepository.new()


func _login(sys_player: Dictionary, lists: Dictionary, diamond: Dictionary = {}) -> void:
	var body := lists.duplicate()
	body["sys_player"] = sys_player
	body["trx_diamond"] = diamond
	_repository.replace(PlayerFixtures.state(body))


func _stamina(current: int) -> Dictionary:
	return {
		"trx_stamina_list":
		[
			{
				"type": "normal",
				"current_stamina": current,
				"last_recovery_at": LAST_AT,
				"recovery_rate_multiplier": "1.00",
			}
		]
	}


func _show_home(master_loaded: Signal = Signal()) -> HomePresenter:
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		master_loaded
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


func _text(screen: Node, path: String) -> String:
	return (screen.get_node(path) as Label).text


## ポップアップを StaminaTapButton の押下で開き、その文を返す。
func _open_popup(screen: Node) -> String:
	(screen.get_node(TAP) as Button).pressed.emit()
	return _text(screen, REMAIN)


## OverlayHost（StaminaPopupLayer）が持つ自動で閉じるタイマー（5 秒・1 回きり）。
func _popup_timer(screen: Node) -> Timer:
	return (screen.get_node(LAYER) as Node).find_children("*", "Timer", false, false)[0] as Timer


func _popup_visible(screen: Node) -> bool:
	return (screen.get_node(LAYER) as Control).visible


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


## 前提: 導線ボタン（未読なし）。期待: 4 つとも文字なし・アイコン付き・読み上げ用の名前つき・押す領域 144 以上。
## 押下の接続は、メール・お知らせ・ログインボーナス・通知が 1 つずつ。
## バッジは数字なし（子の Label なし）。お知らせ・通知のバッジは未読が無いとき非表示（IN-P4）。
func test_nav_buttons_and_badges() -> void:
	_login({"my_id": "a"}, {})
	var screen := await _show_home()
	var expected := {
		MAIL_BUTTON: ["メール", "ui/nav_mail"],
		NOTICE_BUTTON: ["お知らせ", "ui/nav_info"],
		NOTIFICATION_BUTTON: ["通知", "ui/nav_bell"],
		LOGIN_BONUS_BUTTON: ["ログインボーナス", "ui/nav_calendar"],
	}
	for path: String in expected:
		var button := screen.get_node(path) as Button
		assert_str(button.text).is_equal("")
		assert_str(button.accessibility_name).is_equal(expected[path][0])
		assert_str(button.tooltip_text).is_equal(expected[path][0])
		assert_object(button.icon).is_same(ItemIconTable.texture_of(expected[path][1]))
		assert_bool(button.expand_icon).is_true()
		assert_float(button.custom_minimum_size.x).is_greater_equal(144.0)
		assert_float(button.custom_minimum_size.y).is_greater_equal(144.0)
	var mail := screen.get_node(MAIL_BUTTON) as Button
	var notice := screen.get_node(NOTICE_BUTTON) as Button
	var notification := screen.get_node(NOTIFICATION_BUTTON) as Button
	assert_int(mail.pressed.get_connections().size()).is_equal(1)
	assert_int(notice.pressed.get_connections().size()).is_equal(1)
	(
		assert_int((screen.get_node(LOGIN_BONUS_BUTTON) as Button).pressed.get_connections().size())
		. is_equal(1)
	)
	assert_int(notification.pressed.get_connections().size()).is_equal(1)
	assert_int(mail.get_node("MailBadge").get_child_count()).is_equal(0)
	assert_int(notice.get_node("NoticeBadge").get_child_count()).is_equal(0)
	assert_bool((notice.get_node("NoticeBadge") as Control).visible).is_false()
	assert_bool((notification.get_node("NotificationBadge") as Control).visible).is_false()


## 前提: ログイン済み。期待: 名前・ID の枠と、スタミナ・コイン・ダイヤの題のラベルがシーンに無い（文字の題は出さない）。
func test_removed_nodes_are_gone() -> void:
	_login({"my_id": "a", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	for path in [
		"Margin/Root/PlayerPanel",
		"Margin/Root/StaminaPanel",
		"Margin/Root/CurrencyRow",
		"Margin/Root/NavRow",
	]:
		assert_object(screen.get_node_or_null(path)).is_null()
	for node_name in ["NameLabel", "IdLabel", "StaminaTitle", "CoinTitle", "DiamondTitle"]:
		assert_object(screen.find_child(node_name, true, false)).is_null()


## 前提: ログイン済み。期待: 値のラベル（コイン・ダイヤ）とスタミナのタップ領域に読み上げ用の名前がある（画面の文字は無いため）。
func test_value_labels_have_accessibility_names() -> void:
	_login({"my_id": "a", "level": 1}, _stamina(50))
	var screen := await _show_home()
	var expected := {COIN: "コイン", DIAMOND: "ダイヤ"}
	for path: String in expected:
		assert_str((screen.get_node(path) as Label).accessibility_name).is_equal(expected[path])
	# スタミナは押せる部品（StaminaTapButton）に付け、押せることを説明に含める
	var tap := screen.get_node(TAP) as Button
	assert_str(tap.accessibility_name).is_equal("スタミナ")
	assert_str(tap.tooltip_text).is_equal("スタミナ")
	assert_str(tap.accessibility_description).is_equal("タップすると次の回復までの時間を表示します")


## 前提: 1080x1920 に置いたホーム。期待: StaminaTapButton が値の行（ValueRow）の全面を覆い、高さは値の行以上で、
## StaminaBox の矩形の内側。最小高さの強制はしない（最上段の高さを増やさない。H-U18）。
func test_tap_button_covers_stamina_row() -> void:
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	screen.size = Vector2(1080, 1920)
	await get_tree().process_frame
	await get_tree().process_frame
	var button := screen.get_node(TAP) as Button
	var box := screen.get_node(STAMINA_BOX) as Control
	var row := screen.get_node(STAMINA_BOX + "/ValueRow") as Control
	assert_bool(button.get_global_rect().encloses(row.get_global_rect())).is_true()
	assert_bool(box.get_global_rect().encloses(button.get_global_rect())).is_true()
	assert_float(button.custom_minimum_size.y).is_equal(0.0)
	assert_str(button.text).is_equal("")
	assert_int(row.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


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


## レイアウト: 1080x1920（論理の画面。project.godot の window/size と stretch で実機も同じ幅）のビューポートで、
## 最上段（TopBar）の中の要素（レベル・スタミナ・コイン・ダイヤ）が画面内に収まり、互いに重ならず、パネルの内側に入る。
## 全部が最大（Lv.100・999 / 999・999,999,999+・999,999+。設計 10-1 の H-U9・H-U20）でも、1 行に収まり、省略記号が出ない。
## 4 つの導線のボタンは画面内で、右の列は上からログインボーナス→メール、
## 左の列は上からお知らせ→通知。縦の列は最上段・互いに重ならない。
## 幅 720 の仮想の狭い画面は、文字 36 の最上段が収まらない（実測: 4 桁の値でも約 625 > 内側 624。5 桁で約 771）ので
## ここでは検査しない（導線の配置だけ home_nav_layout_test が 720 でも検査する）。実機の論理幅は常に 1080。
## 注意: ヘッドレスのレイアウトは実機と差が出うる（フォントの実寸など）。最終確認は静止画で行う。
## このテストは実機の確認の代わりにならない。
## 過去の見切れ（デスクトップの get_display_safe_area がモニター座標を返した）も、このテストでは検出できなかった。
func test_layout_fits_in_viewport() -> void:
	_levels.rows[100] = 999
	var amounts := {Vector2i(1080, 1920): 1_000_000_000}
	for size: Vector2i in amounts:
		var lists := _stamina(999)
		lists["trx_wallet_list"] = [{"mst_item_id": "coin", "free_amount": amounts[size]}]
		lists["trx_item_list"] = [{"mst_item_id": "free_diamond", "free_amount": 1_000_000}]
		_login({"my_id": "ABCD1234", "name": "ながいなまえのひと", "level": 100}, lists)
		var viewport := SubViewport.new()
		viewport.size = size
		viewport.disable_3d = true
		add_child(auto_free(viewport))
		var screen: HomePresenter = load(HOME_SCENE).instantiate()
		screen.setup(
			GetHomeSummaryUseCase.new(_repository, _levels, _config),
			GetStaminaDisplayUseCase.new(_repository, _clock)
		)
		viewport.add_child(screen)
		for i in range(3):
			await get_tree().process_frame
		var bounds := Rect2(Vector2.ZERO, Vector2(size))
		var top_bar := (screen.get_node("Margin/Root/TopBar") as Control).get_global_rect()
		var top_paths := [
			TOP + "LevelLabel",
			TOP + "StaminaBox",
			TOP + "CoinBox",
			TOP + "DiamondBox",
		]
		var nav_paths := [
			NOTICE_BUTTON,
			NOTIFICATION_BUTTON,
			LOGIN_BONUS_BUTTON,
			MAIL_BUTTON,
		]
		var rects: Dictionary = {}
		for path: String in ["Margin/Root/TopBar"] + top_paths + nav_paths:
			var rect := (screen.get_node(path) as Control).get_global_rect()
			rects[path] = rect
			(
				assert_bool(bounds.encloses(rect))
				. override_failure_message("%s が画面外: %s (%s)" % [path, rect, size])
				. is_true()
			)
		# 最上段の中の 4 つ: パネルの内側に入り、左から順に並んで互いに重ならない
		for i in range(top_paths.size()):
			(
				assert_bool(top_bar.encloses(rects[top_paths[i]]))
				. override_failure_message("%s が最上段からはみ出す (%s)" % [top_paths[i], size])
				. is_true()
			)
			if i > 0:
				assert_float(rects[top_paths[i - 1]].end.x).is_less_equal(
					rects[top_paths[i]].position.x
				)
		# 表示は最大の文字列で、値の文字が潰れていない（文字の幅が確保され、省略記号が出ない）
		assert_str(_text(screen, LEVEL)).is_equal("Lv.100")
		assert_str(_text(screen, STAMINA)).is_equal("999 / 999")
		assert_str(_text(screen, COIN)).is_equal("999,999,999+")
		assert_str(_text(screen, DIAMOND)).is_equal("999,999+")
		for path in [LEVEL, STAMINA, COIN, DIAMOND]:
			var label := screen.get_node(path) as Label
			var text_width := (
				label
				. get_theme_font("font")
				. get_string_size(
					label.text,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					label.get_theme_font_size("font_size")
				)
				. x
			)
			assert_float(label.size.x).is_greater_equal(text_width)
		# 左右の余白が一定（最上段の左端 = 48、右端 = 幅 - 48）
		assert_float(top_bar.position.x).is_equal_approx(48.0, 0.5)
		assert_float(top_bar.end.x).is_equal_approx(size.x - 48.0, 0.5)
		# 縦の列: 最上段より下で、左は上からお知らせ→通知、右は上からログインボーナス→メール
		for path in nav_paths:
			assert_float(rects[path].position.y).is_greater_equal(top_bar.end.y)
			assert_float(rects[path].size.x).is_greater_equal(144.0)
			assert_float(rects[path].size.y).is_greater_equal(144.0)
		assert_float(rects[NOTICE_BUTTON].end.y).is_less_equal(
			rects[NOTIFICATION_BUTTON].position.y
		)
		assert_float(rects[LOGIN_BONUS_BUTTON].end.y).is_less_equal(rects[MAIL_BUTTON].position.y)
		assert_float(rects[NOTICE_BUTTON].position.y).is_equal_approx(
			rects[LOGIN_BONUS_BUTTON].position.y, 0.5
		)
		assert_float(rects[NOTICE_BUTTON].position.x).is_equal_approx(48.0, 0.5)
		assert_float(rects[LOGIN_BONUS_BUTTON].end.x).is_equal_approx(size.x - 48.0, 0.5)
		assert_float(rects[NOTICE_BUTTON].end.x).is_less(rects[LOGIN_BONUS_BUTTON].position.x)
		viewport.queue_free()


## 前提: ログイン済みのホーム。期待: スタミナ・コイン・ダイヤの値の横に ItemIcon が 1 つずつ在り、ui/ の固定のキーの絵が入って
## 大きさは 48（home-player-info 10-3。報酬の items/ の絵とは別。無償ダイヤは合計用の絵を作らず ui/diamond）。値の文字は従来のまま。
func test_value_icons_are_shown_with_fixed_ids() -> void:
	var lists := _stamina(50)
	lists["trx_wallet_list"] = [{"mst_item_id": "coin", "free_amount": 1000}]
	_login({"my_id": "a", "level": 1}, lists)
	var screen := await _show_home()
	var expected := {
		TOP + "StaminaBox/ValueRow/StaminaIcon": "ui/stamina",
		TOP + "CoinBox/CoinIcon": "ui/coin",
		TOP + "DiamondBox/DiamondIcon": "ui/diamond",
	}
	for path: String in expected:
		var icon := screen.get_node(path) as ItemIcon
		assert_object(icon).is_not_null()
		assert_str(icon.resolved_key).is_equal(expected[path])
		assert_vector(icon.custom_minimum_size).is_equal(Vector2(48, 48))
	assert_str(_text(screen, COIN)).is_equal("1,000")


## 前提: 未ログインのホーム。期待: アイコンは出たまま（絵は値に依らない）で、値は「-」。
func test_value_icons_shown_when_not_logged_in() -> void:
	var screen := await _show_home()
	var icon := screen.get_node(TOP + "CoinBox/CoinIcon") as ItemIcon
	assert_object(icon.texture).is_not_null()
	assert_str(_text(screen, COIN)).is_equal("-")


## 前提: ログイン済みのホーム（コイン 1000・ダイヤ 50・スタミナ 50）。操作: ツリーに入れて描画を 2 フレーム回す
## （ヘッドレスでもコンテナのレイアウトは計算される）。期待: 3 つの値ラベルが表示中・幅が文字の幅以上・高さも 0 でなく、
## 文字が期待どおりで、同じ行の ItemIcon の右に並ぶ。
## なぜ必要か: 値ラベルは text_overrun_behavior=trim（最小幅 0）で、ValueRow（HBox）の中で横に広げる指定が無いと
## 幅 1 に潰れ、文字が消えていた（値は取れているのに画面に出ない）。テキストの一致だけでは検出できなかった。
func test_value_labels_have_nonzero_size_beside_icons() -> void:
	var lists := _stamina(50)
	lists["trx_wallet_list"] = [{"mst_item_id": "coin", "free_amount": 1000}]
	lists["trx_item_list"] = [{"mst_item_id": "free_diamond", "free_amount": 50}]
	_login({"my_id": "a", "level": 1}, lists)
	var screen := await _show_home()
	# 親が Control でないテストでは画面の大きさが 0 のままなので、実機と同じ 1080x1920 にして並べ直す
	screen.size = Vector2(1080, 1920)
	await get_tree().process_frame
	await get_tree().process_frame
	var pairs := {
		STAMINA: [TOP + "StaminaBox/ValueRow/StaminaIcon", "50 / 50"],
		COIN: [TOP + "CoinBox/CoinIcon", "1,000"],
		DIAMOND: [TOP + "DiamondBox/DiamondIcon", "50"],
	}
	for label_path: String in pairs:
		var label := screen.get_node(label_path) as Label
		var icon := screen.get_node(pairs[label_path][0]) as ItemIcon
		assert_bool(label.is_visible_in_tree()).is_true()
		# 幅は文字が収まる大きさ（trim の最小幅は 1 で、0 より大きいだけでは「消えている」を見逃す）
		var text_width := (
			label
			. get_theme_font("font")
			. get_string_size(
				label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")
			)
			. x
		)
		assert_float(label.size.x).is_greater_equal(text_width)
		assert_float(label.size.y).is_greater(0.0)
		assert_str(label.text).is_equal(pairs[label_path][1])
		# 同じ行: 縦の範囲が重なり、ラベルはアイコンの右にある
		var label_rect := label.get_global_rect()
		var icon_rect := icon.get_global_rect()
		assert_float(label_rect.position.x).is_greater_equal(icon_rect.end.x - 0.5)
		(
			assert_bool(
				label_rect.position.y < icon_rect.end.y and icon_rect.position.y < label_rect.end.y
			)
			. is_true()
		)


# ------------------------------------------------ ログインボーナスのボタン（V3c。H1） ----


## 前提: ルーターを渡したホーム。期待: ログインボーナスのボタンが出ていて（幅・高さが潰れない）、
## 押すと FROM_HOME の画面へ 1 回だけ遷移する（連打しても 1 回）。
func test_login_bonus_button_goes_to_from_home_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		router
	)
	add_child(auto_free(screen))
	for i in range(3):
		await get_tree().process_frame
	var button := screen.get_node(LOGIN_BONUS_BUTTON) as Button
	# 文字は無く、読み上げ用の名前がある。押す領域は潰れない
	assert_str(button.accessibility_name).is_equal("ログインボーナス")
	assert_bool(button.is_visible_in_tree()).is_true()
	assert_float(button.size.x).is_greater_equal(144.0)
	assert_float(button.size.y).is_greater_equal(144.0)
	# メールと同じ列（右）で、メールの上。バッジは付けない
	var mail := screen.get_node(MAIL_BUTTON) as Button
	assert_float(button.global_position.x).is_equal_approx(mail.global_position.x, 0.5)
	assert_float(button.global_position.y).is_less(mail.global_position.y)
	assert_object(button.get_node_or_null("Badge")).is_null()
	button.pressed.emit()
	button.pressed.emit()
	assert_array(router.calls).is_equal(["login_bonus_from_home"])


func _show_home_with_router(
	router: Object, has_unread: HasUnreadInformationUseCase = null
) -> HomePresenter:
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		router,
		has_unread
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


## 前提: ルーターの偽物を渡して表示。操作: メールのボタンを 2 回押す。期待: ルーターの呼び出しは ["mailbox"] の 1 回だけ。
func test_mail_button_goes_to_mailbox_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var mail := screen.get_node(MAIL_BUTTON) as Button
	mail.pressed.emit()
	mail.pressed.emit()
	assert_array(router.calls).is_equal(["mailbox"])


## 前提: メールを押したあと。期待: ログインボーナスを押しても遷移は増えない（_is_leaving を共有）。逆の順でも同じ。
func test_mail_and_login_bonus_share_leaving_flag() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var mail := screen.get_node(MAIL_BUTTON) as Button
	var bonus := screen.get_node(LOGIN_BONUS_BUTTON) as Button
	mail.pressed.emit()
	bonus.pressed.emit()
	assert_array(router.calls).is_equal(["mailbox"])

	var other_router := ScreenTestDoubles.FakeRouter.new()
	var other := await _show_home_with_router(other_router)
	(other.get_node(LOGIN_BONUS_BUTTON) as Button).pressed.emit()
	(other.get_node(MAIL_BUTTON) as Button).pressed.emit()
	assert_array(other_router.calls).is_equal(["login_bonus_from_home"])


## 前提: ルーターの偽物を渡して表示。操作: お知らせのボタンを 2 回押す。
## 期待: ルーターの呼び出しは ["information"] の 1 回だけ（連打しても 1 回）。
func test_notice_button_goes_to_information_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var notice := screen.get_node(NOTICE_BUTTON) as Button
	notice.pressed.emit()
	notice.pressed.emit()
	assert_array(router.calls).is_equal(["information"])


## 前提: 4 つの導線ボタンのどれかを先に押す。期待: 2 つ目以降は遷移しない（_is_leaving を 4 つで共有）。
func test_nav_buttons_share_leaving_flag() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var paths := [NOTICE_BUTTON, MAIL_BUTTON, LOGIN_BONUS_BUTTON, NOTIFICATION_BUTTON]
	var expected := ["information", "mailbox", "login_bonus_from_home", "notification"]
	for first in range(4):
		var router := ScreenTestDoubles.FakeRouter.new()
		var screen := await _show_home_with_router(router)
		for i in range(4):
			var path: String = paths[(first + i) % 4]
			(screen.get_node(path) as Button).pressed.emit()
		assert_array(router.calls).is_equal([expected[first]])


## 前提: ルーターの偽物を渡して表示。操作: 通知のボタンを 2 回押す。
## 期待: ルーターの呼び出しは ["notification"] の 1 回だけ。ルーターなしでも落ちない。
func test_notification_button_goes_to_notification_once() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var router := ScreenTestDoubles.FakeRouter.new()
	var screen := await _show_home_with_router(router)
	var button := screen.get_node(NOTIFICATION_BUTTON) as Button
	button.pressed.emit()
	button.pressed.emit()
	assert_array(router.calls).is_equal(["notification"])
	var other := await _show_home()
	(other.get_node(NOTIFICATION_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(other)).is_true()


## 通知の点の検査用に、メモリ・偽の API・Ensure を束ねて通知つきのホームを出す。
func _show_home_with_notification(
	memory: LocalNotificationUnreadRepository, api: FakeNotificationRepositories.FakeApi
) -> HomePresenter:
	return await _show_home_with_shared(memory, EnsureNotificationBadgeUseCase.new(api, memory))


func _notification_badge(screen: Node) -> Control:
	return screen.get_node(NOTIFICATION_BUTTON + "/NotificationBadge") as Control


## 前提: 通知の UseCase を渡さない（既存の setup の呼び方）。期待: 点は出ず、Ensure も呼ばれない（通信しない）。
func test_notification_badge_untouched_without_use_cases() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	assert_bool(_notification_badge(screen).visible).is_false()
	assert_str((screen.get_node(NOTIFICATION_BUTTON) as Button).accessibility_name).is_equal("通知")


## 前提: メモリの未読が 1 以上で取得済み。期待: 開いたとき点が出て読み上げ名が「未読あり」、Ensure は通信しない。
## 未読 0 にして reload() すると消える（子は 0 件＝数字なし）。
func test_notification_badge_follows_memory_without_fetching() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	memory.set_unread_count(2)
	memory.set_has_fetched(true)
	var api := FakeNotificationRepositories.FakeApi.new()
	var screen := await _show_home_with_notification(memory, api)
	var badge := _notification_badge(screen)
	assert_bool(badge.visible).is_true()
	assert_int(badge.get_child_count()).is_equal(0)
	assert_str((screen.get_node(NOTIFICATION_BUTTON) as Button).accessibility_name).is_equal(
		"通知（未読あり）"
	)
	assert_array(api.list_calls).is_empty()
	memory.set_unread_count(0)
	screen.reload()
	assert_bool(badge.visible).is_false()
	assert_str((screen.get_node(NOTIFICATION_BUTTON) as Button).accessibility_name).is_equal("通知")


## 前提: 未取得で開く。期待: Ensure が only_unread: true で 1 回だけ呼ばれ、応答後（badge_updated）に点が付く。
## reload() を繰り返しても通信は増えない（Ensure は _ready の 1 回だけ）。
func test_ensure_called_once_and_badge_set_after_response() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	var api := FakeNotificationRepositories.FakeApi.new()
	api.hold = true
	api.list_result = FetchNotificationListResult.new(null, [], 3)
	var screen := await _show_home_with_notification(memory, api)
	assert_array(api.list_calls).is_equal([true])
	assert_bool(_notification_badge(screen).visible).is_false()
	screen.reload()
	screen.reload()
	assert_array(api.list_calls).is_equal([true])
	api.release()
	await get_tree().process_frame
	assert_bool(_notification_badge(screen).visible).is_true()
	assert_array(api.list_calls).is_equal([true])


## 前提: Ensure の通信中にホームが作り直された（古いホームは解放）。期待: 応答後、新しいホームに点が付く
## （新しいホームの Ensure は通信中で何もしないが、badge_updated を購読している）。
func test_recreated_home_gets_badge_from_pending_ensure() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	var api := FakeNotificationRepositories.FakeApi.new()
	api.hold = true
	api.list_result = FetchNotificationListResult.new(null, [], 1)
	var ensure := EnsureNotificationBadgeUseCase.new(api, memory)
	var first := await _show_home_with_shared(memory, ensure)
	first.get_parent().remove_child(first)
	first.free()
	var second := await _show_home_with_shared(memory, ensure)
	assert_array(api.list_calls).is_equal([true])
	api.release()
	await get_tree().process_frame
	assert_bool(_notification_badge(second).visible).is_true()


func _show_home_with_shared(
	memory: LocalNotificationUnreadRepository, ensure: EnsureNotificationBadgeUseCase
) -> HomePresenter:
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		null,
		null,
		HasUnreadNotificationUseCase.new(memory),
		ensure
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


## 前提: ホームを開いている間にトーストの受信（EventBus.notification_received）。メモリが先に更新された場合は点が付く。
## 期待: 受信で点を付け直す（購読の順に依存しない: メモリを更新してから emit する形）。
## ホームを離れたあと（_exit_tree）は購読が切れ、点も購読も残らない。
func test_notification_received_refreshes_badge_and_exit_disconnects() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalNotificationUnreadRepository.new()
	memory.set_has_fetched(true)
	memory.set_unread_count(0)
	var api := FakeNotificationRepositories.FakeApi.new()
	var screen := await _show_home_with_notification(memory, api)
	assert_bool(_notification_badge(screen).visible).is_false()
	memory.set_unread_count(1)
	EventBus.notification_received.emit("friend_apply_received")
	assert_bool(_notification_badge(screen).visible).is_true()
	var count := EventBus.notification_received.get_connections().size()
	screen.get_parent().remove_child(screen)
	assert_int(EventBus.notification_received.get_connections().size()).is_equal(count - 1)
	screen.free()


## 前提: ルーターを渡さない。期待: お知らせを押しても落ちない。
func test_notice_button_without_router_is_safe() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	(screen.get_node(NOTICE_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(screen)).is_true()


## 前提: login の一覧（メモリ）と端末の既読。期待: 未読があれば reload() で NoticeBadge が出る（赤い丸・子は 0 件＝数字なし）、
## 全部既読にして reload() すると非表示。HasUnread を渡さない（null）ときは触らない（既定の非表示のまま）。
func test_notice_badge_follows_unread() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var memory := LocalInformationRepository.new()
	var read := FakeInformationRepositories.FakeRead.new()
	memory.replace([FakeInformationRepositories.item(1)])
	var screen := await _show_home_with_router(null, HasUnreadInformationUseCase.new(memory, read))
	var badge := screen.get_node(NOTICE_BUTTON + "/NoticeBadge") as Control
	assert_bool(badge.visible).is_true()
	assert_int(badge.get_child_count()).is_equal(0)
	assert_str((screen.get_node(NOTICE_BUTTON) as Button).accessibility_name).is_equal("お知らせ（未読あり）")
	read.mark_read(1)
	screen.reload()
	assert_bool(badge.visible).is_false()
	assert_str((screen.get_node(NOTICE_BUTTON) as Button).accessibility_name).is_equal("お知らせ")
	memory.replace([FakeInformationRepositories.item(1), FakeInformationRepositories.item(2)])
	screen.reload()
	assert_bool(badge.visible).is_true()
	# 一覧が空なら出ない
	memory.clear()
	screen.reload()
	assert_bool(badge.visible).is_false()
	var untouched := await _show_home_with_router(null)
	var untouched_badge := untouched.get_node(NOTICE_BUTTON + "/NoticeBadge") as Control
	assert_bool(untouched_badge.visible).is_false()


## 前提: ルーターを渡さない。期待: メールを押しても落ちない。
func test_mail_button_without_router_is_safe() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	(screen.get_node(MAIL_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(screen)).is_true()


## 前提: ルーターを渡さない（既存の呼び出し）。期待: ボタンを押しても落ちない。
func test_login_bonus_button_without_router_is_safe() -> void:
	_login({"my_id": "A", "name": "taro", "level": 1}, _stamina(50))
	var screen := await _show_home()
	(screen.get_node(LOGIN_BONUS_BUTTON) as Button).pressed.emit()
	assert_bool(is_instance_valid(screen)).is_true()


## SceneRouter の定数: FROM_HOME のシーンが実在し、LOGIN_BONUS_SCENE と別で、entry が FROM_HOME。
func test_scene_router_from_home_scene_exists_with_entry() -> void:
	var router_script: GDScript = load("res://app/scene_router.gd")
	var path: String = router_script.get_script_constant_map()["LOGIN_BONUS_FROM_HOME_SCENE"]
	assert_bool(ResourceLoader.exists(path)).is_true()
	assert_str(path).is_not_equal(router_script.get_script_constant_map()["LOGIN_BONUS_SCENE"])
	var scene: LoginBonusPresenter = auto_free(load(path).instantiate())
	assert_int(scene.entry).is_equal(LoginBonusPresenter.Entry.FROM_HOME)
	var base: LoginBonusPresenter = auto_free(
		load(router_script.get_script_constant_map()["LOGIN_BONUS_SCENE"]).instantiate()
	)
	assert_int(base.entry).is_equal(LoginBonusPresenter.Entry.FROM_LOGIN)
