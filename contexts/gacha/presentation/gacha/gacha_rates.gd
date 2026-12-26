## 排出率（重ねる部品。gacha client_design.md 1-6）。
##
## レアリティごとの % を並べる（rarity 降順。% は GachaRateView の換算と丸めだけ。景品の一覧は作らない）。
## 通信中は開かない・閉じない（開く入口と閉じるゲートは GachaOverlayFlow）。
class_name GachaRates
extends PanelContainer

signal close_pressed

@onready var _heading_label: Label = $VBox/HeadingLabel
@onready var _row_list: VBoxContainer = $VBox/RowList
@onready var _close_button: Button = $VBox/CloseButton


func _ready() -> void:
	_heading_label.text = GachaText.rates_title()
	_close_button.text = GachaText.close()
	_close_button.pressed.connect(func() -> void: close_pressed.emit())


## 行を並べる。1 行 = 「★★★★★」と「3%」。
func show_rates(rates: Array[GachaRateRow]) -> void:
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	for rate in rates:
		var row := HBoxContainer.new()
		var rarity_label := Label.new()
		rarity_label.text = GachaText.rarity_text(rate.rarity)
		if rarity_label.text == "":
			rarity_label.text = "0"
		rarity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rarity_label.add_theme_font_size_override("font_size", 36)
		var rate_label := Label.new()
		rate_label.text = rate.percent_text
		rate_label.add_theme_font_size_override("font_size", 36)
		rate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(rarity_label)
		row.add_child(rate_label)
		_row_list.add_child(row)


## 行のテキスト（「★★★|3%」の形ではなく、各行の % の文字。テスト用）。
func percent_texts() -> Array[String]:
	var texts: Array[String] = []
	for row in _row_list.get_children():
		texts.append((row.get_child(1) as Label).text)
	return texts
