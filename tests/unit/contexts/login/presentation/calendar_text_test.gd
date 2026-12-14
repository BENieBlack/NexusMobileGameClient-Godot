## CalendarText（カレンダーの固定文字）のテスト（client_design.md 1-3・1-2）。
## 翻訳移行（client-localization client_design.md 6 節 PR6）: 日本語の文字列を直接比較するのをやめ、
## TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールはテスト間で共有される
## エンジンの状態なので、before_test で ja に固定し、after_test で元に戻す（notification_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## 前提: 日数・数量・件数。期待: 設計の文字（N 日目・x桁区切り・全角プラスの＋n）。
func test_basic_texts() -> void:
	assert_str(CalendarText.day_text(7)).is_equal(
		TranslationServer.translate("login.calendar.day_text") % 7
	)
	assert_str(CalendarText.quantity_text(20000)).is_equal("x20,000")
	assert_str(CalendarText.quantity_text(0)).is_equal("x0")
	assert_str(CalendarText.extra_text(2)).is_equal("＋2")


## 前提: 通常・VIP（レベルあり・なし）。期待: 見出しの文字。VIP は全角スペース区切り、レベル 0 は「VIP ボーナス」だけ。
func test_stage_header() -> void:
	assert_str(CalendarText.stage_header(false, 0)).is_equal(
		TranslationServer.translate("login.calendar.normal_header")
	)
	assert_str(CalendarText.stage_header(true, 3)).is_equal(
		"%s　VIP %d" % [TranslationServer.translate("login.calendar.vip_header"), 3]
	)
	assert_str(CalendarText.stage_header(true, 0)).is_equal(
		TranslationServer.translate("login.calendar.vip_header")
	)


## 前提: 画面の固定文言（受け取り済みの旨・報酬の見出し・読み込み中・今日の印）。
## 期待: それぞれの翻訳キーの ja 訳と一致する（.tscn 側は翻訳キーを text に置き、エンジンの自動翻訳に任せる。
## ここでは CalendarText 側の関数が正しいキーを引くことだけを確かめる）。
func test_static_screen_texts() -> void:
	assert_str(CalendarText.received_notice()).is_equal(
		TranslationServer.translate("login.calendar.received_notice")
	)
	assert_str(CalendarText.rewards_header()).is_equal(
		TranslationServer.translate("login.calendar.rewards_header")
	)
	assert_str(CalendarText.loading()).is_equal(
		TranslationServer.translate("login.calendar.loading")
	)
	assert_str(CalendarText.today_badge()).is_equal(
		TranslationServer.translate("login.calendar.today_badge")
	)
