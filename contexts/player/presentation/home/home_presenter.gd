## ホーム画面の presenter（client_design.md 1-2・3-4）。
##
## 目的: 最上段（TopBar）にレベル・スタミナ・通貨（コイン・ダイヤの合計）を出し、左右の縦の列に導線のボタンを並べる
##       （home-player-info 10 節。名前・ID は出さない）。
##       計算・判定はしない。UseCase を呼んで、結果を HomeText で文字にしてラベルへ反映するだけ。
## 流れ:
##   1. ホームを開いたとき（_ready）と master_data_loaded のとき: GetHomeSummaryUseCase で表示値の束を作り直し、
##      全ラベルを反映する（マスターはこのときだけ読む）
##   2. スタミナの更新: StaminaTimer（1 秒）の tick と、バックグラウンドからの復帰
##      （NOTIFICATION_APPLICATION_RESUMED / FOCUS_IN）で GetStaminaDisplayUseCase を呼び、スタミナのラベルだけ更新する。
##      表示値は毎回「その時点の now」から求めるので、タイマーが遅れても積み上がらない
##   3. 残り時間が無い（最大値・計算不能・行なし）ときはタイマーを止める。状態が変われば（復帰・マスター更新）再開する
##   4. ホームを離れるとき（_exit_tree）はタイマーを止め、シグナルを切る
## 値の横のアイコン: スタミナ・コイン・ダイヤの値ラベルの左に ItemIcon（48）を置く。絵は ui/ のキー（ItemIcon.setup_key）。
## 導線ボタン（アイコンだけ。文字なし。読み上げ用に accessibility_name を付ける）: 右の列は上からログインボーナス・メール、
##   左の列は上からお知らせ・通知。ログインボーナス・メール・お知らせは押すとそれぞれの画面へ遷移する
##   （SceneRouter。_is_leaving を共有するので連打しても 1 回）。通知（NotificationButton）は置くだけで、押下は未接続
##   （通知画面の PR で接続する）。バッジはアイコンの右上。NoticeBadge は reload() のたびに、login の一覧と端末の既読から
##   「未読があるか」だけを HasUnreadInformationUseCase で決める（赤い丸・数字なし・通信しない）。
##   MailBadge は輪郭だけの円のまま、NotificationBadge は非表示のまま（点の出し入れは通知の PR）。
## ノードの取り方: シーン内の一意名（%Name）。再配置でパスが変わっても壊れない。
## セーフエリア: 端末のセーフエリアを SafeAreaMargins でビューポート座標へ直し、Margin の余白に足す。
## 依存: UseCase 2 つと遷移（ルーター）。テストは setup で渡す。
class_name HomePresenter
extends Control

## Margin の基本の余白（ビューポート座標）。セーフエリアの分をこれに足す
const BASE_MARGIN_SIDE := 48
const BASE_MARGIN_VERTICAL := 96

## 値の横のアイコンの一辺（ビューポート単位。要件 I10 のホームの大きさ）
const ICON_SIZE := 48

## 値の横のアイコンの表のキー（assets/icons/ui/。報酬の items/ の絵とは別。home-player-info 10-3）
const KEY_STAMINA := "ui/stamina"
const KEY_COIN := "ui/coin"
const KEY_DIAMOND := "ui/diamond"
## 導線ボタンのアイコンの表のキー
const KEY_NAV_MAIL := "ui/nav_mail"
const KEY_NAV_INFO := "ui/nav_info"
const KEY_NAV_BELL := "ui/nav_bell"
const KEY_NAV_CALENDAR := "ui/nav_calendar"

var _get_home_summary: GetHomeSummaryUseCase
var _get_stamina_display: GetStaminaDisplayUseCase
var _master_data_loaded: Signal
var _router: Object
## ホームのバッジ用。null なら NoticeBadge を触らない（既存のテストの setup はそのまま動く）
var _has_unread_information: HasUnreadInformationUseCase
## ログインボーナス・メール・お知らせの画面へ遷移済みか（連打しても 1 回だけ遷移する。3 つのボタンで共有）
var _is_leaving: bool = false
var _is_configured: bool = false
var _summary: HomeSummary = HomeSummary.new()

@onready var _margin: MarginContainer = $Margin
@onready var _level_label: Label = %LevelLabel
@onready var _stamina_value_label: Label = %StaminaValueLabel
@onready var _stamina_remain_label: Label = %StaminaRemainLabel
@onready var _coin_label: Label = %CoinValueLabel
@onready var _diamond_label: Label = %DiamondValueLabel
@onready var _stamina_icon: ItemIcon = %StaminaIcon
@onready var _coin_icon: ItemIcon = %CoinIcon
@onready var _diamond_icon: ItemIcon = %DiamondIcon
@onready var _mail_button: Button = %MailButton
@onready var _notice_button: Button = %NoticeButton
@onready var _notice_badge: Control = %NoticeBadge
@onready var _notification_button: Button = %NotificationButton
@onready var _login_bonus_button: Button = %LoginBonusButton
@onready var _timer: Timer = $StaminaTimer


## UseCase と master_data_loaded の購読元を渡す。_ready より前に呼ぶとその値を使い、呼ばなければ
## _ready がオートロードから取る。master_data_loaded は Signal() を渡せば購読しない。
func setup(
	get_home_summary: GetHomeSummaryUseCase,
	get_stamina_display: GetStaminaDisplayUseCase,
	master_data_loaded: Signal = Signal(),
	router: Object = null,
	has_unread_information: HasUnreadInformationUseCase = null
) -> void:
	_get_home_summary = get_home_summary
	_get_stamina_display = get_stamina_display
	_master_data_loaded = master_data_loaded
	_router = router
	_has_unread_information = has_unread_information
	_is_configured = true


func _ready() -> void:
	if not _is_configured:
		setup(
			AppContext.get_home_summary_use_case(),
			AppContext.get_stamina_display_use_case(),
			AppContext.check_master_data_use_case().master_data_loaded,
			SceneRouter,
			AppContext.has_unread_information_use_case()
		)
	_mail_button.pressed.connect(_on_mail_pressed)
	_notice_button.pressed.connect(_on_notice_pressed)
	_login_bonus_button.pressed.connect(_on_login_bonus_pressed)
	_timer.wait_time = 1.0
	_timer.one_shot = false
	_timer.timeout.connect(_on_timer_timeout)
	if not _master_data_loaded.is_null():
		_master_data_loaded.connect(_on_master_data_loaded)
	_apply_safe_area()
	_setup_icons()
	_setup_nav_icons()
	_setup_accessibility()
	reload()


func _exit_tree() -> void:
	# ホームを離れたら、タイマーを止めてマスター更新の購読を外す（離れた後に画面を触らないため）
	if _timer != null:
		_timer.stop()
	if (
		not _master_data_loaded.is_null()
		and _master_data_loaded.is_connected(_on_master_data_loaded)
	):
		_master_data_loaded.disconnect(_on_master_data_loaded)


## バックグラウンドからの復帰（モバイル）とウィンドウのフォーカス復帰で、その場で計算し直す（P4）。
## 経過した分は now から求めるので、一度に反映される。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if _is_ready_for_update():
			refresh_stamina()


## 表示値の束を作り直して全ラベルを反映する（ホームを開いたときとマスター更新のとき）。
func reload() -> void:
	_summary = _get_home_summary.handle()
	_level_label.text = HomeText.level_text(_summary)
	_coin_label.text = HomeText.coin_text(_summary)
	_diamond_label.text = HomeText.diamond_text(_summary)
	# お知らせのバッジ: 未読があるときだけ出す（メモリの一覧と端末の既読を見るだけで、通信しない）
	if _has_unread_information != null:
		_notice_badge.visible = _has_unread_information.handle()
		_set_name(
			_notice_button,
			HomeText.NOTICE_UNREAD_NAME if _notice_badge.visible else HomeText.NOTICE_NAME
		)
	refresh_stamina()


## 値の横のアイコン 3 つを出す。ホームは master_data を使わず固定のキー（ui/）で引く。無償ダイヤは「合計」を指すが、
## 合計用の絵は作らず ui/diamond を使う。絵は値が変わっても変わらないので、開くとき 1 回だけ設定する。
func _setup_icons() -> void:
	_stamina_icon.setup_key(KEY_STAMINA, ICON_SIZE)
	_coin_icon.setup_key(KEY_COIN, ICON_SIZE)
	_diamond_icon.setup_key(KEY_DIAMOND, ICON_SIZE)


## 導線ボタンのアイコンを入れる（ui/ のキーを ItemIconTable から引く。動的な load はしない）。
func _setup_nav_icons() -> void:
	_mail_button.icon = ItemIconTable.texture_of(KEY_NAV_MAIL)
	_notice_button.icon = ItemIconTable.texture_of(KEY_NAV_INFO)
	_notification_button.icon = ItemIconTable.texture_of(KEY_NAV_BELL)
	_login_bonus_button.icon = ItemIconTable.texture_of(KEY_NAV_CALENDAR)


## 読み上げ用の名前（画面に文字が無いので accessibility_name と tooltip_text に同じ文字を入れる）。
## お知らせ・通知の「未読あり」への切り替えは、未読の点を出し入れする側（reload）が行う。
func _setup_accessibility() -> void:
	_set_name(_mail_button, HomeText.MAIL_NAME)
	_set_name(_notice_button, HomeText.NOTICE_NAME)
	_set_name(_notification_button, HomeText.NOTIFICATION_NAME)
	_set_name(_login_bonus_button, HomeText.LOGIN_BONUS_NAME)
	_set_name(_stamina_value_label, HomeText.STAMINA_NAME)
	_set_name(_coin_label, HomeText.COIN_NAME)
	_set_name(_diamond_label, HomeText.DIAMOND_NAME)


func _set_name(control: Control, text: String) -> void:
	control.accessibility_name = text
	control.tooltip_text = text


## スタミナのラベルだけ更新する。残り時間が無ければタイマーを止め、あれば（止まっていれば）再開する。
func refresh_stamina() -> void:
	var display := _get_stamina_display.handle(_summary.stamina_source)
	_stamina_value_label.text = HomeText.stamina_text(_summary, display)
	_stamina_remain_label.text = HomeText.remain_text(display)
	if display.seconds_to_next < 0:
		_timer.stop()
	elif _timer.is_stopped():
		_timer.start()


## 「ログインボーナス」ボタン。FROM_HOME の画面へ遷移する（遷移は 1 回だけ。シーンの切り替えはフレームの後に行われ、
## その間に連打されても二重に切り替えない）。
func _on_login_bonus_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_login_bonus_from_home()


## 「メール」ボタン。メール画面へ遷移する（_on_login_bonus_pressed と同じ形。_is_leaving を共有するので、
## どちらかを押したらもう一方も押せない）。
func _on_mail_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_mailbox()


## 「お知らせ」ボタン。お知らせ画面へ遷移する（_on_mail_pressed と同じ形。_is_leaving を共有する）。
func _on_notice_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_information()


func _on_timer_timeout() -> void:
	refresh_stamina()


func _on_master_data_loaded() -> void:
	reload()


## _ready の前に通知が来ても落ちないようにする（@onready 変数と UseCase が揃っているか）。
func _is_ready_for_update() -> bool:
	return is_node_ready() and _get_stamina_display != null


## 端末のセーフエリアを Margin の余白に反映する。値は仮置きで、実機・シミュレーターで調整する（E6）。
## モバイル（iOS・Android）だけで適用する。デスクトップの get_display_safe_area() は「画面（モニター）座標の
## 作業領域」（メニューバー・Dock を除く）で、ウィンドウの位置・大きさと一致しないため、そのまま余白にすると
## 内容が画面の端へ押し出されて見切れる（実際に起きた）。デスクトップの余白は 0。
func _apply_safe_area() -> void:
	if not is_safe_area_platform(OS.get_name()):
		return
	var window_size := DisplayServer.window_get_size()
	var viewport_size := get_viewport().get_visible_rect().size
	var safe := DisplayServer.get_display_safe_area()
	var margins := SafeAreaMargins.to_viewport(safe, window_size, viewport_size)
	_margin.add_theme_constant_override("margin_left", BASE_MARGIN_SIDE + int(margins["left"]))
	_margin.add_theme_constant_override("margin_right", BASE_MARGIN_SIDE + int(margins["right"]))
	_margin.add_theme_constant_override("margin_top", BASE_MARGIN_VERTICAL + int(margins["top"]))
	_margin.add_theme_constant_override(
		"margin_bottom", BASE_MARGIN_VERTICAL + int(margins["bottom"])
	)


## セーフエリアを使う OS か（OS.get_name() の値を受ける純粋関数）。ノッチ・ホームバーがあるモバイルだけ。
static func is_safe_area_platform(os_name: String) -> bool:
	return SafeAreaMargins.is_safe_area_platform(os_name)
