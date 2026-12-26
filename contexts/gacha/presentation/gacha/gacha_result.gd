## 結果（重ねる部品。1 回・10 連。gacha client_design.md 1-8）。
##
## 見出し・景品の行（prize_list の順。10 件は 1 画面に収める。スクロールなし）・「次はステップ N（M 回）」・「閉じる」。
## 次のステップは next_step が null でないときだけ出す（has_next_step が偽のときは domain が null にしている）。
class_name GachaResult
extends PanelContainer

signal close_pressed

const ROW_SCENE := preload("res://contexts/gacha/presentation/gacha/gacha_prize_row.tscn")

@onready var _heading_label: Label = $VBox/HeadingLabel
@onready var _row_list: VBoxContainer = $VBox/RowList
@onready var _next_step_label: Label = $VBox/NextStepLabel
@onready var _close_button: Button = $VBox/CloseButton


func _ready() -> void:
	_heading_label.text = GachaText.result_heading()
	_close_button.text = GachaText.close()
	_close_button.pressed.connect(func() -> void: close_pressed.emit())


## 結果を出す。views は prize_list の順のまま。
func show_result(views: Array[GachaContentView], next_step: GachaNextStep) -> void:
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	for view in views:
		var row: GachaPrizeRow = ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(view)
	_next_step_label.visible = next_step != null
	_next_step_label.text = GachaText.next_step_text(next_step) if next_step != null else ""


## 行の数（テスト用）。
func row_count() -> int:
	return _row_list.get_child_count()
