## ロケールの保存先の契約（client_design.md 2-3）。
##
## テストで偽の実装に差し替える Repository（.claude/architecture.md 2 節）。
## 実装: contexts/settings/data/repositories/local_locale_settings_repository.gd。
class_name LocaleSettingsRepository
extends RefCounted


## 保存済みのロケール（"ja" / "en"）。未保存なら空文字（ResolveInitialLocaleUseCase が次の候補へ進む）。
func saved_locale() -> String:
	push_error("未実装: LocaleSettingsRepository.saved_locale")
	return ""


## ロケールを保存する。
func save_locale(_locale: String) -> void:
	push_error("未実装: LocaleSettingsRepository.save_locale")
