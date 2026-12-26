## POST /auth/login の応答の型（腐敗防止層。client_design.md 4 節、architecture.md 2 節 API 応答）。
##
## 目的: 生の Dictionary を domain に渡さず、ここで型付きに変換する。null と欠落を同じに扱う規則（D3）は
##       JsonReader を通してここに閉じ込める（キーが無い・null・型違いは、配列なら []、辞書なら {}）。
## 項目（サーバー api.md 6 節。9 項目のうち、取り込むもの）:
##   sys_player（SysPlayer に変換。キー無し・null・型違いは既定値の SysPlayer）、
##   trx 一覧 3 種（item / wallet / stamina。TrxItem・TrxWallet・TrxStamina に変換。変換は core の
##   UpdatedResourcesResponse と共有。辞書でない行・主キーが空の行は捨てる）、
##   trx_diamond（有償ダイヤ。X-Platform の platform の 1 行の**単数オブジェクト**。TrxDiamond。行が無ければ null。
##   旧キー trx_diamond_list は読まない）、
##   ユニット・装備（trx_unit_list・trx_equipment_list）は読まない（保持をやめた。設計 2-2）、
##   login_bonus_list（LoginBonus の配列。要素の expire_at・metadata の null は空に直す）、
##   login_bonus_calendar・vip_login_bonus_calendar（段の進捗。LoginBonusCalendarsResponse に任せる。
##   キー欠落・null は「その段なし」。旧サーバーの応答は両方 null）、
##   information_list（お知らせの一覧。SysInformation.parse_list で SysInformation の配列にする。キー無し・null・
##   配列でない → 空。辞書でない要素・ID が数値でない行・重複 ID は捨てて警告）、
##   trx_gacha_list（ガチャの進行。TrxGacha.parse_list で TrxGacha の配列にする。キー無し・null・配列でない → 空。
##   辞書でない要素・mst_gacha_id が空の行・重複 ID は捨てて警告。未知のキーは無視）、
##   daily_reset_at（トップレベルの文字列。キー無し・null・文字列でない → 空文字。表示用の参考値で、
##   クライアントは判定に使わない。gacha client_design.md 5-2）
## 使い方: LoginResponse.from_dict(api_result.data).to_domain() で LoginDataResult にする。
class_name LoginResponse
extends RefCounted

## プレイヤー部分の束（sys_player・所持データ 3 種・有償ダイヤ。サーバー時刻のオフセットは Date ヘッダー由来なので、
## ここでは既定（0・無効）で、LoginApiRepository が結果に書く）
var player: PlayerSnapshot = PlayerSnapshot.new()
var login_bonus_list: Array[LoginBonus] = []
var login_bonus_calendars: LoginBonusCalendars = LoginBonusCalendars.new()
## お知らせの一覧（SysInformation の配列に変換する。型は core/domain/models。client_design.md 2-2）
var information_list: Array[SysInformation] = []
## ガチャの進行の一覧（TrxGacha の配列。型は core/domain/models。gacha client_design.md 5-2）
var trx_gacha_list: Array[TrxGacha] = []
## ガチャの日次の区切りの参考値（表示用。判定に使わない）。無ければ空文字
var daily_reset_at: String = ""


## 応答の辞書から取り込む。キーが無い・null は既定値（D3）。
static func from_dict(data: Dictionary) -> LoginResponse:
	var response := LoginResponse.new()
	response.player = _parse_player(data)
	response.login_bonus_list = parse_login_bonus_list(data)
	response.login_bonus_calendars = LoginBonusCalendarsResponse.from_dict(data)
	response.information_list = SysInformation.parse_list(
		JsonReader.get_array(data, "information_list")
	)
	response.trx_gacha_list = TrxGacha.parse_list(JsonReader.get_array(data, "trx_gacha_list"))
	var raw_reset: Variant = data.get("daily_reset_at", null)
	response.daily_reset_at = raw_reset if raw_reset is String else ""
	return response


## data の login_bonus_list を LoginBonus の配列にする（receive 応答でも同じ変換を使う）。無い・null は空。
static func parse_login_bonus_list(data: Dictionary) -> Array[LoginBonus]:
	var bonuses: Array[LoginBonus] = []
	for raw in JsonReader.get_array(data, "login_bonus_list"):
		if raw is Dictionary:
			bonuses.append(_to_login_bonus(raw))
	return bonuses


## domain の結果型に直す。
func to_domain() -> LoginDataResult:
	return LoginDataResult.new(
		null,
		player,
		login_bonus_list,
		login_bonus_calendars,
		information_list,
		trx_gacha_list,
		daily_reset_at
	)


## data の sys_player・所持データ 3 種・trx_diamond を PlayerSnapshot にする。
static func _parse_player(data: Dictionary) -> PlayerSnapshot:
	var snapshot := PlayerSnapshot.new()
	snapshot.sys_player = _parse_sys_player(JsonReader.get_dict(data, "sys_player"))
	# 一覧 3 種と trx_diamond の変換は updated_resources と共有する（行の読み方を分けない）
	var rows := UpdatedResourcesResponse.from_variant(data)
	snapshot.items = rows.items
	snapshot.wallets = rows.wallets
	snapshot.staminas = rows.staminas
	snapshot.diamond = rows.diamond
	return snapshot


## sys_player の辞書を SysPlayer にする。level は数値のときだけ（読めなければ -1）、name・last_login_at は
## 文字列のときだけ（それ以外は空文字）。数量は整数にする（JSON の数値は float で来る）。
static func _parse_sys_player(raw: Dictionary) -> SysPlayer:
	var raw_name: Variant = raw.get("name", null)
	var raw_level: Variant = raw.get("level", null)
	var raw_login_at: Variant = raw.get("last_login_at", null)
	return SysPlayer.new(
		TrxRowValue.to_text(raw.get("my_id", null)),
		raw_name if raw_name is String else "",
		int(raw_level) if (raw_level is int or raw_level is float) else -1,
		TrxRowValue.to_int(raw.get("level_exp", null)),
		TrxRowValue.to_int(raw.get("vip_point", null)),
		TrxRowValue.to_int(raw.get("total_paid_amount", null)),
		raw_login_at if raw_login_at is String else ""
	)


## 1 件の辞書を LoginBonus にする。amount は Godot が float で持つので int に直す。
## expire_at は常に null（サーバー仕様）なので、null は空文字にする。metadata は null 可なので、null は空の辞書。
static func _to_login_bonus(raw: Dictionary) -> LoginBonus:
	var expire_at: Variant = raw.get("expire_at", null)
	return LoginBonus.new(
		str(raw.get("unique_id", "")),
		str(raw.get("type", "")),
		str(raw.get("id", "")),
		int(raw.get("amount", 0)),
		"" if expire_at == null else str(expire_at),
		JsonReader.get_dict(raw, "metadata")
	)
