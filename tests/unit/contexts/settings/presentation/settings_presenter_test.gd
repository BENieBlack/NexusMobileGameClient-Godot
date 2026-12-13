## SettingsPresenter の単体テスト（client_design.md 1-1・2-3）。
##
## 偽の ChangeLocaleUseCase（FakeLocaleSettingsRepository・FakeLocaleSource を使う本物の UseCase）と、
## 呼び出しを記録する偽のルーター（ScreenTestDoubles.FakeRouter）を渡し、文言・選択中のボタンの
## ハイライト・戻るを確かめる。FakeLocaleSource はエンジンの TranslationServer に触れないので、
## 「画面が作り直されて新しい言語で出る」こと自体の確認だけは SystemLocale（本物）を使う
## （test_pressing_english_changes_locale_and_reloads_scene）。
## reload_current_scene() が .tscn から読んだシーンで tr() 相当を再評価することは、PR1 の試作
## （debug script。8 節未解決点 4）でも確認済み。
## ここでは、.tscn から読んだインスタンスを get_tree().current_scene に設定することで
## reload_current_scene() が実際に動く状態にして確かめる（current_scene はテスト後に null へ戻す）。
extends GdUnitTestSuite

const SETTINGS_SCENE := "res://contexts/settings/presentation/settings/settings.tscn"

var _settings_repository: FakeLocaleSettingsRepository
var _locale_source: FakeLocaleSource
var _router: ScreenTestDoubles.FakeRouter
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_settings_repository = FakeLocaleSettingsRepository.new()
	_locale_source = FakeLocaleSource.new()
	_router = ScreenTestDoubles.FakeRouter.new()


func after_test() -> void:
	get_tree().current_scene = null
	TranslationServer.set_locale(_saved_locale)


## 偽の依存で設定画面を作って載せる。current_scene に設定して reload_current_scene() を使えるようにする
## （SceneTree.set_current_scene はシーン木の root 直下の子しか受け付けないため、
## GdUnitTestSuite 自身〔self〕ではなく get_tree().root に足す）。locale_source は既定で偽物
## （エンジンに触れない）。本物のエンジンの反映を確かめるテストだけ SystemLocale を渡す。
func _start(initial_locale: String, locale_source: LocaleSource = null) -> Control:
	TranslationServer.set_locale(initial_locale)
	var instance: Control = load(SETTINGS_SCENE).instantiate()
	instance.setup(
		ChangeLocaleUseCase.new(
			_settings_repository, locale_source if locale_source else _locale_source
		),
		_router
	)
	get_tree().root.add_child(instance)
	auto_free(instance)
	get_tree().current_scene = instance
	await get_tree().process_frame
	return instance


## 前提: 現在の言語が日本語。期待: タイトル・言語ラベル・戻るボタンが日本語で出て、
## 「日本語」ボタンは押せない（選択中）、「English」は押せる。
func test_renders_japanese_text_and_disables_current_language() -> void:
	var instance := await _start("ja")
	assert_str((instance.get_node("%TitleLabel") as Label).text).is_equal("設定")
	assert_str((instance.get_node("%LanguageLabel") as Label).text).is_equal("言語")
	assert_str((instance.get_node("%BackButton") as Button).text).is_equal("戻る")
	assert_bool((instance.get_node("%JapaneseButton") as Button).disabled).is_true()
	assert_bool((instance.get_node("%EnglishButton") as Button).disabled).is_false()


## 前提: 現在の言語が英語。期待: タイトルなどが英語で出て、「English」が押せない（選択中）。
func test_renders_english_text_and_disables_current_language() -> void:
	var instance := await _start("en")
	assert_str((instance.get_node("%TitleLabel") as Label).text).is_equal("Settings")
	assert_bool((instance.get_node("%JapaneseButton") as Button).disabled).is_false()
	assert_bool((instance.get_node("%EnglishButton") as Button).disabled).is_true()


## 前提: 日本語表示中。操作: 「English」を押す。期待: ChangeLocaleUseCase が "en" で保存・適用され、
## 画面が作り直されて英語表示になる（同じインスタンスではなくなる）。SystemLocale（本物）を使い、
## エンジンの TranslationServer が実際に "en" になることまで確かめる。
func test_pressing_english_changes_locale_and_reloads_scene() -> void:
	var instance := await _start("ja", SystemLocale.new())
	(instance.get_node("%EnglishButton") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_array(_settings_repository.save_calls).is_equal(["en"])
	assert_str(TranslationServer.get_locale()).is_equal("en")
	assert_bool(get_tree().current_scene == instance).is_false()
	assert_str((get_tree().current_scene.get_node("%TitleLabel") as Label).text).is_equal(
		"Settings"
	)
	auto_free(get_tree().current_scene)


## 前提: 画面を開いている。操作: 「戻る」を押す。期待: ルーターの goto_home が 1 回呼ばれる。
func test_back_button_goes_home() -> void:
	var instance := await _start("ja")
	(instance.get_node("%BackButton") as Button).pressed.emit()
	assert_array(_router.calls).is_equal(["home"])


## 連打しても戻る遷移は 1 回だけ。
func test_back_button_only_navigates_once() -> void:
	var instance := await _start("ja")
	var back := instance.get_node("%BackButton") as Button
	back.pressed.emit()
	back.pressed.emit()
	assert_array(_router.calls).is_equal(["home"])
