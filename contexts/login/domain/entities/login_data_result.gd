## LoginRepository.fetch_login() の結果。成功なら login の応答の中身（domain の型）を持つ。
##
## 項目:
##   player          プレイヤー・所持データ・有償ダイヤ・サーバー時刻のオフセットの束（PlayerSnapshot。player に渡す）。
##                   非 null（失敗のときは既定値）。server_time_offset_seconds は応答ヘッダー Date から
##                   LoginApiRepository が作る（has_server_time が偽なら端末時計のみ・オフセット 0）
##   login_bonuses   ログインボーナスの受取結果。付与が無い日は空
##   login_bonus_calendars 通常・VIP の段の進捗（login 応答の新キー。キー欠落・null の段は null）。既定は空の束
##   information_list お知らせの一覧（SysInformation。information の公開 UseCase に渡す）。無ければ空
##   trx_gacha_list  ガチャの進行の一覧（TrxGacha。gacha の公開 UseCase に渡す）。無ければ空
##   daily_reset_at  ガチャの日次の区切りの参考値（表示用。判定に使わない）。無ければ空文字
## 契約ごとの専用型（共用しない方針）。API の応答の型（LoginResponse。data）は domain に出さず、
## data が変換して作る。
class_name LoginDataResult
extends Result

var player: PlayerSnapshot = PlayerSnapshot.new()
var login_bonuses: Array[LoginBonus] = []
var login_bonus_calendars: LoginBonusCalendars = LoginBonusCalendars.new()
var information_list: Array[SysInformation] = []
var trx_gacha_list: Array[TrxGacha] = []
var daily_reset_at: String = ""


func _init(
	p_error: AppError = null,
	p_player: PlayerSnapshot = null,
	p_login_bonuses: Array[LoginBonus] = [],
	p_login_bonus_calendars: LoginBonusCalendars = null,
	p_information_list: Array[SysInformation] = [],
	p_trx_gacha_list: Array[TrxGacha] = [],
	p_daily_reset_at: String = ""
) -> void:
	super(p_error == null, p_error)
	if p_player != null:
		player = p_player
	login_bonuses = p_login_bonuses
	information_list = p_information_list
	trx_gacha_list = p_trx_gacha_list
	daily_reset_at = p_daily_reset_at
	if p_login_bonus_calendars != null:
		login_bonus_calendars = p_login_bonus_calendars
