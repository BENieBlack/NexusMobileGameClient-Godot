## ガチャマスター（mst_gacha）を SQLite から読む（MstGachaRepository の実装）。
##
## 読み方・キャッシュなしの理由は local_mst_unit_repository.gd と同じ。
## 並び: sort_desc 降順、同じなら id 昇順（仮置き）。
## start_at / end_at は NULL（期限なし）を空文字にして持つ。
## title・description は mst_gacha__l10n（親と同じ SQLite ファイル。親名 mst_gacha のキーで引く）から、
## 呼び出しのたびに ApiConfig.language() の言語で読む（LocalMstItemRepository と同じ。言語の連鎖は作らない）。
## l10n の表・行が無いときは空文字（同梱 DB には l10n の表が無い）。
class_name LocalMstGachaRepository
extends MstGachaRepository

const TABLE := "mst_gacha"
const L10N_TABLE := "mst_gacha__l10n"
const COLUMNS := "deploy_key, id, sort_desc, is_active, start_at, end_at, daily_limit, has_step_up"

var _database: MasterDatabase


func _init(database: MasterDatabase) -> void:
	_database = database


func get_all() -> Array[MstGacha]:
	var sql := "SELECT %s FROM %s ORDER BY sort_desc DESC, id ASC" % [COLUMNS, TABLE]
	var gachas: Array[MstGacha] = []
	var rows := _database.select_rows(TABLE, sql)
	if rows.is_empty():
		return gachas
	# l10n は 1 回の問い合わせで全件引く（行ごとに引かない）
	var l10n := _l10n_rows()
	for row: Dictionary in rows:
		var gacha := _row_to_model(row)
		_apply_l10n(gacha, l10n.get(gacha.id, {}))
		gachas.append(gacha)
	return gachas


func get_by_id(id: String) -> MstGacha:
	var sql := "SELECT %s FROM %s WHERE id = ? LIMIT 1" % [COLUMNS, TABLE]
	var rows := _database.select_rows(TABLE, sql, [id])
	if rows.is_empty():
		return null
	var gacha := _row_to_model(rows[0])
	var l10n_sql := (
		"SELECT mst_gacha_id, title, description FROM %s WHERE mst_gacha_id = ? AND language = ? LIMIT 1"
		% L10N_TABLE
	)
	var l10n_rows := _database.select_rows(TABLE, l10n_sql, [id, ApiConfig.language()])
	if not l10n_rows.is_empty():
		_apply_l10n(gacha, l10n_rows[0])
	return gacha


## 今の言語の l10n 行を mst_gacha_id → 行で返す（表が無い・読めないときは空）。
func _l10n_rows() -> Dictionary:
	var sql := "SELECT mst_gacha_id, title, description FROM %s WHERE language = ?" % L10N_TABLE
	var by_id := {}
	for row: Dictionary in _database.select_rows(TABLE, sql, [ApiConfig.language()]):
		by_id[MasterRowReader.get_string(row, "mst_gacha_id")] = row
	return by_id


## l10n の行（無ければ空の辞書）のタイトル・説明をモデルへ書く。NULL は空文字。
func _apply_l10n(gacha: MstGacha, row: Dictionary) -> void:
	gacha.title = MasterRowReader.get_string(row, "title")
	gacha.description = MasterRowReader.get_string(row, "description")


func _row_to_model(row: Dictionary) -> MstGacha:
	var gacha := MstGacha.new()
	gacha.id = str(row.get("id", ""))
	gacha.deploy_key = int(row.get("deploy_key", 0))
	gacha.sort_desc = int(row.get("sort_desc", 0))
	gacha.is_active = int(row.get("is_active", 1)) != 0
	# NULL は null のまま str() すると "<null>" になるので、null を明示的に空文字にする
	var start_at: Variant = row.get("start_at", null)
	var end_at: Variant = row.get("end_at", null)
	gacha.start_at = "" if start_at == null else str(start_at)
	gacha.end_at = "" if end_at == null else str(end_at)
	gacha.daily_limit = int(row.get("daily_limit", 0))
	gacha.has_step_up = int(row.get("has_step_up", 0)) != 0
	return gacha
