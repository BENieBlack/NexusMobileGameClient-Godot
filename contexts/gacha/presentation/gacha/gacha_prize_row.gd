## 景品・候補 1 件の行（結果・候補の選択で共用。gacha client_design.md 1-7・1-8）:
## ItemIcon（64）＋名前＋レアリティ（★）＋「確定」の印＋右寄せ「×数量」。
##
## タップ: 全ノード mouse_filter = IGNORE（装飾だけ。背面のタップを奪わない）。
class_name GachaPrizeRow
extends PanelContainer

const ICON_SIZE := 64

@onready var _icon: ItemIcon = $Row/ItemIcon
@onready var _name_label: Label = $Row/NameLabel
@onready var _rarity_label: Label = $Row/RarityLabel
@onready var _guaranteed_label: Label = $Row/GuaranteedLabel
@onready var _amount_label: Label = $Row/AmountLabel


## view: 表示用の値。rarity が 0 なら★を出さない。is_guaranteed が真なら「確定」の印を出す。
func setup(view: GachaContentView) -> void:
	_icon.setup(view.icon_type, view.icon_id, view.item_type, ICON_SIZE)
	_name_label.text = GachaText.content_name(view)
	_rarity_label.text = GachaText.rarity_text(view.rarity)
	_rarity_label.visible = view.rarity > 0
	_guaranteed_label.text = GachaText.guaranteed_mark()
	_guaranteed_label.visible = view.is_guaranteed
	_amount_label.text = GachaText.amount_text(view.amount)
