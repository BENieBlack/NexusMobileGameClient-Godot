## 確定枠の候補の選択（重ねる部品。gacha client_design.md 1-7）。
##
## 候補を 1 件ずつの行（絵・名前・数量）で縦に並べ、1 つだけ選べる（ラジオ）。選ぶまで「決定」は無効。
## 「決定」で decided(candidate_id)、「キャンセル」で cancelled。閉じる・送るのは GachaOverlayFlow と presenter。
## 選んだ候補は、その draw の操作の中だけ持つ（開き直すたびに選び直す）。
class_name GachaCandidate
extends PanelContainer

signal decided(candidate_id: String)
signal cancelled

const ROW_SCENE := preload("res://contexts/gacha/presentation/gacha/gacha_prize_row.tscn")
const ROW_HEIGHT := 96

var _selected_id: String = ""
var _group: ButtonGroup = ButtonGroup.new()

@onready var _heading_label: Label = $VBox/HeadingLabel
@onready var _notice_label: Label = $VBox/NoticeLabel
@onready var _row_list: VBoxContainer = $VBox/RowList
@onready var _cancel_button: Button = $VBox/ButtonRow/CancelButton
@onready var _decide_button: Button = $VBox/ButtonRow/DecideButton


func _ready() -> void:
	_heading_label.text = GachaText.candidate_heading()
	_cancel_button.text = GachaText.cancel()
	_decide_button.text = GachaText.decide()
	_cancel_button.pressed.connect(func() -> void: cancelled.emit())
	_decide_button.pressed.connect(_on_decide_pressed)


## 候補を並べ直す（選択は空に戻す）。notice が空でなければ見出しの下に出す（19007 の選び直しの案内）。
func show_candidates(candidates: Array[GachaContentView], notice: String = "") -> void:
	_selected_id = ""
	_group = ButtonGroup.new()
	_decide_button.disabled = true
	_notice_label.text = notice
	_notice_label.visible = notice != ""
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	for candidate in candidates:
		_add_row(candidate)


## 選択中の候補の id（無ければ空）。
func selected_id() -> String:
	return _selected_id


## 候補の行（テスト・録画用）。
func rows() -> Array[Button]:
	var list: Array[Button] = []
	for child in _row_list.get_children():
		if child is Button:
			list.append(child)
	return list


## 候補の行（ボタン）を一覧に足す。行の中身は、ボタンがツリーに入ってから作る（@onready のため）。
func _add_row(candidate: GachaContentView) -> void:
	var button := Button.new()
	button.toggle_mode = true
	# 録画ドライバー（debug/e2e_gacha_driver.gd）が候補 id で行を探すための印
	button.set_meta("candidate_id", candidate.candidate_id)
	button.button_group = _group
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.add_theme_stylebox_override("normal", GachaText.panel_style())
	button.add_theme_stylebox_override("hover", GachaText.panel_style())
	var selected := GachaText.panel_style(GachaText.PANEL_BG)
	selected.border_color = GachaText.GOLD
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.toggled.connect(
		func(on: bool) -> void:
			if on:
				_select(candidate.candidate_id)
	)
	_row_list.add_child(button)
	var row: GachaPrizeRow = ROW_SCENE.instantiate()
	button.add_child(row)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.setup(candidate)


func _select(candidate_id: String) -> void:
	_selected_id = candidate_id
	_decide_button.disabled = false


func _on_decide_pressed() -> void:
	if _selected_id == "":
		return
	decided.emit(_selected_id)
