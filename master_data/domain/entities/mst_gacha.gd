## ガチャマスター（mst_gacha）の読み取りモデル。
##
## 計算・判定（開催中か等）は持たない。start_at / end_at は DB の文字列のまま（空なら期限なし）。
## title・description は mst_gacha__l10n から ApiConfig.language() の言語で引いた値（行が無いときは空文字。
## 空のときの代替の文字は使う側が決める）。
class_name MstGacha
extends RefCounted

var id: String = ""
var deploy_key: int = 0
var sort_desc: int = 0
var is_active: bool = true
var start_at: String = ""
var end_at: String = ""
var daily_limit: int = 0
var has_step_up: bool = false
var title: String = ""
var description: String = ""
