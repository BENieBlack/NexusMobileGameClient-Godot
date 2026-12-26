## 引くボタンが引けない理由（表示専用。gacha client_design.md 1-4）。判定ではなく、表示のための印。
##   NONE            引ける
##   SHORT_OF_COST   所持が消費に足りない（文言は消費の種類で分ける）
##   DAILY_LIMIT     日次の上限（daily_draw_count + draw_count > daily_limit）
##   NO_COST_MASTER  その回数の消費のマスターの行が無い
class_name GachaBlockReason
extends RefCounted

enum Reason {
	NONE,
	SHORT_OF_COST,
	DAILY_LIMIT,
	NO_COST_MASTER,
}
