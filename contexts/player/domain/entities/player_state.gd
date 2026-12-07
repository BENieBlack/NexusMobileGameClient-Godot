## プレイヤーと所持データの読み取りモデル（client_design.md 4 節 D2）。
##
## 目的: login の応答のうち、プレイヤー（sys_player）・所持データ（ホームが読む 3 種）・有償ダイヤ（trx_diamond）・
##       サーバー時刻のオフセットを、画面が読める形で持つ。
##       サーバーが正の「読み取りモデル」で、独自の計算・判定は足さない。
## 保持の形（S5b で型付きにした。行の型は core/domain/models/）:
##   sys_player  SysPlayer。ログイン前は null
##   items       Array[TrxItem]（trx_item_list）
##   wallets     Array[TrxWallet]（trx_wallet_list。コインはここから読む）
##   staminas    Array[TrxStamina]（trx_stamina_list）
##   diamond     有償ダイヤ（X-Platform の platform の 1 行の単数）。行が無ければ null。一覧ではない
##   server_time_offset_seconds / has_server_time
##               サーバー時刻 − 端末時刻（login 応答の Date から。client_design.md 3-3）。Date が読めなければ
##               has_server_time = false・オフセット 0（端末時計のみ）
## ユニット・装備（trx_unit_list・trx_equipment_list）は読む処理が無いので保持しない。読む機能を作るときに型を足す。
## 永続化しない（セッションのメモリのみ）。
class_name PlayerState
extends RefCounted

var sys_player: SysPlayer = null
var items: Array[TrxItem] = []
var wallets: Array[TrxWallet] = []
var staminas: Array[TrxStamina] = []
var diamond: TrxDiamond = null
var server_time_offset_seconds: int = 0
var has_server_time: bool = false


func _init(
	p_sys_player: SysPlayer = null,
	p_items: Array[TrxItem] = [],
	p_wallets: Array[TrxWallet] = [],
	p_staminas: Array[TrxStamina] = [],
	p_diamond: TrxDiamond = null,
	p_server_time_offset_seconds: int = 0,
	p_has_server_time: bool = false
) -> void:
	sys_player = p_sys_player
	items = p_items
	wallets = p_wallets
	staminas = p_staminas
	diamond = p_diamond
	server_time_offset_seconds = p_server_time_offset_seconds
	has_server_time = p_has_server_time


## プレイヤー ID（sys_player.my_id）。未取得なら空文字。
func user_id() -> String:
	return "" if sys_player == null else sys_player.my_id


## ログイン前（またはセッション破棄後）で何も持っていないか。sys_player が無い（null）かどうか。
## ログイン後は ApplyLoginDataUseCase が必ず sys_player を入れる。
func is_empty() -> bool:
	return sys_player == null
