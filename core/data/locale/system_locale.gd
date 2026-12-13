## エンジンの現在のロケールを扱う LocaleSource の実装（client_design.md 2-1。SystemClock と同じ形）。
##
## TranslationServer をそのまま呼ぶ（core/data はエンジン呼び出しを直接してよい。0 節 h・ApiConfig と同じ）。
## エンジンは起動時に OS のロケールを初期値にするので、current_locale() は OS 検出を兼ねる。
class_name SystemLocale
extends LocaleSource


func current_locale() -> String:
	return TranslationServer.get_locale()


func set_locale(locale: String) -> void:
	TranslationServer.set_locale(locale)
