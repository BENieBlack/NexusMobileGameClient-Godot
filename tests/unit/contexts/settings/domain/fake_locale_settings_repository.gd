## ResolveInitialLocaleUseCase・ChangeLocaleUseCase のテスト用の偽 LocaleSettingsRepository。
## 保存済みの値を差し替えられ、save_locale() の呼び出しを記録する（ファイルに触れない）。
class_name FakeLocaleSettingsRepository
extends LocaleSettingsRepository

var saved: String = ""
## save_locale() に渡された値の履歴
var save_calls: Array[String] = []


func saved_locale() -> String:
	return saved


func save_locale(locale: String) -> void:
	saved = locale
	save_calls.append(locale)
