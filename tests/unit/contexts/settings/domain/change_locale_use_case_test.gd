## ChangeLocaleUseCase の単体テスト（client_design.md 2-3）。
## 保存 → エンジンへの適用の順。保存先の失敗（push_warning）はここでは確かめず、呼び出しの順序と
## 正規化だけを確かめる（LocalLocaleSettingsRepository 側のテストで保存の失敗耐性を確かめる）。
extends GdUnitTestSuite

var _settings: FakeLocaleSettingsRepository
var _source: FakeLocaleSource
var _use_case: ChangeLocaleUseCase


func before_test() -> void:
	_settings = FakeLocaleSettingsRepository.new()
	_source = FakeLocaleSource.new()
	_use_case = ChangeLocaleUseCase.new(_settings, _source)


## 前提: 対応言語を渡す。期待: 保存とエンジンへの適用の両方にその言語が渡る。
func test_saves_and_applies_locale() -> void:
	_use_case.handle("en")
	assert_array(_settings.save_calls).is_equal(["en"])
	assert_array(_source.applied).is_equal(["en"])


## 前提: 未対応の表記（"en-US"）を渡す。期待: 正規化してから保存・適用する。
func test_normalizes_locale_before_saving_and_applying() -> void:
	_use_case.handle("en-US")
	assert_array(_settings.save_calls).is_equal(["en"])
	assert_array(_source.applied).is_equal(["en"])


## 前提: 未対応のロケール（フランス語）を渡す。期待: 既定（"ja"）に正規化してから保存・適用する。
func test_normalizes_unsupported_locale_to_default() -> void:
	_use_case.handle("fr_FR")
	assert_array(_settings.save_calls).is_equal(["ja"])
	assert_array(_source.applied).is_equal(["ja"])
