## HomePresenter（ホーム画面。client_design.md 1-3 の状態表・3-4）の単体テスト: 導線・アイコンの部品とレイアウト。
## 共通の準備・補助は HomePresenterSuite（home_presenter_suite.gd）。
extends HomePresenterSuite


## 前提: 導線ボタン（未読なし）。期待: 5 つとも文字なし・アイコン付き・読み上げ用の名前つき・押す領域 144 以上。
## 押下の接続は、メール・お知らせ・ログインボーナス・通知・ガチャが 1 つずつ。
## バッジは数字なし（子の Label なし）。お知らせ・通知のバッジは未読が無いとき非表示（IN-P4）。
func test_nav_buttons_and_badges() -> void:
	_login({"my_id": "a"}, {})
	var screen := await _show_home()
	var expected := {
		MAIL_BUTTON: ["メール", "ui/nav_mail"],
		NOTICE_BUTTON: ["お知らせ", "ui/nav_info"],
		NOTIFICATION_BUTTON: ["通知", "ui/nav_bell"],
		LOGIN_BONUS_BUTTON: ["ログインボーナス", "ui/nav_calendar"],
		GACHA_BUTTON: ["ガチャ", "ui/diamond"],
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
	assert_int((screen.get_node(GACHA_BUTTON) as Button).pressed.get_connections().size()).is_equal(
		1
	)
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
	# スタミナは押せる部品（アイコン側 StaminaIconTapButton）に付け、押せることを説明に含める。値側はフォーカスに入れない
	var tap := screen.get_node(ICON_TAP) as Button
	assert_int((screen.get_node(TAP) as Button).focus_mode).is_equal(Control.FOCUS_NONE)
	assert_str(tap.accessibility_name).is_equal("スタミナ")
	assert_str(tap.tooltip_text).is_equal("スタミナ")
	assert_str(tap.accessibility_description).is_equal("タップすると次の回復までの時間を表示します")


## 前提: 1080x1920 に置いたホーム。期待: StaminaIconTapButton がアイコン領域（StaminaIconArea）の全面を、StaminaTapButton が
## 値領域（StaminaValueArea）の全面を覆い、どちらも StaminaBox の矩形の内側で、「+」の矩形と重ならない。
## 最小高さの強制はしない（最上段の高さを増やさない。H-U18）。StaminaBox の子の mouse_filter は、
## 絵・ラベルが IGNORE、2 つの Button が STOP。
func test_tap_buttons_cover_their_areas_and_avoid_plus() -> void:
	_login({"my_id": "a", "level": 1}, _stamina(42))
	var screen := await _show_home()
	screen.size = Vector2(1080, 1920)
	await get_tree().process_frame
	await get_tree().process_frame
	var box := screen.get_node(STAMINA_BOX) as Control
	var plus := (screen.get_node(STAMINA_BOX + "/StaminaPlusButton") as Control).get_global_rect()
	var pairs := {
		ICON_TAP: STAMINA_BOX + "/StaminaIconArea",
		TAP: STAMINA_BOX + "/StaminaValueArea",
	}
	for button_path: String in pairs:
		var button := screen.get_node(button_path) as Button
		var area := screen.get_node(pairs[button_path]) as Control
		assert_bool(button.get_global_rect().encloses(area.get_global_rect())).is_true()
		assert_bool(box.get_global_rect().encloses(button.get_global_rect())).is_true()
		assert_bool(button.get_global_rect().intersects(plus)).is_false()
		assert_float(button.custom_minimum_size.y).is_equal(0.0)
		assert_str(button.text).is_equal("")
		assert_int(button.mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)
	(
		assert_int(
			(screen.get_node(STAMINA_BOX + "/StaminaIconArea/StaminaIcon") as Control).mouse_filter
		)
		. is_equal(Control.MOUSE_FILTER_IGNORE)
	)
	assert_int((screen.get_node(STAMINA) as Control).mouse_filter).is_equal(
		Control.MOUSE_FILTER_IGNORE
	)
	# 領域は余白 0・透明（空の StyleBox）で、アイコン側は絵の幅 40 のまま
	(
		assert_float((screen.get_node(STAMINA_BOX + "/StaminaIconArea") as Control).size.x)
		. is_equal_approx(40.0, 0.5)
	)
	assert_int(box.get_theme_constant("separation")).is_equal(8)


## レイアウト: 1080x1920（論理の画面。project.godot の window/size と stretch で実機も同じ幅）のビューポートで、
## 最上段（TopBar）の中の要素（レベル・スタミナ・各「+」・コイン・ダイヤ）が画面内に収まり、互いに重ならず、パネルの内側に入る。
## 全部が最大（Lv.100・999 / 999・99,999,999+・999,999+。設計 10-1 の H-U9・H-U20）でも、1 行に収まり、省略記号が出ない。
## 5 つの導線のボタンは画面内で、右の列は上からガチャ→ログインボーナス→メール、
## 左の列は上からお知らせ→通知。縦の列は最上段・互いに重ならない。
## 幅 720 の仮想の狭い画面は、文字 36 の最上段が収まらない（実測: 4 桁の値でも約 625 > 内側 624。5 桁で約 771）ので
## ここでは検査しない（導線の配置だけ home_nav_layout_test が 720 でも検査する）。実機の論理幅は常に 1080。
## 注意: ヘッドレスのレイアウトは実機と差が出うる（フォントの実寸など）。最終確認は静止画で行う。
## このテストは実機の確認の代わりにならない。
## 過去の見切れ（デスクトップの get_display_safe_area がモニター座標を返した）も、このテストでは検出できなかった。
func test_layout_fits_in_viewport() -> void:
	_levels.rows[100] = 999
	var amounts := {Vector2i(1080, 1920): 100_000_000}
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
		# 「+」は各箱の中（アイコンと値の間）。箱と同じく画面内・最上段の内側に入る
		var plus_paths := [
			TOP + "StaminaBox/StaminaPlusButton",
			TOP + "CoinBox/CoinPlusButton",
			TOP + "DiamondBox/DiamondPlusButton",
		]
		var nav_paths := [
			NOTICE_BUTTON,
			NOTIFICATION_BUTTON,
			LOGIN_BONUS_BUTTON,
			MAIL_BUTTON,
			GACHA_BUTTON,
		]
		var rects: Dictionary = {}
		for path: String in ["Margin/Root/TopBar"] + top_paths + plus_paths + nav_paths:
			var rect := (screen.get_node(path) as Control).get_global_rect()
			rects[path] = rect
			(
				assert_bool(bounds.encloses(rect))
				. override_failure_message("%s が画面外: %s (%s)" % [path, rect, size])
				. is_true()
			)
		# 最上段の中の 4 つ（レベル・スタミナの箱・コインの箱・ダイヤの箱。「+」は箱の中）: パネルの内側に入り、左から順に並んで互いに重ならない
		for path: String in plus_paths:
			assert_bool(top_bar.encloses(rects[path])).is_true()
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
		assert_str(_text(screen, COIN)).is_equal("99,999,999+")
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
		# 左右の余白が一定（最上段の左端 = 24、右端 = 幅 - 24）
		assert_float(top_bar.position.x).is_equal_approx(24.0, 0.5)
		assert_float(top_bar.end.x).is_equal_approx(size.x - 24.0, 0.5)
		# 縦の列: 最上段より下で、左は上からお知らせ→通知、右は上からガチャ→ログインボーナス→メール
		for path in nav_paths:
			assert_float(rects[path].position.y).is_greater_equal(top_bar.end.y)
			assert_float(rects[path].size.x).is_greater_equal(144.0)
			assert_float(rects[path].size.y).is_greater_equal(144.0)
		assert_float(rects[NOTICE_BUTTON].end.y).is_less_equal(
			rects[NOTIFICATION_BUTTON].position.y
		)
		assert_float(rects[GACHA_BUTTON].end.y).is_less_equal(rects[LOGIN_BONUS_BUTTON].position.y)
		assert_float(rects[LOGIN_BONUS_BUTTON].end.y).is_less_equal(rects[MAIL_BUTTON].position.y)
		# 左右の列の先頭（お知らせ・ガチャ）は同じ高さ
		assert_float(rects[NOTICE_BUTTON].position.y).is_equal_approx(
			rects[GACHA_BUTTON].position.y, 0.5
		)
		assert_float(rects[NOTICE_BUTTON].position.x).is_equal_approx(24.0, 0.5)
		assert_float(rects[LOGIN_BONUS_BUTTON].end.x).is_equal_approx(size.x - 24.0, 0.5)
		assert_float(rects[GACHA_BUTTON].end.x).is_equal_approx(size.x - 24.0, 0.5)
		assert_float(rects[NOTICE_BUTTON].end.x).is_less(rects[LOGIN_BONUS_BUTTON].position.x)
		viewport.queue_free()


## 前提: ログイン済みのホーム。期待: スタミナ・コイン・ダイヤの値の横に ItemIcon が 1 つずつ在り、ui/ の固定のキーの絵が入って
## 大きさは 40（home-player-info 10-3。報酬の items/ の絵とは別。無償ダイヤは合計用の絵を作らず ui/diamond）。値の文字は従来のまま。
func test_value_icons_are_shown_with_fixed_ids() -> void:
	var lists := _stamina(50)
	lists["trx_wallet_list"] = [{"mst_item_id": "coin", "free_amount": 1000}]
	_login({"my_id": "a", "level": 1}, lists)
	var screen := await _show_home()
	var expected := {
		TOP + "StaminaBox/StaminaIconArea/StaminaIcon": "ui/stamina",
		TOP + "CoinBox/CoinIcon": "ui/coin",
		TOP + "DiamondBox/DiamondIcon": "ui/diamond",
	}
	for path: String in expected:
		var icon := screen.get_node(path) as ItemIcon
		assert_object(icon).is_not_null()
		assert_str(icon.resolved_key).is_equal(expected[path])
		assert_vector(icon.custom_minimum_size).is_equal(Vector2(40, 40))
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
## なぜ必要か: 値ラベルは text_overrun_behavior=trim（最小幅 0）で、各値の箱（HBox）の中で横に広げる指定が無いと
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
		STAMINA: [TOP + "StaminaBox/StaminaIconArea/StaminaIcon", "50 / 50"],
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
