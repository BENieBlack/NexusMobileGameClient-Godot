## ガチャの確定枠の設定マスター（mst_gacha_step_bonus）の読み取りモデル。
##
## 目的: 引く前に「候補の選択が要るか」をクライアントが判断する材料（client_design.md 1-7。決定 G-U1 (a)）。
## 項目: id・mst_gacha_step_id・selection_type（none・random・choice。choice だけ選ばせる）・is_active。
##       position・bonus_count などは読まない。
class_name MstGachaStepBonus
extends RefCounted

var id: String = ""
var mst_gacha_step_id: String = ""
var selection_type: String = ""
var is_active: bool = false
