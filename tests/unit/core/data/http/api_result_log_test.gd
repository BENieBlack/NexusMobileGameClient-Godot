## ApiResult.to_app_error のログの種別のテスト。
##
## 目的: 成功の結果に to_app_error を呼ぶのは呼び出し側のバグなので push_error を出し、
##       戻り値は従来どおり SERVER_ERROR の AppError で続くことを固定する（.claude/coding-standards.md「ログ」）。
extends GdUnitTestSuite


## 前提: ok=true の結果。操作: to_app_error。期待: push_error が出る。
func test_to_app_error_on_success_is_push_error() -> void:
	var result := ApiResult.new()
	result.ok = true
	await (
		assert_error(func() -> void: result.to_app_error())
		. is_push_error("ApiResult.to_app_error: 成功の結果に対して呼ばれました")
	)


## 前提: ok=true の結果。期待: 落ちず SERVER_ERROR の AppError を返す（挙動は変えない）。
func test_to_app_error_on_success_returns_safe_value() -> void:
	var result := ApiResult.new()
	result.ok = true
	var error := result.to_app_error()
	assert_int(error.kind).is_equal(AppError.Kind.SERVER_ERROR)
