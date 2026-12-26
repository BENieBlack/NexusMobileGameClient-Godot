## trx_gacha の 1 行（プレイヤー × ガチャの進行。client_design.md 3-2・5 節）。
##
## 目的: login 応答の trx_gacha_list の 1 件と、draw 応答の trx_gacha（単数）で同じ読み方を共有する。
##       login の data（LoginResponse）が gacha の型を直接参照せずに済むよう、information の SysInformation と
##       同じく core/domain/models に置く（Da1・X1）。読み取りだけで、Node・FileAccess に依存しない（D2）。
## 項目（項目名・型の正はサーバーの api.md 2.3・3.2）:
##   mst_gacha_id      主キー。空の行は捨てる
##   current_step      現在のステップ。欠落・型違いは 1（ステップ式でない・行が無いときの値と同じ）
##   daily_draw_count・total_draw_count  引いた回数。欠落・型違いは 0
##   is_delete         論理削除。0/1 の整数も真偽に直す（TrxRowValue）。欠落は偽
##   daily_reset_at    draw 応答の trx_gacha だけに入る（ISO 8601 の文字列のまま）。login の行には無く空文字。
##                     表示用で、日跨ぎの判定・端末の時計との比較には使わない（要件の決定 5）
## Godot は JSON の数値を float で持つので、整数は int() に直す。
class_name TrxGacha
extends RefCounted

var mst_gacha_id: String = ""
var current_step: int = 1
var daily_draw_count: int = 0
var total_draw_count: int = 0
var is_delete: bool = false
var daily_reset_at: String = ""


func _init(
	p_mst_gacha_id: String = "",
	p_current_step: int = 1,
	p_daily_draw_count: int = 0,
	p_total_draw_count: int = 0,
	p_is_delete: bool = false,
	p_daily_reset_at: String = ""
) -> void:
	mst_gacha_id = p_mst_gacha_id
	current_step = p_current_step
	daily_draw_count = p_daily_draw_count
	total_draw_count = p_total_draw_count
	is_delete = p_is_delete
	daily_reset_at = p_daily_reset_at


## 1 件の辞書から作る。mst_gacha_id が空（無い・null）なら null（呼び出し側がその行を捨てる）。
static func from_dict(data: Dictionary) -> TrxGacha:
	var id := TrxRowValue.to_text(data.get("mst_gacha_id", null))
	if id == "":
		return null
	var raw_step: Variant = data.get("current_step", null)
	var raw_reset: Variant = data.get("daily_reset_at", null)
	return TrxGacha.new(
		id,
		int(raw_step) if (raw_step is int or raw_step is float) else 1,
		TrxRowValue.to_int(data.get("daily_draw_count", null)),
		TrxRowValue.to_int(data.get("total_draw_count", null)),
		TrxRowValue.is_deleted(data.get("is_delete", null)),
		raw_reset if raw_reset is String else ""
	)


## 配列（応答の trx_gacha_list）から作る。辞書でない要素・mst_gacha_id が空の行は捨て、同じ ID が重複したら
## 最初の 1 件だけを残す（SysInformation.parse_list と同じ）。順序は入力のまま。捨てた件数は警告に出す。
static func parse_list(rows: Array) -> Array[TrxGacha]:
	var items: Array[TrxGacha] = []
	var seen := {}
	var dropped := 0
	for row in rows:
		var item: TrxGacha = null
		if row is Dictionary:
			item = from_dict(row)
		if item == null or seen.has(item.mst_gacha_id):
			dropped += 1
			continue
		seen[item.mst_gacha_id] = true
		items.append(item)
	if dropped > 0:
		push_warning("ガチャの進行の一覧で読めない行・重複を %d 件捨てました" % dropped)
	return items
