## ガチャの保持先の契約（architecture.md 7 節）。メモリ上の trx_gacha（プレイヤー × ガチャの進行）と daily_reset_at。
##
## 目的: ApplyLoginGachaUseCase・DrawGachaUseCase が保持の実装を知らずに、テストでは偽物に差し替えられるようにする。
## 実装: contexts/gacha/data/repositories/local_gacha_state_repository.gd（メモリのみ。永続化しない）。
## 更新の規則（gacha client_design.md 5-2）: login のたびに全量を置き換える。draw の成功は該当する 1 行だけを置き換える。
##   19001〜19003 の失敗は、その 1 行だけを外す（remove）。
class_name GachaStateRepository
extends RefCounted


## login の応答で全量を置き換える（部分更新しない。空の配列でも置き換える）。
func replace_all(_rows: Array[TrxGacha], _daily_reset_at: String) -> void:
	push_error("未実装: GachaStateRepository.replace_all")


## draw の応答の trx_gacha で、同じ mst_gacha_id の 1 行だけを置き換える（保持に無ければ追加する）。
func upsert(_row: TrxGacha) -> void:
	push_error("未実装: GachaStateRepository.upsert")


## mst_gacha_id の行を保持から外す（19001〜19003 で、そのガチャを一覧から外す。G-U2。無ければ何もしない）。
## login で取り直さない。次の login の置き換えで正しい一覧に戻る。
func remove(_mst_gacha_id: String) -> void:
	push_error("未実装: GachaStateRepository.remove")


## 保持している行（並びは入れた順）。ログイン前・破棄後は空。
func list() -> Array[TrxGacha]:
	push_error("未実装: GachaStateRepository.list")
	return []


## mst_gacha_id の行。無ければ null。
func find(_mst_gacha_id: String) -> TrxGacha:
	push_error("未実装: GachaStateRepository.find")
	return null


## 保持している daily_reset_at（login の値。表示用）。無ければ空文字。
func daily_reset_at() -> String:
	push_error("未実装: GachaStateRepository.daily_reset_at")
	return ""


## 保持を空にする（セッション破棄のとき）。
func clear() -> void:
	push_error("未実装: GachaStateRepository.clear")
