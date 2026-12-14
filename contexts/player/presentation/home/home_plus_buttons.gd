## 最上段の「+」ボタン 3 つ（スタミナ・コイン・ダイヤ）の初期設定（home-player-info 10-2・H-U21〜H-U23）。
##
## 目的: 読み上げ名・tooltip と、押す領域の縦の基準（HomePlusButton.vertical_bound）を設定する。
## なぜ分けたか: HomePresenter が 400 行の上限（依存の検査 F1）を超えたため、「+」に関わる設定だけをここへ出した。
## 注意: 見た目だけのボタンで、pressed は接続しない（空のハンドラも置かない）。ストアへの遷移を足す残件 R1 で
##       presenter 側が接続する。ここは接続しない。
class_name HomePlusButtons
extends RefCounted


## 3 つの「+」を設定する。root は HomePresenter（シーン内の一意名 %StaminaPlusButton などで引く）。
static func setup(root: Node) -> void:
	var stamina_plus: HomePlusButton = root.get_node("%StaminaPlusButton")
	var coin_plus: HomePlusButton = root.get_node("%CoinPlusButton")
	var diamond_plus: HomePlusButton = root.get_node("%DiamondPlusButton")
	_set_name(stamina_plus, HomeText.stamina_plus_name())
	_set_name(coin_plus, HomeText.coin_plus_name())
	_set_name(diamond_plus, HomeText.diamond_plus_name())
	# 押す領域の縦の基準は最上段のパネル
	var top_bar: Control = root.get_node("Margin/Root/TopBar")
	for plus_button: HomePlusButton in [stamina_plus, coin_plus, diamond_plus]:
		plus_button.vertical_bound = top_bar


static func _set_name(button: Button, text: String) -> void:
	button.accessibility_name = text
	button.tooltip_text = text
