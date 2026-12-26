## master_data の組み立て（マスターの同期の UseCase と、mst の Repository 群。client_design.md 2-4）。
class_name MasterDataModule
extends RefCounted

var _check_master_data_use_case: CheckMasterDataUseCase
var _mst_unit_repository: MstUnitRepository
var _mst_equipment_repository: MstEquipmentRepository
var _mst_gacha_repository: MstGachaRepository
var _mst_gacha_detail_repository: MstGachaDetailRepository
var _mst_player_level_repository: MstPlayerLevelRepository
var _mst_config_repository: MstConfigRepository
var _mst_item_repository: MstItemRepository
var _mst_login_bonus_repository: MstLoginBonusRepository
var _mst_vip_login_bonus_repository: MstVipLoginBonusRepository


func build(shared: ModuleShared) -> void:
	var database := shared.master_database
	var master_remote := MasterDataApiRepository.new(shared.api_client)
	_check_master_data_use_case = CheckMasterDataUseCase.new(master_remote, shared.master_storage)
	_mst_unit_repository = LocalMstUnitRepository.new(database)
	_mst_equipment_repository = LocalMstEquipmentRepository.new(database)
	_mst_gacha_repository = LocalMstGachaRepository.new(database)
	_mst_gacha_detail_repository = LocalMstGachaDetailRepository.new(database)
	_mst_player_level_repository = LocalMstPlayerLevelRepository.new(database)
	_mst_config_repository = LocalMstConfigRepository.new(database)
	# 名前の言語は API の Accept-Language と同じ 1 か所の値（ApiConfig.language()。呼び出しのたびに
	# 読み直すので、構築時には渡さない。client-localization client_design.md 2-8 節）
	_mst_item_repository = LocalMstItemRepository.new(database)
	# ログインボーナスのマスターは、テーブルごとに別の SQLite（配信があるときだけ入る任意テーブル）
	_mst_login_bonus_repository = LocalMstLoginBonusRepository.new(database)
	_mst_vip_login_bonus_repository = LocalMstVipLoginBonusRepository.new(database)


func check_master_data_use_case() -> CheckMasterDataUseCase:
	return _check_master_data_use_case


func mst_unit_repository() -> MstUnitRepository:
	return _mst_unit_repository


func mst_equipment_repository() -> MstEquipmentRepository:
	return _mst_equipment_repository


func mst_gacha_repository() -> MstGachaRepository:
	return _mst_gacha_repository


## ガチャの詳細 5 表（消費・排出率・ステップ・確定枠・候補）。配信に無いときは readable が偽の結果を返す。
func mst_gacha_detail_repository() -> MstGachaDetailRepository:
	return _mst_gacha_detail_repository


## スタミナの最大値（レベル → max_stamina）。配信に無いときは get_by_level が null を返す。
func mst_player_level_repository() -> MstPlayerLevelRepository:
	return _mst_player_level_repository


## 設定値（stamina_recovery_interval_seconds など）。配信に無いときは get_by_id が null を返す。
func mst_config_repository() -> MstConfigRepository:
	return _mst_config_repository


## アイテムの表示名（mst_item と l10n）。配信に無い・名前が無いときは get_by_id が null か name 空を返す。
func mst_item_repository() -> MstItemRepository:
	return _mst_item_repository


func mst_login_bonus_repository() -> MstLoginBonusRepository:
	return _mst_login_bonus_repository


func mst_vip_login_bonus_repository() -> MstVipLoginBonusRepository:
	return _mst_vip_login_bonus_repository
