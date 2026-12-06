## 一覧の 1 件（client_design.md 1-2・1-3「一覧の 1 行」）。NotificationItem を渡すと描き、
## タップで pressed(trx_notification_id) を出す。
##
## 構成: PanelContainer の中に、全面の透明なボタン（タップを受ける）と、内容（左端に分類の色の帯・
##   1 行目に「●（未読）・タイトル」・2 行目に本文・3 行目に「分類｜日時」）を重ねる。
##   本文は折り返して全部出す（行数の上限なし）ので、行の高さは内容で決まる。そのためルートを
##   Button ではなく PanelContainer にした（Button は中の子の大きさで高さが決まらない）。
## 注意: ルートを PanelContainer にしたのは、本文を行数の上限なしで折り返すため（設計 md の 1-2・1-3 に反映済み）。
## 状態: 未読は「●」・タイトル Bold・パネルの不透明度 0.95、既読は「●」なし・Regular・0.8。
## タップ: 全面のボタンの pressed（ドラッグでスクロールしたあとには出ない。実機の確認は未確認。1-3）。
##   内容のノードは全て mouse_filter = IGNORE（帯・ラベルがタップを奪わない）。
## 再描画: setup を呼び直す・mark_read() で作り直す（一覧の位置を保つため行そのものは作り直さない）。
## e2e: item・is_read を外から読める（録画ドライバーが行を探す。trx_notification_id は環境で変わる）。
class_name NotificationRow
extends PanelContainer

signal pressed(trx_notification_id: int)

const REGULAR_FONT := preload("res://assets/fonts/MPLUSRounded1c-Regular.ttf")

## 描いている通知（外から読む用）
var item: NotificationItem = NotificationItem.new()
## 既読か（item.is_read と同じ。外から読む用）
var is_read: bool = false

@onready var _press_button: Button = $PressButton
@onready var _stripe: ColorRect = $Margin/HBox/Stripe
@onready var _unread_dot: Label = $Margin/HBox/VBox/TitleRow/UnreadDot
@onready var _title_label: Label = $Margin/HBox/VBox/TitleRow/TitleLabel
@onready var _body_label: Label = $Margin/HBox/VBox/BodyLabel
@onready var _meta_label: Label = $Margin/HBox/VBox/MetaLabel


func _ready() -> void:
	_press_button.pressed.connect(press)
	# 全面のボタンは見た目を持たない（押している間だけ薄く光らせる）。パネルの絵は PanelContainer が描く
	var empty := StyleBoxEmpty.new()
	_press_button.add_theme_stylebox_override("normal", empty)
	_press_button.add_theme_stylebox_override("hover", empty)
	_press_button.add_theme_stylebox_override("focus", empty)
	_press_button.add_theme_stylebox_override(
		"pressed", NotificationText.panel_style(Color(1, 1, 1, 0.12), 28)
	)


## タップされたことを伝える（ボタンの pressed から。録画ドライバー・テストが直接呼んでもよい）。
func press() -> void:
	pressed.emit(item.id)


## p_item を描く。add_child の後（@onready のノードが揃ってから）に呼ぶ。
func setup(p_item: NotificationItem) -> void:
	item = p_item
	is_read = p_item.is_read
	_stripe.color = NotificationText.type_color(item.type)
	_unread_dot.visible = not is_read
	_unread_dot.add_theme_color_override("font_color", NotificationText.UNREAD_DOT_COLOR)
	_title_label.text = NotificationText.title_text(item.title)
	_title_label.add_theme_font_override("font", _title_font())
	_body_label.text = item.body
	# 本文が空のときは行ごと省く
	_body_label.visible = item.body != ""
	_meta_label.text = NotificationText.meta_line(item)
	_apply_panel_style()


## 既読の見た目に切り替える（応答の成功のあと、presenter が呼ぶ）。
func mark_read() -> void:
	item.is_read = true
	setup(item)


## 未読は Bold、既読は Regular（テーマの Label の Bold を既読だけ Regular に替える）。
func _title_font() -> Font:
	if not is_read:
		return get_theme_font("font", "Label")
	return REGULAR_FONT


## 暗い紺のパネル。未読は不透明度 0.95、既読は 0.8（見た目の違いは背景だけ）。
func _apply_panel_style() -> void:
	var alpha := 0.8 if is_read else 0.95
	add_theme_stylebox_override(
		"panel", NotificationText.panel_style(Color(NotificationText.PANEL_BG, alpha), 20)
	)
