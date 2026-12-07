## 応答の updated_resources（変更のあった所持データ）の束（client_design.md 2-2。S5a）。
##
## 目的: メール・ログインボーナスの応答が返す「変わった表だけ」の所持データを、型付きで player に渡す。
##       他コンテキストが辞書を介さず、ApplyUpdatedResourcesUseCase.handle(updated) だけで反映できる。
## 規則（mailbox 設計 0 節 b・api.md）: キーがあれば上書き・無ければ現状維持。そのため種別ごとに「あるか」を持つ。
##   has_items / has_wallets / has_staminas  応答にその一覧のキーがあり、配列だった（空の配列でも true）
##   has_diamond()                           trx_diamond が非空のオブジェクトで来た（null・[]・{} は false）
## 取り込む範囲はホームが読む 4 種だけ（trx_unit_list・trx_equipment_list・sys_player などは持たない）。
## 変換（null と欠落の規則 D3）は data 層の UpdatedResourcesResponse が行い、この型は持つだけ。
class_name UpdatedResources
extends RefCounted

var items: Array[TrxItem] = []
var has_items: bool = false
var wallets: Array[TrxWallet] = []
var has_wallets: bool = false
var staminas: Array[TrxStamina] = []
var has_staminas: bool = false
var diamond: TrxDiamond = null


## trx_diamond が来たか（null なら来ていない）。
func has_diamond() -> bool:
	return diamond != null
