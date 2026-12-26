## ガチャの詳細マスター（5 表）を引いた結果（MstGachaDetailRepository の戻り値）。
##
## 目的: 「読めなかった（テーブルが無い・DB が開けない・列が無い）」と「読めたが 0 件」を区別する
##       （client_design.md 3-2。MasterRowsResult の domain 版）。生の Dictionary は出さない（規則 U2）。
## 項目:
##   readable  false = 読めない。このとき配列はすべて空
##   読んだ表に対応する 1 つの配列だけに行が入る（ほかは空）:
##     costs・rarity_rates・steps・step_bonuses・bonus_contents
##   count()   入っている行の合計（読んだ表の件数。readable で 0 件なら 0）
## 名前について: 設計の名は MstGachaRowsResult だが、ファイル名が mst_ で始まるとテーブル名の一覧（N2）に
##   無く検査が落ちるので、テーブルでない値の名前（LookupStatus と同じ流儀）にしている。
class_name GachaMasterRowsResult
extends RefCounted

var readable: bool = false
var costs: Array[MstGachaCost] = []
var rarity_rates: Array[MstGachaRarityRate] = []
var steps: Array[MstGachaStep] = []
var step_bonuses: Array[MstGachaStepBonus] = []
var bonus_contents: Array[MstGachaStepBonusContent] = []


## 読めなかった結果。
static func unreadable() -> GachaMasterRowsResult:
	return GachaMasterRowsResult.new()


## 読めた結果（行は 0 件でもよい）。読んだ表の配列だけを渡し、ほかは省く。
static func of_costs(rows: Array[MstGachaCost]) -> GachaMasterRowsResult:
	var result := GachaMasterRowsResult.new()
	result.readable = true
	result.costs = rows
	return result


static func of_rarity_rates(rows: Array[MstGachaRarityRate]) -> GachaMasterRowsResult:
	var result := GachaMasterRowsResult.new()
	result.readable = true
	result.rarity_rates = rows
	return result


static func of_steps(rows: Array[MstGachaStep]) -> GachaMasterRowsResult:
	var result := GachaMasterRowsResult.new()
	result.readable = true
	result.steps = rows
	return result


static func of_step_bonuses(rows: Array[MstGachaStepBonus]) -> GachaMasterRowsResult:
	var result := GachaMasterRowsResult.new()
	result.readable = true
	result.step_bonuses = rows
	return result


static func of_bonus_contents(rows: Array[MstGachaStepBonusContent]) -> GachaMasterRowsResult:
	var result := GachaMasterRowsResult.new()
	result.readable = true
	result.bonus_contents = rows
	return result


func count() -> int:
	return (
		costs.size()
		+ rarity_rates.size()
		+ steps.size()
		+ step_bonuses.size()
		+ bonus_contents.size()
	)
