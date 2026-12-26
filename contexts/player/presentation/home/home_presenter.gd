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
##   2b. スタミナのポップアップ（回復タイマー。10-2a）: 回復タイマーはデフォルト非表示。スタミナ（アイコン側・値側の 2 つの Button）を
##       押すと、スタミナの箱の下に自前のパネル（StaminaPopup）を出す。重ね表示は共通部品 OverlayHost（StaminaPopupLayer。
##       DimType.HINT）に載せる。閉じるのは、全面のレイヤーが受けたタップ（マウス左とタッチ。背面には通さない）と、
##       5 秒の自動（OverlayHost の auto_close_sec）。戻る操作は処理しない。開いている間の毎秒の更新は StaminaTimer の
##       refresh_stamina() が、見えているときだけ文を差し替える（新しいタイマーは足さない）
##   3. 残り時間が無い（最大値・計算不能・行なし）ときはタイマーを止める。状態が変われば（復帰・マスター更新）再開する
##   4. ホームを離れるとき（_exit_tree）はタイマーを止め、シグナルを切る
## 値の横のアイコン: スタミナ・コイン・ダイヤの値ラベルの左に ItemIcon（40）を置く。絵は ui/ のキー（ItemIcon.setup_key）。
## 最上段の「+」ボタン 3 つ: 見た目だけ（pressed は接続しない。残件 R1 で接続）。設定は HomePlusButtons（10-2・H-U21〜H-U23）。
## 導線ボタン（アイコンだけ。文字なし。読み上げ用に accessibility_name を付ける）: 右の列は上から
##   ガチャ（gacha client_design.md 1-2。位置・絵は仮置き）・ログインボーナス・メール・設定、
##   左の列は上からお知らせ・通知。ガチャ・ログインボーナス・メール・お知らせは押すとそれぞれの画面へ遷移する
##   （SceneRouter。_is_leaving を共有するので連打しても 1 回）。通知（NotificationButton）も同じ形で通知画面へ遷移する。
##   バッジはアイコンの右上。NoticeBadge は reload() のたびに、login の一覧と端末の既読から
##   「未読があるか」だけを HasUnreadInformationUseCase で決める（赤い丸・数字なし・通信しない）。
##   MailBadge は輪郭だけの円のまま。
## 通知の点（NotificationBadge。notification client_design.md 5 節・home-player-info 10-4）:
##   - reload() のたびに HasUnreadNotificationUseCase（メモリを見るだけ。通信しない）で出し入れする
##   - _ready の最後に EnsureNotificationBadgeUseCase を await せずに 1 回だけ呼ぶ（login のあとの未読数の取得。
##     reload() の中では呼ばない。マスター更新で reload() が繰り返されても通信を増やさないため）
##   - Ensure の badge_updated（応答後。通信中にホームが作り直されても最新のホームが受ける）と
##     EventBus.notification_received（トースト受信）で点を付け直す。_exit_tree で切る
## 設定ボタン（歯車アイコン。client-localization client_design.md 1-2）: 押すと SceneRouter.goto_settings() で
##   設定画面へ遷移する（_is_leaving を他の導線ボタンと共有。連打しても 1 回）。右の列（ログインボーナス・
##   メール）の 3 番目に置く（設計の既定案は TopBar 右端だったが、home-player-info のレイアウトテストが
##   最大の表示値で横幅ぴったりに収まることを検証しており、横に 1 つ足す余地が無いと実装で判明したため、
##   設計 8 節未解決点 5 の代替案〔2×2 の列に 5 個目〕を採用した。配置そのものは人の静止画確認待ちの仮置き）。
## ノードの取り方: シーン内の一意名（%Name）。再配置でパスが変わっても壊れない。
## セーフエリア: 端末のセーフエリアを SafeAreaMargins でビューポート座標へ直し、Margin の余白に足す。
## 依存: UseCase と遷移（ルーター）。テストは setup で渡す。
class_name HomePresenter
extends Control

## Margin の基本の余白（ビューポート座標）。セーフエリアの分をこれに足す
const BASE_MARGIN_SIDE := 24
const BASE_MARGIN_VERTICAL := 96

## ポップアップの位置: スタミナの箱の下端からの間隔
const POPUP_GAP := 8
## スタミナのポップアップの自動で閉じる秒数
const POPUP_AUTO_CLOSE_SEC := 5.0

## 値の横のアイコンの一辺（ビューポート単位。要件 I10 のホームの大きさ）
const ICON_SIZE := 40

## 値の横のアイコンの表のキー（assets/icons/ui/。報酬の items/ の絵とは別。home-player-info 10-3）
const KEY_STAMINA := "ui/stamina"
const KEY_COIN := "ui/coin"
const KEY_DIAMOND := "ui/diamond"
## 導線ボタンのアイコンの表のキー
const KEY_NAV_MAIL := "ui/nav_mail"
const KEY_NAV_INFO := "ui/nav_info"
const KEY_NAV_BELL := "ui/nav_bell"
const KEY_NAV_CALENDAR := "ui/nav_calendar"
const KEY_NAV_SETTINGS := "ui/nav_settings"
## ガチャの導線のアイコン（専用の絵は無いので ui/diamond を仮置き。絵はワイヤーで人が決める。gacha client_design.md 1-2）
const KEY_NAV_GACHA := "ui/diamond"

var _get_home_summary: GetHomeSummaryUseCase
var _get_stamina_display: GetStaminaDisplayUseCase
var _master_data_loaded: Signal
var _router: Object
## ホームのバッジ用。null なら NoticeBadge を触らない（既存のテストの setup はそのまま動く）
var _has_unread_information: HasUnreadInformationUseCase
## 通知の点用。どちらも null なら NotificationBadge を触らない（既存のテストの setup はそのまま動く）
var _has_unread_notification: HasUnreadNotificationUseCase
var _ensure_notification_badge: EnsureNotificationBadgeUseCase
## ガチャ・ログインボーナス・メール・お知らせなどの画面へ遷移済みか（連打しても 1 回だけ遷移する。導線のボタンで共有）
var _is_leaving: bool = false:
	set(value):
		_is_leaving = value
		# 遷移中は重ね表示の部品を開かない・閉じない（OverlayHost の規則 8）
		if _popup_host != null:
			_popup_host.is_leaving = value
var _is_configured: bool = false
var _summary: HomeSummary = HomeSummary.new()

@onready var _margin: MarginContainer = $Margin
@onready var _level_label: Label = %LevelLabel
@onready var _stamina_value_label: Label = %StaminaValueLabel
@onready var _stamina_box: Control = %StaminaBox
@onready var _popup_host: OverlayHost = %StaminaPopupLayer
@onready var _popup: Control = %StaminaPopup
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
@onready var _notification_badge: Control = %NotificationBadge
@onready var _login_bonus_button: Button = %LoginBonusButton
@onready var _gacha_button: Button = %GachaButton
@onready var _settings_button: Button = %SettingsButton
@onready var _timer: Timer = $StaminaTimer


## UseCase と master_data_loaded の購読元を渡す。_ready より前に呼ぶとその値を使い、呼ばなければ
## _ready がオートロードから取る。master_data_loaded は Signal() を渡せば購読しない。
func setup(
	get_home_summary: GetHomeSummaryUseCase,
	get_stamina_display: GetStaminaDisplayUseCase,
	master_data_loaded: Signal = Signal(),
	router: Object = null,
	has_unread_information: HasUnreadInformationUseCase = null,
	has_unread_notification: HasUnreadNotificationUseCase = null,
	ensure_notification_badge: EnsureNotificationBadgeUseCase = null
) -> void:
	_get_home_summary = get_home_summary
	_get_stamina_display = get_stamina_display
	_master_data_loaded = master_data_loaded
	_router = router
	_has_unread_information = has_unread_information
	_has_unread_notification = has_unread_notification
	_ensure_notification_badge = ensure_notification_badge
	_is_configured = true


func _ready() -> void:
	if not _is_configured:
		setup(
			AppContext.get_home_summary_use_case(),
			AppContext.get_stamina_display_use_case(),
			AppContext.check_master_data_use_case().master_data_loaded,
			SceneRouter,
			AppContext.has_unread_information_use_case(),
			AppContext.has_unread_notification_use_case(),
			AppContext.ensure_notification_badge_use_case()
		)
	_mail_button.pressed.connect(_on_mail_pressed)
	_notice_button.pressed.connect(_on_notice_pressed)
	_notification_button.pressed.connect(_on_notification_pressed)
	_login_bonus_button.pressed.connect(_on_login_bonus_pressed)
	_gacha_button.pressed.connect(_on_gacha_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	HomeStaminaTap.setup(self, _on_stamina_pressed)
	_popup_host.register(&"stamina", _popup, OverlayHost.DimType.HINT, true, POPUP_AUTO_CLOSE_SEC)
	_timer.wait_time = 1.0
	_timer.one_shot = false
	_timer.timeout.connect(_on_timer_timeout)
	if not _master_data_loaded.is_null():
		_master_data_loaded.connect(_on_master_data_loaded)
	_apply_safe_area()
	_setup_icons()
	_setup_nav_icons()
	_setup_accessibility()
	HomePlusButtons.setup(self)
	# 通知の点の付け直し（応答後とトースト受信）。AppContext の購読が先に接続済みなので、メモリは更新済みで届く
	if _ensure_notification_badge != null:
		_ensure_notification_badge.badge_updated.connect(_on_notification_badge_updated)
	EventBus.notification_received.connect(_on_notification_received)
	reload()
	# login のあと 1 回だけ未読数を取る。await しない（解放後にこのコルーチンが再開しないため。通信は UseCase 側で動く）
	if _ensure_notification_badge != null:
		_ensure_notification_badge.handle()


func _exit_tree() -> void:
	# ホームを離れたら、タイマーを止めてマスター更新の購読を外す（離れた後に画面を触らないため）
	if _timer != null:
		_timer.stop()
	if (
		not _master_data_loaded.is_null()
		and _master_data_loaded.is_connected(_on_master_data_loaded)
	):
		_master_data_loaded.disconnect(_on_master_data_loaded)
	if (
		_ensure_notification_badge != null
		and _ensure_notification_badge.badge_updated.is_connected(_on_notification_badge_updated)
	):
		_ensure_notification_badge.badge_updated.disconnect(_on_notification_badge_updated)
	if EventBus.notification_received.is_connected(_on_notification_received):
		EventBus.notification_received.disconnect(_on_notification_received)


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
			HomeText.notice_unread_name() if _notice_badge.visible else HomeText.notice_name()
		)
	_refresh_notification_badge()
	refresh_stamina()


## 通知の点を、メモリの未読から決め直す（通信しない）。UseCase を渡されていないときは触らない。
func _refresh_notification_badge() -> void:
	if _has_unread_notification == null:
		return
	_notification_badge.visible = _has_unread_notification.handle()
	_set_name(
		_notification_button,
		(
			HomeText.notification_unread_name()
			if _notification_badge.visible
			else HomeText.notification_name()
		)
	)


## Ensure の応答（メモリを更新した・捨てた）。画面がツリーに無ければ触らない。
func _on_notification_badge_updated() -> void:
	if is_inside_tree() and is_node_ready():
		_refresh_notification_badge()


## トーストで個人宛の通知を受けた。メモリは AppContext が更新済みなので、点を付け直すだけ。
func _on_notification_received(_type: String) -> void:
	if is_inside_tree() and is_node_ready():
		_refresh_notification_badge()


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
	_gacha_button.icon = ItemIconTable.texture_of(KEY_NAV_GACHA)
	_settings_button.icon = ItemIconTable.texture_of(KEY_NAV_SETTINGS)


## 読み上げ用の名前（画面に文字が無いので accessibility_name と tooltip_text に同じ文字を入れる）。
## お知らせ・通知の「未読あり」への切り替えは、未読の点を出し入れする側（reload）が行う。
func _setup_accessibility() -> void:
	_set_name(_mail_button, HomeText.mail_name())
	_set_name(_notice_button, HomeText.notice_name())
	_set_name(_notification_button, HomeText.notification_name())
	_set_name(_login_bonus_button, HomeText.login_bonus_name())
	_set_name(_gacha_button, HomeText.gacha_name())
	# スタミナ（押せる部品の名前・説明）は HomeStaminaTap.setup が付ける（H-U14）
	_set_name(_coin_label, HomeText.coin_name())
	_set_name(_diamond_label, HomeText.diamond_name())
	_set_name(_settings_button, HomeText.settings_name())


func _set_name(control: Control, text: String) -> void:
	control.accessibility_name = text
	control.tooltip_text = text


## スタミナのラベルだけ更新する。残り時間が無ければタイマーを止め、あれば（止まっていれば）再開する。
func refresh_stamina() -> void:
	var display := _get_stamina_display.handle(_summary.stamina_source)
	_stamina_value_label.text = HomeText.stamina_text(_summary, display)
	# ポップアップは見えているときだけ文を更新する（見えていないときはラベルを触らない）
	if _popup_host.is_open():
		if display.is_present:
			_show_popup_text(display)
		else:
			# 開いている間にスタミナの行が無くなった（空の文のまま残さない）。
			# 遷移中は OverlayHost が閉じない。シーンごと破棄されるので問題なし
			_popup_host.close()
	if display.seconds_to_next < 0:
		_timer.stop()
	elif _timer.is_stopped():
		_timer.start()


## スタミナのポップアップを開く専用（押下は 2 つの Button の pressed。開いている間は全面のレイヤーが先にタップを受けるので
## ここへは来ないが、念のため開いているなら何もしない）。スタミナの行が無いとき・遷移中（_is_leaving）は開かない。
## 開くたびに 5 秒から数え直す（OverlayHost が開くたびにタイマーを始める）。閉じるのは OverlayHost（タップ・5 秒の自動）。
func _on_stamina_pressed() -> void:
	if _popup_host.is_open() or _is_leaving:
		return
	var display := _get_stamina_display.handle(_summary.stamina_source)
	if not display.is_present:
		return
	# 置き直しは見えている状態の大きさで行うので、先に開く
	if _popup_host.open(&"stamina"):
		_show_popup_text(display)


## ポップアップの文を差し替えて、スタミナの箱の下に置き直す（文の長さで幅が変わるため毎回置き直す）。
func _show_popup_text(display: StaminaDisplay) -> void:
	_stamina_remain_label.text = HomeText.stamina_popup_text(display)
	_place_popup()


## ポップアップをスタミナの箱の左端に揃え、箱の下端から POPUP_GAP 下げて置く。画面の左右の余白からはみ出さないよう
## 右端を抑える。Home 直下（コンテナの外）に置くので、箱のグローバルの矩形からコードで決める。
func _place_popup() -> void:
	_popup.reset_size()
	var box_rect := _stamina_box.get_global_rect()
	var view_width := get_viewport_rect().size.x
	var right_limit := view_width - BASE_MARGIN_SIDE
	var x := minf(box_rect.position.x, right_limit - _popup.size.x)
	_popup.global_position = Vector2(maxf(x, 0.0), box_rect.end.y + POPUP_GAP)


## 「ログインボーナス」ボタン。FROM_HOME の画面へ遷移する（遷移は 1 回だけ。シーンの切り替えはフレームの後に行われ、
## その間に連打されても二重に切り替えない）。
func _on_login_bonus_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_login_bonus_from_home()


## 「ガチャ」ボタン。ガチャ画面へ遷移する（_on_login_bonus_pressed と同じ形。_is_leaving を共有するので連打しても 1 回）。
func _on_gacha_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_gacha()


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


## 「通知」ボタン。通知画面へ遷移する（_on_notice_pressed と同じ形。_is_leaving を共有する）。
func _on_notification_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_notification()


## 「設定」ボタン。設定画面へ遷移する（_on_notice_pressed と同じ形。_is_leaving を共有する）。
func _on_settings_pressed() -> void:
	if _is_leaving or _router == null:
		return
	_is_leaving = true
	_router.goto_settings()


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
