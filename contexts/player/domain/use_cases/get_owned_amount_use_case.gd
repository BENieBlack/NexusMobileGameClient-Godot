## 種類を指定して所持量を返す UseCase（他コンテキストが player の中身を知らずに所持を読むための公開 UseCase。
## gacha client_design.md 3-3）。
##
## 目的: ガチャの「引けるか」の表示専用の計算（消費に足りるか）が、PlayerState を直接読まずに所持量を得る。
##       通信しない。保持（PlayerRepository）を読むだけ。
## 種類（kind）と所持量:
##   diamond       無償 + 有償の合計（DiamondTotal.calculate）
##   paid_diamond  有償だけ（trx_diamond.paid_amount。行なし・削除行は 0）
##   item          trx_item の mst_item_id の行の free_amount + paid_amount（行なし・削除行は 0）
##   上記以外の種類・未ログイン（保持が空）は 0
## item の数え方（無償・有償のどちらから引かれるか）は api.md に無いので、合計で見る（仮置き。gacha G-U10）。
## 最終の判定はサーバーで、この値は表示のためだけ。
class_name GetOwnedAmountUseCase
extends RefCounted

const KIND_DIAMOND := "diamond"
const KIND_PAID_DIAMOND := "paid_diamond"
const KIND_ITEM := "item"

var _player_repository: PlayerRepository


func _init(player_repository: PlayerRepository) -> void:
	_player_repository = player_repository


## kind の所持量。kind が item のときだけ mst_item_id を使う（それ以外では無視）。
func handle(kind: String, mst_item_id: String = "") -> int:
	var state := _player_repository.current()
	if state.is_empty():
		return 0
	match kind:
		KIND_DIAMOND:
			return DiamondTotal.calculate(state.diamond, state.items)
		KIND_PAID_DIAMOND:
			if state.diamond == null or state.diamond.is_delete:
				return 0
			return state.diamond.paid_amount
		KIND_ITEM:
			return _item_amount(state.items, mst_item_id)
		_:
			return 0


## 削除されていない行の free_amount + paid_amount。行が無ければ 0。
func _item_amount(items: Array[TrxItem], mst_item_id: String) -> int:
	for row in items:
		if row.mst_item_id == mst_item_id and not row.is_delete:
			return row.free_amount + row.paid_amount
	return 0
