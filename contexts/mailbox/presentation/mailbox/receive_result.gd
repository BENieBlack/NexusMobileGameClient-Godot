## 受け取り結果（重ねる部品。単体・一括で共用。client_design.md 1-3「受け取り結果」）。
##
## 目的: 見出し「受け取りました」と、受け取った添付の行（ItemIcon＋名前＋×数量）、「閉じる」を出す。
## 単体: views は応答の received_content_list（数量は付与量そのまま）。
## 一括: 見出しの下に「N 件のメールを受け取りました」。views は合算済みで渡される（表示だけ。MailboxText.merge_views）。
##   添付が 1 件も無いときは「添付はありません」。
## 行が多いときは行だけ縦にスクロールする（最大 MAX_VISIBLE_ROWS 行分の高さ）。
class_name ReceiveResult
extends PanelContainer

signal close_pressed

## 行の領域に見せる最大の行数（超えたらスクロール。仮置き）
const MAX_VISIBLE_ROWS := 6
const ROW_HEIGHT := 80
## 行と行の間隔（RowList の separation）
const ROW_GAP := 12

const CONTENT_ROW_SCENE := preload("res://contexts/mailbox/presentation/mailbox/content_row.tscn")

@onready var _heading_label: Label = $VBox/HeadingLabel
@onready var _sub_label: Label = $VBox/SubLabel
@onready var _rows_scroll: ScrollContainer = $VBox/RowsScroll
@onready var _row_list: VBoxContainer = $VBox/RowsScroll/RowList
@onready var _close_button: Button = $VBox/CloseButton


func _ready() -> void:
	_close_button.pressed.connect(func() -> void: close_pressed.emit())


## 結果を出す。sub_text が空でなければ見出しの下に出す（一括の件数）。views が空なら「添付はありません」。
func show_result(sub_text: String, views: Array[MailContentView]) -> void:
	_heading_label.text = MailboxText.result_heading()
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	var sub := sub_text
	if views.is_empty() and sub == "":
		sub = MailboxText.no_content_notice()
	elif views.is_empty():
		sub += "\n" + MailboxText.no_content_notice()
	_sub_label.text = sub
	_sub_label.visible = sub != ""
	for view in views:
		var row: ContentRow = CONTENT_ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(view)
	_rows_scroll.visible = not views.is_empty()
	var shown := mini(views.size(), MAX_VISIBLE_ROWS)
	_rows_scroll.custom_minimum_size.y = float(shown * ROW_HEIGHT + maxi(shown - 1, 0) * ROW_GAP)
