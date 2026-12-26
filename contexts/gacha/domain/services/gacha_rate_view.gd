## 排出率（mst_gacha_rarity_rate.rate。1/10000 単位）を表示の % に直す純粋関数（gacha client_design.md 1-6）。
##
## 規則（これだけ）: 許可する変換は「換算（rate / 100 = %）と丸め」だけ。景品の重みから確率を計算しない（要件の決定 1）。
##   丸めは小数 1 桁（四捨五入。G-U8 の仮置き）。丸めで合計が 100 からずれても補正しない。
## 計算は整数で行う（浮動小数の誤差で 0.5% が 0.4% にならないように）。
##   例: 300 → 3%・50 → 0.5%・333 → 3.3%・1 → 0%（0.01% は小数 1 桁で 0）・10000 → 100%
## 通信・状態は持たない。
class_name GachaRateView
extends RefCounted


## % の値を 10 倍した整数（小数 1 桁に四捨五入）。rate は 1/10000 単位。負の値は 0 とみなす。
static func percent_x10(rate: int) -> int:
	var safe := maxi(rate, 0)
	# rate / 100 (%) × 10 = rate / 10。四捨五入 = (rate + 5) / 10（整数除算）
	return (safe + 5) / 10


## 表示の文字列。整数の % は小数なし（"3%"）、そうでなければ小数 1 桁（"0.5%"・"3.3%"）。
static func format(rate: int) -> String:
	var x10 := percent_x10(rate)
	var whole := x10 / 10
	var fraction := x10 % 10
	if fraction == 0:
		return "%d%%" % whole
	return "%d.%d%%" % [whole, fraction]
