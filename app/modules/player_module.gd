## player の組み立て（所持データ・ホームの表示値。client_design.md 2-4）。
class_name PlayerModule
extends RefCounted

var _player_repository: PlayerRepository
var _apply_login_data_use_case: ApplyLoginDataUseCase
var _get_player_id_use_case: GetPlayerIdUseCase
var _get_home_summary_use_case: GetHomeSummaryUseCase
var _get_stamina_display_use_case: GetStaminaDisplayUseCase
var _apply_updated_resources_use_case: ApplyUpdatedResourcesUseCase
var _get_owned_amount_use_case: GetOwnedAmountUseCase


func build(shared: ModuleShared) -> void:
	_player_repository = LocalPlayerRepository.new()
	_apply_login_data_use_case = ApplyLoginDataUseCase.new(_player_repository)
	_get_player_id_use_case = GetPlayerIdUseCase.new(_player_repository)
	_get_home_summary_use_case = GetHomeSummaryUseCase.new(
		_player_repository,
		shared.master_data.mst_player_level_repository(),
		shared.master_data.mst_config_repository()
	)
	_get_stamina_display_use_case = GetStaminaDisplayUseCase.new(_player_repository, shared.clock)
	_apply_updated_resources_use_case = ApplyUpdatedResourcesUseCase.new(_player_repository)
	_get_owned_amount_use_case = GetOwnedAmountUseCase.new(_player_repository)


## セッションが無効になった。所持データを空にする。
func clear_session() -> void:
	_player_repository.clear()


func apply_login_data_use_case() -> ApplyLoginDataUseCase:
	return _apply_login_data_use_case


func get_player_id_use_case() -> GetPlayerIdUseCase:
	return _get_player_id_use_case


## ホームの表示値の束を作る（ホームを開いたときとマスター更新時）。
func get_home_summary_use_case() -> GetHomeSummaryUseCase:
	return _get_home_summary_use_case


## スタミナの表示値を now 時点で求める（tick・復帰のたび）。
func get_stamina_display_use_case() -> GetStaminaDisplayUseCase:
	return _get_stamina_display_use_case


## updated_resources をホームの所持数の保持へ取り込む（player の公開 UseCase）。
func apply_updated_resources_use_case() -> ApplyUpdatedResourcesUseCase:
	return _apply_updated_resources_use_case


## 種類（diamond・paid_diamond・item）を指定して所持量を返す（他コンテキストの表示用。通信しない）。
func get_owned_amount_use_case() -> GetOwnedAmountUseCase:
	return _get_owned_amount_use_case


## 保持中のプレイヤー状態（e2e の出力用。読み取り専用で使う。製品の画面は使わない）。
func debug_player_state() -> PlayerState:
	return _player_repository.current()
