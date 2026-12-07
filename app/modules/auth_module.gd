## auth の組み立て（トークンの保存の窓口は AppContext が ApiClient より前に作って共有で渡す。client_design.md 2-4）。
class_name AuthModule
extends RefCounted

var _auth_token_repository: LocalAuthTokenRepository
var _authenticate_use_case: AuthenticateUseCase
var _clear_auth_session_use_case: ClearAuthSessionUseCase
var _get_access_token_use_case: GetAccessTokenUseCase


func build(shared: ModuleShared) -> void:
	_auth_token_repository = shared.auth_token_repository
	var auth_repository := AuthApiRepository.new(shared.api_client, _auth_token_repository)
	_authenticate_use_case = AuthenticateUseCase.new(auth_repository, _auth_token_repository)
	_clear_auth_session_use_case = ClearAuthSessionUseCase.new(_auth_token_repository)
	_get_access_token_use_case = GetAccessTokenUseCase.new(_auth_token_repository)


## セッションが無効になった。トークンを消す。
func clear_session() -> void:
	_clear_auth_session_use_case.handle()


func authenticate_use_case() -> AuthenticateUseCase:
	return _authenticate_use_case


func clear_auth_session_use_case() -> ClearAuthSessionUseCase:
	return _clear_auth_session_use_case


func get_access_token_use_case() -> GetAccessTokenUseCase:
	return _get_access_token_use_case


## トークンと device_id の保存の窓口（e2e・api_test 用。製品の画面は使わない）。
func debug_auth_token_repository() -> LocalAuthTokenRepository:
	return _auth_token_repository
