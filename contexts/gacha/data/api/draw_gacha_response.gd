## POST /gacha/draw の応答の型（腐敗防止層。gacha client_design.md 5-1、architecture.md 2 節 API 応答）。
##
## 目的: 生の Dictionary を domain に渡さず、ここで型付きに変換する。null と欠落を同じに扱う規則（D3）は
##       JsonReader・TrxRowValue を通してここに閉じ込める。JSON の数値は float で来るので int() に直す。
## 取り出し（どのキーが欠けても失敗にしない。api.md 2.3）:
##   prize_list        GachaPrize の配列。順を保つ。キー無し・null・配列でない → 空。辞書でない要素は捨てる。
##                     amount が 0（欠落・型違い）の景品があれば警告を 1 つ出す。content_option は読まない
##   has_next_step     欠落は偽
##   next_step_info    GachaNextStep。has_next_step が偽なら入っていても null（ループ無しの最終ステップ）。
##                     null・欠落・辞書でない・step_number が数値でない → null。draw_count は int() に直す
##   trx_gacha         TrxGacha（daily_reset_at つき。更新の正）。キー無し・null・辞書でない・mst_gacha_id が空 →
##                     null（警告を 1 つ。結果は表示する。状態は更新しない）
##   current_step・daily_draw_count・total_draw_count（トップレベル）
##                     状態の更新には使わない。trx_gacha と食い違うときは警告を 1 つ出し、trx_gacha を採る
##   updated_resources UpdatedResources（UpdatedResourcesResponse に任せる。キー無し・null・[] は何も持たない値）
## 使い方: DrawGachaResponse.from_dict(api_result.data).to_domain() で DrawGachaResult にする。
class_name DrawGachaResponse
extends RefCounted

var prizes: Array[GachaPrize] = []
var has_next_step: bool = false
var next_step: GachaNextStep = null
var trx_gacha: TrxGacha = null
var updated_resources: UpdatedResources = UpdatedResources.new()


static func from_dict(data: Dictionary) -> DrawGachaResponse:
	var response := DrawGachaResponse.new()
	response.prizes = _parse_prizes(JsonReader.get_array(data, "prize_list"))
	response.has_next_step = data.get("has_next_step", null) == true
	if response.has_next_step:
		response.next_step = _parse_next_step(data.get("next_step_info", null))
	response.trx_gacha = _parse_trx_gacha(data)
	response.updated_resources = UpdatedResourcesResponse.from_variant(
		data.get("updated_resources", null)
	)
	return response


func to_domain() -> DrawGachaResult:
	return DrawGachaResult.new(null, prizes, next_step, trx_gacha, updated_resources)


## prize_list を GachaPrize の配列にする（順を保つ）。
static func _parse_prizes(rows: Array) -> Array[GachaPrize]:
	var prizes_out: Array[GachaPrize] = []
	var zero_amount := false
	for row in rows:
		if not (row is Dictionary):
			continue
		var prize := GachaPrize.new(
			TrxRowValue.to_text(row.get("content_type", null)),
			TrxRowValue.to_text(row.get("content_mst_id", null)),
			TrxRowValue.to_int(row.get("amount", null)),
			TrxRowValue.to_int(row.get("rarity", null)),
			row.get("is_guaranteed", null) == true
		)
		if prize.amount <= 0:
			zero_amount = true
		prizes_out.append(prize)
	if zero_amount:
		push_warning("ガチャの景品に数量が読めない行があります（契約は 1 以上）")
	return prizes_out


## next_step_info を GachaNextStep にする。辞書でない・step_number が数値でないときは null。
static func _parse_next_step(raw: Variant) -> GachaNextStep:
	if not (raw is Dictionary):
		return null
	var step: Variant = raw.get("step_number", null)
	if not (step is int or step is float):
		return null
	return GachaNextStep.new(int(step), TrxRowValue.to_int(raw.get("draw_count", null)))


## 外側の trx_gacha を TrxGacha にし、トップレベルの値と食い違えば警告を 1 つ出す。読めなければ null。
static func _parse_trx_gacha(data: Dictionary) -> TrxGacha:
	var raw: Variant = data.get("trx_gacha", null)
	var row: TrxGacha = null
	if raw is Dictionary:
		row = TrxGacha.from_dict(raw)
	if row == null:
		push_warning("draw 応答の trx_gacha を読めないので、ガチャの状態を更新しません")
		return null
	if _differs_from_top_level(data, row):
		push_warning("draw 応答のトップレベルの回数・ステップが trx_gacha と違います（trx_gacha を採用）")
	return row


## トップレベルの current_step・daily_draw_count・total_draw_count が、あるのに trx_gacha と違うか。
static func _differs_from_top_level(data: Dictionary, row: TrxGacha) -> bool:
	var pairs := {
		"current_step": row.current_step,
		"daily_draw_count": row.daily_draw_count,
		"total_draw_count": row.total_draw_count,
	}
	for key: String in pairs:
		var value: Variant = data.get(key, null)
		if (value is int or value is float) and int(value) != pairs[key]:
			return true
	return false
