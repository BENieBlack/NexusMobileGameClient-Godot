## ホーム画面のフッター（下のボタン 5 つ。左から 育成・編成・ホーム・ガチャ・ショップ）。
##
## 目的: ボタンの文字・アイコンと、押したときの振る舞いをまとめる（presenter を太らせない）。
## - ガチャ: gacha_pressed を出す。遷移（SceneRouter.goto_gacha()）と連打の抑止（_is_leaving）は HomePresenter 側。
## - ホーム: いまがホーム画面なので何もしない（押した状態の見た目はシーン側で付けている）。
## - 育成・編成・ショップ: 遷移先がまだ無いので「準備中です」を一定時間だけ出す。
## アイコンは専用の絵が無いので既存の ui/ のキーを仮置きにする（新しい画像は作らない。絵は人が決める）。
## 見た目の数値（高さ 144・余白 8・表示時間）は仮置き。
class_name HomeFooter
extends HBoxContainer

## ガチャのボタンが押された（遷移は受け取った側が決める）
signal gacha_pressed

## 「準備中です」を出しておく秒数（仮置き）
const PREPARING_SECONDS := 2.0

## アイコンの表のキー（すべて仮置き。ホームは ui/nav_calendar、育成は ui/stamina、編成は ui/nav_info、ショップは ui/coin）
const KEY_TRAIN := "ui/stamina"
const KEY_PARTY := "ui/nav_info"
const KEY_HOME := "ui/nav_calendar"
const KEY_GACHA := "ui/diamond"
const KEY_SHOP := "ui/coin"

var _preparing_serial: int = 0

@onready var _train_button: Button = %FooterTrainButton
@onready var _party_button: Button = %FooterPartyButton
@onready var _home_button: Button = %FooterHomeButton
@onready var _gacha_button: Button = %FooterGachaButton
@onready var _shop_button: Button = %FooterShopButton
@onready var _preparing_label: Label = %PreparingLabel


func _ready() -> void:
	_setup_button(_train_button, HomeText.footer_train(), KEY_TRAIN)
	_setup_button(_party_button, HomeText.footer_party(), KEY_PARTY)
	_setup_button(_home_button, HomeText.footer_home(), KEY_HOME)
	_setup_button(_gacha_button, HomeText.gacha_name(), KEY_GACHA)
	_setup_button(_shop_button, HomeText.footer_shop(), KEY_SHOP)
	_preparing_label.text = HomeText.footer_preparing()
	_train_button.pressed.connect(_on_preparing_pressed)
	_party_button.pressed.connect(_on_preparing_pressed)
	_shop_button.pressed.connect(_on_preparing_pressed)
	_gacha_button.pressed.connect(_on_gacha_pressed)


func _setup_button(button: Button, label: String, icon_key: String) -> void:
	button.text = label
	button.icon = ItemIconTable.texture_of(icon_key)
	button.accessibility_name = label
	button.tooltip_text = label


func _on_gacha_pressed() -> void:
	gacha_pressed.emit()


## 「準備中です」を出し、PREPARING_SECONDS 後に消す（続けて押したら最後に押した時点から数え直す）。
func _on_preparing_pressed() -> void:
	_preparing_serial += 1
	var serial := _preparing_serial
	_preparing_label.visible = true
	await get_tree().create_timer(PREPARING_SECONDS).timeout
	if serial == _preparing_serial and is_instance_valid(_preparing_label):
		_preparing_label.visible = false
