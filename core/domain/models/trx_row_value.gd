## 所持データの行（trx_*）の値の読み方（client_design.md 2-2。S5a）。
##
## 目的: 行の型（TrxItem など）が共通で使う「is_delete の判定」と「数量の整数化」を 1 か所に置く。
##       S5a のあいだは PlayerState.is_row_deleted・to_int も同じ関数を呼ぶ（読み方を分けない）。
## 状態を持たない静的関数だけ。
class_name TrxRowValue
extends RefCounted


## is_delete の値が「削除済み」か。サーバーは真偽値で返す（Q8）が、移行の間は 0/1 の整数も来うる
## （api.md 3.1）ので両方読む。true と 0 以外の数値は削除、false・0・null・その他の型は有効。
## サーバーは削除済みの行を返さないので実際は保険。
static func is_deleted(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return false


## 数量・件数の値を整数にする。JSON の数値は float で来るので int() に直す。
## 数値以外（null・文字列）は 0。int(null) などでエラーにしないための入口。
static func to_int(value: Variant) -> int:
	if value is int or value is float:
		return int(value)
	return 0


## 文字列の項目の値。null は空文字、文字列以外の値（数値など）は str() で文字列にする。
static func to_text(value: Variant) -> String:
	if value == null:
		return ""
	return str(value)
