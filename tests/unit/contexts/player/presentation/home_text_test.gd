## HomeText（ホームの文字列）のテスト。通貨の頭打ち（home-player-info 10-2a・F13・N9）と、
## スタミナのポップアップの文（remain_text・stamina_popup_text）を確かめる。
## 翻訳移行（client-localization client_design.md 6 節 PR10）: 日本語の文字列を直接比較するのをやめ、
## TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールはテスト間で共有される
## エンジンの状態なので、before_test で ja に固定し、after_test で元に戻す（notification_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _summary(coin: int, diamond: int, logged_in: bool = true) -> HomeSummary:
	var summary := HomeSummary.new()
	summary.is_logged_in = logged_in
	summary.coin = coin
	summary.diamond_total = diamond
	return summary


## コインの表示の最大値は 99,999,999（8 桁。2026-12-14 に 9 桁から変更）。ちょうど最大値は「+」なし、超えたら「99,999,999+」。
func test_coin_is_capped_with_plus() -> void:
	assert_str(HomeText.coin_text(_summary(99_999_998, 0))).is_equal("99,999,998")
	assert_str(HomeText.coin_text(_summary(99_999_999, 0))).is_equal("99,999,999")
	assert_str(HomeText.coin_text(_summary(100_000_000, 0))).is_equal("99,999,999+")
	assert_str(HomeText.coin_text(_summary(9_000_000_000_000, 0))).is_equal("99,999,999+")


## ダイヤの表示の最大値は 999,999。ちょうど最大値は「+」なし、超えたら「999,999+」。
func test_diamond_is_capped_with_plus() -> void:
	assert_str(HomeText.diamond_text(_summary(0, 999_999))).is_equal("999,999")
	assert_str(HomeText.diamond_text(_summary(0, 1_000_000))).is_equal("999,999+")
	assert_str(HomeText.diamond_text(_summary(0, 9_000_000_000_000))).is_equal("999,999+")


## 0・負・未ログイン。負は頭打ちしない（そのまま）、未ログインは「-」。
func test_currency_zero_negative_and_logged_out() -> void:
	assert_str(HomeText.coin_text(_summary(0, 0))).is_equal("0")
	assert_str(HomeText.diamond_text(_summary(0, 0))).is_equal("0")
	assert_str(HomeText.coin_text(_summary(-5, -1234))).is_equal("-5")
	assert_str(HomeText.diamond_text(_summary(-5, -1234))).is_equal("-1,234")
	assert_str(HomeText.coin_text(_summary(1, 1, false))).is_equal("-")
	assert_str(HomeText.diamond_text(_summary(1, 1, false))).is_equal("-")


## 頭打ちは表示だけ。HomeSummary の値は変わらない。
func test_capping_does_not_change_summary() -> void:
	var summary := _summary(1_500_000_000, 2_000_000)
	HomeText.coin_text(summary)
	HomeText.diamond_text(summary)
	assert_int(summary.coin).is_equal(1_500_000_000)
	assert_int(summary.diamond_total).is_equal(2_000_000)


## スタミナは 3 桁（999 / 999）まで。頭打ちはしない。
func test_stamina_text_three_digits() -> void:
	var summary := _summary(0, 0)
	assert_str(HomeText.stamina_text(summary, StaminaDisplay.new(999, 999, -1, true))).is_equal(
		"999 / 999"
	)


## remain_text: 回復中は「次の回復まで mm:ss」、1 時間以上は h:mm:ss、出さないときは空文字。
func test_remain_text() -> void:
	assert_str(HomeText.remain_text(StaminaDisplay.new(42, 50, 200, true))).is_equal(
		TranslationServer.translate("player.home.remain_text") % "03:20"
	)
	assert_str(HomeText.remain_text(StaminaDisplay.new(1, 50, 3725, true))).is_equal(
		TranslationServer.translate("player.home.remain_text") % "1:02:05"
	)
	assert_str(HomeText.remain_text(StaminaDisplay.new(50, 50, -1, true))).is_equal("")


## stamina_popup_text: 回復中・満タン・最大値超過・時間が出せない・行なし。
func test_stamina_popup_text() -> void:
	assert_str(HomeText.stamina_popup_text(StaminaDisplay.new(42, 50, 200, true))).is_equal(
		TranslationServer.translate("player.home.remain_text") % "03:20"
	)
	assert_str(HomeText.stamina_popup_text(StaminaDisplay.new(50, 50, -1, true))).is_equal(
		TranslationServer.translate("player.home.stamina_full_text")
	)
	assert_str(HomeText.stamina_popup_text(StaminaDisplay.new(55, 50, -1, true))).is_equal(
		TranslationServer.translate("player.home.stamina_full_text")
	)
	# 最大値が不明・回復間隔が不明（現在値は最大値未満だが残り時間が出せない）
	assert_str(HomeText.stamina_popup_text(StaminaDisplay.new(42, -1, -1, true))).is_equal(
		TranslationServer.translate("player.home.stamina_unknown_text")
	)
	assert_str(HomeText.stamina_popup_text(StaminaDisplay.new(42, 50, -1, true))).is_equal(
		TranslationServer.translate("player.home.stamina_unknown_text")
	)
	# スタミナの行が無い: 空文字（開かない）
	assert_str(HomeText.stamina_popup_text(StaminaDisplay.new())).is_equal("")


## 読み上げ用の名前・設定ボタンの名前・スタミナのタップ領域の説明（固定文言）が、正しいキーを引くことを確かめる
## （.tscn 側は値を持たず、presenter が HomeText 経由で accessibility_name・tooltip_text に設定する）。
func test_static_screen_texts() -> void:
	assert_str(HomeText.mail_name()).is_equal(TranslationServer.translate("player.home.mail_name"))
	assert_str(HomeText.notice_name()).is_equal(
		TranslationServer.translate("player.home.notice_name")
	)
	assert_str(HomeText.notice_unread_name()).is_equal(
		TranslationServer.translate("player.home.notice_unread_name")
	)
	assert_str(HomeText.notification_name()).is_equal(
		TranslationServer.translate("player.home.notification_name")
	)
	assert_str(HomeText.notification_unread_name()).is_equal(
		TranslationServer.translate("player.home.notification_unread_name")
	)
	assert_str(HomeText.login_bonus_name()).is_equal(
		TranslationServer.translate("player.home.login_bonus_name")
	)
	assert_str(HomeText.stamina_name()).is_equal(
		TranslationServer.translate("player.home.stamina_name")
	)
	assert_str(HomeText.coin_name()).is_equal(TranslationServer.translate("player.home.coin_name"))
	assert_str(HomeText.diamond_name()).is_equal(
		TranslationServer.translate("player.home.diamond_name")
	)
	assert_str(HomeText.settings_name()).is_equal(
		TranslationServer.translate("player.home.settings_name")
	)
	assert_str(HomeText.stamina_tap_description()).is_equal(
		TranslationServer.translate("player.home.stamina_tap_description")
	)


## 「+」ボタンの読み上げ名は翻訳キーから引く（日本語は「…を増やす」。10-2 の仮置き）。
func test_plus_button_names() -> void:
	assert_str(HomeText.stamina_plus_name()).is_equal("スタミナを増やす")
	assert_str(HomeText.diamond_plus_name()).is_equal("ダイヤを増やす")
	assert_str(HomeText.coin_plus_name()).is_equal("コインを増やす")
