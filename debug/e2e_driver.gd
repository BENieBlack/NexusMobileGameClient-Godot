## e2e 確認用ドライバー（デバッグ専用のオートロード `E2EDriver`。最後に登録する）。
##
## 目的: 実サーバーに対して「タイトル → 認証 → login → 規約 → ログインボーナス → ホーム」の通しを、
##       人の操作なしで最後まで動かす（client_design.md 7 節）。動画撮影・通しの確認で使う。録画自体はしない。
## 通常起動への影響: 起動引数に `--e2e` 系が無ければ何もしない（_ready で処理を止める）。
## 製品ビルドへの混入防止（二重）:
##   1. `make release-project` が debug/ を除いた製品用の複製を作り、その project.godot から
##      この autoload の行も外す（元の project.godot は変えない）。
##   2. 万一この処理が製品ビルドに混ざっても、debug ビルドでなければ（OS.is_debug_build() が偽）
##      引数があっても無効にする（is_enabled）。
## 使い方: 引数は Godot の `--` の後ろに付ける（`--` の前でも読む）。
##   godot --path . -- --e2e-case=case1 --e2e-reset
##   godot --headless --path . -- --e2e-case=smoke --e2e-timeout=60
## 引数一覧（`--名前` か `--名前=値`）:
##   --e2e / --e2e=<名前> / --e2e-case=<名前>
##                          ドライバーを有効にする。名前は出力に出すだけのラベル（どれか 1 つが必要）
##   --e2e-reset            起動時にトークンと device_id を消す（新規ユーザーの再現。マスターは消さない）
##   --e2e-fail-login=<種別> login の応答を偽の失敗にする。503（メンテナンス）/ 409 / 429 / network /
##                          500（SERVER_ERROR）/ parse（PARSE。この 2 つは QA の通知ダイアログの確認用）
##   --e2e-fail-count=<回数> 上の失敗を返す回数（既定 1。超えたら本物のサーバーへ送る）
##   --e2e-corrupt-token    規約画面に入る前にアクセストークンを不正値にする（401 → refresh の確認）
##   --e2e-corrupt-refresh  上に加えてリフレッシュトークンも不正値にする（refresh 失敗 → タイトルへ戻る確認）
##   --e2e-no-retry         エラー表示（再試行ボタン）が出たら、押さずに内容を出力して終了する（コード 0）
##   --e2e-shot=<ディレクトリ> 画面ごとにビューポートを PNG に保存する（ヘッドレスでは保存できない）
##   --e2e-dwell=<秒>       画面の操作とエラー表示の再試行の前に止まる秒数（既定 0。録画で画面・エラー文を読めるようにする。
##                          エラーは表示されてから dwell 秒たつまで再試行を押さない。失敗が続いても毎回見える。
##                          429 は dwell と、再試行ボタンが有効になるまでの両方を待つ）
##   --e2e-view-terms       規約画面で、最初の規約の「確認する」を押して閲覧画面を開き、dwell 秒止まる →
##                          本文を数回スクロールして下を見せる → 「閉じる」を押す → 既存どおり同意ボタンへ（動画用）
##   --e2e-home-hold=<秒>   ホームで止まる秒数。HOME_QUIT_DELAY（2 秒）+ --e2e-dwell に加算する（置き換えない。既定 0。
##                          スタミナの回復を画面に出し続けて撮るため。--e2e-dwell は全画面に効くので別にする）
##   --e2e-stamina-popup[=auto|outside|toggle|repeat]
##                          ホームでスタミナをタップして回復タイマーのポップアップを開く（詳細は debug/e2e_stamina_popup.gd。
##                          不正なら `E2E_RESULT: FAIL bad-stamina-popup-arg …`）。--e2e-home-hold と併用できる
##   --e2e-clock-skew=<秒>  端末時計のずれ（AppContext.debug_clock().skew_seconds）。正なら端末が進んでいる
##                          （サーバー時刻のオフセット補正の確認）
##   --e2e-moon-date=<日付> 背景の月をその時刻の月にする（YYYY-MM-DD または YYYY-MM-DDTHH:MM。UTC・末尾に Z は付けない。
##                          時刻を省くと 12:00 UTC。MoonOverride.set_unix。client_design 5 節）
##   --e2e-moon-age=<日数>  背景の月の月齢を直接指定する（0 以上 29.53 未満の小数。--e2e-moon-date とは併用不可）
##   --e2e-moon-hemisphere=north|south
##                          背景の月の半球を指定する（指定しなければタイムゾーンからの判定）。
##                          月の引数が不正なら起動直後に `E2E_RESULT: FAIL bad-moon-arg <理由>`（コード 1）で止まる
##   --e2e-moon-hour=<時> 背景の月の傾きの計算に使う現地の太陽時を直接指定する（0 以上 24 未満の小数。
##                          指定しなければ時刻 + タイムゾーンの差。月の傾き F16。E2E: moon 行に tilt=<度> が出る）
##   --e2e-omit-platform    X-Platform を付けない状態にする（api_client().set_platform("")。99003 の表示の確認）
##   --e2e-frame-probe=<秒> ログインボーナス画面・ホーム・メールの一覧（一覧が出てから。--e2e-open-mailbox と併用）の
##                          表示から指定秒のあいだ、描画の指標（処理時間・ドロー呼び出し・
##                          オブジェクト数・ノード数）を毎フレーム集めて `E2E_PROBE:` の行に平均・最大を出す（FrameProbe。
##                          client_design.md 7 節）。記録中は画面の操作（クリック・終了）を待つ。ヘッドレスでは描画統計が
##                          取れないので、行に `render=unavailable(headless)` が付く。--write-movie とは併用しない
##   --e2e-probe-scroll=<px/秒> --e2e-frame-probe と併用。メールの一覧で、その速さで一覧を往復させながら測る（件数の多い一覧の重さ。M4）
##   --e2e-stall-sec=<秒>   同じ画面に居続けて進まないとみなす秒数（既定 30。0 以下で検出しない）。クリック回数の条件と両方
##                          満たしたら、すぐ `E2E_RESULT: FAIL stalled ...`（コード 1）で終わる（StallDetector）
##   --e2e-stall-clicks=<回> 上と合わせて見る、その画面でのクリック回数（既定 5）。dwell で止まっているだけ・再試行を
##                          数回押す確認では失敗にしない。失敗し続ける画面を長く見せる使い方（429・503 を --e2e-fail-count で
##                          約 20 回を超えて返す動画など）は FAIL になるので、--e2e-stall-sec=0 で検出を切る
##   --e2e-open-login-bonus ホームで「ログインボーナス」ボタンをクリックして FROM_HOME の画面を開く（ACTION_DELAY + dwell 待つ）。
##                          その画面で dwell 待ち、ボタンの無い位置（「タップして続ける」の枠）をクリックしてホームへ戻り、終了する
##   --e2e-receive=home|login 指定した入口の画面で、受け取りボタンが出ていれば dwell の後にボタンの中心をクリックする（無ければ
##                          「ボタン無し」を出す）。指定と違う入口では押さず、ボタンの無い位置をクリックして進む。値なしは無効。
##                          押した後は応答（`E2E: 受け取り応答 frame=… t=…`。再受け取りの押印のコマの基準。設計 11-1）を待ち、
##                          dwell 後にボタンの無い位置をクリックする。home は --e2e-open-login-bonus と併せて使う
##   --e2e-stale-receive    --e2e-receive が押す画面で、押す直前にドライバーが ReceiveVipLoginBonusUseCase を直接呼んで先に
##                          サーバー側を受け取り済みにする（業務エラー → 取り直しの再現。値なしのフラグ）
##   --e2e-fail-bonus=<種別> /login_bonus/* の応答を偽の失敗にする（種別は --e2e-fail-login と同じ:
##                          503 / 409 / 429 / network。回数は --e2e-fail-count。FROM_HOME の list の失敗の確認）
##   --e2e-open-settings    ホームの歯車アイコンを押して設定画面を開く（ACTION_DELAY + dwell 待つ。client-localization
##                          client_design.md 7-4）。設定画面では、現在の言語と反対のボタン（ja なら English、それ以外なら
##                          日本語）を dwell の後に押して ChangeLocaleUseCase → reload_current_scene() を発火させ、
##                          再構築後に dwell 待ってから TitleLabel の文言を `E2E: 設定画面の表示 title=…` で出力し
##                          （tr() の反映を動画と行の両方で確認できるようにする）、「戻る」を押してホームへ戻る
##   --e2e-timeout=<秒>     この秒数で打ち切る（既定 120。コード 1）
## 構成（このファイルは入口・画面の振り分け・共通の道具〔クリック・静止画・偽の失敗〕を持ち、機能ごとの操作は分けてある）:
##   引数の解釈 debug/e2e_args.gd（月は e2e_moon_args.gd、メール・お知らせ・通知は各 *_plan.gd）/
##   ログインボーナス debug/e2e_login_bonus_driver.gd（状態の整形は e2e_bonus_format.gd）/
##   規約の閲覧 debug/e2e_terms_driver.gd / 描画の指標 debug/e2e_probe_run.gd /
##   ホームの記録と結果の行 debug/e2e_home_record.gd / 偽の失敗 debug/e2e_fake_failure.gd /
##   各画面のドライバーが借りる操作の束 debug/e2e_screen_ops.gd（メール・お知らせ・通知・スタミナは各 *_driver.gd）。
## クリックの送り方: 実際のマウス操作に近づけ、移動 → 押下 → 数フレーム → 解放の順に送る（動画で押下の
##   見た目が出る）。座標はビューポート座標で指定し、ウィンドウ座標へ変換して送る（下の make_* と
##   to_window_position。画面より大きい解像度でウィンドウが縮むと、そのままでは別の場所を押すため）。
## 操作（画面ごと。シーンのパスで判定する）:
##   タイトル: 再試行ボタンが見えて押せるなら押す / 規約: 再試行 → 同意ボタンの順に押す
##   ログインボーナス（login 直後・ホームから）: ボタンの無い位置をクリック（--e2e-receive の指定があれば受け取りボタン）/
##   ホーム: 2 秒（+ dwell + home-hold）後にホームの値を出して終了（--e2e-open-login-bonus ならボタンを押して FROM_HOME へ、
##   --e2e-open-settings なら歯車アイコンを押して設定画面へ）/
##   設定画面（--e2e-open-settings）: 言語切替ボタンを押して reload_current_scene() の反映を確認してから「戻る」
##   メール画面（--e2e-open-mailbox ほか --e2e-mailbox-*・--e2e-fail-skip）の引数は
##   debug/e2e_mailbox_plan.gd の冒頭、操作の流れは debug/e2e_mailbox_driver.gd。
##   引数が不正なら起動直後に `E2E_RESULT: FAIL bad-mailbox-arg <理由>`（コード 1）で止まる。
##   ガチャ画面（--e2e-open-gacha ほか --e2e-gacha-*）は debug/e2e_gacha_plan.gd の冒頭と
##   debug/e2e_gacha_driver.gd。不正なら `E2E_RESULT: FAIL bad-gacha-arg <理由>`（コード 1）。
##   通知画面（--e2e-open-notification ほか --e2e-notification-*）は debug/e2e_notification_plan.gd の冒頭と
##   debug/e2e_notification_driver.gd。不正なら `E2E_RESULT: FAIL bad-notification-arg <理由>`（コード 1）。
##   お知らせ画面（--e2e-open-information ほか --e2e-information-*）は debug/e2e_information_plan.gd の冒頭と
##   debug/e2e_information_driver.gd。不正なら `E2E_RESULT: FAIL bad-information-arg <理由>`（コード 1）。
##   `--e2e-fail-count` は login・ログインボーナス・メール・お知らせで共有される（併用すると回数が混ざる。メールの失敗は単独で使う）
## 出力: `E2E: ...` の行に経過、最後に `E2E_RESULT: OK ...`（コード 0）、
##       `E2E_RESULT: FAIL stalled scene=… last_api_error=…`
##       （画面が進まない。コード 1。last_api_error は直近の API 失敗。無ければ none）か `E2E_RESULT: TIMEOUT ...`（コード 1）。
##       `E2E_RESULT: OK` の末尾に、ログインボーナス画面の最後の状態（bonus_login=… bonus_home=… receive=…。形は
##       E2eBonusFormat.format_bonus_state。マスの状態の並び・受け取りボタンの有無）を足す。
##       ホームへ最初に入ったフレームで `E2E_STARTUP: seconds=…`（評価後対応 CA1）を 1 回出す。seconds は _elapsed
##       （このドライバーの _process が動き始めてからの積算秒）で、OS のプロセス起動・エンジンの初期化・
##       プロジェクトの読み込みにかかる時間は含まない（_ready が呼ばれた後から数える）ため、実際の
##       「起動 → ホーム」の体感時間より短く出る近似値である旨に注意（docs/ASSETS.md に記録する際に明記する）。
##       トークン・秘密鍵・device_id は出さない。
extends Node

## 画面が出てから操作するまでの待ち（秒。録画で表示が見えるように）
const ACTION_DELAY := 1.5
## 画面のスクリーンショットを撮るまでの待ち（秒。レイアウトが落ち着いてから）
const SHOT_DELAY := 1.0
## ホームに入ってから終了するまでの秒数
const HOME_QUIT_DELAY := 2.0
## 押下してから解放するまでのフレーム数（Button が押下の見た目になり、動画に映る長さ）
const PRESS_HOLD_FRAMES := 4

const TITLE_RETRY_PATH := "CenterContainer/PanelContainer/VBoxContainer/RetryButton"
const TITLE_STATUS_PATH := "CenterContainer/PanelContainer/VBoxContainer/StatusLabel"
const AGREEMENT_RETRY_PATH := "VBoxContainer/RetryButton"
const AGREEMENT_AGREE_PATH := "VBoxContainer/AgreeAllButton"
const AGREEMENT_STATUS_PATH := "VBoxContainer/StatusLabel"

## ホームの設定ボタン（歯車アイコン）と、設定画面（settings.tscn）の部品のパス（--e2e-open-settings。client-localization
## client_design.md 1-1・1-2・2-3）
const HOME_SETTINGS_BUTTON_PATH := "Margin/Root/Middle/RightNav/SettingsButton"
const SETTINGS_TITLE_PATH := "Margin/Root/Header/HeaderRow/TitleLabel"
const SETTINGS_BACK_PATH := "Margin/Root/Header/HeaderRow/BackButton"
const SETTINGS_LANGUAGE_ROW := "Margin/Root/LanguageSection/LanguageColumn/LanguageRow/"
const SETTINGS_JAPANESE_PATH := SETTINGS_LANGUAGE_ROW + "JapaneseButton"
const SETTINGS_ENGLISH_PATH := SETTINGS_LANGUAGE_ROW + "EnglishButton"

const StallDetector := preload("res://debug/e2e_stall_detector.gd")

## 引数の辞書（キーは "e2e-reset" のように先頭の -- を除いた名前。値の無いものは true）
var _args: Dictionary = {}
var _fail_kind: String = ""
var _fail_remaining: int = 0
var _scene_path: String = ""
## 現在の画面に入ってからの秒数
var _scene_time: float = 0.0
var _elapsed: float = 0.0
var _timeout: float = 120.0
## 各画面で追加で止まる秒数（--e2e-dwell）
var _dwell: float = 0.0
## クリックの送信中（移動 → 押下 → 解放の途中）は次のクリックを始めない
var _is_clicking: bool = false
## このフレームの経過秒（エラー表示の経過時間の更新に使う）
var _error_delta: float = 0.0
## 再試行ボタン（エラー表示）が見えてからの秒数。見えていないときは -1（next_error_time で更新）
var _error_time: float = -1.0
var _quitting: bool = false
## 撮影済みの画面（キー: 画面のパス + 状態）。同じ状態は 1 回だけ撮る
var _shot_keys: Dictionary = {}
var _shot_count: int = 0
## トークンを不正値にしたか。1 回だけにする（毎回壊すと、タイトルへ戻って復旧しても再び壊して無限に戻る）
var _tokens_corrupted: bool = false
## ホームで止まる追加の秒数（--e2e-home-hold）
var _home_hold: float = 0.0
## ホームに入った最初の値（login_stamina・open_stamina の出力用）。入るまでは null
var _home: E2eHomeRecord = E2eHomeRecord.new()
## 偽の失敗（--e2e-fail-bonus）の種別と残り回数
var _bonus_fail_kind: String = ""
var _bonus_fail_remaining: int = 0
## メール画面の操作・偽の失敗（--e2e-open-mailbox ほか。引数が無くても作る。debug/e2e_mailbox_driver.gd）
var _mailbox: E2eMailboxDriver = null
## ガチャ画面の操作・偽の失敗（--e2e-open-gacha ほか。引数が無くても作る。debug/e2e_gacha_driver.gd）
var _gacha: E2eGachaDriver = null
## お知らせ画面の操作・既読の操作・偽の失敗（debug/e2e_information_driver.gd）
var _information: E2eInformationDriver = null
## 通知画面の操作・偽の失敗・受信の偽装（debug/e2e_notification_driver.gd）
var _notification: E2eNotificationDriver = null
## スタミナのポップアップの操作（--e2e-stamina-popup。引数が無ければ null）
var _stamina_popup: E2eStaminaPopup = null
## ログインボーナス画面・ホームのボタンの操作（--e2e-open-login-bonus・--e2e-receive ほか。debug/e2e_login_bonus_driver.gd）
var _bonus: E2eLoginBonusDriver = null
## 規約の閲覧の操作（--e2e-view-terms。debug/e2e_terms_driver.gd）
var _terms: E2eTermsDriver = null
## 描画の指標の記録の進行（--e2e-frame-probe。debug/e2e_probe_run.gd）
var _probe_run: E2eProbeRun = null
## 「画面が進まない」の検出（_ready で引数から作る）。同じ画面で押し続けても遷移しないと FAIL にする
var _stall: RefCounted = StallDetector.new()
## ホームの歯車アイコンを押して設定画面を開いたか（--e2e-open-settings は 1 回だけ）
var _settings_opened: bool = false
## 設定画面で言語切替のボタンを押したか（reload_current_scene() の前後で 1 回だけ切り替える）
var _settings_switched: bool = false
## 起動時間（E2E_STARTUP）を出したか（ホームへの最初の進入で 1 回だけ。評価後対応 CA1）
var _startup_logged: bool = false


func _ready() -> void:
	_args = E2eArgs.parse()
	if not E2eArgs.is_enabled(_args, OS.is_debug_build()):
		# 通常起動、または debug ビルドでない（製品ビルド）: 何もしない（_process も止める）
		set_process(false)
		return

	print("E2E: ドライバー有効 case=", _args.get("e2e-case", _args.get("e2e", "")), " args=", _args)
	_timeout = float(_args.get("e2e-timeout", 120))
	_dwell = float(_args.get("e2e-dwell", 0))
	_home_hold = E2eArgs.home_hold_seconds(_args)
	_stall = StallDetector.from_args(_args)

	# --- 0. 端末時計のずれ・X-Platform の省略（ホームの確認用） ---
	if _args.has("e2e-clock-skew"):
		AppContext.debug_clock().skew_seconds = E2eArgs.clock_skew_seconds(_args)
		print("E2E: 端末時計のずれ ", AppContext.debug_clock().skew_seconds, " 秒")
	var moon_error := E2eMoonArgs.apply(_args)
	if moon_error != "":
		# 月の引数が不正: 録画で黙って別の月が出ないよう、画面を出す前に止める
		print("E2E_RESULT: FAIL bad-moon-arg ", moon_error)
		_quit(1)
		return
	# 画面ごとのドライバーが共有するクリックの送り方と、クリック送信中かの問い合わせ
	var click := func(p: Vector2) -> void: _click_at(p, false)
	var clicking := func() -> bool: return _is_clicking
	var ops := E2eScreenOps.new(
		_click_at, _click_if_ready, clicking, _maybe_shot, func() -> void: _scene_time = 0.0
	)
	_bonus = E2eLoginBonusDriver.new(_args, _dwell, ops)
	_terms = E2eTermsDriver.new(_args, _dwell, ops)
	_probe_run = E2eProbeRun.new(func() -> void: _scene_time = 0.0)
	_mailbox = E2eMailboxDriver.new(E2eMailboxPlan.parse(_args), _dwell, click, clicking)
	_gacha = E2eGachaDriver.new(E2eGachaPlan.parse(_args), _dwell, click, clicking)
	_information = E2eInformationDriver.new(
		E2eInformationPlan.parse(_args), _dwell, click, clicking
	)
	_notification = E2eNotificationDriver.new(
		E2eNotificationPlan.parse(_args), _dwell, click, clicking
	)
	# メール・お知らせ・通知の引数が不正: 録画で黙って別の操作にならないよう、画面を出す前に止める
	for entry: Array in [
		[_mailbox, "bad-mailbox-arg"],
		[_gacha, "bad-gacha-arg"],
		[_information, "bad-information-arg"],
		[_notification, "bad-notification-arg"]
	]:
		if entry[0].plan_error() != "":
			print("E2E_RESULT: FAIL ", entry[1], " ", entry[0].plan_error())
			_quit(1)
			return
	_stamina_popup = E2eStaminaPopup.create(_args, _dwell, click, clicking)
	if _stamina_popup != null and _stamina_popup.plan_error() != "":
		print("E2E_RESULT: FAIL bad-stamina-popup-arg ", _stamina_popup.plan_error())
		_quit(1)
		return
	_information.reset_read_if_needed()
	if _information.has_mark_all_read():
		get_tree().node_added.connect(_information.on_node_added)
	if (
		_mailbox.has_fault()
		or _information.has_fault()
		or _notification.has_fault()
		or _gacha.has_fault()
	):
		AppContext.api_client().debug_override = _override_request
	if _args.has("e2e-omit-platform"):
		AppContext.api_client().set_platform("")
		print("E2E: X-Platform を付けません")

	# --- 1. 保存の消去（新規ユーザーの再現） ---
	# AppContext は 2 番目のオートロードで、もう組み立て済み。トークンと device_id は保存の窓口から消す
	if _args.has("e2e-reset"):
		var tokens := AppContext.debug_auth_token_repository()
		tokens.save_tokens("", "")
		tokens.reset_device_id()
		print("E2E: トークンと device_id を消しました")

	# --- 2. login・ログインボーナス API の偽の失敗（どちらも同じ差し替えの口を使う） ---
	if _args.has("e2e-fail-login"):
		_fail_kind = str(_args["e2e-fail-login"])
		_fail_remaining = int(_args.get("e2e-fail-count", 1))
		AppContext.api_client().debug_override = _override_request
	if _args.has("e2e-fail-bonus"):
		_bonus_fail_kind = str(_args["e2e-fail-bonus"])
		_bonus_fail_remaining = int(_args.get("e2e-fail-count", 1))
		AppContext.api_client().debug_override = _override_request

	# --- 3. トークンを不正値にする（規約画面がツリーに入る瞬間に差し替える） ---
	if _args.has("e2e-corrupt-token") or _args.has("e2e-corrupt-refresh"):
		get_tree().node_added.connect(_on_node_added)


func _process(delta: float) -> void:
	if _quitting:
		return
	_elapsed += delta
	if _elapsed > _timeout:
		print("E2E_RESULT: TIMEOUT scene=", _scene_path)
		_quit(1)
		return

	var scene := get_tree().current_scene
	if scene == null:
		return
	if scene.scene_file_path != _scene_path:
		_scene_path = scene.scene_file_path
		_scene_time = 0.0
		# frame・t は押印のコマを抜く基準時刻（設計 11-1）。t は録画（Movie Maker は 30fps 固定の delta）の
		# 動画の先頭からの秒と一致する（_elapsed は delta の積算）。ログインボーナス画面の行の t に 0.2・0.5・1.1 秒を
		# 足して ffmpeg -ss を決める（押印前・押印中・着地後）
		print(
			"E2E: 画面 ", _scene_path, " frame=", Engine.get_frames_drawn(), " t=", "%.3f" % _elapsed
		)
		_print_moon_line()
	_scene_time += delta
	_error_delta = delta

	# --- 描画の指標の記録（--e2e-frame-probe）。記録中は画面の操作を止める（記録の窓の途中で画面が変わらないように） ---
	if not _probe_run.run(_args, _scene_path, delta, scene):
		return

	# --- 画面が進まない検出。同じ画面で秒数・クリック回数が閾値に達したら、原因を添えてすぐ失敗にする ---
	var api_client: ApiClient = AppContext.api_client()
	_stall.observe(_scene_path, delta, api_client.error_serial)
	if _stall.is_stalled():
		var error_screen := _screen_error(scene)
		print(_stall.fail_line(api_client.last_error, error_screen[0], error_screen[1]))
		_quit(1)
		return

	match _scene_path:
		SceneRouter.TITLE_SCENE:
			_drive_title(scene)
		SceneRouter.AGREEMENT_SCENE:
			_drive_agreement(scene)
		SceneRouter.LOGIN_BONUS_SCENE:
			_bonus.drive(scene, "login", _scene_time, _error_delta, _elapsed)
		SceneRouter.LOGIN_BONUS_FROM_HOME_SCENE:
			_bonus.drive(scene, "home", _scene_time, _error_delta, _elapsed)
		SceneRouter.HOME_SCENE:
			_drive_home(scene)
		SceneRouter.MAILBOX_SCENE:
			_drive_mailbox(scene)
		SceneRouter.GACHA_SCENE:
			_drive_gacha(scene)
		SceneRouter.INFORMATION_SCENE:
			_drive_information(scene)
		SceneRouter.NOTIFICATION_SCENE:
			_drive_notification(scene)
		SceneRouter.SETTINGS_SCENE:
			_drive_settings(scene)


# --- ホーム・各画面の操作 ---


## ホーム: 写真を撮り、--e2e-open-login-bonus なら「ログインボーナス」ボタンを押して FROM_HOME へ進む（1 回だけ）。
## それ以外（または FROM_HOME から戻った後）は、従来どおり一定時間後にホームの値を出して終了する。
func _drive_home(scene: Node) -> void:
	if not _startup_logged:
		# 起動（このドライバーの _process が動き始めてから）→ ホーム画面へ最初に入るまでの秒数（評価後対応 CA1）
		_startup_logged = true
		print("E2E_STARTUP: seconds=%.3f" % _elapsed)
	_home.record_open()
	_maybe_shot("home_after_bonus" if _bonus.has_opened() else "home", SHOT_DELAY, "home")
	# 各画面のドライバーが、ホームから自分の画面を開く（開く指定があるものが先に動く。1 回で 1 つだけ）
	_notification.drive_home(_scene_time)
	for driver: Object in [_mailbox, _gacha, _information, _notification]:
		if driver.open_pending():
			if driver.open_from_home(scene, _scene_time):
				_scene_time = 0.0
			return
	if _bonus.open_from_home(scene, _scene_time):
		return
	if _open_settings_from_home(scene):
		return
	var quit_time := HOME_QUIT_DELAY + _dwell + _home_hold
	if _stamina_popup != null:
		_stamina_popup.drive(scene, _scene_time, quit_time, ACTION_DELAY + _dwell)
		if _stamina_popup.is_open():
			_maybe_shot(
				"stamina_popup_open", ACTION_DELAY + _dwell + SHOT_DELAY, "home_stamina_popup"
			)
		if not _stamina_popup.is_finished(_scene_time, quit_time):
			return
	if _scene_time > quit_time:
		print(
			(
				_home.result_line()
				+ _bonus.result_suffix()
				+ _mailbox.result_suffix()
				+ _gacha.result_suffix()
				+ _information.result_suffix(scene)
				+ _notification.result_suffix(scene)
				+ E2eStaminaPopup.suffix_of(_stamina_popup)
			)
		)
		_quit(0)


## メール画面: 静止画（状態ごと）を撮り、操作の流れ（E2eMailboxDriver）を進める。全部済んだら結果を出して終了する。
## 戻る（--e2e-mailbox-back）があれば、ホームへ戻ったあとの終了は _drive_home。
func _drive_mailbox(scene: Node) -> void:
	var shot := _mailbox.shot_info(scene)
	if not shot.is_empty():
		_maybe_shot(shot[1], SHOT_DELAY, shot[0])
	if _mailbox.drive(scene, _error_delta):
		print(_home.result_line() + _mailbox.result_suffix())
		_quit(0)


## ガチャ画面: 静止画（状態ごと）を撮り、操作の流れ（E2eGachaDriver）を進める。操作が済んだら「戻る」でホームへ戻り、
## 終了は _drive_home（最後の draw の結果を添える）。
func _drive_gacha(scene: Node) -> void:
	var shot := _gacha.shot_info(scene)
	if not shot.is_empty():
		_maybe_shot(shot[1], SHOT_DELAY, shot[0])
	_gacha.drive(scene, _error_delta)


## お知らせ画面: 静止画（状態ごと）を撮り、操作の流れ（E2eInformationDriver）を進める。全部済んだら結果を出して終了する。
## 戻る（--e2e-information-back）があれば、ホームへ戻ったあとの終了は _drive_home（info_badge を添える）。
func _drive_information(scene: Node) -> void:
	var shot := _information.shot_info(scene)
	if not shot.is_empty():
		_maybe_shot(shot[1], SHOT_DELAY, shot[0])
	if _information.drive(scene, _error_delta):
		print(_home.result_line())
		_quit(0)


## 通知画面: 静止画（状態ごと）を撮り、操作の流れ（E2eNotificationDriver）を進める。全部済んだら結果を出して終了する。
## notif_badge は付けない（ホームの点なので、ホームで終わるときだけ _drive_home が添える）。
## 戻る（--e2e-notification-back）があれば、ホームへ戻ったあとの終了は _drive_home。
func _drive_notification(scene: Node) -> void:
	var shot := _notification.shot_info(scene)
	if not shot.is_empty():
		_maybe_shot(shot[1], SHOT_DELAY, shot[0])
	if _notification.drive(scene, _error_delta):
		print(_home.result_line())
		_quit(0)


## ホームの歯車アイコンを押して設定画面を開く（--e2e-open-settings。1 回だけ。client-localization client_design.md 1-2）。
## 戻り値: このフレームの操作を済ませた（ホームの呼び出し側は以降の処理をしない）なら true。
func _open_settings_from_home(scene: Node) -> bool:
	if not _args.has("e2e-open-settings") or _settings_opened:
		return false
	var button := scene.get_node_or_null(HOME_SETTINGS_BUTTON_PATH) as Button
	if button == null:
		# ボタンが無い（開けない）。そのまま終了へ進む
		print("E2E: ホームに設定のボタンがありません")
		_settings_opened = true
		return true
	if _scene_time < ACTION_DELAY + _dwell or _is_clicking:
		return true
	_settings_opened = true
	_scene_time = 0.0
	_click_at(button.get_global_rect().get_center())
	return true


## 設定画面（settings.tscn）: 現在の言語と反対のボタン（ja なら English、それ以外なら日本語）を
## dwell の後に押して ChangeLocaleUseCase → reload_current_scene()（settings_presenter.gd 1-1 節）を
## 発火させ、作り直し後に dwell 待ってから TitleLabel の文言を出力し（tr() の反映を動画と行の両方で
## 確認できるようにする）、「戻る」を押してホームへ戻る（--e2e-open-settings。client-localization
## client_design.md 7-4）。reload_current_scene() は scene_file_path を変えないため、_process の
## 自動リセットには頼らず、押した直後にここで画面の時間を 0 に戻す。
func _drive_settings(scene: Node) -> void:
	var back := scene.get_node_or_null(SETTINGS_BACK_PATH) as Button
	var title := scene.get_node_or_null(SETTINGS_TITLE_PATH) as Label
	var japanese := scene.get_node_or_null(SETTINGS_JAPANESE_PATH) as Button
	var english := scene.get_node_or_null(SETTINGS_ENGLISH_PATH) as Button
	_maybe_shot(
		"settings_after" if _settings_switched else "settings_before", SHOT_DELAY, "settings"
	)
	if not _settings_switched:
		var target := english if TranslationServer.get_locale().begins_with("ja") else japanese
		if target == null or _scene_time < ACTION_DELAY + _dwell or _is_clicking:
			return
		_settings_switched = true
		_scene_time = 0.0
		print("E2E: 設定画面で言語を切り替えます target=", target.text)
		_click_at(target.get_global_rect().get_center())
		return
	if title != null and _scene_time > SHOT_DELAY:
		print("E2E: 設定画面の表示 title=", title.text)
	if back != null and _scene_time > ACTION_DELAY + _dwell and not _is_clicking:
		_scene_time = 0.0
		_click_at(back.get_global_rect().get_center())


## 背景の月がある画面が出たとき、UseCase が計算した直近の月の値を 1 行出す（録画の期待値の照合用）。
## 画面のノードは探さず、MoonOverride.last_view（デバッグ観測用）を読む。月の無い画面（規約）では出さない。
func _print_moon_line() -> void:
	var view := AppContext.debug_moon_override().last_view
	if view != null and E2eMoonArgs.MOON_SCENES.has(_scene_path):
		print(E2eMoonArgs.format_line(view))


# --- 画面ごとの操作 ---


func _drive_title(scene: Node) -> void:
	var retry := scene.get_node_or_null(TITLE_RETRY_PATH) as Button
	var status := scene.get_node_or_null(TITLE_STATUS_PATH) as Label
	if retry != null and retry.visible:
		# エラー表示中。内容を撮ってから、押す（--e2e-no-retry なら内容を出して終了）
		_maybe_shot("title_error_" + str(status.text.hash()))
		if _args.has("e2e-no-retry") and _scene_time > SHOT_DELAY + 0.5:
			print("E2E_RESULT: ERROR_SCREEN title: ", status.text.replace("\n", " / "))
			_quit(0)
			return
	elif status != null:
		_maybe_shot("title")
	_error_time = next_error_time(_error_time, retry != null and retry.visible, _error_delta)
	_click_retry_if_ready(retry)


func _drive_agreement(scene: Node) -> void:
	var retry := scene.get_node_or_null(AGREEMENT_RETRY_PATH) as Button
	var agree := scene.get_node_or_null(AGREEMENT_AGREE_PATH) as Button
	var status := scene.get_node_or_null(AGREEMENT_STATUS_PATH) as Label
	if retry != null and retry.visible:
		_maybe_shot("agreement_error_" + str(status.text.hash()))
		if _args.has("e2e-no-retry") and _scene_time > SHOT_DELAY + 0.5:
			print("E2E_RESULT: ERROR_SCREEN agreement: ", status.text.replace("\n", " / "))
			_quit(0)
			return
	elif agree != null and agree.visible:
		_maybe_shot("agreement")
	# 再試行が出ていればそれを、無ければ（規約の閲覧の操作 → ）同意ボタンを押す
	_error_time = next_error_time(_error_time, retry != null and retry.visible, _error_delta)
	if retry != null and retry.visible:
		_click_retry_if_ready(retry)
	elif not _terms.drive(scene, agree, _error_delta):
		_click_if_ready(agree)


## 再試行ボタンを押す。通常の条件（_click_if_ready）に加えて、エラーが表示されてから dwell 秒
## たっていること（動画でエラー文が読める。dwell 0 なら従来どおり即）。押したら計り直す
## （次の失敗の表示も dwell 秒見せるため）。429 のボタン無効中は押せないので、その間も表示される。
func _click_retry_if_ready(retry: Button) -> void:
	if retry == null or _error_time < _dwell:
		return
	var before := _scene_time
	_click_if_ready(retry)
	if _scene_time < before:
		# _click_if_ready が押した（_scene_time を 0 に戻した）
		_error_time = -1.0


## ボタンが見えていて押せるとき、画面に出てから ACTION_DELAY 秒後に中心をクリックする。
## counts_as_progress は _click_at へ渡す（進まない検出に数えるか）。
func _click_if_ready(button: Button, counts_as_progress: bool = true) -> void:
	if button == null or not button.is_visible_in_tree() or button.disabled:
		return
	if _scene_time < ACTION_DELAY + _dwell or _is_clicking:
		return
	_scene_time = 0.0
	_click_at(button.get_global_rect().get_center(), counts_as_progress)


## 画面のエラー表示（タイトル・規約）を [再試行ボタンが見えているか, StatusLabel の文] で返す。
## 対象外の画面は [false, ""]。進まない失敗の行に添えて、API エラーと画面の表示を突き合わせられるようにする。
func _screen_error(scene: Node) -> Array:
	var retry_path := ""
	var status_path := ""
	match _scene_path:
		SceneRouter.TITLE_SCENE:
			retry_path = TITLE_RETRY_PATH
			status_path = TITLE_STATUS_PATH
		SceneRouter.AGREEMENT_SCENE:
			retry_path = AGREEMENT_RETRY_PATH
			status_path = AGREEMENT_STATUS_PATH
		SceneRouter.LOGIN_BONUS_FROM_HOME_SCENE:
			# ホームから開いた画面の list の失敗（エラー文＋再試行）
			retry_path = E2eLoginBonusDriver.BONUS_RETRY_PATH
			status_path = E2eLoginBonusDriver.BONUS_STATUS_PATH
		_:
			return [false, ""]
	var retry := scene.get_node_or_null(retry_path) as Button
	var status := scene.get_node_or_null(status_path) as Label
	if retry == null or status == null:
		return [false, ""]
	return [retry.visible, status.text]


## ビューポート座標の位置を左クリックする（移動 → 押下 → PRESS_HOLD_FRAMES フレーム → 解放）。
## 移動を先に送るのは、Control がホバー（マウスの下にある状態）になってから押されるようにするため。
## 押下と解放を同じフレームに送ると、押下の見た目が出ず、環境によって Button が反応しないことがある。
## counts_as_progress は、画面を進めるためのクリックか（進まない検出の回数に数える。規約の閲覧の開閉は数えない）。
func _click_at(viewport_position: Vector2, counts_as_progress: bool = true) -> void:
	_is_clicking = true
	if counts_as_progress:
		_stall.record_click()
	var window_position := to_window_position(
		viewport_position, get_viewport().get_final_transform()
	)
	print("E2E: クリック ", viewport_position)
	Input.parse_input_event(make_motion(window_position))
	await get_tree().process_frame
	Input.parse_input_event(make_button(window_position, true))
	for i in range(PRESS_HOLD_FRAMES):
		await get_tree().process_frame
	Input.parse_input_event(make_button(window_position, false))
	_is_clicking = false


## エラー表示（再試行ボタンが見えている状態）の経過秒を 1 フレーム進める。
## 見えていなければ -1（エラーなし）、見え始めたフレームは 0、見え続けていれば delta だけ増やす。
static func next_error_time(current: float, is_error_visible: bool, delta: float) -> float:
	if not is_error_visible:
		return -1.0
	if current < 0.0:
		return 0.0
	return current + delta


## ビューポート座標をウィンドウ座標へ変換する。Input.parse_input_event の位置はウィンドウ座標として扱われ、
## stretch（canvas_items）の逆変換がかかる。ウィンドウが画面に収まらず縮む（例: 1080x1920 が 1832 の高さ
## になる）と、ビューポート座標のまま送ると別の場所（画面の外を含む）を押してしまう。
static func to_window_position(viewport_position: Vector2, final_transform: Transform2D) -> Vector2:
	return final_transform * viewport_position


## マウスの移動イベント（ボタンは押していない）。
static func make_motion(window_position: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = window_position
	event.global_position = window_position
	event.button_mask = 0
	return event


## 左ボタンの押下・解放イベント。押下中は button_mask に左ボタンが立ち、解放では 0 になる（実機と同じ）。
static func make_button(window_position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = window_position
	event.global_position = window_position
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	return event


# --- 偽の失敗・トークンの差し替え ---


## ApiClient.debug_override から呼ばれる。login（--e2e-fail-login）と /login_bonus/*（--e2e-fail-bonus）だけ、
## 指定の回数まで偽の失敗を返す（他は null = 本物を送る）。
func _override_request(_method: String, endpoint: String) -> Variant:
	# 通知・お知らせ・メールの偽の失敗（endpoint が違えば空文字。順は従来どおり）
	for driver: Object in [_notification, _information, _mailbox, _gacha]:
		var kind: String = driver.fault_kind(endpoint)
		if kind != "":
			print("E2E: ", endpoint, " を偽の失敗にします kind=", kind)
			return E2eFakeFailure.make(kind)
	if endpoint == "/auth/login" and _fail_remaining > 0:
		_fail_remaining -= 1
		print("E2E: login を偽の失敗にします kind=", _fail_kind, " 残り=", _fail_remaining)
		return E2eFakeFailure.make(_fail_kind)
	if endpoint.begins_with("/login_bonus/") and _bonus_fail_remaining > 0:
		_bonus_fail_remaining -= 1
		print(
			"E2E: ", endpoint, " を偽の失敗にします kind=", _bonus_fail_kind, " 残り=", _bonus_fail_remaining
		)
		return E2eFakeFailure.make(_bonus_fail_kind)
	return null


## 規約画面がツリーに入った直後（_ready の前）に、トークンを不正値へ差し替える。
func _on_node_added(node: Node) -> void:
	if _tokens_corrupted or node.scene_file_path != SceneRouter.AGREEMENT_SCENE:
		return
	_tokens_corrupted = true
	var tokens := AppContext.debug_auth_token_repository()
	var refresh := tokens.refresh_token()
	if _args.has("e2e-corrupt-refresh"):
		# サーバーが受け付けない 64 桁（refresh の形式）の不正値
		refresh = "x".repeat(64)
	print("E2E: トークンを不正値にします（refresh も: ", _args.has("e2e-corrupt-refresh"), "）")
	tokens.save_tokens("invalid.access.token", refresh)


# --- スクリーンショット ---


## --e2e-shot が指定されていて、画面が落ち着いたら 1 回だけ保存する。
## 同じ状態（key）は 1 回だけ。ヘッドレス（描画なし）では画像が取れないので何もしない。
## file_name を渡すとファイル名に使う（既定は key の最初の「_」までの部分。title_error_<hash> のハッシュを落とすため）。
func _maybe_shot(key: String, delay: float = SHOT_DELAY, file_name: String = "") -> void:
	if not _args.has("e2e-shot") or _scene_time < delay:
		return
	var shot_key := _scene_path + "#" + key
	if _shot_keys.has(shot_key):
		return
	_shot_keys[shot_key] = true
	var texture := get_viewport().get_texture()
	if texture == null:
		return
	var directory := str(_args["e2e-shot"])
	DirAccess.make_dir_recursive_absolute(directory)
	_shot_count += 1
	var name_part := file_name if file_name != "" else key.get_slice("_", 0)
	var path := "%s/%02d_%s.png" % [directory, _shot_count, name_part]
	var error := texture.get_image().save_png(path)
	print("E2E: スクリーンショット ", path, " (", error, ")")


func _quit(code: int) -> void:
	_quitting = true
	get_tree().quit(code)
