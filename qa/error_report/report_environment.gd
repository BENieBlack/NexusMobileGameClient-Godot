## 環境情報の収集（client_design 5-4。要件 F6）。版・ビルド・OS・機種・発生時刻（UTC）。
##
## OS・Time・ProjectSettings・Engine を呼ぶのはここだけ。値は overrides で差し替えられるので、
## 単体テストは端末に依存しない値で確かめられる。取れない値は空にして、ReportBuilder が「取得できず」と
## 書く（投稿は止めない。F15）。端末識別子・ユーザー名は集めない（model は型番で、識別子ではない）。
## overrides のキー: app_version・build_kind・commit・built_at・godot_version・os_name・os_version・
##   model・datetime_utc（"2026-12-11T09:12:34" の形。末尾に Z を付けて使う）
class_name ReportEnvironment
extends RefCounted

var app_version: String = ""
var build: String = ""
var godot_version: String = ""
var os_name: String = ""
var model: String = ""
var occurred_at_utc: String = ""


## 実行中の環境から集める。overrides に同じ名前のキーがあれば、その値を使う（テスト用）。
static func collect(overrides: Dictionary = {}) -> ReportEnvironment:
	var env := ReportEnvironment.new()
	# 版: config/version が空なら空のまま（仮置き H-5。足さない設計で、版の代わりに build 欄の
	# コミットの短縮形を使う）
	env.app_version = str(
		overrides.get("app_version", ProjectSettings.get_setting("application/config/version", ""))
	)
	env.build = build_label(
		str(overrides.get("build_kind", QaBuildInfo.KIND)),
		str(overrides.get("commit", QaBuildInfo.COMMIT)),
		str(overrides.get("built_at", QaBuildInfo.BUILT_AT))
	)
	env.godot_version = str(overrides.get("godot_version", _engine_version()))
	var os_name_value := str(overrides.get("os_name", OS.get_name()))
	var os_version_value := str(overrides.get("os_version", OS.get_version()))
	env.os_name = (os_name_value + " " + os_version_value).strip_edges()
	env.model = str(overrides.get("model", OS.get_model_name()))
	# 発生時刻は端末の時計の UTC（ずれうる。サーバー時刻のずれは扱わない）
	var datetime := str(overrides.get("datetime_utc", Time.get_datetime_string_from_system(true)))
	env.occurred_at_utc = "" if datetime.is_empty() else datetime + "Z"
	return env


## build 欄の文字。QA の複製は「qa コミット 生成時刻」、開発の実行（KIND が空）は「dev」、
## それ以外の種類はその名前だけ。コミット・時刻が取れていなければ unknown。
static func build_label(kind: String, commit: String, built_at: String) -> String:
	if kind.is_empty():
		return "dev"
	if kind != ReportGate.BUILD_KIND_QA:
		return kind
	return (
		"%s %s %s"
		% [kind, commit if commit != "" else "unknown", built_at if built_at != "" else "unknown"]
	)


## Godot の版（例 4.7.2.stable）
static func _engine_version() -> String:
	var info := Engine.get_version_info()
	return "%d.%d.%d.%s" % [info["major"], info["minor"], info["patch"], info["status"]]
