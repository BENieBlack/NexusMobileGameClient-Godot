## UnexpectedErrorPolicy（想定外の判定。client_design 5-1）と ReportSource の単体テスト。
## 通信・画面なしで、全 AppError.Kind と全 ReportSource の表を確かめる。
extends GdUnitTestSuite

## 設計 5-1 の表。キーは AppError.Kind の名前、値は「APP_ERROR のとき通知の対象か」。
## AppError.Kind に値が足されたら、下の網羅テストが落ちて、この表に 1 行足す判断を促す
const EXPECTED := {
	"NONE": false,
	"NETWORK": false,
	"MAINTENANCE": false,
	"SERVER_BUSY": false,
	"RATE_LIMITED": false,
	"CONFLICT": false,
	"BUSINESS": false,
	"SESSION_EXPIRED": false,
	"VALIDATION": true,
	"SERVER_ERROR": true,
	"PARSE": true,
	"SIGNATURE": false,
	"LOCAL": false,
}


## 前提: AppError.Kind の全値（13 種）。操作: APP_ERROR として判定する。
## 期待: 表（EXPECTED）と一致する。表に無い Kind が出たら（新しい Kind が足された）失敗する。
func test_app_error_kinds_match_the_table() -> void:
	var names: Array = AppError.Kind.keys()
	assert_int(names.size()).is_equal(13)
	for kind_name in names:
		(
			assert_bool(EXPECTED.has(kind_name))
			. override_failure_message(
				"表に無い AppError.Kind: %s（5-1 の判定を決めて EXPECTED に足す）" % kind_name
			)
			. is_true()
		)
		var kind: AppError.Kind = AppError.Kind[kind_name]
		assert_bool(UnexpectedErrorPolicy.is_target(ReportSource.Value.APP_ERROR, kind)).is_equal(
			EXPECTED[kind_name]
		)
	assert_int(EXPECTED.size()).is_equal(names.size())


## 前提: B 系統（実行時エラー・push_error）は AppError の種別を持たない。
## 操作: あらゆる Kind を添えて判定する。期待: 常に対象（Kind の値に依らない）。
func test_script_and_push_errors_are_always_targets() -> void:
	for source in [ReportSource.Value.SCRIPT_ERROR, ReportSource.Value.PUSH_ERROR]:
		for kind in AppError.Kind.values():
			assert_bool(UnexpectedErrorPolicy.is_target(source, kind)).is_true()


## 前提: ReportSource の全値。操作: 投稿用の名前を引く。
## 期待: 空でなく、互いに異なる（Bot が取り出す固定の名前）。値を足して label を直し忘れると落ちる。
func test_every_source_has_a_distinct_label() -> void:
	var labels := {}
	for source in ReportSource.Value.values():
		var label := ReportSource.label(source)
		assert_str(label).is_not_empty()
		labels[label] = true
	assert_int(labels.size()).is_equal(ReportSource.Value.size())
	assert_str(ReportSource.label(ReportSource.Value.APP_ERROR)).is_equal("app_error")
