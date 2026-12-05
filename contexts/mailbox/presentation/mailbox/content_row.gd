## 添付 1 件の行（詳細・受け取り結果で共用。client_design.md 1-3）: ItemIcon（72）＋名前＋右寄せ「×数量」。
##
## 詳細ではレアリティ（SR など）を名前の後ろに小さく添え、強調（is_highlight）の行は縁を金にする（仮置き）。
## タップ: 全ノード mouse_filter = IGNORE（装飾だけ。背面のタップを奪わない）。
class_name ContentRow
extends PanelContainer

const ICON_SIZE := 72
const HIGHLIGHT_BORDER := Color(1.0, 0.85, 0.3, 1)

@onready var _icon: ItemIcon = $Row/ItemIcon
@onready var _name_label: Label = $Row/NameLabel
@onready var _rarity_label: Label = $Row/RarityLabel
@onready var _amount_label: Label = $Row/AmountLabel


## view: 表示用の値（名前・絵・数量）。rarity が空でなければ名前の後ろに出す。highlight が真なら縁を金にする。
func setup(view: MailContentView, rarity: String = "", highlight: bool = false) -> void:
	_icon.setup(view.icon_type, view.icon_id, view.item_type, ICON_SIZE)
	_name_label.text = view.name
	_rarity_label.text = rarity
	_rarity_label.visible = rarity != ""
	_amount_label.text = MailboxText.amount_text(view.amount)
	if highlight:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0, 0, 0, 0)
		style.set_corner_radius_all(12)
		style.set_border_width_all(3)
		style.border_color = HIGHLIGHT_BORDER
		style.content_margin_left = 8.0
		style.content_margin_right = 8.0
		style.content_margin_top = 4.0
		style.content_margin_bottom = 4.0
		add_theme_stylebox_override("panel", style)
