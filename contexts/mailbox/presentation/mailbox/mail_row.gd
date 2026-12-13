## 一覧の 1 通（client_design.md 1-3「一覧の 1 行」）。MailItem を渡すと描き、タップで pressed_mail(mail_id) を出す。
##
## 構成: 左端に優先度の色の帯（幅 12）、1 行目に「●（未読）・タイトル・ロック」、2 行目に
##   「カテゴリ｜優先度｜送信者｜作成日時」、3 行目に添付（最大 2 件＋「ほか N 件」・添付なしは「添付なし」）と
##   右端の「受け取り済み」か期限。残り時間のカウントダウン・期限が近い印は付けない（要件に無い。9 節）。
## 状態: 未読は「●」・タイトル Bold・パネルの不透明度 0.95、既読は Regular・0.8。受け取り済みは添付の部分だけ 0.5。
##   受け取りは既読を付けないので、未読かつ受け取り済みが起こりうる（5-2）。
## タップ: 行は Button（pressed はドラッグでスクロールしたあとには出ない。1-7）。中のノードは全て mouse_filter = IGNORE。
## 再描画: setup を呼び直すと作り直す（書き込みの応答の反映。一覧の位置を保つため行そのものは作り直さない）。
class_name MailRow
extends Button

signal pressed_mail(mail_id: int)

const ICON_SIZE := 56
## 一覧に並べる添付の最大件数（超えた分は「ほか N 件」）
const MAX_SHOWN_CONTENTS := 2
## 未読の「●」の色。優先度の帯（赤・橙）と紛らわしくない水色
const UNREAD_DOT_COLOR := Color(0.55, 0.85, 1.0, 1)
const CONTENT_ICON_SCENE := preload("res://core/presentation/item_icon/item_icon.tscn")
const REGULAR_FONT := preload("res://assets/fonts/MPLUSRounded1c-Regular.ttf")

var mail_id: int = 0
## 録画ドライバーが行を探すための識別子（rec_mail_ の後ろの名前など。trx_mailbox_id は環境ごとに変わる）
var mst_mailbox_id: String = ""

@onready var _stripe: ColorRect = $Stripe
@onready var _unread_dot: Label = $Margin/VBox/TitleRow/UnreadDot
@onready var _title_label: Label = $Margin/VBox/TitleRow/TitleLabel
@onready var _lock_label: Label = $Margin/VBox/TitleRow/LockLabel
@onready var _meta_label: Label = $Margin/VBox/MetaLabel
@onready var _content_box: HBoxContainer = $Margin/VBox/BottomRow/ContentBox
@onready var _status_label: Label = $Margin/VBox/BottomRow/StatusLabel


func _ready() -> void:
	pressed.connect(func() -> void: pressed_mail.emit(mail_id))


## mail を描く。views は mail.contents に対応する表示用の値（名前・絵。presenter が MailContentViewBuilder で作る）。
func setup(mail: MailItem, views: Array[MailContentView]) -> void:
	mail_id = mail.trx_mailbox_id
	mst_mailbox_id = mail.mst_mailbox_id
	_stripe.color = MailboxText.priority_color(mail.priority_color)
	_unread_dot.visible = mail.is_unread
	_unread_dot.add_theme_color_override("font_color", UNREAD_DOT_COLOR)
	_title_label.text = mail.title
	_title_label.add_theme_font_override("font", _title_font(mail.is_unread))
	_lock_label.visible = mail.is_protected
	_meta_label.text = MailboxText.meta_line(mail)
	_apply_panel_style(mail.is_unread)
	_build_contents(mail, views)
	if mail.is_received:
		_status_label.text = MailboxText.received()
	else:
		_status_label.text = MailboxText.expires_text(mail.expires_at)


## 未読は Bold、既読は Regular（テーマの Label の Bold を既読だけ Regular に替える）。
func _title_font(is_unread: bool) -> Font:
	if is_unread:
		return get_theme_font("font", "Label")
	return REGULAR_FONT


## 暗い紺のパネル。未読は不透明度 0.95、既読は 0.8（見た目の違いは背景だけ）。
func _apply_panel_style(is_unread: bool) -> void:
	var bg := Color(MailboxText.PANEL_BG, 0.95 if is_unread else 0.8)
	var style := MailboxText.panel_style(bg, 20)
	add_theme_stylebox_override("normal", style)
	add_theme_stylebox_override("hover", style)
	add_theme_stylebox_override(
		"pressed", MailboxText.panel_style(MailboxText.PANEL_SELECTED_BG, 20)
	)
	add_theme_stylebox_override("disabled", style)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## 添付の並び（最大 2 件＋「ほか N 件」。添付なしは「添付なし」）。受け取り済みは不透明度 0.5。
func _build_contents(mail: MailItem, views: Array[MailContentView]) -> void:
	for child in _content_box.get_children():
		_content_box.remove_child(child)
		child.queue_free()
	_content_box.modulate.a = 0.5 if mail.is_received else 1.0
	if views.is_empty():
		_content_box.add_child(_make_label(MailboxText.no_content(), 30))
		return
	for i in range(mini(views.size(), MAX_SHOWN_CONTENTS)):
		_content_box.add_child(_make_content(views[i]))
	var more := MailboxText.more_text(views.size(), MAX_SHOWN_CONTENTS)
	if more != "":
		_content_box.add_child(_make_label(more, 30))


## 添付 1 件（絵＋名前＋×数量）。
func _make_content(view: MailContentView) -> Control:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	var icon: ItemIcon = CONTENT_ICON_SCENE.instantiate()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	icon.setup(view.icon_type, view.icon_id, view.item_type, ICON_SIZE)
	box.add_child(_make_label("%s %s" % [view.name, MailboxText.amount_text(view.amount)], 30))
	return box


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
