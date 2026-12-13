## LocaleCode.normalize() の単体テスト（client_design.md 2-1）。
extends GdUnitTestSuite


## 前提: 対応言語のロケール（"_" 区切り）。期待: 言語部分だけを小文字で返す。
func test_normalizes_supported_locale_with_underscore() -> void:
	assert_str(LocaleCode.normalize("ja_JP")).is_equal("ja")
	assert_str(LocaleCode.normalize("en_US")).is_equal("en")


## 前提: "-" 区切りの表記（例: ブラウザ・HTTP の Accept-Language 風）。期待: 同じく言語部分を返す。
func test_normalizes_supported_locale_with_hyphen() -> void:
	assert_str(LocaleCode.normalize("en-US")).is_equal("en")


## 前提: 大文字・小文字混在。期待: 大文字小文字を区別せず判定する。
func test_normalizes_case_insensitively() -> void:
	assert_str(LocaleCode.normalize("JA")).is_equal("ja")
	assert_str(LocaleCode.normalize("EN_us")).is_equal("en")


## 前提: 未対応のロケール（フランス語）。期待: 既定（"ja"）に落ちる。
func test_unsupported_locale_falls_back_to_default() -> void:
	assert_str(LocaleCode.normalize("fr_FR")).is_equal(LocaleCode.DEFAULT)


## 前提: 空文字（未設定）。期待: 既定（"ja"）。
func test_empty_locale_falls_back_to_default() -> void:
	assert_str(LocaleCode.normalize("")).is_equal("ja")
