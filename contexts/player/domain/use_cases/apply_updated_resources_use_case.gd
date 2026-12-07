## 各 API 応答の updated_resources を、ホームが読む所持データの保持へ取り込む UseCase（client_design.md 3-3）。
##
## 目的: login 以外の応答（ログインボーナスの再受け取り・メールの受け取りなど）が返す「変更のあった所持データ」を、
##       他コンテキストが player の中身（entities・Repository）を知らずに、公開 UseCase だけで反映できるようにする
##       （architecture.md 2 節 他コンテキスト）。
## 入力: UpdatedResources（core/domain/models。応答の辞書は data 層の UpdatedResourcesResponse が変換済み）。
## 取り込む範囲（ホームが読む 4 種だけ。ほかのキーは UpdatedResources が持たない）:
##   items（trx_item_list）      行の mst_item_id を主キーに差し替え（無ければ追加。変更のあった行だけが載りうるので全置き換えにしない）
##   wallets（trx_wallet_list）  行の mst_item_id を主キーに差し替え（無ければ追加。コインはここから読む）
##   staminas（trx_stamina_list）行の type を主キーに差し替え（無ければ追加）
##   diamond（trx_diamond）      単数。あれば置き換える
##   trx_unit_list・trx_equipment_list は今のホームが読まないので取り込まない
## 入力の扱い: has_*（キーが無い・null・型違い）が偽、または空なら現状維持（何も壊さない）。主キーの無い行は変換の段階で捨て済み。
## 削除行（is_delete）: 差し替えの行をそのまま入れ、表示側（CoinAmount など）の既存の除外に任せる。
## 一時のつなぎ（S5a。設計 2-2。S5b で消す）: PlayerState がまだ辞書で持つので、型付きの行は to_dict() で
##   応答と同じ形の辞書に戻してからマージする。このため U1 の許可リストにこのファイルが残る（Dictionary の語が残る）。
## 保持の更新: current() の trx_lists を直接書き換えず、新しい PlayerState を作って replace() する（全量置き換えの契約）。
## サーバー時刻のオフセットは更新しない（login のときだけ）。
## 失敗の扱い: 失敗しない（メモリのみ）。他の UseCase と形をそろえて Result を返す。
class_name ApplyUpdatedResourcesUseCase
extends RefCounted

const KEY_ITEMS := "trx_item_list"
const KEY_WALLETS := "trx_wallet_list"
const KEY_STAMINAS := "trx_stamina_list"

var _player_repository: PlayerRepository


func _init(player_repository: PlayerRepository) -> void:
	_player_repository = player_repository


func handle(updated_resources: UpdatedResources) -> Result:
	var current := _player_repository.current()
	# --- 1. 一覧 3 種を主キーで差し替える（元の配列は書き換えず、新しい辞書・配列を作る）---
	var trx_lists: Dictionary = current.trx_lists.duplicate()
	if updated_resources.has_items and not updated_resources.items.is_empty():
		var rows: Array = []
		for item in updated_resources.items:
			rows.append(item.to_dict())
		trx_lists[KEY_ITEMS] = _merge_rows(current.trx_list(KEY_ITEMS), rows, "mst_item_id")
	if updated_resources.has_wallets and not updated_resources.wallets.is_empty():
		var rows: Array = []
		for wallet in updated_resources.wallets:
			rows.append(wallet.to_dict())
		trx_lists[KEY_WALLETS] = _merge_rows(current.trx_list(KEY_WALLETS), rows, "mst_item_id")
	if updated_resources.has_staminas and not updated_resources.staminas.is_empty():
		var rows: Array = []
		for stamina in updated_resources.staminas:
			rows.append(stamina.to_dict())
		trx_lists[KEY_STAMINAS] = _merge_rows(current.trx_list(KEY_STAMINAS), rows, "type")

	# --- 2. 有償ダイヤ（単数）。あれば置き換える ---
	var trx_diamond: Dictionary = current.trx_diamond
	if updated_resources.has_diamond():
		trx_diamond = updated_resources.diamond.to_dict()

	# --- 3. 新しい PlayerState で置き換える（サーバー時刻の情報は引き継ぐ）---
	_player_repository.replace(
		PlayerState.new(
			current.sys_player,
			trx_lists,
			trx_diamond,
			current.server_time_offset_seconds,
			current.has_server_time
		)
	)
	return Result.success()


## existing に incoming の行を、primary_key の値で差し替える（無ければ末尾に追加。他の行は残す）。
## incoming は to_dict() の行（主キーは空でない）。
static func _merge_rows(existing: Array, incoming: Array, primary_key: String) -> Array:
	var merged: Array = existing.duplicate()
	for row: Dictionary in incoming:
		var key := str(row.get(primary_key, ""))
		var index := _index_of(merged, primary_key, key)
		if index >= 0:
			merged[index] = row
		else:
			merged.append(row)
	return merged


static func _index_of(rows: Array, primary_key: String, key: String) -> int:
	for i in range(rows.size()):
		var row: Variant = rows[i]
		if row is Dictionary and str(row.get(primary_key, "")) == key:
			return i
	return -1
