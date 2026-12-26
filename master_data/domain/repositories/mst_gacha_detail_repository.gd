## ガチャの詳細マスター 5 表（消費・排出率・ステップ・確定枠・候補）を読む契約。contexts から読み取り専用で使う。
## 実装: master_data/data/repositories/local_mst_gacha_detail_repository.gd（SQLite）。
##
## 戻り値はすべて domain の GachaMasterRowsResult（読めない = readable が偽。読めた 0 件と区別する）。
## 有効な行だけへの絞り込み（is_active）は使う側が行う（行は無効なものも含めて返す）。
class_name MstGachaDetailRepository
extends RefCounted


## mst_gacha_cost の行（mst_gacha_id で絞る。id 昇順）。結果の costs に入る。
func costs(_gacha_id: String) -> GachaMasterRowsResult:
	push_error("未実装: MstGachaDetailRepository.costs")
	return GachaMasterRowsResult.unreadable()


## mst_gacha_rarity_rate の行（rarity 降順）。結果の rarity_rates に入る。
func rarity_rates(_gacha_id: String) -> GachaMasterRowsResult:
	push_error("未実装: MstGachaDetailRepository.rarity_rates")
	return GachaMasterRowsResult.unreadable()


## mst_gacha_step の行（step_number 昇順）。結果の steps に入る。
func steps(_gacha_id: String) -> GachaMasterRowsResult:
	push_error("未実装: MstGachaDetailRepository.steps")
	return GachaMasterRowsResult.unreadable()


## mst_gacha_step_bonus の行（mst_gacha_step_id で絞る。id 昇順）。結果の step_bonuses に入る。
func step_bonuses(_step_id: String) -> GachaMasterRowsResult:
	push_error("未実装: MstGachaDetailRepository.step_bonuses")
	return GachaMasterRowsResult.unreadable()


## mst_gacha_step_bonus_content の行（mst_gacha_step_bonus_id で絞る。sort_order 昇順、同じなら id 昇順）。
## 結果の bonus_contents に入る。
func bonus_contents(_bonus_id: String) -> GachaMasterRowsResult:
	push_error("未実装: MstGachaDetailRepository.bonus_contents")
	return GachaMasterRowsResult.unreadable()
