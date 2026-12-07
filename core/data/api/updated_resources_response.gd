## 応答の updated_resources（辞書）を UpdatedResources に変換する（腐敗防止層。client_design.md 2-2。S5a）。
##
## メール 2 つ（receive・receive_all）と VIP の再受け取りの *_response.gd が共有する変換。
## 規則 D3（null と欠落を同じに扱う）はここに閉じ込める:
##   - 引数が辞書でない（null・欠落・PHP の空配列 [] など）→ 何も持たない UpdatedResources（現状維持）
##   - 一覧 3 種（trx_item_list・trx_wallet_list・trx_stamina_list）: 配列ならキーあり（has_*）。
##     配列でない（null・欠落・型違い）はキー無し。辞書でない行・主キーが空の行は捨てる
##   - trx_diamond: 非空の辞書のときだけ持つ。null・欠落・型違い・空の辞書は持たない
##   - 数量は整数、is_delete は真偽値に直す（0/1 の整数も読む）。unit・equipment・sys_player などは読まない
class_name UpdatedResourcesResponse
extends RefCounted


static func from_variant(raw: Variant) -> UpdatedResources:
	var resources := UpdatedResources.new()
	if not (raw is Dictionary):
		return resources
	var data: Dictionary = raw
	var item_rows: Variant = data.get("trx_item_list", null)
	if item_rows is Array:
		resources.has_items = true
		for row: Variant in item_rows:
			var item := _item_of(row)
			if item != null:
				resources.items.append(item)
	var wallet_rows: Variant = data.get("trx_wallet_list", null)
	if wallet_rows is Array:
		resources.has_wallets = true
		for row: Variant in wallet_rows:
			var wallet := _wallet_of(row)
			if wallet != null:
				resources.wallets.append(wallet)
	var stamina_rows: Variant = data.get("trx_stamina_list", null)
	if stamina_rows is Array:
		resources.has_staminas = true
		for row: Variant in stamina_rows:
			var stamina := _stamina_of(row)
			if stamina != null:
				resources.staminas.append(stamina)
	var diamond: Variant = data.get("trx_diamond", null)
	if diamond is Dictionary and not (diamond as Dictionary).is_empty():
		resources.diamond = _diamond_of(diamond)
	return resources


## 行が辞書で mst_item_id が空でなければ TrxItem。それ以外は null。
static func _item_of(row: Variant) -> TrxItem:
	if not (row is Dictionary):
		return null
	var id := TrxRowValue.to_text(row.get("mst_item_id", null))
	if id == "":
		return null
	return TrxItem.new(
		id,
		TrxRowValue.to_int(row.get("free_amount", null)),
		TrxRowValue.to_int(row.get("paid_amount", null)),
		TrxRowValue.is_deleted(row.get("is_delete", null))
	)


static func _wallet_of(row: Variant) -> TrxWallet:
	if not (row is Dictionary):
		return null
	var id := TrxRowValue.to_text(row.get("mst_item_id", null))
	if id == "":
		return null
	return TrxWallet.new(
		id,
		TrxRowValue.to_int(row.get("free_amount", null)),
		TrxRowValue.to_int(row.get("paid_amount", null)),
		TrxRowValue.is_deleted(row.get("is_delete", null))
	)


## 行が辞書で type が空でなければ TrxStamina。回復倍率は文字列・数値を文字列にし、それ以外は空文字。
## 回復時刻は文字列だけ読み、それ以外は空文字。
static func _stamina_of(row: Variant) -> TrxStamina:
	if not (row is Dictionary):
		return null
	var type := TrxRowValue.to_text(row.get("type", null))
	if type == "":
		return null
	var rate: Variant = row.get("recovery_rate_multiplier", null)
	var rate_text := ""
	if rate is String or rate is int or rate is float:
		rate_text = str(rate)
	var recovered_at: Variant = row.get("last_recovery_at", null)
	return TrxStamina.new(
		type,
		TrxRowValue.to_int(row.get("current_stamina", null)),
		rate_text,
		recovered_at if recovered_at is String else "",
		TrxRowValue.is_deleted(row.get("is_delete", null))
	)


static func _diamond_of(row: Dictionary) -> TrxDiamond:
	return TrxDiamond.new(
		TrxRowValue.to_text(row.get("platform", null)),
		TrxRowValue.to_int(row.get("paid_amount", null)),
		TrxRowValue.is_deleted(row.get("is_delete", null))
	)
