## MasterDatabase.open_bundled のログの種別のテスト（.claude/coding-standards.md「ログ」）。
##
## 目的: 同梱 SQLite を開けない失敗は、起動を続けられる初期化の失敗なので push_warning で、
##       戻り値は false・同梱 DB に切り替わらないことを固定する。
extends GdUnitTestSuite


## 前提: 存在しないディレクトリ配下のパス（SQLite は親ディレクトリを作らないので開けない）。
## 期待: push_warning が出て、false を返し、is_bundled() は false のまま。
func test_open_bundled_failure_is_push_warning() -> void:
	var path := "user://test_master_database_log_no_such_dir/base.db"
	var database := MasterDatabase.new()
	var holder := [true]
	await (
		assert_error(func() -> void: holder[0] = database.open_bundled(path))
		. is_push_warning("同梱 SQLite を開けません: " + path)
	)
	assert_bool(holder[0]).is_false()
	assert_bool(database.is_bundled()).is_false()
