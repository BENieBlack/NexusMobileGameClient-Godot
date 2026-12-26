## 「引けるか」の表示専用の計算（gacha client_design.md 1-4）。通信しない純粋関数。
##
## 目的: 引くボタンを無効にして理由を出すための事前判定。**サーバーの判定を置き換えない**（最終の判定は
##       サーバーの 1700 と 19xxx・1901・1902）。端末の保持値とサーバーの値がずれていても、引いた結果のエラーで止まる。
## 規則:
##   足りるか   所持量 >= 消費量（所持量の数え方は GetOwnedAmountUseCase。item は無償 + 有償の合計。仮置き G-U10）
##   日次の上限 daily_limit > 0 のとき、daily_draw_count + draw_count > daily_limit なら超える
##              （サーバーの判定式と同じ。残り 1 回で 10 連は不可、残り 10 回で 10 連は可。api.md 19004）。
##              daily_limit = 0 は無制限
##   理由の優先 消費のマスターが無い > 日次の上限 > 足りない（上限に達しているなら、足しても引けないので上限を先に出す）
class_name GachaDrawAvailability
extends RefCounted


## 所持が消費に足りないか。
static func is_short_of_cost(owned_amount: int, cost_amount: int) -> bool:
	return owned_amount < cost_amount


## 日次の上限を超えるか。daily_limit が 0 以下（無制限）なら常に偽。
static func exceeds_daily_limit(daily_limit: int, daily_draw_count: int, draw_count: int) -> bool:
	if daily_limit <= 0:
		return false
	return daily_draw_count + draw_count > daily_limit


## 引けない理由（引けるなら NONE）。has_cost_row が偽（消費のマスターの行が無い）なら NO_COST_MASTER。
static func evaluate(
	has_cost_row: bool,
	owned_amount: int,
	cost_amount: int,
	daily_limit: int,
	daily_draw_count: int,
	draw_count: int
) -> GachaBlockReason.Reason:
	if not has_cost_row:
		return GachaBlockReason.Reason.NO_COST_MASTER
	if exceeds_daily_limit(daily_limit, daily_draw_count, draw_count):
		return GachaBlockReason.Reason.DAILY_LIMIT
	if is_short_of_cost(owned_amount, cost_amount):
		return GachaBlockReason.Reason.SHORT_OF_COST
	return GachaBlockReason.Reason.NONE
