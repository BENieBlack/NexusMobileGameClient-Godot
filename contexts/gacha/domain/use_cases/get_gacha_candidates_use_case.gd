## 引く前に、確定枠の候補を選ばせるか・並べる候補を返す UseCase（gacha client_design.md 1-7。決定 G-U1 (a)）。通信しない。
##
## 流れ（handle）:
##   1. ステップ式（has_step_up）のガチャで、保持の行がある。そうでなければ選択は要らない
##   2. 現在のステップ（mst_gacha_step の step_number が current_step で有効な行）を引く。読めない・無いときは要らない
##   3. そのステップの mst_gacha_step_bonus のうち、有効で selection_type = choice の先頭 1 行があれば選択が要る
##      （1 回・10 連の両方に同じに掛ける。複数あるときは id 昇順の先頭。仮置き）
##   4. 候補は mst_gacha_step_bonus_content の有効な行（sort_order 昇順）。名前・絵は GachaContentViewBuilder
##      数量は content_quantity × amount。サーバーへ送る id は candidate_id（その表の id）
## 判断はマスターだけで、サーバーの判定の代わりではない。19008（候補が必要）が来たら、画面がここを呼び直して選択を開く。
class_name GetGachaCandidatesUseCase
extends RefCounted

const SELECTION_TYPE_CHOICE := "choice"

var _state_repository: GachaStateRepository
var _mst_gacha_repository: MstGachaRepository
var _detail_repository: MstGachaDetailRepository
var _builder: GachaContentViewBuilder


func _init(
	state_repository: GachaStateRepository,
	mst_gacha_repository: MstGachaRepository,
	detail_repository: MstGachaDetailRepository,
	builder: GachaContentViewBuilder
) -> void:
	_state_repository = state_repository
	_mst_gacha_repository = mst_gacha_repository
	_detail_repository = detail_repository
	_builder = builder


func handle(mst_gacha_id: String) -> GachaCandidates:
	var result := GachaCandidates.new()
	var master := _mst_gacha_repository.get_by_id(mst_gacha_id)
	var row := _state_repository.find(mst_gacha_id)
	if master == null or row == null or not master.has_step_up:
		return result
	var step_id := _current_step_id(mst_gacha_id, row.current_step)
	if step_id == "":
		return result
	var bonus_id := _choice_bonus_id(step_id)
	if bonus_id == "":
		return result
	result.needs_selection = true
	var contents := _detail_repository.bonus_contents(bonus_id)
	if not contents.readable:
		return result
	for content in contents.bonus_contents:
		if not content.is_active:
			continue
		var view := _builder.build(
			content.content_type, content.content_mst_id, content.content_quantity * content.amount
		)
		view.candidate_id = content.id
		result.candidates.append(view)
	return result


## 現在のステップの mst_gacha_step.id。読めない・無いときは空。
func _current_step_id(mst_gacha_id: String, current_step: int) -> String:
	var steps := _detail_repository.steps(mst_gacha_id)
	if not steps.readable:
		return ""
	for step in steps.steps:
		if step.is_active and step.step_number == current_step:
			return step.id
	return ""


## そのステップの choice の確定枠の mst_gacha_step_bonus.id。読めない・無いときは空。
func _choice_bonus_id(step_id: String) -> String:
	var bonuses := _detail_repository.step_bonuses(step_id)
	if not bonuses.readable:
		return ""
	for bonus in bonuses.step_bonuses:
		if bonus.is_active and bonus.selection_type == SELECTION_TYPE_CHOICE:
			return bonus.id
	return ""
