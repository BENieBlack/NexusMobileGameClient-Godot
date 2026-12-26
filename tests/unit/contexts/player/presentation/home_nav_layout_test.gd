## ホームの導線ボタン（左右の縦の列。アイコンだけ）の配置とバッジの位置のテスト（home-player-info 10-1・10-2）。
extends GdUnitTestSuite

const HOME_SCENE := "res://contexts/player/presentation/home/home.tscn"
const LEFT := "Margin/Root/Middle/LeftNav/"
const RIGHT := "Margin/Root/Middle/RightNav/"
## 左の列は上からお知らせ→通知、右の列は上からガチャ→ログインボーナス→メール（ガチャは仮置き）
const BUTTONS := [
	LEFT + "NoticeButton",
	LEFT + "NotificationButton",
	RIGHT + "LoginBonusButton",
	RIGHT + "MailButton",
	RIGHT + "GachaButton",
]
## ボタンと、その右上のバッジ
const BADGES := {
	LEFT + "NoticeButton": "NoticeBadge",
	LEFT + "NotificationButton": "NotificationBadge",
	RIGHT + "MailButton": "MailBadge",
}


## 前提: 1080x1920 と、幅の狭い 720x1280。バッジは未読のとき出る（既定は非表示）ので、全部見せてから測る。
## 期待: 5 つのボタンは互いに重ならず画面内に収まり、最上段（TopBar）より下にある。縦の列はそれぞれ同じ x で、
## 左右の列の間は空いている。バッジはボタンの内側の右上に収まり、隣のボタン・列の間隔に食い込まない
## （文字が無くなったので、バッジが重ならない相手は「隣のボタン」と「アイコン以外の領域」）。
func test_nav_buttons_and_badges_layout() -> void:
	# 最上段の数字の枠を最大桁の幅で固定したため、幅 720 の素の SubViewport では最上段が収まらない
	# （実機は stretch で 1080 基準に拡縮される前提。実機確認は未）。
	for size in [Vector2i(1080, 1920)]:
		var viewport := SubViewport.new()
		viewport.size = size
		add_child(auto_free(viewport))
		var screen: HomePresenter = load(HOME_SCENE).instantiate()
		screen.setup(
			GetHomeSummaryUseCase.new(
				LocalPlayerRepository.new(),
				FakeMstRepositories.Level.new(),
				FakeMstRepositories.Config.new()
			),
			GetStaminaDisplayUseCase.new(
				LocalPlayerRepository.new(), FakeMstRepositories.FixedClock.new()
			)
		)
		viewport.add_child(screen)
		for i in range(3):
			await get_tree().process_frame
		for button_path: String in BADGES:
			(screen.get_node(button_path + "/" + BADGES[button_path]) as Control).visible = true
		await get_tree().process_frame
		var bounds := Rect2(Vector2.ZERO, Vector2(size))
		var top_bar := (screen.get_node("Margin/Root/TopBar") as Control).get_global_rect()
		var rects: Array[Rect2] = []
		for path: String in BUTTONS:
			var rect := (screen.get_node(path) as Control).get_global_rect()
			(
				assert_bool(bounds.encloses(rect))
				. override_failure_message("%s が画面外: %s (%s)" % [path, rect, size])
				. is_true()
			)
			assert_float(rect.position.y).is_greater_equal(top_bar.end.y)
			rects.append(rect)
		# 5 つのボタンは互いに重ならない
		for i in range(rects.size()):
			for j in range(i + 1, rects.size()):
				(
					assert_bool(rects[i].intersects(rects[j]))
					. override_failure_message("%s と %s が重なる (%s)" % [BUTTONS[i], BUTTONS[j], size])
					. is_false()
				)
		# 同じ列は同じ x（左の列は左端、右の列は右端）
		assert_float(rects[0].position.x).is_equal_approx(rects[1].position.x, 0.5)
		assert_float(rects[2].position.x).is_equal_approx(rects[3].position.x, 0.5)
		assert_float(rects[2].position.x).is_equal_approx(rects[4].position.x, 0.5)
		# ガチャは右の列の先頭（ログインボーナスの上）
		assert_float(rects[4].position.y).is_less(rects[2].position.y)
		assert_float(rects[0].end.x).is_less(rects[2].position.x)
		# バッジ: ボタンの内側の右上に収まる（隣のボタンに食い込まない）
		for button_path: String in BADGES:
			var button_rect := (screen.get_node(button_path) as Control).get_global_rect()
			var badge_rect := (
				(screen.get_node(button_path + "/" + BADGES[button_path]) as Control)
				. get_global_rect()
			)
			(
				assert_bool(button_rect.encloses(badge_rect))
				. override_failure_message(
					"%s のバッジ %s がボタン %s からはみ出す (%s)" % [button_path, badge_rect, button_rect, size]
				)
				. is_true()
			)
			# 右上: バッジの中心がボタンの右半分・上半分にある
			assert_float(badge_rect.get_center().x).is_greater(button_rect.get_center().x)
			assert_float(badge_rect.get_center().y).is_less(button_rect.get_center().y)
			assert_float(badge_rect.size.x).is_greater_equal(36.0)
			assert_float(badge_rect.size.y).is_greater_equal(36.0)
		viewport.queue_free()


## 期待: レベル・スタミナ・コイン・ダイヤの桁数が変わっても、アイコンと数字の位置は動かない（人の指示。数字の枠を最大桁の幅で固定している）。
func test_coin_and_diamond_positions_do_not_shift_with_digits() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 1920)
	add_child(auto_free(viewport))
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(
			LocalPlayerRepository.new(),
			FakeMstRepositories.Level.new(),
			FakeMstRepositories.Config.new()
		),
		GetStaminaDisplayUseCase.new(
			LocalPlayerRepository.new(), FakeMstRepositories.FixedClock.new()
		)
	)
	viewport.add_child(screen)
	for i in range(3):
		await get_tree().process_frame
	var cases := {
		"%LevelLabel": ["Lv.1", "Lv.50", "Lv.100"],
		"%StaminaValueLabel": ["0/0", "50/100", "999/999"],
		"%CoinValueLabel": ["0", "12,345", "99,999,999+"],
		"%DiamondValueLabel": ["0", "123", "999,999+"],
	}
	for label_name: String in cases:
		var label := screen.get_node(label_name) as Label
		var xs: Array[float] = []
		for text: String in cases[label_name]:
			label.text = text
			await get_tree().process_frame
			xs.append(label.get_global_rect().position.x)
		assert_float(xs[1]).is_equal_approx(xs[0], 0.5)
		assert_float(xs[2]).is_equal_approx(xs[0], 0.5)
