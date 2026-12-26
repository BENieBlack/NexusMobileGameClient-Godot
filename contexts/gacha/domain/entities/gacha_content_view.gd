## 景品・候補 1 件の表示用の値（名前・絵・数量。gacha client_design.md 1-7・1-8）。
##
## 項目:
##   content_type・content_mst_id  元の種別・ID（item・unit・equipment。未知の値もそのまま）
##   name           mst_item の名前（item で引けたときだけ。引けない・unit・equipment は空。
##                  代替の文字「ユニット (ID:…)」は表示側が content_type・content_mst_id から作る。G-U3）
##   icon_type・icon_id・item_type  ItemIcon.setup の引数（unit・equipment は種別のまま渡し、絵は unknown になる）
##   amount         数量（景品は応答の amount。候補は content_quantity × amount）
##   rarity・is_guaranteed  景品のときだけ（候補は 0・偽）
##   candidate_id   候補のときだけ。サーバーへ送る selected_candidate_id（候補の表の id）
class_name GachaContentView
extends RefCounted

var content_type: String = ""
var content_mst_id: String = ""
var name: String = ""
var icon_type: String = ""
var icon_id: String = ""
var item_type: String = ""
var amount: int = 0
var rarity: int = 0
var is_guaranteed: bool = false
var candidate_id: String = ""
