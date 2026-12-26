## 詳細の表示値（GachaDetail）を作る UseCase（gacha client_design.md 1-4〜1-6）。通信しない。
##
## 流れ（handle）:
##   1. 保持の行（is_delete でない）・MstGacha（is_active）が無ければ null（一覧に出ないガチャ）
##   2. 消費（mst_gacha_cost）: is_active の行を draw_count ごとにまとめ、同じ回数の複数行は id 昇順の先頭 1 行を使う（G-U10）
##      ステップ式（has_step_up）は、現在のステップ（mst_gacha_step の step_number が current_step の有効な行）の
##      draw_count のボタンだけを出す（G-F5。仮置き G-U6）。ステップの行が読めない・無いときはボタンを出さない
##   3. 各ボタンの所持量（GetOwnedAmountUseCase）・アイテム名（MstItemRepository）・引けない理由（GachaDrawAvailability）
##   4. 排出率（mst_gacha_rarity_rate）を rarity 降順に並べ、表示の % は GachaRateView（景品の重みから計算しない）
## 引けない理由は表示専用で、サーバーの判定の代わりにしない。
class_name GetGachaDetailUseCase
extends RefCounted

var _state_repository: GachaStateRepository
var _mst_gacha_repository: MstGachaRepository
var _detail_repository: MstGachaDetailRepository
var _mst_item_repository: MstItemRepository
var _get_owned_amount: GetOwnedAmountUseCase


func _init(
	state_repository: GachaStateRepository,
	mst_gacha_repository: MstGachaRepository,
	detail_repository: MstGachaDetailRepository,
	mst_item_repository: MstItemRepository,
	get_owned_amount: GetOwnedAmountUseCase
) -> void:
	_state_repository = state_repository
	_mst_gacha_repository = mst_gacha_repository
	_detail_repository = detail_repository
	_mst_item_repository = mst_item_repository
	_get_owned_amount = get_owned_amount


func handle(mst_gacha_id: String) -> GachaDetail:
	# --- 1. 出せるガチャか ---
	var row := _state_repository.find(mst_gacha_id)
	var master := _mst_gacha_repository.get_by_id(mst_gacha_id)
	if row == null or row.is_delete or master == null or not master.is_active:
		return null
	var detail := GachaDetail.new()
	detail.mst_gacha_id = master.id
	detail.title = master.title
	detail.description = master.description
	detail.has_step_up = master.has_step_up
	detail.current_step = row.current_step
	detail.daily_limit = master.daily_limit
	detail.daily_draw_count = row.daily_draw_count

	# --- 2・3. 引くボタン ---
	var costs := _detail_repository.costs(master.id)
	detail.costs_readable = costs.readable
	if costs.readable:
		detail.options = _build_options(master, row, costs.costs)

	# --- 4. 排出率 ---
	var rates := _detail_repository.rarity_rates(master.id)
	detail.rates_readable = rates.readable and not rates.rarity_rates.is_empty()
	if detail.rates_readable:
		detail.rates = _build_rates(rates.rarity_rates)
	return detail


## 有効な消費の行から、引くボタン（draw_count 昇順）を作る。
func _build_options(
	master: MstGacha, row: TrxGacha, costs: Array[MstGachaCost]
) -> Array[GachaDrawOption]:
	var options: Array[GachaDrawOption] = []
	# 同じ draw_count は id 昇順の先頭 1 行（repository が id 昇順で返す）
	var first_by_count := {}
	for cost in costs:
		if cost.is_active and not first_by_count.has(cost.draw_count):
			first_by_count[cost.draw_count] = cost
	var counts: Array[int] = []
	for key: int in first_by_count.keys():
		counts.append(key)
	counts.sort()
	var step_count := _current_step_draw_count(master, row)
	for draw_count: int in counts:
		# ステップ式は現在のステップの回数のボタンだけ（ステップが読めない・無いときは出さない）
		if master.has_step_up and draw_count != step_count:
			continue
		options.append(_option_of(master, row, first_by_count[draw_count]))
	return options


## ステップ式の現在のステップの draw_count。ステップ式でない・読めない・行が無いときは -1。
func _current_step_draw_count(master: MstGacha, row: TrxGacha) -> int:
	if not master.has_step_up:
		return -1
	var steps := _detail_repository.steps(master.id)
	if not steps.readable:
		return -1
	for step in steps.steps:
		if step.is_active and step.step_number == row.current_step:
			return step.draw_count
	return -1


func _option_of(master: MstGacha, row: TrxGacha, cost: MstGachaCost) -> GachaDrawOption:
	var option := GachaDrawOption.new()
	option.draw_count = cost.draw_count
	option.cost_type = cost.cost_type
	option.cost_mst_id = cost.cost_mst_id
	option.cost_amount = cost.cost_amount
	option.owned_amount = _get_owned_amount.handle(cost.cost_type, cost.cost_mst_id)
	if cost.cost_type == GetOwnedAmountUseCase.KIND_ITEM and cost.cost_mst_id != "":
		var item := _mst_item_repository.get_by_id(cost.cost_mst_id)
		if item != null:
			option.cost_item_name = item.name
	option.block_reason = GachaDrawAvailability.evaluate(
		true,
		option.owned_amount,
		cost.cost_amount,
		master.daily_limit,
		row.daily_draw_count,
		cost.draw_count
	)
	return option


## 排出率の行を作る（repository が rarity 降順で返す。並びはそのまま）。
func _build_rates(rows: Array[MstGachaRarityRate]) -> Array[GachaRateRow]:
	var rates: Array[GachaRateRow] = []
	for rate_row in rows:
		var view := GachaRateRow.new()
		view.rarity = rate_row.rarity
		view.rate = rate_row.rate
		view.percent_text = GachaRateView.format(rate_row.rate)
		rates.append(view)
	return rates
