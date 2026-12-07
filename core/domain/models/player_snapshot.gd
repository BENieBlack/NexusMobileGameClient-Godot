## login 応答の player 部分の束（client_design.md 2-2。S5b）。
##
## 目的: login が player に渡す「プレイヤー・所持データ・有償ダイヤ・サーバー時刻のオフセット」を、
##       辞書を介さず 1 つの型で ApplyLoginDataUseCase.handle(snapshot) に渡す。
## 項目:
##   sys_player   プレイヤー。非 null（応答に無くても既定値の SysPlayer）
##   items・wallets・staminas  所持データの行（ホームが読む 3 種）。ユニット・装備は載せない（保持をやめた）
##   diamond      有償ダイヤ（X-Platform の platform の 1 行の単数）。行が無ければ null
##   server_time_offset_seconds  サーバー時刻 − 端末時刻（秒。応答ヘッダー Date から LoginApiRepository が作る）
##   has_server_time  Date が読めてオフセットが有効か。偽なら端末時計のみ（オフセット 0）
## 変換は data 層の LoginResponse が行い、この型は持つだけ。
class_name PlayerSnapshot
extends RefCounted

var sys_player: SysPlayer = SysPlayer.new()
var items: Array[TrxItem] = []
var wallets: Array[TrxWallet] = []
var staminas: Array[TrxStamina] = []
var diamond: TrxDiamond = null
var server_time_offset_seconds: int = 0
var has_server_time: bool = false
