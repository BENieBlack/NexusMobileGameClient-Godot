## login の組み立て（ログイン・ログインボーナス。client_design.md 2-4）。
##
## 注意: player の ApplyLoginDataUseCase・ApplyUpdatedResourcesUseCase、information の
##       ApplyLoginInformationUseCase、gacha の ApplyLoginGachaUseCase、master_data の Repository を使うので、
##       それらより後に作る。
class_name LoginModule
extends RefCounted

var _login_bonus_repository: LoginBonusStateRepository
var _login_use_case: LoginUseCase
var _get_login_bonuses_use_case: GetLoginBonusesUseCase
var _get_login_bonus_displays_use_case: GetLoginBonusDisplaysUseCase
var _prepare_login_bonus_master_use_case: PrepareLoginBonusMasterUseCase
var _fetch_login_bonus_calendars_use_case: FetchLoginBonusCalendarsUseCase
var _receive_vip_login_bonus_use_case: ReceiveVipLoginBonusUseCase
var _get_login_bonus_screen_use_case: GetLoginBonusScreenUseCase


func build(shared: ModuleShared) -> void:
	var api_client := shared.api_client
	var master_data := shared.master_data
	var apply_updated_resources := shared.player.apply_updated_resources_use_case()
	_login_bonus_repository = LocalLoginBonusStateRepository.new()
	_login_use_case = LoginUseCase.new(
		LoginApiRepository.new(api_client, shared.clock),
		_login_bonus_repository,
		shared.player.apply_login_data_use_case(),
		shared.information.apply_login_information_use_case(),
		shared.gacha.apply_login_gacha_use_case()
	)
	_get_login_bonuses_use_case = GetLoginBonusesUseCase.new(_login_bonus_repository)
	_get_login_bonus_displays_use_case = GetLoginBonusDisplaysUseCase.new(
		_get_login_bonuses_use_case, master_data.mst_item_repository()
	)
	var calendar_repository := LoginBonusCalendarApiRepository.new(api_client)
	_prepare_login_bonus_master_use_case = PrepareLoginBonusMasterUseCase.new(
		LoginBonusStageMasterReader.new(
			master_data.mst_login_bonus_repository(), master_data.mst_vip_login_bonus_repository()
		),
		master_data.check_master_data_use_case(),
		_login_bonus_repository
	)
	_fetch_login_bonus_calendars_use_case = FetchLoginBonusCalendarsUseCase.new(
		calendar_repository, _login_bonus_repository
	)
	_receive_vip_login_bonus_use_case = ReceiveVipLoginBonusUseCase.new(
		calendar_repository, _login_bonus_repository, apply_updated_resources
	)
	_get_login_bonus_screen_use_case = GetLoginBonusScreenUseCase.new(
		_login_bonus_repository, _get_login_bonus_displays_use_case
	)


## セッションが無効になった。ログインボーナスを空にする。
func clear_session() -> void:
	_login_bonus_repository.clear()


func login_use_case() -> LoginUseCase:
	return _login_use_case


func get_login_bonuses_use_case() -> GetLoginBonusesUseCase:
	return _get_login_bonuses_use_case


## ログインボーナス画面の表示用の値（受取 + mst_item の名前）。
func get_login_bonus_displays_use_case() -> GetLoginBonusDisplaysUseCase:
	return _get_login_bonus_displays_use_case


## 画面を出す前に、段の ID をマスターから引く（引けなければ 1 回だけマスターを取り直す。2-4）。
func prepare_login_bonus_master_use_case() -> PrepareLoginBonusMasterUseCase:
	return _prepare_login_bonus_master_use_case


## POST /login_bonus/list で段の進捗を取り直す（ホームから開くとき・再受け取りの業務エラーの後）。
func fetch_login_bonus_calendars_use_case() -> FetchLoginBonusCalendarsUseCase:
	return _fetch_login_bonus_calendars_use_case


## POST /login_bonus/receive（VIP の再受け取り）。
func receive_vip_login_bonus_use_case() -> ReceiveVipLoginBonusUseCase:
	return _receive_vip_login_bonus_use_case


## ログインボーナス画面の表示モデル（LoginBonusScreen）を作る。
func get_login_bonus_screen_use_case() -> GetLoginBonusScreenUseCase:
	return _get_login_bonus_screen_use_case
