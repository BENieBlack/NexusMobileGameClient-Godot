## トーストの表示（キューと UI）。オートロード `Toast`。
##
## 目的: 画面の上に出る通知（トースト）を 1 か所で出す。表示だけを持ち、通信は持たない。
##       サーバーからの通知（Reverb）の受信は notification コンテキストの ReverbClient（data 層）が行い、
##       AppContext が EventBus.toast_requested へ中継する（client-architecture S3。設計 2-3）。
## 使い方:
##   Toast.show_toast(title, body, type)   トーストを出す（キューに積んで順に出す）
##   EventBus.toast_requested(title, body, type) を受けて、同じく show_toast する（_ready で購読）
## 注意: オートロードなので class_name を付けない（依存チェック L1）。_ready は UI を作って購読するだけ。
extends Node

# ============================================================
# 定数
# ============================================================
# トースト表示時間（秒）
const TOAST_DISPLAY_SEC = 3.0
# トーストアニメーション時間（秒）
const TOAST_ANIM_SEC = 0.3
# トースト上端オフセット（画面外にある状態の Y 位置）
const TOAST_HIDDEN_Y = -160.0
# トースト表示時の Y 位置（画面上部から少し下）
const TOAST_VISIBLE_Y = 60.0

# 通知タイプ → 絵文字アイコンのマッピング
const NOTIFICATION_ICONS = {
	"mission_completed": "🎯",
	"mission_reward_ready": "🎁",
	"friend_apply_received": "👤",
	"friend_apply_accepted": "✅",
	"guild_apply_received": "🏰",
	"guild_apply_accepted": "✅",
	"guild_apply_rejected": "❌",
	"mailbox_received": "📬",
	"login_bonus_ready": "🎊",
	"system_announcement": "📢",
	"maintenance_notice": "🔧",
	# ギルド全員向け通知アイコン
	"guild_member_joined": "🏰",
	"guild_member_left": "👋",
	"guild_level_up": "⬆️",
}
const DEFAULT_ICON = "🔔"

# ============================================================
# 内部状態
# ============================================================
# トーストキュー（Dictionary: title, body, type）
var _toast_queue: Array[Dictionary] = []
var _is_showing_toast: bool = false

# トースト UI ノード
var _canvas_layer: CanvasLayer = null
var _toast_panel: PanelContainer = null
var _icon_label: Label = null
var _title_label: Label = null
var _body_label: Label = null


# ============================================================
# ライフサイクル
# ============================================================
func _ready() -> void:
	_build_toast_ui()
	# 通知の受信（AppContext が中継する）をトーストにする。EventBus は 1 番目のオートロードなので使える
	EventBus.toast_requested.connect(show_toast)
	print("[Toast] 初期化完了")


# ============================================================
# 公開メソッド
# ============================================================


## 手動でトーストを表示する（デバッグ・他シーンからの呼び出し用）
func show_toast(title: String, body: String, type: String = "") -> void:
	_toast_queue.append({"title": title, "body": body, "type": type})
	if not _is_showing_toast:
		_show_next_toast()


# ============================================================
# トースト UI 構築
# ============================================================
func _build_toast_ui() -> void:
	# CanvasLayer（最前面に常時表示）
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.layer = 100  # 高いレイヤーで最前面
	add_child(_canvas_layer)

	# PanelContainer（トースト本体）
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	# 画面上部中央に配置
	_toast_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_panel.custom_minimum_size = Vector2(800, 0)
	_toast_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_toast_panel.position = Vector2(0, TOAST_HIDDEN_Y)
	_toast_panel.visible = false
	_canvas_layer.add_child(_toast_panel)

	# HBoxContainer
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.add_child(hbox)
	_toast_panel.add_child(margin)

	# IconLabel（絵文字アイコン）
	_icon_label = Label.new()
	_icon_label.name = "IconLabel"
	_icon_label.add_theme_font_size_override("font_size", 48)
	_icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(_icon_label)

	# VBoxContainer（テキスト部分）
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(vbox)

	# TitleLabel
	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.add_theme_font_size_override("font_size", 36)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	# BodyLabel
	_body_label = Label.new()
	_body_label.name = "BodyLabel"
	_body_label.add_theme_font_size_override("font_size", 28)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	vbox.add_child(_body_label)


# ============================================================
# トースト表示・アニメーション
# ============================================================
func _show_next_toast() -> void:
	if _toast_queue.is_empty():
		_is_showing_toast = false
		return

	_is_showing_toast = true
	var item: Dictionary = _toast_queue.pop_front()
	_display_toast(item["title"], item["body"], item["type"])


func _display_toast(title: String, body: String, type: String) -> void:
	# アイコン設定
	_icon_label.text = NOTIFICATION_ICONS.get(type, DEFAULT_ICON)
	_title_label.text = title
	_body_label.text = body

	# 初期位置を画面外（上）に設定して表示
	_toast_panel.position.y = TOAST_HIDDEN_Y
	_toast_panel.visible = true

	# スライドインアニメーション
	var tween: Tween = create_tween()
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_toast_panel, "position:y", TOAST_VISIBLE_Y, TOAST_ANIM_SEC)
	await tween.finished

	# 表示時間待機
	await get_tree().create_timer(TOAST_DISPLAY_SEC).timeout

	# スライドアウトアニメーション
	var tween_out: Tween = create_tween()
	tween_out.set_ease(Tween.EASE_IN)
	tween_out.set_trans(Tween.TRANS_CUBIC)
	tween_out.tween_property(_toast_panel, "position:y", TOAST_HIDDEN_Y, TOAST_ANIM_SEC)
	await tween_out.finished

	_toast_panel.visible = false

	# 次のトーストを表示
	_show_next_toast()
