## 端末の既読の契約（client_design.md 5 節）。
##
## 目的: どのお知らせを読んだかを端末に持つ。判定は常にメモリを見る。
## 実装: contexts/information/data/repositories/local_information_read_repository.gd（ファイル）。
class_name InformationReadRepository
extends RefCounted


func is_read(_id: int) -> bool:
	push_error("未実装: InformationReadRepository.is_read")
	return false


## 既読の ID（昇順・重複なし）。
func read_ids() -> Array[int]:
	push_error("未実装: InformationReadRepository.read_ids")
	return []


## 既読にする。既に既読なら何もしない（書き込みもしない）。
func mark_read(_id: int) -> void:
	push_error("未実装: InformationReadRepository.mark_read")


## ids に無い ID を捨てる。変更があったときだけ書く。
func retain_only(_ids: Array[int]) -> void:
	push_error("未実装: InformationReadRepository.retain_only")
