## 一覧の 1 件（client_design.md 1-3「一覧の 1 行」）。InformationEntry を渡すと描き、タップで
## pressed_information(information_id) を出す。
##
## 構成: 左端にカテゴリの色の帯（幅 12）、1 行目に「●（未読）・タイトル」、2 行目に「カテゴリ｜公開日」。
## 状態: 未読は「●」・タイトル Bold・パネルの不透明度 0.95、既読は「●」なし・Regular・0.8。
## タップ: 行は Button（pressed はドラッグでスクロールしたあとには出ない。実機の確認は未確認。1-3）。
##   中のノードは全て mouse_filter = IGNORE（帯・ラベルがタップを奪わない）。
## 再描画: setup を呼び直すと作り直す（既読の反映。一覧の位置を保つため行そのものは作り直さない）。
## e2e: item を外から読める（録画ドライバーが title・表示順で行を探す。sys_information_id は環境で変わる）。
class_name InformationRow
extends Button

signal pressed_information(information_id: int)

const REGULAR_FONT := preload("res://assets/fonts/MPLUSRounded1c-Regular.ttf")

## 描いているお知らせ（外から読む用）と、未読か
var item: InformationItem = InformationItem.new()
var is_unread: bool = false

@onready var _stripe: ColorRect = $Stripe
@onready var _unread_dot: Label = $Margin/VBox/TitleRow/UnreadDot
@onready var _title_label: Label = $Margin/VBox/TitleRow/TitleLabel
@onready var _meta_label: Label = $Margin/VBox/MetaLabel


func _ready() -> void:
	pressed.connect(func() -> void: pressed_information.emit(item.id))


## entry を描く。add_child の後（@onready のノードが揃ってから）に呼ぶ。
func setup(entry: InformationEntry) -> void:
	item = entry.item
	is_unread = entry.is_unread
	_stripe.color = InformationText.category_color(item.category)
	_unread_dot.visible = is_unread
	_unread_dot.add_theme_color_override("font_color", InformationText.UNREAD_DOT_COLOR)
	_title_label.text = InformationText.title_text(item.title)
	_title_label.add_theme_font_override("font", _title_font())
	_meta_label.text = InformationText.meta_line(item)
	_apply_panel_style()


## 未読は Bold、既読は Regular（テーマの Label の Bold を既読だけ Regular に替える）。
func _title_font() -> Font:
	if is_unread:
		return get_theme_font("font", "Label")
	return REGULAR_FONT


## 暗い紺のパネル。未読は不透明度 0.95、既読は 0.8（見た目の違いは背景だけ）。
func _apply_panel_style() -> void:
	var style := InformationText.panel_style(
		Color(InformationText.PANEL_BG, 0.95 if is_unread else 0.8), 20
	)
	add_theme_stylebox_override("normal", style)
	add_theme_stylebox_override("hover", style)
	add_theme_stylebox_override(
		"pressed", InformationText.panel_style(InformationText.PANEL_SELECTED_BG, 20)
	)
	add_theme_stylebox_override("disabled", style)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
