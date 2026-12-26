## ガチャの消費マスター（mst_gacha_cost）の読み取りモデル（1 行 = 1 つの消費の定義）。
##
## 目的: 引くボタンに出す消費（ダイヤ ×150 など）と、引けるかの表示専用の計算の入力にする（client_design.md 1-5・6 節）。
## 項目:
##   id          行の ID（同じ回数に複数行あるときは id 昇順の先頭を使う。1-5）
##   mst_gacha_id・draw_count（1 回・10 連など）
##   cost_type   diamond（無償を含む）・paid_diamond（有償のみ）・item（それ以外の値もそのまま持つ）
##   cost_mst_id cost_type が item のときのアイテム ID。NULL は空文字
##   cost_amount 消費量
##   is_active   無効な行は使う側が除く
## 判定・計算は持たない（サーバーの判定が正）。
class_name MstGachaCost
extends RefCounted

var id: String = ""
var mst_gacha_id: String = ""
var draw_count: int = 0
var cost_type: String = ""
var cost_mst_id: String = ""
var cost_amount: int = 0
var is_active: bool = false
