## gacha の組み立て（ガチャの保持・draw・一覧と詳細の表示値。gacha client_design.md 3-2・3-5）。
##
## 注意: login が公開 UseCase（ApplyLoginGachaUseCase）を呼ぶので、login より前
##       （information の後）に作る。
##       player の ApplyUpdatedResourcesUseCase・GetOwnedAmountUseCase と master_data の
##       Repository を使うので、それらより後に作る。
## 状態は LocalGachaStateRepository（メモリ）が 1 つ持つ。新しいオートロードは作らない。
class_name GachaModule
extends RefCounted

var _state_repository: GachaStateRepository
var _apply_login_gacha_use_case: ApplyLoginGachaUseCase
var _draw_gacha_use_case: DrawGachaUseCase
var _get_gacha_list_use_case: GetGachaListUseCase
var _get_gacha_detail_use_case: GetGachaDetailUseCase


func build(shared: ModuleShared) -> void:
	var master_data := shared.master_data
	_state_repository = LocalGachaStateRepository.new()
	_apply_login_gacha_use_case = ApplyLoginGachaUseCase.new(_state_repository)
	_draw_gacha_use_case = DrawGachaUseCase.new(
		GachaApiRepository.new(shared.api_client),
		_state_repository,
		shared.player.apply_updated_resources_use_case()
	)
	_get_gacha_list_use_case = GetGachaListUseCase.new(
		_state_repository, master_data.mst_gacha_repository()
	)
	_get_gacha_detail_use_case = GetGachaDetailUseCase.new(
		_state_repository,
		master_data.mst_gacha_repository(),
		master_data.mst_gacha_detail_repository(),
		master_data.mst_item_repository(),
		shared.player.get_owned_amount_use_case()
	)


## セッションが無効になった。ガチャの保持（メモリ）を空にする。
func clear_session() -> void:
	_state_repository.clear()


## login の応答の trx_gacha_list・daily_reset_at を保持へ置き換える（login の UseCase が呼ぶ）。
func apply_login_gacha_use_case() -> ApplyLoginGachaUseCase:
	return _apply_login_gacha_use_case


## POST /gacha/draw（保持の置き換えと所持の反映まで行う）。
func draw_gacha_use_case() -> DrawGachaUseCase:
	return _draw_gacha_use_case


## 一覧の表示値（通信しない）。
func get_gacha_list_use_case() -> GetGachaListUseCase:
	return _get_gacha_list_use_case


## 詳細の表示値（通信しない）。
func get_gacha_detail_use_case() -> GetGachaDetailUseCase:
	return _get_gacha_detail_use_case
