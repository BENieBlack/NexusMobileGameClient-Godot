## AgreementText（規約同意画面の固定文言。client_design.md: title-to-home/client_design.md 1-2・
## client-localization/client_design.md 6 節 PR11）の単体テスト。
## 翻訳移行: 日本語の文字列を直接比較するのをやめ、TranslationServer.translate(key) の戻り値（ja ロケール）と
## 比較する。ロケールはテスト間で共有されるエンジンの状態なので、before_test で ja に固定し、
## after_test で元に戻す（title_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## 前提: 画面の固定文言（見出し・取得中・ボタン各種）。
## 期待: それぞれの翻訳キーの ja 訳と一致する（AgreementText 側が正しいキーを引くことだけを確かめる）。
func test_texts() -> void:
	assert_str(AgreementText.title()).is_equal(TranslationServer.translate("agreement.list.title"))
	assert_str(AgreementText.loading()).is_equal(
		TranslationServer.translate("agreement.list.loading")
	)
	assert_str(AgreementText.confirm_button()).is_equal(
		TranslationServer.translate("agreement.list.confirm_button")
	)
	assert_str(AgreementText.agree_all()).is_equal(
		TranslationServer.translate("agreement.list.agree_all")
	)
	assert_str(AgreementText.retry()).is_equal(
		TranslationServer.translate("agreement.common.retry")
	)
	assert_str(AgreementText.sending()).is_equal(
		TranslationServer.translate("agreement.list.sending")
	)
