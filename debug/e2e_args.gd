## e2e ドライバーの起動引数の解釈（デバッグ専用。E2EDriver が大きくなりすぎないよう分けた。状態を持たない静的関数だけ）。
##
## 引数は `--e2e` で始まる `--名前[=値]`（Godot の `--` の後ろでも前でも読む）。一覧は E2EDriver の冒頭。
class_name E2eArgs
extends RefCounted


## `--` の後ろ（ユーザー引数）と通常の引数から、--e2e で始まる --key[=value] を集める。
## キーは先頭の -- を除いた名前（例: "e2e-reset"）。値の無いものは true。
static func parse() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if not arg.begins_with("--e2e"):
			continue
		var body: String = arg.substr(2)
		var separator := body.find("=")
		if separator < 0:
			result[body] = true
		else:
			result[body.substr(0, separator)] = body.substr(separator + 1)
	return result


## ドライバーを有効にするか。debug ビルドで、かつ --e2e か --e2e-case の引数があるときだけ真。
## debug ビルドでないときは引数があっても偽（製品ビルドに混ざっても動かさない）。
## OS.is_debug_build() を引数で受けるのは、テストで製品ビルドの場合を再現するため。
static func is_enabled(args: Dictionary, is_debug_build: bool) -> bool:
	if not is_debug_build:
		return false
	return args.has("e2e") or args.has("e2e-case")


## --e2e-home-hold の値（秒）。無い・数値でない・負は 0。
static func home_hold_seconds(args: Dictionary) -> float:
	var value: Variant = args.get("e2e-home-hold", null)
	if value is String and value.is_valid_float():
		return maxf(0.0, value.to_float())
	return 0.0


## --e2e-clock-skew の値（秒。負も可）。無い・整数でない（値なしの true を含む）は 0。
static func clock_skew_seconds(args: Dictionary) -> int:
	var value: Variant = args.get("e2e-clock-skew", null)
	if value is String and value.is_valid_int():
		return value.to_int()
	return 0
