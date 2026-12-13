## ResolveInitialLocaleUseCase の単体テスト（client_design.md 2-3）。
## 優先順: ① 保存済みの値 ② エンジンの現在ロケール ③ LocaleCode.DEFAULT。
extends GdUnitTestSuite

var _settings: FakeLocaleSettingsRepository
var _source: FakeLocaleSource


func before_test() -> void:
	_settings = FakeLocaleSettingsRepository.new()
	_source = FakeLocaleSource.new()


## 前提: 保存済みの値がある。期待: 保存済みの値を正規化して使う（エンジンの現在値は見ない）。
func test_uses_saved_locale_when_present() -> void:
	_settings.saved = "en"
	_source.current = "ja_JP"
	var use_case := ResolveInitialLocaleUseCase.new(_settings, _source)
	assert_str(use_case.handle()).is_equal("en")
	assert_array(_source.applied).is_equal(["en"])


## 前提: 保存済みの値が未対応の表記。期待: 正規化してから使う。
func test_normalizes_saved_locale() -> void:
	_settings.saved = "en_US"
	var use_case := ResolveInitialLocaleUseCase.new(_settings, _source)
	assert_str(use_case.handle()).is_equal("en")


## 前提: 保存済みの値が無い。期待: エンジンの現在ロケール（OS 検出）を正規化して使う。
func test_falls_back_to_engine_locale_when_not_saved() -> void:
	_settings.saved = ""
	_source.current = "en_US"
	var use_case := ResolveInitialLocaleUseCase.new(_settings, _source)
	assert_str(use_case.handle()).is_equal("en")
	assert_array(_source.applied).is_equal(["en"])


## 前提: 保存済みの値もエンジンの現在ロケールも未対応・空。期待: 既定（"ja"）を使う。
func test_falls_back_to_default_when_nothing_resolves() -> void:
	_settings.saved = ""
	_source.current = ""
	var use_case := ResolveInitialLocaleUseCase.new(_settings, _source)
	assert_str(use_case.handle()).is_equal(LocaleCode.DEFAULT)
