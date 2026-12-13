## ロケールの端末内保存（LocaleSettingsRepository の実装。client_design.md 2-3・5-4）。
##
## 目的: 設定画面で選んだ言語を次回起動でも引き継ぐ。
## 保存する場所（storage_dir の下。既定 user://）: locale_settings.json {"locale": "en"}
## 書き込みは一時ファイル（.tmp）に書いてから rename で確定する
## （LocalAuthTokenRepository.save_tokens() と同じ手順。書きかけのファイルで壊れないように）。
## 秘密情報ではないので暗号化は不要（既存の user://auth_tokens.json・device_id.save・master_state.json と
## 同じ置き場に並ぶ。5-4 節）。
class_name LocalLocaleSettingsRepository
extends LocaleSettingsRepository

const SETTINGS_FILE := "locale_settings.json"

var _storage_dir: String
var _locale: String = ""


## storage_dir は保存先のディレクトリ（テストで実機の user:// を汚さないよう差し替えられる）。
## 起動時に保存済みの値を読み込む。
func _init(storage_dir: String = "user://") -> void:
	_storage_dir = storage_dir if storage_dir.ends_with("/") else storage_dir + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_storage_dir))
	_load_locale()


func saved_locale() -> String:
	return _locale


## ロケールを保存する。書き込みに失敗してもメモリには保持する
## （この起動中は使え、次回起動は保存できていた前回の値、または未保存ならエンジンの現在ロケールに戻る）。
func save_locale(locale: String) -> void:
	_locale = locale
	var path := _storage_dir + SETTINGS_FILE
	var text := JSON.stringify({"locale": _locale})
	if not _write_atomically(path, text):
		push_warning("言語の設定を保存できませんでした")


## 保存済みの値を読む。ファイルが無い・壊れているときは空のまま（未保存扱い）。
func _load_locale() -> void:
	var path := _storage_dir + SETTINGS_FILE
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	_locale = str(parsed.get("locale", ""))


## path に text を書く（一時ファイル → rename）。成功なら true。
func _write_atomically(path: String, text: String) -> bool:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	# close の後で書き込みエラーを見る（バッファは close で flush される）
	file.close()
	var absolute_temp := ProjectSettings.globalize_path(temp_path)
	var write_ok := file.get_error() == OK
	if write_ok:
		write_ok = (
			DirAccess.rename_absolute(absolute_temp, ProjectSettings.globalize_path(path)) == OK
		)
	if not write_ok:
		DirAccess.remove_absolute(absolute_temp)
	return write_ok
