## InformationText（お知らせ画面の文言・ラベル・色・日付・タブ。client_design.md 1-3・1-5・8-1）の単体テスト。
extends GdUnitTestSuite


## 前提: サーバーの 4 カテゴリのコード。期待: 固定のラベル（重要・イベント・メンテナンス・不具合）。
func test_category_labels() -> void:
	assert_str(InformationText.category_label("important")).is_equal("重要")
	assert_str(InformationText.category_label("event")).is_equal("イベント")
	assert_str(InformationText.category_label("maintenance")).is_equal("メンテナンス")
	assert_str(InformationText.category_label("bug")).is_equal("不具合")


## 前提: 廃止した gacha・未知・空のカテゴリ。期待: ラベルは「お知らせ」、色は灰（落ちない）。
func test_unknown_category_falls_back() -> void:
	assert_str(InformationText.category_label("")).is_equal("お知らせ")
	assert_str(InformationText.category_label("zzz")).is_equal("お知らせ")
	# 廃止した gacha は未知と同じ（ラベル・色の定義は無い）
	assert_str(InformationText.category_label("gacha")).is_equal("お知らせ")
	assert_object(InformationText.category_color("gacha")).is_equal(Color("#6C757D"))
	assert_object(InformationText.category_color("zzz")).is_equal(Color("#6C757D"))
	assert_object(InformationText.category_color("")).is_equal(Color("#6C757D"))


## 前提: 4 カテゴリ。期待: 設計 1-3 の固定色（重要 #E5484D・イベント #3E8EF7・
## メンテナンス #F59E0B・不具合 #14B8A6）。
func test_category_colors() -> void:
	assert_object(InformationText.category_color("important")).is_equal(Color("#E5484D"))
	assert_object(InformationText.category_color("event")).is_equal(Color("#3E8EF7"))
	assert_object(InformationText.category_color("maintenance")).is_equal(Color("#F59E0B"))
	assert_object(InformationText.category_color("bug")).is_equal(Color("#14B8A6"))


## 前提: タブの並び。期待: 4 カテゴリの順（「すべて」のタブは無い）。既定のタブは先頭の「重要」。
func test_tab_codes_and_labels() -> void:
	assert_array(InformationText.TAB_CODES).is_equal(["important", "event", "maintenance", "bug"])
	assert_str(InformationText.DEFAULT_TAB).is_equal("important")
	assert_str(InformationText.tab_label("important")).is_equal("重要")
	assert_str(InformationText.tab_label("event")).is_equal("イベント")


## 前提: 未読の有無。期待: 未読ありは「<ラベル> ●」、なしはラベルだけ（数字は出さない）。
func test_tab_text_marks_unread() -> void:
	assert_str(InformationText.tab_text("重要", true)).is_equal("重要 ●")
	assert_str(InformationText.tab_text("重要", false)).is_equal("重要")


## 前提: 正常・時刻つき・T 区切り・空・形式違い。期待: 先頭の日付を YYYY/MM/DD にする（時差は変換しない）。読めないものは空。
func test_format_date() -> void:
	assert_str(InformationText.format_date("2026-12-05 09:00:00")).is_equal("2026/12/05")
	assert_str(InformationText.format_date("2026-12-04 23:59:59")).is_equal("2026/12/04")
	assert_str(InformationText.format_date("2026-12-05T00:00:00Z")).is_equal("2026/12/05")
	assert_str(InformationText.format_date("2026-12-05")).is_equal("2026/12/05")
	assert_str(InformationText.format_date("")).is_equal("")
	assert_str(InformationText.format_date("12/05/2026")).is_equal("")
	assert_str(InformationText.format_date("あした")).is_equal("")


## 前提: 日付あり・日付なし・未知のカテゴリ。期待: 「カテゴリ｜日付」、日付が読めなければ区切りごと省く。
func test_meta_line() -> void:
	var item := InformationItem.new(1, "t", "important", "/a.html", "2026-12-05 00:00:00")
	assert_str(InformationText.meta_line(item)).is_equal("重要｜2026/12/05")
	item.start_at = ""
	assert_str(InformationText.meta_line(item)).is_equal("重要")
	item.category = "zzz"
	item.start_at = "2026-01-02 00:00:00"
	assert_str(InformationText.meta_line(item)).is_equal("お知らせ｜2026/01/02")


## 前提: 空のタイトル。期待: 「（タイトルなし）」。あれば本文のまま。
func test_title_text() -> void:
	assert_str(InformationText.title_text("")).is_equal("（タイトルなし）")
	assert_str(InformationText.title_text("【録画用】重要")).is_equal("【録画用】重要")


## 前提: パネルの見た目。期待: メール（MailboxText）と同じ暗い紺・縁・角丸で、縁の太さは 3
## （全画面の枠を揃えた調整の退行を防ぐ。値は二重管理なので、メールの値と一致することも確かめる）。
func test_panel_style_matches_mailbox_values() -> void:
	assert_object(InformationText.PANEL_BG).is_equal(MailboxText.PANEL_BG)
	assert_object(InformationText.PANEL_BORDER).is_equal(MailboxText.PANEL_BORDER)
	assert_object(InformationText.PANEL_SELECTED_BG).is_equal(MailboxText.PANEL_SELECTED_BG)
	var style := InformationText.panel_style()
	assert_object(style.bg_color).is_equal(Color(0.07, 0.11, 0.2, 0.92))
	assert_int(style.corner_radius_top_left).is_equal(28)
	assert_int(style.border_width_left).is_equal(3)
