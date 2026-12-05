## 端末の既読の保存（InformationReadRepository の実装。client_design.md 5 節）。
##
## 目的: お知らせの既読 ID を端末のファイルに持つ。LocalAuthTokenRepository と同じ作り（FileAccess は data だけ）。
## 保存する場所: storage_dir（既定 user://）の information_read.json
##   {"version": 1, "read_ids": [101, 102]}（read_ids は整数・重複なし・昇順）。秘密ではない。暗号化しない。
## 読み込み: _init で 1 回だけ読み、以後の判定はメモリの集合を見る（毎回ファイルを読まない）。
##   - ファイルが無い → 空（すべて未読）
##   - 壊れている（JSON として読めない・辞書でない・read_ids が配列でない・version が 1 でない）
##     → 空として扱い push_warning。ファイルはその場で消さない（次に既読を書くときに上書きされる）。落ちない
##   - read_ids の要素が数値でない・負数・整数でない → その要素だけ捨てる（他は生かす）
## 書き込み: 変更があったときだけ、.tmp に書いて rename_absolute で確定する（書きかけで壊れない）。
##   失敗してもメモリには保持して push_warning（この起動中は効き、次回起動で未読に戻りうる）。
## 端末単位: アカウントを区別しない。セッション切れでも消さない（お知らせは全員共通。device_id を残す前例と同じ）。
class_name LocalInformationReadRepository
extends InformationReadRepository

const FILE_NAME := "information_read.json"
const FORMAT_VERSION := 1

var _storage_dir: String
## 既読の ID の集合（キー = ID、値 = true）
var _read: Dictionary = {}


## storage_dir は保存先（テストで実機の user:// を汚さないよう差し替えられる）。起動時に既読を読み込む。
func _init(storage_dir: String = "user://") -> void:
	_storage_dir = storage_dir if storage_dir.ends_with("/") else storage_dir + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_storage_dir))
	_load()


func is_read(id: int) -> bool:
	return _read.has(id)


func read_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _read:
		ids.append(id)
	ids.sort()
	return ids


func mark_read(id: int) -> void:
	if _read.has(id):
		return
	_read[id] = true
	_save()


func retain_only(ids: Array[int]) -> void:
	var keep := {}
	for id in ids:
		keep[id] = true
	var changed := false
	for id: int in _read.keys():
		if not keep.has(id):
			_read.erase(id)
			changed = true
	if changed:
		_save()


## 保存済みの既読を読む。無い・壊れているときは空のまま（壊れているときは警告。ファイルは消さない）。
func _load() -> void:
	var path := _storage_dir + FILE_NAME
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_warning("お知らせの既読ファイルを読めませんでした（空として扱います）")
		return
	var data: Dictionary = parsed
	var version: Variant = data.get("version", null)
	var raw_ids: Variant = data.get("read_ids", null)
	if not (version is float or version is int) or int(version) != FORMAT_VERSION:
		push_warning("お知らせの既読ファイルの版が違います（空として扱います）")
		return
	if not raw_ids is Array:
		push_warning("お知らせの既読ファイルの read_ids が配列ではありません（空として扱います）")
		return
	for raw: Variant in raw_ids:
		# JSON の数値は float。負数・整数でない値・数値でない値は、その要素だけ捨てる
		if (raw is float or raw is int) and raw >= 0 and float(int(raw)) == float(raw):
			_read[int(raw)] = true


## 既読をファイルに書く（失敗してもメモリは保持する）。
func _save() -> void:
	var text := JSON.stringify({"version": FORMAT_VERSION, "read_ids": read_ids()})
	if not _write_atomically(_storage_dir + FILE_NAME, text):
		push_warning("お知らせの既読を保存できませんでした")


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
