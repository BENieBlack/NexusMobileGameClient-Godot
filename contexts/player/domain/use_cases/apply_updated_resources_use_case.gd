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
## 保持の更新: current() の行を直接書き換えず、新しい PlayerState を作って replace() する（全量置き換えの契約）。
## サーバー時刻のオフセットは更新しない（login のときだけ）。
## 失敗の扱い: 失敗しない（メモリのみ）。他の UseCase と形をそろえて Result を返す。
class_name ApplyUpdatedResourcesUseCase
extends RefCounted

var _player_repository: PlayerRepository


func _init(player_repository: PlayerRepository) -> void:
	_player_repository = player_repository


func handle(updated_resources: UpdatedResources) -> Result:
	var current := _player_repository.current()
	var items := current.items
	var wallets := current.wallets
	var staminas := current.staminas
	var diamond := current.diamond
	# --- 1. 一覧 3 種を主キーで差し替える（元の配列は書き換えず、新しい配列を作る）---
	if updated_resources.has_items and not updated_resources.items.is_empty():
		items = _merged_items(items, updated_resources.items)
	if updated_resources.has_wallets and not updated_resources.wallets.is_empty():
		wallets = _merged_wallets(wallets, updated_resources.wallets)
	if updated_resources.has_staminas and not updated_resources.staminas.is_empty():
		staminas = _merged_staminas(staminas, updated_resources.staminas)

	# --- 2. 有償ダイヤ（単数）。あれば置き換える ---
	if updated_resources.has_diamond():
		diamond = updated_resources.diamond

	# --- 3. 新しい PlayerState で置き換える（サーバー時刻の情報は引き継ぐ）---
	_player_repository.replace(
		PlayerState.new(
			current.sys_player,
			items,
			wallets,
			staminas,
			diamond,
			current.server_time_offset_seconds,
			current.has_server_time
		)
	)
	return Result.success()


## existing に incoming の行を、mst_item_id で差し替える（無ければ末尾に追加。他の行は残す）。
static func _merged_items(existing: Array[TrxItem], incoming: Array[TrxItem]) -> Array[TrxItem]:
	var merged: Array[TrxItem] = existing.duplicate()
	for row in incoming:
		var index := -1
		for i in range(merged.size()):
			if merged[i].mst_item_id == row.mst_item_id:
				index = i
				break
		if index >= 0:
			merged[index] = row
		else:
			merged.append(row)
	return merged


static func _merged_wallets(
	existing: Array[TrxWallet], incoming: Array[TrxWallet]
) -> Array[TrxWallet]:
	var merged: Array[TrxWallet] = existing.duplicate()
	for row in incoming:
		var index := -1
		for i in range(merged.size()):
			if merged[i].mst_item_id == row.mst_item_id:
				index = i
				break
		if index >= 0:
			merged[index] = row
		else:
			merged.append(row)
	return merged


## staminas は type を主キーに差し替える。
static func _merged_staminas(
	existing: Array[TrxStamina], incoming: Array[TrxStamina]
) -> Array[TrxStamina]:
	var merged: Array[TrxStamina] = existing.duplicate()
	for row in incoming:
		var index := -1
		for i in range(merged.size()):
			if merged[i].type == row.type:
				index = i
				break
		if index >= 0:
			merged[index] = row
		else:
			merged.append(row)
	return merged
