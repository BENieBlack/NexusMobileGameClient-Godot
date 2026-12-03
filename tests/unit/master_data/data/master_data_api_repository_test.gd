## MasterDataApiRepository の単体テスト（version API の呼び出しと url の解決）。
## ApiClient は FakeApiClient（実通信なし）。
extends GdUnitTestSuite

var _client: FakeApiClient
var _repository: MasterDataApiRepository


func before_test() -> void:
	_client = auto_free(FakeApiClient.new())
	_repository = MasterDataApiRepository.new(_client)


## 前提: サーバーが 200 で needs_update: true を返す。操作: fetch_version(7)。
## 期待: GET /auth/version?deploy_version=7 を認証なしで送り、MasterVersion を返す。
## version は認証前に呼ぶので、Authorization を付けないこと（設計 5 節の確認の時機）を守る。
func test_fetch_version_success() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(
			200, {"needs_update": true, "sys_deploy_id": 8, "master": {"hash": "h", "tables": {}}}
		)
	var result := await _repository.fetch_version(7)
	assert_bool(result.ok).is_true()
	assert_int(result.version.sys_deploy_id).is_equal(8)
	assert_str(_client.calls[0]["method"]).is_equal("GET")
	assert_str(_client.calls[0]["url"]).ends_with("/auth/version?deploy_version=7")
	var headers: PackedStringArray = _client.calls[0]["headers"]
	assert_str(FakeApiClient.header_value(headers, "Authorization")).is_empty()


## 前提: サーバーが 299（デプロイ無し）/ 通信断。操作: fetch_version。
## 期待: 失敗で、AppError の kind は BUSINESS / NETWORK。
func test_fetch_version_failure_is_mapped_to_app_error() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(
			299, {"error_code": 99999, "message": "No active deploy data found"}
		)
	var business := await _repository.fetch_version(0)
	assert_bool(business.ok).is_false()
	assert_int(business.error.kind).is_equal(AppError.Kind.BUSINESS)
	assert_int(business.error.error_code).is_equal(99999)

	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.network_error()
	var network := await _repository.fetch_version(0)
	assert_int(network.error.kind).is_equal(AppError.Kind.NETWORK)


## 前提: url と server_base_url の組み合わせ（client_design.md 3-2 の表の全行）。操作: resolve_url。
## 期待: サーバーの基準 URL が有効ならそれを優先、空なら設定値、絶対 URL はそのまま、
## "/" で始まらない・空・"//" 始まりは空（失敗）。
func test_resolve_url_table() -> void:
	var path := "/masterdata/h/f.sqlite"
	assert_str(_repository.resolve_url(path, "https://cdn.example.com")).is_equal(
		"https://cdn.example.com" + path
	)
	assert_str(_repository.resolve_url(path, "")).is_equal(ApiConfig.master_base_url() + path)
	for server in ["", "https://cdn.example.com"]:
		assert_str(_repository.resolve_url("https://cdn.test/f", server)).is_equal(
			"https://cdn.test/f"
		)
		assert_str(_repository.resolve_url("f.sqlite", server)).is_empty()
		assert_str(_repository.resolve_url("", server)).is_empty()
		assert_str(_repository.resolve_url("//evil.example.com/f", server)).is_empty()


func _bytes_handler() -> Callable:
	return func(_m, _u, _h, _b):
		return {
			"result": HTTPRequest.RESULT_SUCCESS,
			"status": 200,
			"headers": PackedStringArray(),
			"body": PackedByteArray([9, 8]),
		}


## 前提: 配信ホストがバイト列を返す / 不正な url。操作: download_table（基準 URL 空）。
## 期待: 成功ならバイト列、不正な url は通信せずに失敗（PARSE）。
func test_download_table() -> void:
	_client.handler = _bytes_handler()
	var ok := await _repository.download_table(
		MasterTable.new("mst_unit", "h", "/masterdata/h/f.sqlite", 2), ""
	)
	assert_bool(ok.ok).is_true()
	assert_array(ok.bytes).contains_exactly([9, 8])

	_client.calls.clear()
	var bad := await _repository.download_table(MasterTable.new("mst_unit", "h", "nope", 2), "")
	assert_bool(bad.ok).is_false()
	assert_int(bad.error.kind).is_equal(AppError.Kind.PARSE)
	assert_int(_client.calls.size()).is_equal(0)


## 前提: サーバーの基準 URL あり / なし。操作: download_table。
## 期待: ありならその URL で 1 回だけ取りに行く（設定値へは再試行しない）、なしなら設定値の URL。
func test_download_table_uses_server_base_url_then_fallback() -> void:
	_client.handler = _bytes_handler()
	var table := MasterTable.new("mst_unit", "h", "/masterdata/h/f.sqlite", 2)
	await _repository.download_table(table, "https://cdn.example.com")
	assert_int(_client.calls.size()).is_equal(1)
	assert_str(_client.calls[0]["url"]).is_equal("https://cdn.example.com/masterdata/h/f.sqlite")

	_client.calls.clear()
	await _repository.download_table(table, "")
	assert_str(_client.calls[0]["url"]).is_equal(
		ApiConfig.master_base_url() + "/masterdata/h/f.sqlite"
	)

	# サーバーの値でも失敗したら失敗のまま返し、設定値へは再試行しない
	_client.calls.clear()
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.network_error()
	var failed := await _repository.download_table(table, "https://cdn.example.com")
	assert_bool(failed.ok).is_false()
	assert_int(_client.calls.size()).is_equal(1)
