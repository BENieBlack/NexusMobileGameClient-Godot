## 最上段の「+」ボタン（home-player-info 10-2・H-U21〜H-U23。残件 R1 までは見た目だけ）のテスト。
## 共通の準備・補助は HomePresenterSuite（home_presenter_suite.gd）。
## 見ること: 3 つが在る・直径 40・アイコンの右・値の左との間隔 8（[アイコン][+][値]）・pressed を接続していない・実際のクリックで何も変わらない・
## スタミナの「+」の押す領域のクリックでポップアップが開かない（絵側と値側のクリックは両方とも開く）・開いている間は押せない・
## StaminaIconTapButton・StaminaTapButton と重ならない・読み上げ名・押す領域の広がり。
## クリックは SubViewport へ入力イベントを渡して再現する（push_input。本物の入力経路でボタンの判定を通る）。
extends HomePresenterSuite

const STAMINA_PLUS := STAMINA_BOX + "/StaminaPlusButton"
const COIN_PLUS := TOP + "CoinBox/CoinPlusButton"
const DIAMOND_PLUS := TOP + "DiamondBox/DiamondPlusButton"
const STAMINA_ICON_AREA := STAMINA_BOX + "/StaminaIconArea"
const STAMINA_VALUE_AREA := STAMINA_BOX + "/StaminaValueArea"
const PLUS_PATHS := [STAMINA_PLUS, COIN_PLUS, DIAMOND_PLUS]

var _router: ScreenTestDoubles.FakeRouter


## 値のラベル 4 つの文字（変わっていないことの比較用）。
func _texts(screen: Node) -> Array:
	return [
		_text(screen, LEVEL),
		_text(screen, STAMINA),
		_text(screen, COIN),
		_text(screen, DIAMOND),
	]


## 1080x1920 の SubViewport に置いたホーム（ログイン済み・スタミナ回復中）を返す。
func _show_sized_home() -> HomePresenter:
	_login({"my_id": "a", "level": 1}, _stamina(42))
	_router = ScreenTestDoubles.FakeRouter.new()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 1920)
	viewport.disable_3d = true
	add_child(auto_free(viewport))
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		Signal(),
		_router
	)
	viewport.add_child(screen)
	for i in range(3):
		await get_tree().process_frame
	return screen


## 画面の座標 pos を左クリック（押す→離す）する。ボタンは離したときに pressed を出す。
func _click(screen: Node, pos: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		screen.get_viewport().push_input(event)
	await get_tree().process_frame


## 前提: ホーム。期待: 3 つの「+」が Button で在り、文字は「+」、直径 40。disabled ではない。
func test_three_plus_buttons_exist_with_size_40() -> void:
	var screen := await _show_sized_home()
	for path: String in PLUS_PATHS:
		var button := screen.get_node(path) as Button
		assert_object(button).is_not_null()
		assert_str(button.text).is_equal("+")
		assert_bool(button.disabled).is_false()
		assert_vector(button.custom_minimum_size).is_equal(Vector2(40, 40))
		assert_vector(button.size).is_equal(Vector2(40, 40))


## 前提: ホーム。期待: 「+」は各箱の中で、アイコンと値の間に間隔 8 ずつで並ぶ（スタミナ・コイン・ダイヤとも。[アイコン][+][値]）。
func test_plus_buttons_sit_between_icon_and_value_with_gap_8() -> void:
	var screen := await _show_sized_home()
	var triples := [
		[STAMINA_ICON_AREA, STAMINA_PLUS, STAMINA_VALUE_AREA],
		[TOP + "CoinBox/CoinIcon", COIN_PLUS, TOP + "CoinBox/CoinValueLabel"],
		[TOP + "DiamondBox/DiamondIcon", DIAMOND_PLUS, TOP + "DiamondBox/DiamondValueLabel"],
	]
	for triple: Array in triples:
		var icon := screen.get_node(triple[0]) as Control
		var plus := screen.get_node(triple[1]) as Control
		var value := screen.get_node(triple[2]) as Control
		assert_object(plus.get_parent()).is_same(icon.get_parent())
		assert_object(value.get_parent()).is_same(icon.get_parent())
		assert_int(plus.get_index()).is_equal(icon.get_index() + 1)
		assert_int(value.get_index()).is_equal(plus.get_index() + 1)
		(
			assert_float(plus.get_global_rect().position.x - icon.get_global_rect().end.x)
			. is_equal_approx(8.0, 0.5)
		)
		(
			assert_float(value.get_global_rect().position.x - plus.get_global_rect().end.x)
			. is_equal_approx(8.0, 0.5)
		)


## 前提: ホーム。期待: コインの箱の右端とダイヤの箱の左端の隙間は 8（要素の間隔。スタミナの箱の右の隙間は Spacer が広がるので見ない）。
func test_gap_between_coin_box_and_diamond_box_is_8() -> void:
	var screen := await _show_sized_home()
	var coin := (screen.get_node(TOP + "CoinBox") as Control).get_global_rect()
	var box := (screen.get_node(TOP + "DiamondBox") as Control).get_global_rect()
	assert_float(box.position.x - coin.end.x).is_equal_approx(8.0, 0.5)


## 前提: ホーム。期待: pressed にどの関数も接続していない（空のハンドラも置かない。残件 R1 で接続する）。
func test_plus_buttons_have_no_pressed_connection() -> void:
	var screen := await _show_sized_home()
	for path: String in PLUS_PATHS:
		assert_int((screen.get_node(path) as Button).pressed.get_connections().size()).is_equal(0)


## 前提: ホーム（回復中）。操作: 3 つの「+」の中心を実際にクリックする。期待: ポップアップは開かず、表示（値のラベル）は変わらず、
## 遷移中にもならない（遷移の呼び出しが無く、そのあとメールのボタンを押せば 1 回呼ばれる）。
func test_clicking_plus_changes_nothing() -> void:
	var screen := await _show_sized_home()
	var before := _texts(screen)
	# クリックが本当に「+」に届いたことを確かめるため、検査用に pressed を数える（製品のコードは接続しない）。
	var pressed_counts: Array[int] = [0]
	for path: String in PLUS_PATHS:
		(screen.get_node(path) as Button).pressed.connect(func() -> void: pressed_counts[0] += 1)
	for path: String in PLUS_PATHS:
		await _click(screen, (screen.get_node(path) as Control).get_global_rect().get_center())
	assert_int(pressed_counts[0]).is_equal(PLUS_PATHS.size())
	assert_bool(_popup_visible(screen)).is_false()
	assert_array(_texts(screen)).is_equal(before)
	assert_array(_router.calls).is_empty()
	(screen.get_node(MAIL_BUTTON) as Button).pressed.emit()
	assert_array(_router.calls).is_equal(["mailbox"])


## 前提: ホーム。期待: スタミナの「+」の押す領域（中心・広げた左右の端・TopBar の上端付近）のクリックでは開かない
## （「+」の領域はタップ領域に入らない）。アイコン側の中心をクリックすると開き、閉じてから値側の中心をクリックしても開く。
func test_icon_and_value_clicks_open_but_plus_area_click_does_not() -> void:
	var screen := await _show_sized_home()
	var plus := (screen.get_node(STAMINA_PLUS) as Control).get_global_rect()
	var bar := (screen.get_node("Margin/Root/TopBar") as Control).get_global_rect()
	var extra := HomePlusButton.HIT_EXTRA_X
	# 検査用に pressed を数える（製品のコードは接続しない）。広げた領域が効かず穴に落ちても通る偽陽性を防ぐ。
	var pressed_counts: Array[int] = [0]
	(screen.get_node(STAMINA_PLUS) as Button).pressed.connect(
		func() -> void: pressed_counts[0] += 1
	)
	var hit_points := [
		plus.get_center(),
		Vector2(plus.position.x - extra + 1.0, plus.get_center().y),
		Vector2(plus.end.x + extra - 1.0, plus.get_center().y),
		Vector2(plus.get_center().x, bar.position.y + 2.0),
	]
	# クリックのたびに閉じたままであること（開いて次のクリックで閉じる、という偶然で通らないように 1 回ずつ見る）。
	for point: Vector2 in hit_points:
		await _click(screen, point)
		assert_bool(_popup_visible(screen)).is_false()
	# 4 点とも「+」に届いた
	assert_int(pressed_counts[0]).is_equal(hit_points.size())
	var icon_center := (
		(screen.get_node(STAMINA_ICON_AREA) as Control).get_global_rect().get_center()
	)
	await _click(screen, icon_center)
	assert_bool(_popup_visible(screen)).is_true()
	# 開いている間のクリックは全面のレイヤーが受けて閉じる
	await _click(screen, icon_center)
	assert_bool(_popup_visible(screen)).is_false()
	await _click(
		screen, (screen.get_node(STAMINA_VALUE_AREA) as Control).get_global_rect().get_center()
	)
	assert_bool(_popup_visible(screen)).is_true()


## 前提: ホーム。期待: アイコン領域と「+」の間・「+」と値領域の間の「穴」（広げた押す領域の外の 4 ずつ）のクリックでは、
## ポップアップが開かず、「+」の pressed も数えられない（H-U22: 間に 4 ずつ残り、重ならない）。座標はノードの矩形から求める。
func test_gap_clicks_open_nothing_and_do_not_reach_plus() -> void:
	var screen := await _show_sized_home()
	var icon := (screen.get_node(STAMINA_ICON_AREA) as Control).get_global_rect()
	var plus := (screen.get_node(STAMINA_PLUS) as Control).get_global_rect()
	var value := (screen.get_node(STAMINA_VALUE_AREA) as Control).get_global_rect()
	var extra := HomePlusButton.HIT_EXTRA_X
	var pressed_counts: Array[int] = [0]
	(screen.get_node(STAMINA_PLUS) as Button).pressed.connect(
		func() -> void: pressed_counts[0] += 1
	)
	var y := plus.get_center().y
	var left_gap := Rect2(icon.end.x, 0.0, plus.position.x - extra - icon.end.x, 1.0)
	var right_gap := Rect2(plus.end.x + extra, 0.0, value.position.x - plus.end.x - extra, 1.0)
	for gap: Rect2 in [left_gap, right_gap]:
		assert_float(gap.size.x).is_greater(0.0)
		await _click(screen, Vector2(gap.position.x + gap.size.x * 0.5, y))
		assert_bool(_popup_visible(screen)).is_false()
	assert_int(pressed_counts[0]).is_equal(0)


## 前提: ポップアップが開いている。期待: 「+」の位置のクリックは全面のレイヤーが受けて閉じるだけで、背面の「+」には届かない
## （背面に通さない。10-2a）。表示も遷移も変わらない。
func test_plus_is_not_pressed_while_popup_is_open() -> void:
	var screen := await _show_sized_home()
	_open_popup(screen)
	assert_bool(_popup_visible(screen)).is_true()
	var before := _texts(screen)
	await _click(screen, (screen.get_node(COIN_PLUS) as Control).get_global_rect().get_center())
	assert_bool(_popup_visible(screen)).is_false()
	assert_array(_texts(screen)).is_equal(before)
	assert_array(_router.calls).is_empty()


## 前提: ホーム。期待: StaminaIconTapButton・StaminaTapButton の矩形は、「+」の見た目の矩形とも、広げた押す領域とも重ならない。
func test_tap_buttons_do_not_overlap_plus() -> void:
	var screen := await _show_sized_home()
	var plus_node := screen.get_node(STAMINA_PLUS) as HomePlusButton
	var plus := plus_node.get_global_rect()
	var extra := HomePlusButton.HIT_EXTRA_X
	var hit := plus.grow_individual(extra, 0.0, extra, 0.0)
	for path: String in [ICON_TAP, TAP]:
		var tap := (screen.get_node(path) as Control).get_global_rect()
		assert_bool(tap.intersects(plus)).is_false()
		assert_bool(tap.intersects(hit)).is_false()


## 前提: ホーム。期待: 読み上げ名と tooltip が「…を増やす」。
func test_plus_buttons_have_accessibility_names() -> void:
	var screen := await _show_sized_home()
	var expected := {
		STAMINA_PLUS: "スタミナを増やす",
		DIAMOND_PLUS: "ダイヤを増やす",
		COIN_PLUS: "コインを増やす",
	}
	for path: String in expected:
		var button := screen.get_node(path) as Button
		assert_str(button.accessibility_name).is_equal(expected[path])
		assert_str(button.tooltip_text).is_equal(expected[path])


## 前提: ホーム。期待: 押す領域は見た目の丸より広く、左右は 4、上下は最上段のパネルいっぱいまで（H-U22 の既定案）。
## それより外は押す領域に入らない。
func test_plus_hit_area_is_wider_than_the_circle() -> void:
	var screen := await _show_sized_home()
	var button := screen.get_node(COIN_PLUS) as HomePlusButton
	var bar := (screen.get_node("Margin/Root/TopBar") as Control).get_global_rect()
	var rect := button.get_global_rect()
	var extra := HomePlusButton.HIT_EXTRA_X
	assert_bool(button._has_point(Vector2(-extra + 0.5, 20.0))).is_true()
	assert_bool(button._has_point(Vector2(-extra - 0.5, 20.0))).is_false()
	assert_bool(button._has_point(Vector2(button.size.x + extra + 0.5, 20.0))).is_false()
	assert_bool(button._has_point(Vector2(20.0, bar.position.y - rect.position.y + 0.5))).is_true()
	assert_bool(button._has_point(Vector2(20.0, bar.end.y - rect.position.y - 0.5))).is_true()
	assert_bool(button._has_point(Vector2(20.0, bar.end.y - rect.position.y + 0.5))).is_false()
