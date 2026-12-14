## スタミナの 2 つのタップ領域（アイコン側・値側）の初期設定（home-player-info 10-2a・H-U11・H-U14）。
##
## 目的: どちらの Button の pressed も同じ「開く」専用ハンドラへ接続し、読み上げの設定を付ける。
## なぜ分けたか: HomePresenter が 400 行の上限（依存の検査 F1）に達しているため、スタミナのタップ領域に関わる設定だけをここへ出した。
## 読み上げ（仮置き）: 順序は アイコン → 「+」 → 値。名前・説明・tooltip はアイコン側に付ける。
##   値側は focus_mode = FOCUS_NONE（フォーカスの順に入れず、読み上げの二重を避ける。指のタップには効く）。
class_name HomeStaminaTap
extends RefCounted


## root は HomePresenter（シーン内の一意名 %StaminaIconTapButton・%StaminaTapButton で引く）。on_pressed は開く専用のハンドラ。
static func setup(root: Node, on_pressed: Callable) -> void:
	var icon_button: Button = root.get_node("%StaminaIconTapButton")
	var value_button: Button = root.get_node("%StaminaTapButton")
	icon_button.pressed.connect(on_pressed)
	value_button.pressed.connect(on_pressed)
	value_button.focus_mode = Control.FOCUS_NONE
	icon_button.accessibility_name = HomeText.stamina_name()
	icon_button.tooltip_text = HomeText.stamina_name()
	icon_button.accessibility_description = HomeText.stamina_tap_description()
