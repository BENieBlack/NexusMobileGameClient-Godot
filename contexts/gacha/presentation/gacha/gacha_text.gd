## ガチャ画面の文言・文の組み立て・エラー文の選び方（gacha client_design.md 1-9・4-4。純粋な関数）。
##
## 目的: 画面（presenter・各部品）が固定文字を持たず、ここから引く。単体テストで文言を確かめる。
## 分類と文言の分担: error_code の分類は domain の GachaError、文言はここ。ガチャ固有の失敗以外は ErrorMessages.text に任せる。
##   BUSINESS の message は本番でマスクされるので使わない（error_code だけで分ける）。
## 翻訳: MailboxText と同じく、固定文字は翻訳の表（assets/i18n/text.csv）のキー gacha.* を
##       `TranslationServer.translate(key)` で引く（日本語の文字をコードに書くと検査 J1 に落ちる）。
##       `*_text.gd` は static func だけで Node を持たないので `tr()` ではなく TranslationServer を使う。
##       `%d`・`%s` の差し込みは `%` 演算子をそのまま使う。
## 注意: 数値・色・文言は仮置き（設計 9 節。人がワイヤーで確定する）。
class_name GachaText
extends RefCounted

## 一覧の行・パネルの暗い紺（mailbox・ホームの暗い紺のパネルに合わせる。仮置き）
const PANEL_BG := Color(0.07, 0.11, 0.2, 0.92)
const PANEL_BORDER := Color(0.45, 0.6, 0.85, 0.7)
## 確定の印・候補の選択中の縁の金（仮置き）
const GOLD := Color(1.0, 0.85, 0.3, 1)
## 引けない理由・エラーの文の色（仮置き）
const WARNING_COLOR := Color(1.0, 0.75, 0.55, 1)


static func back() -> String:
	return _t("gacha.back")


static func title() -> String:
	return _t("gacha.title")


static func back_to_list() -> String:
	return _t("gacha.back_to_list")


## マスターを読めない（一覧の領域・詳細の領域。再試行は出さない。通信で直らない）
static func master_unreadable() -> String:
	return _t("gacha.master_unreadable")


static func empty() -> String:
	return _t("gacha.empty")


static func busy() -> String:
	return _t("gacha.busy")


static func close() -> String:
	return _t("gacha.close")


static func cancel() -> String:
	return _t("gacha.cancel")


static func decide() -> String:
	return _t("gacha.decide")


static func retry() -> String:
	return _t("gacha.retry")


static func rates_button() -> String:
	return _t("gacha.rates_button")


static func rates_title() -> String:
	return _t("gacha.rates_title")


static func rates_unavailable() -> String:
	return _t("gacha.rates_unavailable")


static func result_heading() -> String:
	return _t("gacha.result_heading")


static func guaranteed_mark() -> String:
	return _t("gacha.guaranteed")


static func candidate_heading() -> String:
	return _t("gacha.candidate_heading")


static func candidates_unavailable() -> String:
	return _t("gacha.candidates_unavailable")


static func cannot_draw() -> String:
	return _t("gacha.cannot_draw")


static func day_changed() -> String:
	return _t("gacha.day_changed")


## 消費は反映済みで結果を出せないとき（引き直しは止める）
static func result_unavailable() -> String:
	return _t("gacha.result_unavailable")


static func relogin_done() -> String:
	return _t("gacha.relogin_done")


static func relogin_limit() -> String:
	return _t("gacha.relogin_limit")


static func diamond_text(total: int) -> String:
	return _t("gacha.diamond") % total


static func step_text(step_number: int) -> String:
	return _t("gacha.step") % step_number


## 日次の「本日 N / M 回」（上限があるときだけ出す）
static func daily_text(drawn: int, limit: int) -> String:
	return _t("gacha.daily") % [drawn, limit]


static func next_step_text(next: GachaNextStep) -> String:
	return _t("gacha.next_step") % [next.step_number, next.draw_count]


static func amount_text(amount: int) -> String:
	return _t("gacha.amount") % amount if amount > 0 else _t("gacha.amount_unknown")


## レアリティを「★」の個数で（0 は出さない。仮置き）
static func rarity_text(rarity: int) -> String:
	return "★".repeat(maxi(rarity, 0))


## 引くボタンの文字（「1 回」「10 回」と消費。通信中は「通信中…」）
static func draw_button_text(option: GachaDrawOption, is_busy: bool) -> String:
	if is_busy:
		return busy()
	return "%s\n%s" % [_t("gacha.draw_count") % option.draw_count, cost_text(option)]


## 消費の文字（「ダイヤ ×150」。item は名前、引けなければ「アイテム (ID:…)」）
static func cost_text(option: GachaDrawOption) -> String:
	var label := ""
	match option.cost_type:
		GetOwnedAmountUseCase.KIND_DIAMOND:
			label = _t("gacha.cost_diamond")
		GetOwnedAmountUseCase.KIND_PAID_DIAMOND:
			label = _t("gacha.cost_paid_diamond")
		_:
			label = (
				option.cost_item_name
				if option.cost_item_name != ""
				else _t("gacha.cost_item_unknown") % option.cost_mst_id
			)
	return _t("gacha.cost") % [label, option.cost_amount]


## 景品・候補の名前。名前が引けないとき（unit・equipment・マスターに無い item）は「ユニット (ID:…)」の形（G-U3）。
static func content_name(view: GachaContentView) -> String:
	if view.name != "":
		return view.name
	var label := ""
	match view.content_type:
		"item":
			label = _t("gacha.content_item")
		"unit":
			label = _t("gacha.content_unit")
		"equipment":
			label = _t("gacha.content_equipment")
		_:
			label = view.content_type
	return _t("gacha.content_with_id") % [label, view.content_mst_id]


## 1 つの引くボタンが引けない理由の文（引ける・消費の行なしは空。消費の行なしはボタン自体を出さない）。
static func block_text(option: GachaDrawOption) -> String:
	match option.block_reason:
		GachaBlockReason.Reason.DAILY_LIMIT:
			return _t("gacha.block_daily_limit")
		GachaBlockReason.Reason.SHORT_OF_COST:
			if option.cost_type == GetOwnedAmountUseCase.KIND_ITEM:
				return _t("gacha.short_item")
			return _t("gacha.short_diamond")
	return ""


## 詳細の ShortageLabel の文。引けないボタンが複数あるときは、優先順位の高い理由（日次の上限 > 足りない）を 1 つだけ出す。
## 全部引ける（または引くボタンが無い）ときは空。
static func shortage_text(options: Array[GachaDrawOption]) -> String:
	for reason: GachaBlockReason.Reason in [
		GachaBlockReason.Reason.DAILY_LIMIT, GachaBlockReason.Reason.SHORT_OF_COST
	]:
		for option in options:
			if option.block_reason == reason:
				return block_text(option)
	return ""


## draw の失敗の文。ガチャ固有の分類は専用の文、それ以外（OTHER）は ErrorMessages.text。
## 1700（DAY_CHANGED）は専用の流れ（再ログイン）で、ここでは day_changed() を返す。
static func error_text(error: AppError) -> String:
	match GachaError.classify(error):
		GachaError.Category.GACHA_UNAVAILABLE:
			return _t("gacha.error_unavailable")
		GachaError.Category.OUT_OF_PERIOD:
			return _t("gacha.error_out_of_period")
		GachaError.Category.DAILY_LIMIT:
			return _t("gacha.block_daily_limit")
		GachaError.Category.COST_NOT_FOUND, GachaError.Category.DRAW_NOT_POSSIBLE:
			return cannot_draw()
		GachaError.Category.CANDIDATE_INVALID:
			return _t("gacha.error_candidate_invalid")
		GachaError.Category.CANDIDATE_REQUIRED:
			return _t("gacha.candidate_heading")
		GachaError.Category.ITEM_SHORT:
			return _t("gacha.short_item")
		GachaError.Category.DIAMOND_SHORT:
			return _t("gacha.short_diamond")
		GachaError.Category.DAY_CHANGED:
			return day_changed()
	return ErrorMessages.text(error)


## 再試行を出すか。ガチャ固有の分類（再試行しても同じ結果）は出さない。それ以外（通信断・409・503・汎用の BUSINESS など）は出す。
static func can_retry(error: AppError) -> bool:
	return GachaError.classify(error) == GachaError.Category.OTHER


static func _t(key: String) -> String:
	return TranslationServer.translate(key)


## 暗い紺のパネルの見た目（行・ヘッダー・部品）。bg の不透明度は呼び出し側が決める。
static func panel_style(bg: Color = PANEL_BG, radius: int = 24) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.set_border_width_all(3)
	style.border_color = PANEL_BORDER
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	return style
