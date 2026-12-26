## draw の失敗（AppError の error_code）の分類（gacha client_design.md 4-4）。
##
## 目的: BUSINESS の message は本番でマスクされるので、文言・後処理は error_code で分ける。その分類だけをここに置く
##       （文言は持たない。文言は画面側の GachaText）。判定・計算は持たない静的関数だけ。
## 数値の正: 19001〜19010 は api.md 2.4。1700（DAY_CHANGED）は api.md 2.4・4 節。1901（アイテム不足）・
##   1902（ダイヤ不足）はサーバーの実装（ResourceErrorCode）の値（設計 0 節 l。api.md には名前だけ）。
class_name GachaError
extends RefCounted

enum Category {
	## ガチャの失敗ではない・知らない error_code（汎用の扱い）
	OTHER,
	## 19001・19002: ガチャが無い・無効
	GACHA_UNAVAILABLE,
	## 19003: 開催期間の外
	OUT_OF_PERIOD,
	## 19004: 日次の上限
	DAILY_LIMIT,
	## 19005: 消費のマスターが無い
	COST_NOT_FOUND,
	## 19006・19009・19010: ステップ・回数・景品の不整合（現行では出ない。来たら「現在引けません」）
	DRAW_NOT_POSSIBLE,
	## 19007: 選んだ候補が選べない
	CANDIDATE_INVALID,
	## 19008: 候補の選択が必要
	CANDIDATE_REQUIRED,
	## 1901: アイテム不足
	ITEM_SHORT,
	## 1902: ダイヤ不足
	DIAMOND_SHORT,
	## 1700: 日跨ぎ（再ログインして画面を更新する）
	DAY_CHANGED,
}

const GACHA_NOT_FOUND := 19001
const GACHA_INACTIVE := 19002
const GACHA_NOT_AVAILABLE := 19003
const GACHA_DAILY_LIMIT_EXCEEDED := 19004
const GACHA_COST_NOT_FOUND := 19005
const GACHA_STEP_NOT_FOUND := 19006
const GACHA_CANDIDATE_NOT_FOUND := 19007
const GACHA_CANDIDATE_REQUIRED := 19008
const GACHA_INVALID_DRAW_COUNT := 19009
const GACHA_NO_PRIZES_AVAILABLE := 19010
const ITEM_NOT_ENOUGH := 1901
const DIAMOND_NOT_ENOUGH := 1902
const DAY_CHANGED := 1700


## error_code の分類。知らない値は OTHER。
static func classify_code(error_code: int) -> Category:
	match error_code:
		GACHA_NOT_FOUND, GACHA_INACTIVE:
			return Category.GACHA_UNAVAILABLE
		GACHA_NOT_AVAILABLE:
			return Category.OUT_OF_PERIOD
		GACHA_DAILY_LIMIT_EXCEEDED:
			return Category.DAILY_LIMIT
		GACHA_COST_NOT_FOUND:
			return Category.COST_NOT_FOUND
		GACHA_STEP_NOT_FOUND, GACHA_INVALID_DRAW_COUNT, GACHA_NO_PRIZES_AVAILABLE:
			return Category.DRAW_NOT_POSSIBLE
		GACHA_CANDIDATE_NOT_FOUND:
			return Category.CANDIDATE_INVALID
		GACHA_CANDIDATE_REQUIRED:
			return Category.CANDIDATE_REQUIRED
		ITEM_NOT_ENOUGH:
			return Category.ITEM_SHORT
		DIAMOND_NOT_ENOUGH:
			return Category.DIAMOND_SHORT
		DAY_CHANGED:
			return Category.DAY_CHANGED
		_:
			return Category.OTHER


## AppError の分類。業務エラー（BUSINESS）だけ error_code で分け、それ以外の種別（通信断・409・503 など）や
## null は OTHER（既存の汎用の扱いに任せる）。
static func classify(error: AppError) -> Category:
	if error == null or error.kind != AppError.Kind.BUSINESS:
		return Category.OTHER
	return classify_code(error.error_code)


## 保持の一覧からそのガチャを外してよい失敗か（19001〜19003。G-U2。login で取り直さない）。
static func removes_from_list(category: Category) -> bool:
	return category == Category.GACHA_UNAVAILABLE or category == Category.OUT_OF_PERIOD
