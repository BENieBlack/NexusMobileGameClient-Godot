## ガチャの確定枠の候補マスター（mst_gacha_step_bonus_content）の読み取りモデル（1 行 = 1 候補）。
##
## 目的: 候補の選択の部品に並べる候補（client_design.md 1-7）。
## 項目:
##   id                      サーバーに送る selected_candidate_id（この表の id）
##   mst_gacha_step_bonus_id 親（mst_gacha_step_bonus.id）
##   content_type・content_mst_id・content_quantity・amount（実配布量 = content_quantity × amount）
##   sort_order              表示順（昇順）
##   is_active               無効な行は使う側が除く
## content_option・weight は読まない。
class_name MstGachaStepBonusContent
extends RefCounted

var id: String = ""
var mst_gacha_step_bonus_id: String = ""
var content_type: String = ""
var content_mst_id: String = ""
var content_quantity: int = 0
var amount: int = 0
var sort_order: int = 0
var is_active: bool = false
