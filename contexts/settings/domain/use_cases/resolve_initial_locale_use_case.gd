## 起動時のロケールを決め、エンジンへ適用する（client_design.md 2-3・2-4・2-5）。
##
## AppContext が ApiClient を作る前（_build の最初）に 1 回だけ呼ぶ。以後の ApiConfig.language()・
## tr() がここで確定した値を使う。
## 優先順:
##   ① 保存済みの値（LocaleSettingsRepository.saved_locale()。空でなければ LocaleCode.normalize() を通す）
##   ② エンジンの現在ロケール（LocaleSource.current_locale() を正規化。Godot はエンジン起動時に
##      OS のロケールを初期値にするため、ここで OS 検出を兼ねる）
##   ③ LocaleCode.DEFAULT（"ja"）
class_name ResolveInitialLocaleUseCase
extends RefCounted

var _locale_settings_repository: LocaleSettingsRepository
var _locale_source: LocaleSource


func _init(
	locale_settings_repository: LocaleSettingsRepository, locale_source: LocaleSource
) -> void:
	_locale_settings_repository = locale_settings_repository
	_locale_source = locale_source


## 決めたロケール（"ja" / "en"）を返す。副作用として LocaleSource.set_locale() で適用する。
func handle() -> String:
	var saved := _locale_settings_repository.saved_locale()
	var source := saved if saved != "" else _locale_source.current_locale()
	var locale := LocaleCode.normalize(source)
	_locale_source.set_locale(locale)
	return locale
