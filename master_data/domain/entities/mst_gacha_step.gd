## ガチャのステップマスター（mst_gacha_step）の読み取りモデル（1 行 = 1 ステップ）。
##
## 目的: ステップ式のガチャで、現在のステップの回数（draw_count）を引く（client_design.md 1-5・6 節）。
## 項目: id・mst_gacha_id・step_number・draw_count・is_active。
##       is_loop_start は読まない（ループの計算はサーバー）。消費の列（cost_*）も読まない（要件の決定）。
class_name MstGachaStep
extends RefCounted

var id: String = ""
var mst_gacha_id: String = ""
var step_number: int = 0
var draw_count: int = 0
var is_active: bool = false
