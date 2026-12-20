## 設定画面の presenter（client_design.md 1-1・2-3）。
##
## 目的: 言語の選択（日本語／English）を表示・切り替える。通信は行わない（ローカルの設定のみ）。
## 流れ:
##   1. 開いたとき（_ready）: 現在の言語（TranslationServer.get_locale() を LocaleCode.normalize() した値）
##      に合わせて、選択中の言語のボタンを押せない見た目にする（1-1 節）
##   2. 言語のボタンを押す: ChangeLocaleUseCase.handle(locale) を呼び、保存と TranslationServer への
##      適用を終えたあと get_tree().reload_current_scene() で自分自身を作り直す（1-1 節。設定画面の
##      ラベルがその場で新しい言語に変わることをその場で確認できる。reload_current_scene() が
##      .tscn から読んだシーンで tr() を再評価することは PR1 の試作で確認済み。8 節未解決点 4）
##   3. 「戻る」: SceneRouter.goto_home()（他画面と同じ形。連打しても 1 回だけ遷移する）
## 状態: 読み込み中・エラー・空は無い（ローカル処理のみで失敗がほぼ無いため。保存に失敗しても
##   ChangeLocaleUseCase 側で続ける〔push_warning。メモリ・エンジンへの反映は続ける〕ので、
##   画面側で失敗を表示する分岐は持たない。1-1 節）。
## Android の戻る操作: 「戻る」ボタンと同じ（仮置き。実機は未確認。他画面と同じ扱い）。
class_name SettingsPresenter
extends Control

var _change_locale: ChangeLocaleUseCase
var _router: Object
var _is_configured: bool = false
## reload_current_scene() 待ち・遷移中（連打しても 1 回だけにする）
var _is_leaving: bool = false

@onready var _header: PanelContainer = %Header
@onready var _language_section: PanelContainer = %LanguageSection
@onready var _back_button: Button = %BackButton
@onready var _title_label: Label = %TitleLabel
@onready var _language_label: Label = %LanguageLabel
@onready var _japanese_button: Button = %JapaneseButton
@onready var _english_button: Button = %EnglishButton


## UseCase と遷移の相手を渡す。_ready より前に呼ぶとその値を使い、呼ばなければ _ready がオートロードから取る。
func setup(change_locale: ChangeLocaleUseCase, router: Object) -> void:
	_change_locale = change_locale
	_router = router
	_is_configured = true


func _ready() -> void:
	if not _is_configured:
		setup(AppContext.change_locale_use_case(), SceneRouter)
	_header.add_theme_stylebox_override("panel", SettingsText.panel_style())
	_language_section.add_theme_stylebox_override("panel", SettingsText.panel_style())
	_back_button.pressed.connect(_on_back_pressed)
	_japanese_button.pressed.connect(_on_japanese_pressed)
	_english_button.pressed.connect(_on_english_pressed)
	_render_text()
	_render_selection()


## Android の戻る操作: 「戻る」と同じ（仮置き。実機は未確認。他画面と同じ扱い）。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not BackRequest.is_consumed(self):
		_on_back_pressed()


## 固定の文言を反映する（tr() は SettingsText 経由。言語名のラベル自体は翻訳しない）。
func _render_text() -> void:
	_title_label.text = SettingsText.title()
	_language_label.text = SettingsText.language_label()
	_back_button.text = SettingsText.back()
	_japanese_button.text = SettingsText.JAPANESE_LABEL
	_english_button.text = SettingsText.ENGLISH_LABEL


## 現在の言語に合わせて、選択中のボタンを押せない見た目にする。
func _render_selection() -> void:
	var current := LocaleCode.normalize(TranslationServer.get_locale())
	_japanese_button.disabled = current == "ja"
	_english_button.disabled = current == "en"


func _on_japanese_pressed() -> void:
	_change_language("ja")


func _on_english_pressed() -> void:
	_change_language("en")


## 保存＋エンジンへの適用を終えてから、画面自体を作り直す（1-1 節）。
func _change_language(locale: String) -> void:
	if _is_leaving:
		return
	_change_locale.handle(locale)
	_is_leaving = true
	get_tree().reload_current_scene()


func _on_back_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_home()
