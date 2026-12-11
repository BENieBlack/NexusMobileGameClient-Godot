## ApiClient の失敗の観測口（failure_observer）と request_serial の単体テスト
## （error-report-to-slack client_design.md 3-3・4-4）。
##
## 確かめること: 未設定なら何も起きない・設定すれば失敗のときだけ呼ばれる・debug_override の偽の失敗でも
##   ヘッダー・本文を空にして呼ばれる・失敗の連番が ApiResult と AppError に載る。
## HTTP の送信は FakeApiClient が差し替えるので、実通信はしない。
extends GdUnitTestSuite

var _client: FakeApiClient


func before_test() -> void:
	_client = auto_free(FakeApiClient.new())
	_client.configure(
		FakeApiClient.FakeAuth.new("access", "refresh"), FakeApiClient.FakeMasterHash.new("")
	)


## 失敗の観測口に渡された引数を溜める。
func _observe() -> Array:
	var seen: Array = []
	_client.failure_observer = func(m, e, h, b, status, serial) -> void:
		seen.append(
			{
				"method": m,
				"endpoint": e,
				"headers": h,
				"body": b,
				"status": status,
				"serial": serial
			}
		)
	return seen


## 前提: failure_observer 未設定。期待: 失敗しても何も起きず、結果は従来どおり。
func test_failure_observer_unset_does_nothing() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(500)
	var result := await _client.request("POST", "/x", {"a": 1}, {"auth": false})
	assert_bool(result.ok).is_false()
	assert_int(result.kind).is_equal(AppError.Kind.SERVER_ERROR)


## 前提: 設定済み。操作: 失敗 → 成功。期待: 失敗のときだけ 1 回、ヘッダー・本文・状態・連番つきで呼ばれる。
func test_failure_observer_called_only_on_failure() -> void:
	var seen := _observe()
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(500)
	await _client.request("POST", "/x?q=1", {"a": 1}, {"auth": false})
	assert_int(seen.size()).is_equal(1)
	assert_str(seen[0]["method"]).is_equal("POST")
	assert_str(seen[0]["endpoint"]).is_equal("/x?q=1")
	assert_int(seen[0]["status"]).is_equal(500)
	assert_int(seen[0]["serial"]).is_equal(1)
	assert_str(seen[0]["body"]).contains('"a"')
	assert_bool((seen[0]["headers"] as PackedStringArray).is_empty()).is_false()
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {})
	await _client.request("GET", "/y", {}, {"auth": false, "allow_empty_body": true})
	assert_int(seen.size()).is_equal(1)


## 前提: debug_override の偽の失敗。期待: 通信せずに観測口が呼ばれ、ヘッダー・本文は空。
func test_failure_observer_called_for_debug_override_with_empty_request() -> void:
	var seen := _observe()
	_client.debug_override = func(_m: String, _e: String) -> Variant:
		return ApiResult.make_error(AppError.Kind.SERVER_ERROR, 500)
	await _client.request("POST", "/auth/login", {"p": "secret"})
	assert_int(_client.calls.size()).is_equal(0)
	assert_int(seen.size()).is_equal(1)
	assert_str(seen[0]["endpoint"]).is_equal("/auth/login")
	assert_int(seen[0]["status"]).is_equal(500)
	assert_bool((seen[0]["headers"] as PackedStringArray).is_empty()).is_true()
	assert_str(seen[0]["body"]).is_empty()


## 期待: 失敗の連番が ApiResult.request_serial に入り AppError に写る。成功・AppError の直接生成は 0。
func test_request_serial_is_carried_to_app_error() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(500)
	var first := await _client.request("GET", "/a", {}, {"auth": false})
	var second := await _client.request("GET", "/b", {}, {"auth": false})
	assert_int(first.request_serial).is_equal(1)
	assert_int(second.to_app_error().request_serial).is_equal(2)
	assert_int(second.to_app_error().request_serial).is_equal(_client.last_error["serial"])
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {})
	var ok := await _client.request("GET", "/c", {}, {"auth": false, "allow_empty_body": true})
	assert_int(ok.request_serial).is_equal(0)
	assert_int(AppError.new(AppError.Kind.PARSE).request_serial).is_equal(0)
