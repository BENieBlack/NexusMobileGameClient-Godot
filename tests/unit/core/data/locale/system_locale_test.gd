## SystemLocale の単体テスト（TranslationServer をそのまま呼ぶ薄い実装。client_design.md 2-1）。
## エンジンのロケールはテスト間で共有される状態なので、before_test で退避し after_test で元に戻す。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## 前提: set_locale() で "en" に変える。期待: current_locale() が TranslationServer.get_locale() と一致する。
func test_set_locale_is_reflected_in_current_locale() -> void:
	var locale := SystemLocale.new()
	locale.set_locale("en")
	assert_str(locale.current_locale()).is_equal("en")
	assert_str(locale.current_locale()).is_equal(TranslationServer.get_locale())
