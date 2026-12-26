## 詳細の表示値（タイトル・説明・ステップ・日次・引くボタン・排出率）。gacha client_design.md 3-2。
##
## 項目:
##   mst_gacha_id・title・description（l10n。無いときは空）
##   has_step_up・current_step・daily_limit・daily_draw_count  GachaSummary と同じ
##   options          引くボタン（draw_count 昇順）。消費のマスターが読めない・行が無い・ステップが読めないときは出さない
##   costs_readable   mst_gacha_cost を読めたか（偽なら「マスターを読めない」の扱い）
##   rates_readable   mst_gacha_rarity_rate が読めて 1 行以上あるか（偽なら排出率のボタンを無効にして文を出す）
##   rates            排出率の行（rarity 降順）
## 引けるかの印（options[].block_reason）は表示専用で、判定はサーバー。
class_name GachaDetail
extends RefCounted

var mst_gacha_id: String = ""
var title: String = ""
var description: String = ""
var has_step_up: bool = false
var current_step: int = 1
var daily_limit: int = 0
var daily_draw_count: int = 0
var options: Array[GachaDrawOption] = []
var costs_readable: bool = false
var rates_readable: bool = false
var rates: Array[GachaRateRow] = []


func has_daily_limit() -> bool:
	return daily_limit > 0
