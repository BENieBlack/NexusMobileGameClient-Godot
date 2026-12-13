## 現在のエンジンのロケールを扱う契約（client_design.md 2-1。Clock/SystemClock と同じ形）。
##
## 目的: 言語の判定・切り替え（contexts/settings の ResolveInitialLocaleUseCase・ChangeLocaleUseCase）が
##       TranslationServer を直接呼ばず、この契約を通して読み書きする。テストは偽の実装に差し替え、
##       エンジンのロケールに依存せずに期待値を固定できる。
## 実装: core/data/locale/system_locale.gd（TranslationServer をそのまま呼ぶ）。
class_name LocaleSource
extends RefCounted


## 現在のエンジンのロケール（例 "ja_JP"）。正規化（"ja" / "en" への変換）は呼び出し側（LocaleCode）が行う。
func current_locale() -> String:
	push_error("未実装: LocaleSource.current_locale")
	return ""


## エンジンのロケールを変える（以後の tr() ・ApiConfig.language() がこの値を使う）。
func set_locale(_locale: String) -> void:
	push_error("未実装: LocaleSource.set_locale")
