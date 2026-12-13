## 言語（ロケール）の組み立て（client-localization client_design.md 2-4・2-5）。
##
## AppContext が最初に作る（CoreModule・ApiClient より前）。ApiClient を作る前に Accept-Language の
## 元になるロケールを確定させる必要があるため（version・sign_up・sign_in は起動直後に呼ばれる）。
class_name SettingsModule
extends RefCounted

var _locale_settings_repository: LocaleSettingsRepository
var _locale_source: LocaleSource
var _change_locale_use_case: ChangeLocaleUseCase


func build(shared: ModuleShared) -> void:
	_locale_settings_repository = LocalLocaleSettingsRepository.new(shared.root)
	_locale_source = SystemLocale.new()
	var resolve_initial_locale_use_case := ResolveInitialLocaleUseCase.new(
		_locale_settings_repository, _locale_source
	)
	# 起動のこの時点で TranslationServer にロケールを適用する（以後の ApiConfig.language() や
	# tr() がこの値を使う）。戻り値は使わない（適用が目的）
	resolve_initial_locale_use_case.handle()
	_change_locale_use_case = ChangeLocaleUseCase.new(_locale_settings_repository, _locale_source)


func change_locale_use_case() -> ChangeLocaleUseCase:
	return _change_locale_use_case
