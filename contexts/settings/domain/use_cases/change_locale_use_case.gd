## 言語の切り替え（client_design.md 2-3。設定画面から呼ぶ）。
##
## 流れ: LocaleCode.normalize(locale) → LocaleSettingsRepository.save_locale() →
##       LocaleSource.set_locale()。
## 保存に失敗しても（LocaleSettingsRepository 側が push_warning する）set_locale() は実行し、
## 今回の起動中は選んだ言語で表示する（LocalAuthTokenRepository.save_tokens() と同じ「保存失敗でも
## メモリ・エンジンへの反映は続ける」考え方）。
class_name ChangeLocaleUseCase
extends RefCounted

var _locale_settings_repository: LocaleSettingsRepository
var _locale_source: LocaleSource


func _init(
	locale_settings_repository: LocaleSettingsRepository, locale_source: LocaleSource
) -> void:
	_locale_settings_repository = locale_settings_repository
	_locale_source = locale_source


func handle(locale: String) -> void:
	var normalized := LocaleCode.normalize(locale)
	_locale_settings_repository.save_locale(normalized)
	_locale_source.set_locale(normalized)
