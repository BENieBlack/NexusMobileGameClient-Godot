## ResolveInitialLocaleUseCase・ChangeLocaleUseCase のテスト用の偽 LocaleSource。
## current_locale を差し替えられ、set_locale() の呼び出しを記録する（エンジンの TranslationServer に触れない）。
class_name FakeLocaleSource
extends LocaleSource

var current: String = ""
## set_locale() に渡された値の履歴
var applied: Array[String] = []


func current_locale() -> String:
	return current


func set_locale(locale: String) -> void:
	current = locale
	applied.append(locale)
