## HomePresenter（ホーム画面）の単体テスト（home_presenter_*_test.gd）の共通部品。
##
## シーン・ノードのパス、時計・マスター・プレイヤーの偽の準備、ホームの組み立て・スタミナのポップアップ操作の補助。
## （GdUnit4 の 1 ファイルの public メソッド数の上限に収めるため、テストを複数ファイルに分けて共有する）
## UseCase には本物を使い、Repository と時計だけ偽物にする（時計は固定）。
## 翻訳移行（client-localization client_design.md 6 節 PR10）: ここから先の presenter レベルのテストは、
## HomeText が返す文言を日本語のリテラルのまま比較する（既存の方針を維持。他 PR の *_presenter_test.gd と
## 同じ考え方）。ロケールはテスト間で共有されるエンジンの状態なので、before_test で ja に固定し、
## after_test で元に戻す（mailbox_presenter_suite.gd と同じ考え方）。
class_name HomePresenterSuite
extends GdUnitTestSuite

const HOME_SCENE := "res://contexts/player/presentation/home/home.tscn"
const T0 := 1_800_000_000
const LAST_AT := "2027-01-15 08:00:00"
const TOP := "Margin/Root/TopBar/Row/"
const LEVEL := TOP + "LevelLabel"
const STAMINA := TOP + "StaminaBox/StaminaValueArea/StaminaValueLabel"
const STAMINA_BOX := TOP + "StaminaBox"
const TAP := STAMINA_BOX + "/StaminaValueArea/StaminaTapButton"
const ICON_TAP := STAMINA_BOX + "/StaminaIconArea/StaminaIconTapButton"
const LAYER := "StaminaPopupLayer"
const POPUP := LAYER + "/StaminaPopup"
const REMAIN := POPUP + "/StaminaRemainLabel"
const COIN := TOP + "CoinBox/CoinValueLabel"
const DIAMOND := TOP + "DiamondBox/DiamondValueLabel"
const NAV := "Margin/Root/Middle/"
const MAIL_BUTTON := NAV + "RightNav/MailButton"
const LOGIN_BONUS_BUTTON := NAV + "RightNav/LoginBonusButton"
## ガチャボタン（gacha client_design.md 1-2。フッターの 4 番目。フッターは画面の下。絵は仮置き）
const FOOTER := "Margin/Root/Footer/"
const GACHA_BUTTON := FOOTER + "FooterGachaButton"
const NOTICE_BUTTON := NAV + "LeftNav/NoticeButton"
const NOTIFICATION_BUTTON := NAV + "LeftNav/NotificationButton"
## 設定ボタン（client-localization client_design.md 1-2。右の列・ログインボーナス/メールの下の 3 番目。
## 横幅に余裕が無い TopBar〔home-player-info のレイアウトテストが上限ぴったりの数値を検証している〕を
## 避け、縦の列に 5 個目として足す代替案〔client_design.md 8 節未解決点 5〕を採用した。実装で判明した点）
const SETTINGS_BUTTON := NAV + "RightNav/SettingsButton"

var _clock: FakeMstRepositories.FixedClock
var _levels: FakeMstRepositories.Level
var _config: FakeMstRepositories.Config
var _repository: LocalPlayerRepository
var _loaded := Signal()
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_clock = FakeMstRepositories.FixedClock.new()
	_clock.now = ServerDatetime.parse_to_unix(LAST_AT)
	_levels = FakeMstRepositories.Level.new()
	_levels.rows[1] = 50
	_config = FakeMstRepositories.Config.new()
	_config.put_int("stamina_recovery_interval_seconds", "300")
	_repository = LocalPlayerRepository.new()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _login(sys_player: Dictionary, lists: Dictionary, diamond: Dictionary = {}) -> void:
	var body := lists.duplicate()
	body["sys_player"] = sys_player
	body["trx_diamond"] = diamond
	_repository.replace(PlayerFixtures.state(body))


func _stamina(current: int) -> Dictionary:
	return {
		"trx_stamina_list":
		[
			{
				"type": "normal",
				"current_stamina": current,
				"last_recovery_at": LAST_AT,
				"recovery_rate_multiplier": "1.00",
			}
		]
	}


func _show_home(master_loaded: Signal = Signal()) -> HomePresenter:
	var screen: HomePresenter = load(HOME_SCENE).instantiate()
	screen.setup(
		GetHomeSummaryUseCase.new(_repository, _levels, _config),
		GetStaminaDisplayUseCase.new(_repository, _clock),
		master_loaded
	)
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


func _text(screen: Node, path: String) -> String:
	return (screen.get_node(path) as Label).text


## ポップアップを StaminaTapButton の押下で開き、その文を返す。
func _open_popup(screen: Node) -> String:
	(screen.get_node(TAP) as Button).pressed.emit()
	return _text(screen, REMAIN)


## OverlayHost（StaminaPopupLayer）が持つ自動で閉じるタイマー（5 秒・1 回きり）。
func _popup_timer(screen: Node) -> Timer:
	return (screen.get_node(LAYER) as Node).find_children("*", "Timer", false, false)[0] as Timer


func _popup_visible(screen: Node) -> bool:
	return (screen.get_node(LAYER) as Control).visible
