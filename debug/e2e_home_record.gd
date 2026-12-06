## ホームに入った最初の値の記録と、E2E_RESULT の行の組み立て（デバッグ専用。E2EDriver が大きくなりすぎないよう分けた）。
##
## 目的: login 時点のスタミナとホームの最初の表示値を残し、二重加算の確認（open_stamina が login_stamina と一致するか）に使う。
## 画面の文字ではなく UseCase の結果を出す（目視と照合する）。書式は format_home_result。
class_name E2eHomeRecord
extends RefCounted

var _open_summary: HomeSummary = null
var _open_stamina: int = -1


## ホームに入った最初のフレームで、login 時点の値とホームの最初の表示値を記録する（1 回だけ）。
func record_open() -> void:
	if _open_summary != null:
		return
	_open_summary = AppContext.get_home_summary_use_case().handle()
	var display := AppContext.get_stamina_display_use_case().handle(_open_summary.stamina_source)
	_open_stamina = display.current


## 終了時に出す行（書式は format_home_result）。
func result_line() -> String:
	var summary := AppContext.get_home_summary_use_case().handle()
	var display := AppContext.get_stamina_display_use_case().handle(summary.stamina_source)
	var login_stamina := summary.stamina_source.current
	if _open_summary != null:
		login_stamina = _open_summary.stamina_source.current
	return format_home_result(
		summary, display, login_stamina, _open_stamina, _server_time_offset_text()
	)


## サーバー時刻のオフセット（秒）。Date が読めていなければ "none"。
func _server_time_offset_text() -> String:
	var state := AppContext.debug_player_state()
	if not state.has_server_time:
		return "none"
	return str(state.server_time_offset_seconds)


## E2E_RESULT: OK の行を作る。形（設計 8-2）:
##   player_id=… name=… level=… stamina=現在値/最大値 remain=… coin=… diamond=…
##   login_stamina=… open_stamina=… offset=…
## 最大値が不明なら stamina は「42/--」、残り時間なしなら remain は none、スタミナ行なしは stamina=none。
static func format_home_result(
	summary: HomeSummary,
	display: StaminaDisplay,
	login_stamina: int,
	open_stamina: int,
	offset_text: String
) -> String:
	var stamina := "none"
	if display.is_present:
		var max_text := "--" if display.max_stamina < 0 else str(display.max_stamina)
		stamina = "%d/%s" % [display.current, max_text]
	var remain := "none" if display.seconds_to_next < 0 else str(display.seconds_to_next)
	return (
		(
			"E2E_RESULT: OK player_id=%s name=%s level=%d stamina=%s remain=%s coin=%d diamond=%d"
			+ " login_stamina=%d open_stamina=%d offset=%s"
		)
		% [
			summary.player_id,
			summary.player_name,
			summary.level,
			stamina,
			remain,
			summary.coin,
			summary.diamond_total,
			login_stamina,
			open_stamina,
			offset_text,
		]
	)
