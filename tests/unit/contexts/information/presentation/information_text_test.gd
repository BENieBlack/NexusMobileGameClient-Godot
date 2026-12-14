## InformationText（お知らせ画面の文言・ラベル・色・日付・タブ。client_design.md 1-3・1-5・8-1）の単体テスト。
## 翻訳移行（client-localization client_design.md 6 節 PR8）: 日本語の文字列を直接比較するのをやめ、
## TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールはテスト間で共有される
## エンジンの状態なので、before_test で ja に固定し、after_test で元に戻す（notification_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## 前提: サーバーの 4 カテゴリのコード。期待: 固定のラベル（重要・イベント・メンテナンス・不具合）。
func test_category_labels() -> void:
	assert_str(InformationText.category_label("important")).is_equal(
		TranslationServer.translate("information.category.important")
	)
	assert_str(InformationText.category_label("event")).is_equal(
		TranslationServer.translate("information.category.event")
	)
	assert_str(InformationText.category_label("maintenance")).is_equal(
		TranslationServer.translate("information.category.maintenance")
	)
	assert_str(InformationText.category_label("bug")).is_equal(
		TranslationServer.translate("information.category.bug")
	)


## 前提: 廃止した gacha・未知・空のカテゴリ。期待: ラベルは既定（information.category.unknown）、色は灰（落ちない）。
func test_unknown_category_falls_back() -> void:
	for category in ["", "zzz", "gacha"]:
		# 廃止した gacha は未知と同じ（ラベル・色の定義は無い）
		assert_str(InformationText.category_label(category)).is_equal(
			TranslationServer.translate("information.category.unknown")
		)
		assert_object(InformationText.category_color(category)).is_equal(Color("#6C757D"))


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
	assert_str(InformationText.tab_label("important")).is_equal(
		TranslationServer.translate("information.category.important")
	)
	assert_str(InformationText.tab_label("event")).is_equal(
		TranslationServer.translate("information.category.event")
	)


## 前提: 未読の有無。期待: 未読ありは「<ラベル> ●」、なしはラベルだけ（数字は出さない）。
## ●（UNREAD_MARK）は言語に依存しない記号なので、ラベル側だけキー経由にする。
func test_tab_text_marks_unread() -> void:
	var label := TranslationServer.translate("information.category.important")
	assert_str(InformationText.tab_text(label, true)).is_equal(
		label + " " + InformationText.UNREAD_MARK
	)
	assert_str(InformationText.tab_text(label, false)).is_equal(label)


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
	var item := SysInformation.new(1, "t", "important", "/a.html", "2026-12-05 00:00:00")
	assert_str(InformationText.meta_line(item)).is_equal(
		TranslationServer.translate("information.category.important") + "｜2026/12/05"
	)
	item.start_at = ""
	assert_str(InformationText.meta_line(item)).is_equal(
		TranslationServer.translate("information.category.important")
	)
	item.category = "zzz"
	item.start_at = "2026-01-02 00:00:00"
	assert_str(InformationText.meta_line(item)).is_equal(
		TranslationServer.translate("information.category.unknown") + "｜2026/01/02"
	)


## 前提: 空のタイトル。期待: 既定文言（information.list.no_title）。あれば本文のまま。
func test_title_text() -> void:
	assert_str(InformationText.title_text("")).is_equal(
		TranslationServer.translate("information.list.no_title")
	)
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


## 前提: 画面の固定文言（戻る・タイトル・更新中・再試行・読み込み中・空の一覧・カテゴリ 0 件）。
## 期待: それぞれの翻訳キーの ja 訳と一致する（.tscn 側は翻訳キーを text に置き、エンジンの自動翻訳に任せる。
## ここでは InformationText 側の関数が正しいキーを引くことだけを確かめる）。
func test_static_screen_texts() -> void:
	assert_str(InformationText.back()).is_equal(
		TranslationServer.translate("information.common.back")
	)
	assert_str(InformationText.title()).is_equal(
		TranslationServer.translate("information.list.title")
	)
	assert_str(InformationText.refreshing()).is_equal(
		TranslationServer.translate("information.list.refreshing")
	)
	assert_str(InformationText.loading()).is_equal(
		TranslationServer.translate("information.body.loading")
	)
	assert_str(InformationText.retry()).is_equal(
		TranslationServer.translate("information.common.retry")
	)
	assert_str(InformationText.empty()).is_equal(
		TranslationServer.translate("information.list.empty")
	)
	assert_str(InformationText.empty_category()).is_equal(
		TranslationServer.translate("information.list.empty_category")
	)


## 前提: 本文が取れたが表示できるものが無い。期待: PR3 で先に移行済みの文言（information.content_unreadable）。
func test_content_unreadable_message() -> void:
	assert_str(InformationText.content_unreadable_message()).is_equal(
		TranslationServer.translate("information.content_unreadable")
	)
