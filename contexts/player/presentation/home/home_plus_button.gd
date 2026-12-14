## 最上段の「+」ボタン（home-player-info client_design.md 10-2・H-U22）。
##
## 目的: 見た目の丸は直径 40 のまま、押す領域だけを広げる（40×40 では押し損ないが増えるため。仮置き）。
##       左右は隣との間隔 8 の半分（HIT_EXTRA_X = 4）まで、上下は vertical_bound（最上段のパネル）の矩形いっぱいまで。
##       左右を 4 に抑えるので、隣の StaminaIconTapButton・StaminaTapButton（スタミナの絵側・値側）の押す領域とは重ならない。
## 注意: 見た目だけのボタンで、pressed は接続しない（残件 R1 で接続する）。ここにも押下の処理は無い。
## 仕組み: Control._has_point の上書き。Godot は _has_point が真なら矩形の外でも入力をこのコントロールへ渡す。
class_name HomePlusButton
extends Button

## 左右に広げる量（隣の要素との間隔 8 の半分）
const HIT_EXTRA_X := 4.0

## 押す領域の縦を決める箱（最上段のパネル）。null なら縦は広げない。presenter が入れる
var vertical_bound: Control = null


## ローカル座標 pos が押す領域に入るか。
func _has_point(pos: Vector2) -> bool:
	var top := 0.0
	var bottom := size.y
	if vertical_bound != null:
		var own := get_global_rect()
		var bound := vertical_bound.get_global_rect()
		# グローバルの差をローカルの縦へ直す（拡大・縮小は無い前提。stretch はビューポート側で効く）
		top = minf(0.0, bound.position.y - own.position.y)
		bottom = maxf(size.y, bound.end.y - own.position.y)
	return Rect2(-HIT_EXTRA_X, top, size.x + HIT_EXTRA_X * 2.0, bottom - top).has_point(pos)
