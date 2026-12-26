## gacha の UseCase のテスト用の偽物（Repository）。結果・行を差し替えられ、呼び出しを記録する。
class_name FakeGachaRepositories
extends RefCounted


## 偽の draw API。result を返し、渡された引数を記録する。
class FakeGacha:
	extends GachaRepository
	var result: DrawGachaResult = DrawGachaResult.new()
	## draw に渡された {id, count, candidate, key}
	var calls: Array[Dictionary] = []

	func draw(
		mst_gacha_id: String,
		draw_count: int,
		selected_candidate_id: String,
		idempotency_key: String
	) -> DrawGachaResult:
		(
			calls
			. append(
				{
					"id": mst_gacha_id,
					"count": draw_count,
					"candidate": selected_candidate_id,
					"key": idempotency_key,
				}
			)
		)
		return result


## 偽の MstGacha（id → MstGacha。get_all の順は入れた順）。
class FakeMstGacha:
	extends MstGachaRepository
	var rows: Array[MstGacha] = []

	func get_all() -> Array[MstGacha]:
		return rows

	func get_by_id(id: String) -> MstGacha:
		for row in rows:
			if row.id == id:
				return row
		return null


## 偽の詳細マスター 5 表。各結果を差し替えられる（既定は読めない）。
class FakeDetail:
	extends MstGachaDetailRepository
	var cost_result: GachaMasterRowsResult = GachaMasterRowsResult.unreadable()
	var rate_result: GachaMasterRowsResult = GachaMasterRowsResult.unreadable()
	var step_result: GachaMasterRowsResult = GachaMasterRowsResult.unreadable()

	func costs(_gacha_id: String) -> GachaMasterRowsResult:
		return cost_result

	func rarity_rates(_gacha_id: String) -> GachaMasterRowsResult:
		return rate_result

	func steps(_gacha_id: String) -> GachaMasterRowsResult:
		return step_result


## 偽の MstItem（id → 名前）。
class FakeMstItem:
	extends MstItemRepository
	var names: Dictionary = {}

	func get_by_id(id: String) -> MstItem:
		if not names.has(id):
			return null
		var item := MstItem.new()
		item.id = id
		item.name = names[id]
		return item


static func mst_gacha(
	id: String, daily_limit: int = 0, has_step_up: bool = false, is_active: bool = true
) -> MstGacha:
	var model := MstGacha.new()
	model.id = id
	model.title = "title_" + id
	model.description = "desc_" + id
	model.daily_limit = daily_limit
	model.has_step_up = has_step_up
	model.is_active = is_active
	return model


static func cost(
	id: String, draw_count: int, cost_type: String, amount: int, cost_mst_id: String = ""
) -> MstGachaCost:
	var model := MstGachaCost.new()
	model.id = id
	model.draw_count = draw_count
	model.cost_type = cost_type
	model.cost_mst_id = cost_mst_id
	model.cost_amount = amount
	model.is_active = true
	return model


static func costs_result(rows: Array[MstGachaCost]) -> GachaMasterRowsResult:
	return GachaMasterRowsResult.of_costs(rows)
