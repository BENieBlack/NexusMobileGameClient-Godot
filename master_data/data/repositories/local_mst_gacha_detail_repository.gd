## ガチャの詳細マスター 5 表を SQLite から読む（MstGachaDetailRepository の実装）。
##
## 目的: MasterDatabase.try_select_rows の結果（data の型 MasterRowsResult）を、domain の
##       GachaMasterRowsResult に変換して返す。data の型はここで閉じる。select_rows は使わない
##       （失敗が空配列になり、読めないと 0 件を区別できないため）。
## 5 表は同梱 DB に無く、配信があるときだけ更新 DB に入る（必須テーブルにしない。client_design.md 0 節 c）。
##   無いとき・列が無いときは readable = false。読めて 0 件のときは readable = true の空。
## 列は SELECT * で読む（古い配信ファイルで列が欠けても、並べ替えに使う列以外は既定値で読める）。
##   NULL・欠落は MasterRowReader の既定値（空文字・0・偽）。キャッシュは持たない。
class_name LocalMstGachaDetailRepository
extends MstGachaDetailRepository

const TABLE_COST := "mst_gacha_cost"
const TABLE_RARITY_RATE := "mst_gacha_rarity_rate"
const TABLE_STEP := "mst_gacha_step"
const TABLE_STEP_BONUS := "mst_gacha_step_bonus"
const TABLE_BONUS_CONTENT := "mst_gacha_step_bonus_content"

var _database: MasterDatabase


func _init(database: MasterDatabase) -> void:
	_database = database


func costs(gacha_id: String) -> GachaMasterRowsResult:
	var sql := "SELECT * FROM %s WHERE mst_gacha_id = ? ORDER BY id ASC" % TABLE_COST
	var fetched := _database.try_select_rows(TABLE_COST, sql, [gacha_id])
	if not fetched.ok:
		return GachaMasterRowsResult.unreadable()
	var rows: Array[MstGachaCost] = []
	for row: Dictionary in fetched.rows:
		var model := MstGachaCost.new()
		model.id = MasterRowReader.get_string(row, "id")
		model.mst_gacha_id = MasterRowReader.get_string(row, "mst_gacha_id")
		model.draw_count = MasterRowReader.get_int(row, "draw_count")
		model.cost_type = MasterRowReader.get_string(row, "cost_type")
		model.cost_mst_id = MasterRowReader.get_string(row, "cost_mst_id")
		model.cost_amount = MasterRowReader.get_int(row, "cost_amount")
		model.is_active = MasterRowReader.get_bool(row, "is_active")
		rows.append(model)
	return GachaMasterRowsResult.of_costs(rows)


func rarity_rates(gacha_id: String) -> GachaMasterRowsResult:
	var sql := (
		"SELECT * FROM %s WHERE mst_gacha_id = ? ORDER BY rarity DESC, id ASC" % TABLE_RARITY_RATE
	)
	var fetched := _database.try_select_rows(TABLE_RARITY_RATE, sql, [gacha_id])
	if not fetched.ok:
		return GachaMasterRowsResult.unreadable()
	var rows: Array[MstGachaRarityRate] = []
	for row: Dictionary in fetched.rows:
		var model := MstGachaRarityRate.new()
		model.id = MasterRowReader.get_string(row, "id")
		model.mst_gacha_id = MasterRowReader.get_string(row, "mst_gacha_id")
		model.rarity = MasterRowReader.get_int(row, "rarity")
		model.rate = MasterRowReader.get_int(row, "rate")
		rows.append(model)
	return GachaMasterRowsResult.of_rarity_rates(rows)


func steps(gacha_id: String) -> GachaMasterRowsResult:
	var sql := (
		"SELECT * FROM %s WHERE mst_gacha_id = ? ORDER BY step_number ASC, id ASC" % TABLE_STEP
	)
	var fetched := _database.try_select_rows(TABLE_STEP, sql, [gacha_id])
	if not fetched.ok:
		return GachaMasterRowsResult.unreadable()
	var rows: Array[MstGachaStep] = []
	for row: Dictionary in fetched.rows:
		var model := MstGachaStep.new()
		model.id = MasterRowReader.get_string(row, "id")
		model.mst_gacha_id = MasterRowReader.get_string(row, "mst_gacha_id")
		model.step_number = MasterRowReader.get_int(row, "step_number")
		model.draw_count = MasterRowReader.get_int(row, "draw_count")
		model.is_active = MasterRowReader.get_bool(row, "is_active")
		rows.append(model)
	return GachaMasterRowsResult.of_steps(rows)


func step_bonuses(step_id: String) -> GachaMasterRowsResult:
	var sql := "SELECT * FROM %s WHERE mst_gacha_step_id = ? ORDER BY id ASC" % TABLE_STEP_BONUS
	var fetched := _database.try_select_rows(TABLE_STEP_BONUS, sql, [step_id])
	if not fetched.ok:
		return GachaMasterRowsResult.unreadable()
	var rows: Array[MstGachaStepBonus] = []
	for row: Dictionary in fetched.rows:
		var model := MstGachaStepBonus.new()
		model.id = MasterRowReader.get_string(row, "id")
		model.mst_gacha_step_id = MasterRowReader.get_string(row, "mst_gacha_step_id")
		model.selection_type = MasterRowReader.get_string(row, "selection_type")
		model.is_active = MasterRowReader.get_bool(row, "is_active")
		rows.append(model)
	return GachaMasterRowsResult.of_step_bonuses(rows)


func bonus_contents(bonus_id: String) -> GachaMasterRowsResult:
	var sql := (
		"SELECT * FROM %s WHERE mst_gacha_step_bonus_id = ? ORDER BY sort_order ASC, id ASC"
		% TABLE_BONUS_CONTENT
	)
	var fetched := _database.try_select_rows(TABLE_BONUS_CONTENT, sql, [bonus_id])
	if not fetched.ok:
		return GachaMasterRowsResult.unreadable()
	var rows: Array[MstGachaStepBonusContent] = []
	for row: Dictionary in fetched.rows:
		var model := MstGachaStepBonusContent.new()
		model.id = MasterRowReader.get_string(row, "id")
		model.mst_gacha_step_bonus_id = MasterRowReader.get_string(row, "mst_gacha_step_bonus_id")
		model.content_type = MasterRowReader.get_string(row, "content_type")
		model.content_mst_id = MasterRowReader.get_string(row, "content_mst_id")
		model.content_quantity = MasterRowReader.get_int(row, "content_quantity")
		model.amount = MasterRowReader.get_int(row, "amount")
		model.sort_order = MasterRowReader.get_int(row, "sort_order")
		model.is_active = MasterRowReader.get_bool(row, "is_active")
		rows.append(model)
	return GachaMasterRowsResult.of_bonus_contents(rows)
