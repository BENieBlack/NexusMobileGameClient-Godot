## ガチャの保持先（GachaStateRepository の実装。メモリのみ）。
##
## 目的: login の trx_gacha_list と draw の trx_gacha を、画面が表示するまで持つ（画面は通信しない）。
##       LocalLoginBonusStateRepository と同じ作り。永続化しない。セッションが無効になったときは
##       clear() で空にする（GachaModule.clear_session。別のプレイヤーの状態を残さない）。
class_name LocalGachaStateRepository
extends GachaStateRepository

var _rows: Array[TrxGacha] = []
var _daily_reset_at: String = ""


func replace_all(rows: Array[TrxGacha], daily_reset_at: String) -> void:
	_rows = rows.duplicate()
	_daily_reset_at = daily_reset_at


func upsert(row: TrxGacha) -> void:
	for i in range(_rows.size()):
		if _rows[i].mst_gacha_id == row.mst_gacha_id:
			_rows[i] = row
			return
	_rows.append(row)


func remove(mst_gacha_id: String) -> void:
	for i in range(_rows.size()):
		if _rows[i].mst_gacha_id == mst_gacha_id:
			_rows.remove_at(i)
			return


func list() -> Array[TrxGacha]:
	return _rows


func find(mst_gacha_id: String) -> TrxGacha:
	for row in _rows:
		if row.mst_gacha_id == mst_gacha_id:
			return row
	return null


func daily_reset_at() -> String:
	return _daily_reset_at


func clear() -> void:
	_rows = []
	_daily_reset_at = ""
