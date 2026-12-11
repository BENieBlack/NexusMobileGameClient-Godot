# 実装履歴

## 2026-09-02

### 認証フローの修正・改善

**問題**: クライアントとサーバのレスポンスキーが不一致
- `auth_service.gd` が `data.dtoToken`・`data.sysPlayer` を期待していたが、サーバは `token`・`sys_player` を返していた

**修正内容**:

1. **`auth_service.gd`**: レスポンスキー修正 (`dtoToken` → `token`, `sysPlayer` → `sys_player`)
   - シグナル `auth_completed` に `refresh_token` 引数を追加

2. **`api_client.gd`**: 以下を追加
   - HTTP 299 ビジネスエラー対応（`business_error` シグナル）
   - アクセストークン自動リフレッシュ（HTTP 401 時に `POST /auth/refresh_token` を呼び再送）

3. **`user_data_manager.gd`**: 以下を追加
   - `refresh_token` フィールドの保存・復元
   - `update_tokens()` メソッド（リフレッシュ後のトークン更新用）
   - `set_login_data()` メソッド（ログインAPI後のゲームデータ保存用）
   - `trx_unit_list`, `trx_item_list`, `trx_wallet_list`, `login_bonus_list` フィールド

4. **`title.gd`**: 認証完了後に `POST /auth/login` を呼び出し、ゲームデータを取得してからログインボーナス画面へ遷移

5. **`login_bonus.gd`**: `UserDataManager.login_bonus_list` のデータを実際に表示（ダイヤ・ゴールド・ユニット等のリソースタイプに対応）

6. **`.claude/` ディレクトリ**: プロジェクトドキュメントを整備
   - `README.md`, `architecture.md`, `coding-standards.md`, `api.md`, `language.md`
   - `.opencode` を `.claude` へのシンボリックリンクとして設定

## 2026-11-12

### タイトル〜ホームの新構成への移行完了（S5 第 3 段）

設計: `docs/design/title-to-home/client_design.md`。サーバー設計（正）に合わせ、旧構成（`scenes/` と `scripts/`）を新構成（クリーンアーキテクチャ + 軽量 DDD。`architecture.md`）へ置き換えた。旧構成は削除済み。

1. **画面（presentation）**: 各画面を `contexts/<名前>/presentation/<画面>/` の `*.tscn` + `*_presenter.gd` に移した。presenter は UseCase だけを呼ぶ。
   - タイトル（`TitlePresenter`）: マスター確認 → 認証 → login を段階で直列に進め、失敗した段階から「再試行」。login が成功するまで先へ進まない（旧実装の「login 失敗でもホームへ進む」を廃止）。冪等キーは presenter が保持（`IdempotencyKey.can_reuse` で再利用か作り直しかを決める）
   - 規約（`AgreementPresenter`）: 未同意が無ければ画面を見せずにスキップ。取得失敗はスキップせずエラー + 再試行。同意は規約ごとの冪等キーで 1 件ずつ送り、失敗した規約から再試行
   - ログインボーナス: 通信せず `GetLoginBonusesUseCase` の一覧を表示（`grade` は metadata にあるときだけ）。ホーム: `GetPlayerIdUseCase`
   - エラー文言は `core/presentation/error_messages.gd`、表示は `error_view.gd` に共通化（429 は `retry_after` の間、再試行ボタンを無効にする）
2. **オートロードの整理**: `EventBus` → `AppContext` → `SceneRouter` → `Toast`（+ 開発専用の `E2EDriver`）。旧 `UserDataManager` / `SceneManager` / `AuthService` / `MasterDataManager` / `ToastManager` を廃止。`Toast` は Reverb 接続の認証情報を `connect_to_reverb(user_id, access_token)` で受け取る形に変えた（挙動は旧と同じ。ギルドの自動購読は新構成へ移るまで行わない）
3. **旧構成の削除**: `scenes/`・`scripts/`（managers / services / models / repositories / tests）を削除。`api_test` は `debug/api_test/`（`AppContext` の `ApiClient` を使う形に書き換え）
4. **改名**: `master_data/` の `Master*`（`MasterUnit` など）を `Mst*` に、規約の `PendingAgreement` を `SysAgreement` に
5. **e2e ドライバー**: `debug/e2e_driver.gd`（`--e2e-case` / `--e2e-reset` / `--e2e-fail-login` / `--e2e-corrupt-token` など）。通しの確認に使う
6. **ドキュメント**: README・architecture（移行完了）・api・MASTER_DATA.md を新構成に合わせて更新

実サーバー（`http://localhost:8090`）に対し、e2e ドライバーでタイトル → 認証 → login → 規約（未同意なしでスキップ）→ ログインボーナス → ホームの通しが最後まで動くことを確認した。

## home-player-info 第 1 段: 基盤（2026-11）

設計: `docs/design/home-player-info/client_design.md`（2・3-3・5・6・7 節）。ホーム画面・スタミナ/ダイヤの計算は第 2 段。

- `X-Platform`: `ApiConfig.platform()`（環境変数 → `[nexus] platform` → OS の既定）を `ApiClient._build_headers()` の 1 か所で全 `request()` に付与。`download()` と Toast には付けない。`set_platform("")` で欠落を再現（e2e）
- 時刻: login 応答の `Date`（`HttpDate`）からサーバー時刻とのオフセットを作り `PlayerState` に保持。`Clock` / `SystemClock`（`skew_seconds`）、`ServerDatetime`（`Y-m-d H:i:s` の読み取り。失敗は -1）
- login 応答: `trx_diamond`（単数）を取り込み、旧 `trx_diamond_list` は読まない。`TRX_LIST_KEYS` は 5 種。`is_delete` は `PlayerState.is_row_deleted()`（真偽値・0/1）
- master_data: `mst_player_level` / `mst_config` の読み取りモデルと Repository（同梱せず、`REQUIRED_TABLES` も変えない）

## home-player-info 第 2 段: ホーム画面（2026-11）

設計: `docs/design/home-player-info/client_design.md`（1・2・3・4・8-2 節）。

- domain（`player/domain/`）: `StaminaRecovery`（整数計算の回復表示。起点は不変で二重加算なし）・`DiamondTotal`・`CoinAmount`（`services/` の純粋関数。architecture.md に例外を追記）、`StaminaSource` / `StaminaDisplay` / `HomeSummary` / `PlayerResourceIds`、`GetHomeSummaryUseCase`（開いたときとマスター更新時）・`GetStaminaDisplayUseCase`（tick ごと。now = 端末時計 + サーバー時刻のオフセット）
- presentation: `home.tscn` を縦並び（プレイヤー・スタミナ・通貨・導線）に作り直し。`HomePresenter` は UseCase を呼ぶだけ。1 秒の `StaminaTimer`（残り時間が無いとき止める）、復帰通知で再計算、`HomeText`（文言・桁区切り・時間）、`SafeAreaMargins`（セーフエリアの物理ピクセル → ビューポート座標）
- e2e: `--e2e-home-hold` / `--e2e-clock-skew` / `--e2e-omit-platform`、`E2E_RESULT` にホームの値

## free-diamond-item（2026-11）

設計: `docs/design/free-diamond-item/client_design.md`（1〜7 節）。

- `DiamondTotal`: 暫定項 `trx_diamond.free_amount` を削除（有償 `paid_amount` + `trx_item_list` の `free_diamond` だけ。キーが来ても足さない）
- ログインボーナス: `LoginBonus.is_free_diamond()`、`GetLoginBonusDisplaysUseCase`（`LoginBonusDisplay` = 受取 + `mst_item` の名前）、`LoginBonusPresenter` は名前を優先し、引けなければ `free_diamond` は「無償ダイヤ」・他の item は「アイテム (ID:…)」。`diamond` の分岐は削除
- master_data: `MstItem` / `MstItemRepository` / `LocalMstItemRepository`（`mst_item` と `mst_item__l10n`。同梱せず `REQUIRED_TABLES` も変えない）
- 言語: `ApiConfig.language()`（`ja` 固定）、`ApiClient._build_headers()` で全 `request()` に `Accept-Language: ja`（`download()`・Toast には付けない）
- e2e ドライバーは変更なし

## login-bonus-calendar V3a: マスターの読み取り・データ層・ドメイン層（2026-11）

設計: `docs/design/login-bonus-calendar/client_design.md`（2・3・4 節、9 節 V3）。画面は変えない（V3b・V3c）。

- master_data: `MstLoginBonus`・`MstVipLoginBonus` と報酬行、`Local*` Repository（テーブルごとに別の SQLite。`find_by_id` は FOUND / NOT_FOUND / UNREADABLE）、`MasterDatabase.try_select_rows`（失敗と 0 件を区別）、`MstItem.is_wallet`（`SELECT *`。列が無い古い配信ファイルでも引ける）
- login: 段の進捗 `LoginBonusCalendar(s)`、`LoginBonusStageMasterReader`、`PrepareLoginBonusMasterUseCase`（古いマスターは再取得 1 回。引けない段はその段だけ出さず、出せる段が無いときだけ文字の画面）、`GetLoginBonusScreenUseCase`（表示モデル `LoginBonusScreen`）、`FetchLoginBonusCalendarsUseCase`、`ReceiveVipLoginBonusUseCase`、`LoginBonusCalendarApiRepository`（list は冪等キー無し、receive は有り）
- player: `ApplyUpdatedResourcesUseCase`

## login-bonus-calendar V2: アイテムアイコン（2026-11）

設計: `docs/design/login-bonus-calendar/client_design.md`（5 節）。手順・規格は `docs/ASSETS.md`。

- アイコン: 自作 SVG（`assets/icons/items/<mst_item.id>.svg`・`fallback/`・`ui/stamp_check.svg`）を `tools/icons/generate_icons.py` で生成（`make icons`）。検査は `make check-icons`（`make check` に含む）
- core: `ItemIconResolver`（絵のキーを決める純粋関数。絵の有無は述語 `Callable` で受けるので `core/domain` に置ける）、`core/presentation/item_icon/` の `ItemIcon`（共通部品）と生成物 `ItemIconTable`（`preload` の表。動的な `load` は使わない）
- player: ホームのスタミナ・コイン・ダイヤの値の横にアイコン（`HomePresenter`）。値ラベルが幅 1 に潰れる不具合も修正
- debug: `icon_gallery`（全アイコンの一覧。マスターに在って絵が無い ID を赤く出す）

## e2e ドライバー: 進まない画面の検出（2026-11）

- `debug/e2e_stall_detector.gd`（`StallDetector`）: 同じ画面に居続け、クリック回数も条件を満たしたら `E2E_RESULT: FAIL stalled scene=… last_api_error=…`（コード 1）で早く終わる。`--e2e-stall-sec`（既定 30。0 以下で無効）・`--e2e-stall-clicks`（既定 5）。直近の API 失敗は `ApiClient`（`last_error`）が保持する

## login-bonus-calendar V3b・V3c: カレンダー画面・ホームの入口・VIP の再受け取り（2026-11）

設計: `docs/design/login-bonus-calendar/client_design.md`（1・3・6・7 節）。V3a の UseCase に画面をつないだ。

- 画面（`login/presentation/login_bonus/`）: `LoginBonusPresenter`（入口 `FROM_LOGIN` / `FROM_HOME`。継承シーン `login_bonus_from_home.tscn` が `entry` だけ変える）、`CalendarSection`・`CalendarCell`・`CalendarText`（固定文字を作る静的関数。段・マスの文字の画面は `LoginBonusPresenter.build_text`）・`RewardRow`（今日の報酬の行）・`StampPlayer`（押印のアニメーション）。のち presenter から `LoginBonusReceiveFlow`（受け取りボタンの置き場・押下・冪等キー・取り直し。493 → 351 行）と `LoginBonusText`（報酬の文字の静的関数。presenter の `build_text`・`build_row_text` は委譲）を切り出した。`LoginBonusPresenter` は背面の `TapCatcher` でホームへ進み、前面の表示専用ノードは `mouse_filter = IGNORE`
- 入口: login 直後は通信しない。ホームの「ログインボーナス」ボタン（`SceneRouter.goto_login_bonus_from_home()`）は開くたびに `POST /login_bonus/list`（冪等キーなし。`FetchLoginBonusCalendarsUseCase`）
- 再受け取り: 受け取りボタン → `ReceiveVipLoginBonusUseCase`（`POST /login_bonus/receive`。冪等キーは `LoginBonusReceiveFlow` が持つ）。成功で `ApplyUpdatedResourcesUseCase` が所持数を反映し、VIP の段を置き換える。BUSINESS（26001〜26003）はコードで分岐せず、新しいキーで状態を取り直す
- `SafeAreaMargins` を `contexts/player/presentation/home/` から `core/presentation/` へ移動（ホームとログインボーナス画面が共有）
- e2e ドライバー: `--e2e-open-login-bonus`（ホームのボタンから開く）・`--e2e-receive=home|login`・`--e2e-stale-receive`（押す直前に先に受け取って業務エラーを再現）・`--e2e-fail-bonus=<種別>`（`/login_bonus/*` の偽の失敗）。`E2E_RESULT: OK` にログインボーナス画面の最後の状態を足す
- debug: `login_bonus_preview`（偽のマスター・API で画面を描いて撮る）

## 背景の月の満ち欠け 第 2 段: 描画・3 画面への組み込み・e2e 引数・動画の再生成（2026-11）

設計: `docs/design/background-moon-phase/client_design.md`。第 1 段（`core/domain/moon/` の純関数・`GetBackgroundMoonUseCase`・`AppContext` の `get_background_moon_use_case()` / `debug_moon_override()`）に描画をつないだ。

- 共通部品 `core/presentation/background_moon/`（`BackgroundMoon`・`moon.gdshader`・`halo.gdshader`）: `ColorRect` 3 枚（`FogLight`・`Glow`・`Moon`）とシェーダーで描く。`_ready` で 1 回だけ値を受け取り（`_process` なし。画面を開くたびに決め直し）、`resized` で割合（中心 横 78%・縦 11.5%、半径 幅の 125/1080）から置き直す。値の元は旧動画の月。光の矩形はガウスの広がりの 3.2 倍で、縁も 0 へ落とす
- 3 画面（タイトル・ログインボーナス［両入口は基底の継承］・ホーム）の `.tscn` の `BgVideo` 直後に `BackgroundMoon` を 1 ノード足した。構成テスト（1 つだけ・BgVideo の直後・矩形が BgVideo と一致）あり
- 霧の月明かりは全面の加算光の近似（雲の位置を知らない）。強さ 0.05 は、旧動画 8 コマから月なしの動画と光のにじみを引いた残りの最小二乗（0.031〜0.065、平均約 0.046）。暗い側（地球照）・模様・陰影の強さは shader の uniform で、人が動画で確認して OK（2026-11-22。最初の強い版は「リッチすぎる」で弱め、明暗の境界のグラデーションだけ強い版に戻した）
- 動画: `tools/bg_video/generate_bg_video.py` から月・光のにじみ・霧の月明かりを削り `assets/video/bg_loop.ogv` を再生成（1,869,429 B。旧 2,028,637 B）。乱数の並びは変わらない
- e2e: `--e2e-moon-date`（UTC・時刻省略は 12:00）・`--e2e-moon-age`・`--e2e-moon-hemisphere`。解釈と行の書式は `debug/e2e_moon_args.gd`（`E2eMoonArgs`。`e2e_driver.gd` が 1000 行の lint 上限を超えたため分割）。不正は `E2E_RESULT: FAIL bad-moon-arg <理由>`（コード 1）。月のある画面が出るたび `E2E: moon age=… phase=… illumination=… lit=right|left hemisphere=north|south` を出す（`MoonOverride.last_view` を読む）
- 月の傾き（要件 F16。人の決定 2026-11-22。旧「対象外」を変更）: `core/domain/moon/moon_tilt.gd`（`MoonTilt`。赤緯 0・緯度 ±35 度・現地平均太陽時の近似で、明るい縁の向きの傾きを求める純関数）、`BackgroundMoonView.tilt_radians`、`MoonOverride.local_hour`、シェーダーの `tilt`（明暗の境目だけを回し、模様は回さない）。`--e2e-moon-hour=<時>` と `E2E: moon … tilt=<度>`。式・仮定・限界は client_design 3-3
- 月の見た目: 明暗の境界は「強い版」のやわらかい陰影（`terminator_soft` 0.30。細い三日月・満月・新月の近くは自動で狭まる）、模様・周縁減光・地球照は控えめ版

## mailbox S5-2: メール画面・ホームの入口・e2e ドライバー（2026-12）

設計: `docs/design/mailbox/client_design.md`（1・2・3・5・7 節）。S5-1（domain・data。#24）に画面をつないだ。

- 画面（`contexts/mailbox/presentation/mailbox/`）: `mailbox.tscn` / `MailboxPresenter`（一覧・カテゴリのタブ〔未読数つき〕・優先度・未読のみ・ロック中のみ・空・取得失敗〔再試行〕・取り直し中）、`MailRow`、重ねる部品 `MailDetail`・`ReceiveResult`・`ConfirmDialog`、共用の `ContentRow`、文言・エラー文・再試行の可否の `MailboxText`（分類は S5-1 の `MailboxError`、文言はここ）
- 同時 1 リクエスト（`_busy`）。冪等キーは presenter が操作ごとに持つ（`IdempotencyKey.can_reuse` で再利用か作り直し）。受け取り後は応答が返す項目だけ即時反映し、詳細・結果・確認を閉じるときに `list` を取り直す（`_dirty`）
- 入口: `SceneRouter.goto_mailbox()`。ホームの「メール」ボタンを接続（`_is_leaving` はログインボーナスのボタンと共有。バッジの数字は触らない）。home-player-info の設計・ホームのテストを同時に変更
- `AppContext.mail_content_view_builder()` を追加（一覧・詳細の添付の名前の引き）
- e2e: `--e2e-open-mailbox[=button|direct]`・`--e2e-mailbox-filter|open|receive|lock|receive-all|wait|stale|back`・`--e2e-mailbox-fail=<種別>@<対象>`・`--e2e-fail-skip`。解釈は `debug/e2e_mailbox_plan.gd`、操作の流れは `debug/e2e_mailbox_driver.gd`。`e2e_driver.gd` は呼び出し口の追加で 1000 行を超えたため、先頭の gdlint の指定で上限を外した（分割は別途）

## information S5-1: core への移動・domain・data・login の取り込み（2026-12）

設計: `docs/design/information/client_design.md`（2〜6 節・8 節の S5-1）。画面・ホームの接続・e2e ドライバー・動画は S5-2。

- 規約の部品を core へ移した（N4）: `HtmlToBbcode` を `contexts/agreement/presentation/terms_viewer/` から `core/presentation/html_to_bbcode.gd` へ（`class_name` は変えず、`.uid` も `git mv` で一緒に移動。テストは `tests/unit/core/presentation/` へ）。URL の解決を `core/data/http/document_url.gd`（`DocumentUrl.resolve`）に切り出し、`AgreementDocumentHttpRepository.resolve_url` は委譲する薄い static として残した。information の presentation・data から他コンテキストの内部を参照しないため
- `contexts/information/{domain,data}/`: `InformationItem`（`from_dict`・`parse_list`。読めない行は捨て、重複 ID は最初の 1 件。未知の category はそのまま）、`InformationEntry`、Repository の契約 4 つ（一覧 API・本文・メモリの一覧・端末の既読）、UseCase 6 つ（`ApplyLoginInformationUseCase`・`FetchInformationListUseCase`・`GetInformationListUseCase`・`HasUnreadInformationUseCase`・`FetchInformationBodyUseCase`・`MarkInformationReadUseCase`）。一覧の取り直しは冪等キーなし
- 端末の既読 `LocalInformationReadRepository`: `information_read.json`（`{"version":1,"read_ids":[...]}`）。起動時に読み、変更時だけ `.tmp` 経由で確定。壊れたファイルは空として扱い警告（ファイルは消さない）。整理は一覧が 1 件以上のときだけ。セッション切れでも消さない
- login の応答に `information_list` を足した（`LoginResponse`・`LoginDataResult`・`LoginUseCase`・`AppContext`）。辞書のまま `ApplyLoginInformationUseCase` に渡す（`ApplyLoginDataUseCase` の前例）。login が失敗したときは触らない。`AppContext._on_session_expired` はメモリの一覧だけ空にする

## information S5-2: お知らせ画面・ホームの接続・e2e ドライバー（2026-12）

設計: `docs/design/information/client_design.md`（1・2・7・8 節。「実装時に決めたこと」を末尾に追記）。動画は人が静止画で見た目を確定してから撮る。

- `contexts/information/presentation/information/`: `information.tscn`（Header・カテゴリのタブ・取り直しの帯・一覧・状態・本文の全面パネル）と `information_presenter.gd`、`information_row.tscn`、`information_body.tscn`、`information_text.gd`（のち presenter から一覧とタブを `information_list_view.gd` に切り出した。文言・カテゴリのラベルと色・日付・タブ・パネルの色。メールと同じ暗い紺を持ち直した）。開いた直後に login の一覧をすぐ出し、取り直しは 1 本（`_is_fetching`）。失敗は一覧を残して帯（0 件なら中央）。本文が表示できたときだけ既読（`displayed` シグナル。取得中・失敗・閉じた後は既読にしない）
- `SceneRouter.goto_information()`、ホームの「お知らせ」ボタンの接続（`_is_leaving` は 3 つのボタンで共有）、`NoticeBadge` を未読のときだけ出す赤い丸に（`HasUnreadInformationUseCase`。`HomePresenter.setup` の末尾の省略可能な引数）。ホームのテストを更新
- e2e: `--e2e-open-information[=button|direct]`・`--e2e-information-reset-read|mark-all-read|tab|open|retry|scroll-end|wait|back|fail`。解釈は `debug/e2e_information_plan.gd`、操作は `debug/e2e_information_driver.gd`。`AppContext.debug_information_read_repository()` を追加（既読を `retain_only([])` で空にする）。`e2e_driver.gd` が 1000 行（lint の上限）に近いため、ログインボーナスの状態の整形（静的関数）を `debug/e2e_bonus_format.gd` へ分けた（`E2eBonusFormat`。中身は同じ）


## notification S5 PR 2: 通知画面・ホームの接続・e2e ドライバー（2026-12）

設計: `docs/design/notification/client_design.md`（1〜5・7・8 節）。

- `contexts/notification/{domain,data,presentation}/`: 通知の一覧・既読・すべて既読の UseCase、未読の状態（メモリ。`generation`・`is_fetching`・`has_fetched`・受信の印）、通知画面（`NotificationPresenter`・`NotificationRow`・`NotificationText`。のち presenter から `NotificationListView`・`NotificationOperation` を切り出した）。契約のファイル名は `notification_repository.gd`、行のルートは `PanelContainer`（設計 md との差分。受け入れ済み）
- `EventBus.notification_received(type)`: `Toast` が直接出し、`AppContext` が未読ありにする。`SceneRouter.goto_notification()`
- ホーム: `NotificationButton` の接続（`_is_leaving` は 4 ボタンで共有）、`NotificationBadge` の出し入れ、`EnsureNotificationBadgeUseCase`（`_ready` の最後に await せず 1 回）と `badge_updated`・`notification_received` の購読。`HomePresenter.setup` の末尾の省略可能な引数
- 取得失敗後の再試行は、開始で失敗の表示を捨てて「読み込み中…」に戻す（`_list_loaded` で「通知はありません」と区別）
- e2e: `--e2e-open-notification`・`--e2e-notification-wait|read|read-all|retry|back|reenter|fake-received|fail`。解釈は `debug/e2e_notification_plan.gd`、操作は `debug/e2e_notification_driver.gd`。`list_home` と `list` は `AppContext.debug_notification_unread_repository().is_fetching()` で見分ける。`E2E_RESULT` の `notif_badge` はホームで終わるときだけ付く（通知画面で終わるときは付けない）。`e2e_driver.gd` は 1000 行の上限のため、3 つのドライバーの共有部分をループにまとめた

## マスターデータの更新失敗を原因ごとに表示（2026-12）

設計: `docs/design/title-to-home/client_design.md`（5 節「戻り値」「更新失敗時（D8）」「失敗の種類」・7-2 のケース 6・14・16・17）。これまでは原因が違っても同じ「更新できませんでした」だった。

- `CheckMasterDataResult` に `FailureReason`（`NONE` / `VERSION_UNAVAILABLE` / `INVALID_DISTRIBUTION` / `DOWNLOAD_FAILED` / `LOCAL_FAILED`）と `failure_reason`、`_init` の第 4 引数 `p_reason`（既定 `NONE`）を追加。原因は `AppError.Kind` から導かず、呼んだ段階で決める
- `CheckMasterDataUseCase._failed` は `reason` を必須の引数にした（渡し忘れ防止）。version 失敗 → `VERSION_UNAVAILABLE`、更新ありで `tables` 空 → `INVALID_DISTRIBUTION`、ダウンロード失敗 → `DOWNLOAD_FAILED`、保存失敗・切り替え失敗 → `LOCAL_FAILED`。ログ（`push_warning`）の文言は変えない
- `TitlePresenter._run_master_stage` は `master_failure_texts(reason)`（原因 → `status_label` の文と Toast の短い文を返す静的な純粋関数）で出し分ける。`NONE`・未知の値は従来文
- テスト: `check_master_data_use_case_test.gd`（原因ごと・1 つ目のダウンロード失敗・成功系は `NONE`）、`title_presenter_test.gd`（原因ごとの文・`NONE` と未知の値・更新不要では通知なし・通知後も AUTH へ進む）。`FakeToast` に本文の記録 `bodies` を追加


## 429 のカウントダウン（title-to-home 1-3。2026-12）

設計: [docs/design/title-to-home/client_design.md](../docs/design/title-to-home/client_design.md) 1-3「429 のカウントダウン」。

- `ErrorMessages.rate_limited_countdown_text(remaining)` を追加し、`_rate_limited_text` を置き換え（`retry_after` が 0 以下の文は `text(error)` に残す）
- `ErrorView`: `show_error` が 429 で `ErrorView.tick_seconds`（既定 1.0。単体テストだけ短くして必ず戻す。**S4 で `show_error` の引数に変更**）ごとに残りを減らして文を書き換え、0 で「もう一度お試しください」の文にしてボタンを有効にする。`show_error` の第 4 引数 `format`（任意の整形 Callable）。ボタンの meta に予約番号（**S4 で `RefCounted` の参照に変更**）・エラーの参照・状態（`LockState`）を持ち、最新のエラー表示だけが更新する。止める 3 条件（破棄・ボタンが隠れた・番号の置き換え）を `await` のあと毎回確かめる。公開関数 `invalidate`（`hide_retry` も番号を新しくする）。同じ `AppError` の再表示は、動作中・終了済みなら何もしない
- 待つ間に解放された参照を型付きの引数で扱うと実行時エラーになるので、`_count_down`・`_is_alive` の引数は `Variant`（`is_instance_valid` のあとで `as` する）
- 呼び出し側: `MailboxText.show_error` の専用文の枝で `invalidate`。notification は `_show_error_text` が整形 Callable を受け、SESSION_EXPIRED の枝（`hide_retry` を先に）と中央の失敗の `show_error` に渡し、`_render` の事後 `replace` を削除。agreement の `_fail`・login_bonus の `_show_load_error` の SESSION_EXPIRED の枝に `hide_retry` を足した
- login_bonus の受け取り失敗（通信断・409・503・429）は `ErrorView.show_error(_receive_message, _receive_button, error)` に寄せ、`_lock_button_for_rate_limit` を削除。`_set_receive_message` の先頭で `invalidate`
- テスト: `error_messages_test.gd` に追加、`error_view_test.gd` を新規。mailbox・login_bonus・notification のテストに足した


## e2e ドライバーの機能別の分割（リファクタリング。2026-12）

`debug/e2e_driver.gd` が 999 行で lint の行数上限（1000 行）に当たっていたため、挙動を変えずに機能ごとのファイルへ移した（純粋な移動。公開の引数名・`E2E:` の出力行・`E2E_RESULT` の書式・終了コード・autoload 名 `E2EDriver` は変えていない）。e2e_driver.gd は約 600 行になった。

- 新しいファイル（`debug/`。製品の複製には入らない）: `e2e_args.gd`（`E2eArgs`。引数の解析・有効化の判定・`--e2e-home-hold`・`--e2e-clock-skew`）、`e2e_login_bonus_driver.gd`（`E2eLoginBonusDriver`。ログインボーナス画面の操作・受け取り・先行受け取り・ホームのボタン・`--e2e-receive` の解釈・最後の状態）、`e2e_terms_driver.gd`（`E2eTermsDriver`。`--e2e-view-terms`）、`e2e_probe_run.gd`（`E2eProbeRun`。`--e2e-frame-probe` の進行）、`e2e_screen_ops.gd`（`E2eScreenOps`。ログインボーナス・規約の操作がクリック・静止画・画面の時間のリセットを E2EDriver から借りる Callable の束）
- `E2eHomeRecord` に `format_home_result`（`E2E_RESULT: OK` の行の書式）を移し、`result_line()` は引数なしにした
- 残したもの: 画面の振り分け（`_process`）・タイトルと規約の同意の操作・再試行とクリックの共通の道具（`_click_at`・`_click_if_ready`・`_click_retry_if_ready`）・静止画（`_maybe_shot`）・偽の失敗の振り分け（`_override_request`）・トークンの差し替え・クリック入力の組み立て（`to_window_position`・`make_motion`・`make_button`）・`next_error_time`
- テスト: `e2e_driver_test.gd` の引数・結果の行・`--e2e-receive` のテストは移した先のファイルを呼ぶように直した（観点は同じ）。`frame_probe_test.gd` の記録秒数のテストは `E2eProbeRun` を呼ぶ
- 確認: 分割の前後で、実サーバーに向けて同じ引数の出力（`E2E:` 行・`E2E_RESULT:` 行。時刻・ID・月の値は正規化）を比べて一致を確かめた


## 検査の土台: 許可リスト方式と規則 P3・U1・U2・H1・V1・V2・F1（client-architecture S1。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 3 節。`tools/check_dependencies.py` に許可リスト方式（`tools/dependency_pending.txt`。サーバーの `PENDING` と同じ「件数が一致なら通る・多くても少なくても失敗」）と、規則 P3・U1・U2・H1・V1・V2・F1 を足した。アプリのコードは変えていない。

- 既存の違反を許可リストに入れて追加し、以降の各段で縮めた（初期の実測は計 94 件: F1 6・H1 11・P3 6・U1 17・U2 15・V1 2・V2 37。設計の初期値と S1 の実測が違うときは実測が正。例: H1 は設計 13、実測 11）
- 許可リストの不整合は規則 PL1 で失敗にする（許可リストでは許せない）
- PR: #46

## presenter の是正: ログインボーナス画面が Repository を持たない（client-architecture S2。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 2-1。規則 P3 の違反 6 件を 0 にした。見た目・挙動は変えていない。

- `PrepareLoginBonusMasterUseCase.handle()` を引数なしにし、コンストラクタで受ける `LoginBonusRepository` から `calendars()` を呼び出しの時点で読む（業務エラー後の取り直しなど、引き直しのたびに最新の進捗の段の ID を使う。UseCase・presenter の両方のテストで確認）
- `LoginBonusPresenter` は `_repository`・`setup` の第 1 引数・`AppContext.login_bonus_repository()` の呼び出しを削除。`AppContext.login_bonus_repository()` も削除（他に使う箇所なし）
- 許可リスト: P3 の行を削除（6 → 0）。F1 は `login_bonus_presenter.gd` 497 → 493、`app_context.gd` 569 → 566 に実測へ合わせた
- テスト: `prepare_login_bonus_master_use_case_test.gd` は引数なしの呼び出しに（進捗は `LocalLoginBonusRepository` に入れる）。`login_bonus_screen_fixtures.gd` の `FakePrepare` は偽の Repository を持ち、`handle()` の時点で進捗を読んで記録する。`debug/login_bonus_preview.gd` の `FakePrepare` と `setup` の呼び出しも合わせた

## 命名の統一: mst_ の整理・契約と実装の対応（client-architecture S6。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 4 節。見た目・挙動を変えない改名だけ（`git mv` で `.gd` と `.gd.uid` を一緒に移動。`uid` の値は変わらない）。

- `mst_` の整理（テーブルでないもの）: `MstLookupStatus` → `LookupStatus`、`MstLoginBonusLookup` → `LoginBonusLookup`、`MstVipLoginBonusLookup` → `VipLoginBonusLookup`（`master_data/domain/entities/`）、`mst_row_reader.gd`（`MstRowReader`）→ `master_row_reader.gd`（`MasterRowReader`）
- 契約と実装の対応: `MasterDataRemoteRepository` → `MasterDataRepository`（実装 `MasterDataApiRepository` は変えない）、`LocalMasterDataRepository` → `LocalMasterStorageRepository`（契約 `MasterStorageRepository`）、`NotificationApiHttpRepository` → `NotificationApiRepository`、`LoginBonusRepository` → `LoginBonusStateRepository`・`LocalLoginBonusRepository` → `LocalLoginBonusStateRepository`。`LoginBonusCalendarRepository` ↔ `LoginBonusCalendarApiRepository` と `InformationBodyHttpRepository`・`AgreementDocumentHttpRepository` は変えない。変数名（`_login_bonus_repository` など）は型名の改名に合わせず残した
- テストのファイル名も追従（`local_master_storage_repository_test.gd`・`notification_api_repository_test.gd`）
- 検査: R1（契約と実装の命名）・N2（`mst_` の命名。`MST_TABLES` 10 件）を追加。許可リストは使わず違反ゼロ。N1 に `*_http_repository.gd` を `data/repositories/` にだけ置く判定を追加。単体テストを 8 件追加
- 文書: architecture.md の 6 節（命名表に `*_http_repository.gd`・R1・N2）・9 節（規則表）、`docs/MASTER_DATA.md` の構成の注。他の機能の設計 md（`master-distribution`・`notification`・`login-bonus-calendar` ほか）の旧名は設計当時の記述として残し、冒頭に改名の注を足した

## Toast の通信・購読を data 層・UseCase に分ける（client-architecture S3。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 2-3。`core/presentation/toast.gd`（544 行）を表示だけ（183 行）にし、Reverb の通信を notification コンテキストへ移した。見た目・挙動は変えていない（通知の届き方・順序・接続のタイミング）。

- 新規: `ReverbClient`（`contexts/notification/data/realtime/`。`Node`。WebSocketPeer の接続・`_process` での受信・再接続・Pusher プロトコル・チャンネル認証の HTTPRequest。処理は関数単位でそのまま移し、型だけ付けた）、契約 `NotificationRealtimeRepository`（`start(user_id, access_token)`・`stop()`。`connect`/`disconnect` は `Object` と衝突するため使わない）、実装 `NotificationRealtimeApiRepository`、`StartRealtimeUseCase`（`GetPlayerIdUseCase`・`GetAccessTokenUseCase` から値を取って `start`）
- `ReverbClient` のシグナル: `notification_arrived(title, body, type)`（個人宛）と、`guild_notification_arrived(title, body, type)`（ギルド全員宛。旧の `_handle_guild_notification` が `show_toast` だけして未読にしない挙動を、`AppContext` の中継で保つために足した。設計は `notification_arrived` だけを書いていた）
- `ReverbClient` のシグナルへ渡す `type` は `str(type)` を通すので、type が非文字列のときだけ元と扱いが変わる（元は型エラーになりうる側。改善の側）。チャンネル認証の `auth` は元どおり型なし（Variant）で読む
- `EventBus` のシグナルを 3 → 4（`toast_requested`）。`AppContext` が `notification_arrived` を受けて `toast_requested` → `notification_received` の順に出す（旧の `show_toast` → `notification_received` と同じ）。ギルド宛は `toast_requested` だけ。`Toast` は `toast_requested` を購読して表示する
- 切断: 旧は Toast が自分で `session_expired` を購読していたのを、`AppContext._on_session_expired` が `stop()` を呼ぶ形に。`_ready` では接続も切断もしない（中継の登録だけ）
- `TitlePresenter`: `_toast` は「マスターデータ」のトースト用に残し、`_get_player_id`・`_get_access_token`・`_reverb_endpoint`・`AppContext.reverb_endpoint()` を消して `StartRealtimeUseCase.handle()` を呼ぶ。`ReverbEndpoint` は `AppContext` が `ApiConfig` から作って `NotificationRealtimeApiRepository` へ渡す
- チャンネル認証の HTTP は `ApiClient` に通さず `ReverbClient` が自分の `HTTPRequest` で行う（認証先が `/api` の外。architecture.md 11 節に例外を 1 行足した。設計 Q16）
- 許可リスト: H1 `toast.gd` 11 → 0（設計の初期値 13 は S1 の実測で 11）、V2 `toast.gd` 37 → 0、F1 `toast.gd` 544 の行を削除。F1 `app_context.gd` は 564 → 592（+28 行。取得メソッド・組み立て・中継・`stop()` の追加）
- テスト: 旧 `toast_test.gd` の 4 テストを `reverb_client_test.gd`（認証要求の組み立て・接続先 null・個人宛が `notification_arrived`・ギルド宛は出ない）と `app_context_test.gd`（`toast_requested` → `notification_received` の順・ギルド宛は toast のみ・`session_expired` で停止）へ移した。`toast_test.gd` は表示だけのテスト（購読・アイコン・キュー）に差し替え。新規 `start_realtime_use_case_test.gd`。`screen_test_doubles.gd` の `FakeToast` から `connect_to_reverb` を外し、`FakeStartRealtime` を足した
- 未確認: Reverb の実動作（接続・再接続・認証・機内モードから戻したとき）は単体テストでは確かめられない。`docs/DEVICE_CHECKS.md` の C8・N2 を実サーバー（Reverb 起動）で行う

## 辞書の境界その 1: updated_resources を型付きにする（client-architecture S5a。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 2-2。メール 2 つ（receive・receive_all）と VIP の再受け取りが返す `updated_resources` を、辞書から型付きの `UpdatedResources` に変えた。見た目・挙動は変えていない。

- 新規 `core/domain/models/`: `TrxItem`・`TrxWallet`・`TrxStamina`・`TrxDiamond`（行の型。すべて `RefCounted`。`to_dict()` で応答と同じキーの辞書に戻せる）、`UpdatedResources`（`items`・`wallets`・`staminas`・`diamond`。種別ごとに「あるか」を `has_items`・`has_wallets`・`has_staminas`・`has_diamond()` で持つ。キーがあれば上書き・無ければ現状維持を保つ）、`TrxRowValue`（`is_delete` の判定・数量の整数化・文字列化。`PlayerState.is_row_deleted`・`to_int` も同じ関数を呼ぶ）
- 新規 `core/data/api/UpdatedResourcesResponse.from_variant()`: 3 つの `*_response.gd` が共有する変換。null と欠落の規則 D3 はここに閉じ込めた（辞書でない入力・null・[]・型違いは何も持たない。一覧は配列ならキーあり、辞書でない行と主キーが空の行は捨てる。主キーが null の行も捨てる〔旧は `str(null)` = `<null>` で取り込んでいた。読む道は無く、バグ側の修正〕。`trx_diamond` は非空の辞書だけ）
- 結果型 3 件（`ReceiveMailResult`・`ReceiveAllMailResult`・`ReceiveVipLoginBonusResult`）の `updated_resources` を `UpdatedResources` に。`ApplyUpdatedResourcesUseCase.handle(updated: UpdatedResources)`。呼び出し側の `receive_*_use_case.gd` は値をそのまま渡す（`ReceiveMailUseCase` の open 失敗の戻り値だけ `{}` を `UpdatedResources.new()` に）
- 一時のつなぎ（S5b で消した）: `PlayerState` がまだ辞書で持つので、`ApplyUpdatedResourcesUseCase` の中で型付きの行を `to_dict()` で辞書に戻してマージする。このため `apply_updated_resources_use_case.gd` は U1 の許可リストに残る（10 件のまま。理由の文言を書き換えた）
- スタミナの `recovery_rate_multiplier`・`last_recovery_at` は文字列で持つ（読めない値は空文字。読む側は元から「読めなければ 0・-1」なので結果は同じ）
- 許可リスト: U2 の 3 ファイル（`receive_vip_login_bonus_result.gd`・`receive_all_mail_result.gd`・`receive_mail_result.gd` 各 2 件）を削除（U2 は 15 → 9 件）。U1 は 17 件のまま
- テスト: 新規 `trx_models_test.gd`・`updated_resources_response_test.gd`。`apply_updated_resources_use_case_test.gd` は辞書の入力を `UpdatedResourcesResponse.from_variant` で型付きにして渡す形にし、型付きの直接入力・`has_*` が偽・削除行のテストを足した。応答・結果型を使うテストは型付きの値に書き換え

## 辞書の境界その 2: SysPlayer・PlayerSnapshot・PlayerState を型付きにする（client-architecture S5b。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 2-2。login 応答の player 部分と `PlayerState` を辞書から型付きに変えた。S5a の一時のつなぎ（`to_dict()`・`TrxRowValue` への委譲）は消した。

- 新規 `core/domain/models/`: `SysPlayer`（`my_id`・`name`・`level`・`level_exp`・`vip_point`・`total_paid_amount`・`last_login_at`。`level` は読めなければ -1）、`PlayerSnapshot`（`sys_player`・`items`・`wallets`・`staminas`・`diamond`・`server_time_offset_seconds`・`has_server_time`。`sys_player` は非 null の既定値つき）。行の型 4 つから `to_dict()` を削除
- `LoginResponse` が `PlayerSnapshot` を作る（`player`）。一覧 3 種と `trx_diamond` の変換は S5a の `UpdatedResourcesResponse.from_variant` を共有（行の読み方を二重に持たない）。`sys_player` の変換（名前・時刻は文字列だけ、数量は整数、`level` は数値だけ）は `LoginResponse` の中。`TRX_LIST_KEYS`（`LoginResponse` と `PlayerState`）は削除
- `LoginDataResult` は `sys_player`・`trx_lists`・`trx_diamond`・サーバー時刻の 4 項目を `player: PlayerSnapshot` 1 つに（コンストラクタは `error, player, login_bonuses, login_bonus_calendars, information_list`）。`LoginApiRepository` は `Date` ヘッダーのオフセットを `result.player` に書く。`LoginUseCase` は `ApplyLoginDataUseCase.handle(fetched.player)` を呼ぶ（順序・副作用は同じ）
- `PlayerState` は `sys_player: SysPlayer`・`items`・`wallets`・`staminas`・`diamond: TrxDiamond` を持つ。`trx_list()`・`is_row_deleted()`・`to_int()` は削除。`is_empty()` は「`sys_player` が null か」（ログイン後は `ApplyLoginDataUseCase` が必ず `sys_player` を入れるので、結果は同じ）
- `ApplyLoginDataUseCase`・`ApplyUpdatedResourcesUseCase`・`GetHomeSummaryUseCase`・`CoinAmount`・`DiamondTotal` を型付きに。主キーでの差し替えは、要素の型ごとに 3 関数（型付き配列に `Array` 汎用が使えないため U1 を満たす形）
- **ユニット・装備の保持をやめた**（`trx_unit_list`・`trx_equipment_list`。読む処理が無く、メモリのみ。画面・e2e に影響なし）。`debug/verify_auth_login.gd` の件数の出力は items・wallets・staminas・diamond の有無に
- 挙動の差（バグ側の修正・境界）: 主キーが空の一覧の行は login でも捨てる（旧は辞書のまま保持していたが読む道が無かった）。`sys_player.my_id` が null のとき旧は `"<null>"`、新は空文字。名前が文字列でないときは旧も空文字
- 許可リスト: U1 の `apply_updated_resources_use_case.gd` 10・`apply_login_data_use_case.gd` 5・`get_home_summary_use_case.gd` 1 を削除（U1 は `apply_login_information_use_case.gd` 1 件だけ）。U2 の `login_data_result.gd` は 8 → 2（`information_list` の項目とコンストラクタ引数。S5c で消した）
- テスト: 新規 `tests/unit/contexts/player/player_fixtures.gd`（login 本文の辞書から本番の `LoginResponse` を通して `PlayerSnapshot`・`PlayerState` を作る）。`apply_login_data_use_case_test.gd`・`apply_updated_resources_use_case_test.gd`・`diamond_total_test.gd`・`login_response_test.gd`・`trx_models_test.gd` ほかを型付きの入力に直した。観点は維持（`is_empty()` の変更・`sys_player` の型違い・読めない行を捨てる・旧キー `free_amount` を足さない・削除行）

## 辞書の境界その 3: InformationItem → SysInformation（client-architecture S5c。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 2-2。login 応答の `information_list` を辞書から型付きに変えた。

- `InformationItem` を `SysInformation` に改名して `core/domain/models/` へ（`git mv`・`.uid` も追従。`from_dict`・`parse_list` の規則は変えない）。テストも `tests/unit/core/domain/models/sys_information_test.gd` へ
- `LoginResponse.information_list` は `Array[SysInformation]`（`SysInformation.parse_list(JsonReader.get_array(...))`）。`LoginDataResult.information_list` も同じ型。`LoginUseCase` はそのまま `ApplyLoginInformationUseCase.handle(items: Array[SysInformation])` に渡し、`handle` の中の変換はなくなった（変換は `LoginResponse` が持つ）
- 許可リスト: U1 の `apply_login_information_use_case.gd` 1・U2 の `login_data_result.gd` 2 を削除（U1 は空、U2 は恒久の `table_hashes()` 1 件だけ）
- 挙動の差: なし（辞書でない要素・ID が数値でない行・重複 ID を捨てる規則と警告は、変換の場所が `LoginResponse` に移っただけ。警告の文言は「お知らせの一覧で読めない行・重複を N 件捨てました」の 1 本になった）
- テスト: `login_response_test.gd`（型付きの出力・読めない行と重複 ID の除去を追加）、`login_use_case_test.gd`（型付きの入力）

## AppContext の分割（client-architecture S7。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 2-4。`app/app_context.gd`（592 行）を、コンテキストごとの組み立て（`app/modules/*_module.gd`）に分けた。ほとんどが移動で、公開 API・組み立ての順序・副作用は変えていない。

- 新規 `app/modules/`: `core_module`（時計・月）・`master_data_module`・`auth_module`・`player_module`・`information_module`・`login_module`・`mailbox_module`・`notification_module`・`agreement_module`（9 つ。`RefCounted`・`class_name` あり。`build(shared)` と取得メソッド）と、共有の束 `module_shared.gd`（`ModuleShared`。`ApiClient`・時計・保存先・トークンと マスターの保存実装・`parent`・先に作ったモジュール）
- `AppContext` は、保存の窓口と時計・ApiClient（`add_child`・`configure`）を作ったあと、モジュールを core → master_data → auth → player → information → login → mailbox → notification → agreement の順に作る（旧 `_build` と同じ順。`ReverbClient` の `add_child` は `ApiClient` の後のまま）。取得メソッド（`debug_*` も含む 51 件）は各モジュールへの 1 行の委譲で、名前・型は変えない。592 → 383 行
- イベント接続・受け手は `AppContext` に残した（`_register_event_bus`・`_on_notification_arrived` など）。`_on_session_expired` は各モジュールの `clear_session()` を旧と同じ順に呼ぶ（auth → player → login → information → notification。通知は未読を空にしてから購読を止める）。`_on_notification_received` は notification の `mark_received()`、`_on_master_update_required` は master_data の同期 UseCase を呼ぶ
- 許可リスト: F1 の `app/app_context.gd` 1 行を削除（F1 は presenter の見送り 4 件だけ）
- テスト: 新規 `tests/unit/app/modules/app_modules_test.gd`（モジュールごとの組み立てと取得メソッドが非 null、notification の `mark_received`・`clear_session`、`AppContext` の公開メソッド 51 件が残ること）。`app_context_test.gd` は、AppContext の private な持ち物を直接読んでいた所だけを、取得メソッド（`debug_*`）かモジュールの持ち物への経路に書き換えた（検証の中身は同じ）
- AppContext の private なフィールド名は `_xxx_module`（`_notification` は `Node` の組み込みメソッドと衝突するため、全モジュールで `_module` を付けた）

## AppContext から EventBus の中継を分ける（クライアント再評価 A1。2026-12）

`app/app_context.gd`（395 行。F1 の上限 400 の手前）を 333 行にした。挙動は変えない純粋な移動。

- 新規 `app/event_bus_bridge.gd`（`EventBusBridge`・`RefCounted`、112 行）: ApiClient・ReverbClient のシグナルの EventBus への中継と、EventBus の受け手（`session_expired`・`master_update_required`・`notification_received`、通知の到着、Reverb の再開）。`connect_all()` / `disconnect_all()`。モジュールは AppContext が作ったものを受け取り、受け手は呼ぶ時点で各モジュールの UseCase を読む
- `AppContext` は `_ready` でモジュールを作ったあと `EventBusBridge` を作って `connect_all()` し、`_exit_tree` で `disconnect_all()` する。取得メソッド（51 件）は名前・型・委譲のまま（presenter・debug・テストの呼び出しは変えない）
- テスト: 新規 `tests/unit/app/event_bus_bridge_test.gd`（登録・解除・未読）。既存の `app_context_test.gd` の中継・再開のテストは変更なし
- 許可リスト: 変更なし

## 可変の static の解消（client-architecture S4。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md) 2-5。`ErrorView` の可変の `static var` 2 件をなくした。

- `tick_seconds` は `show_error` の任意の第 5 引数（`tick_seconds: float = DEFAULT_TICK_SECONDS`。定数 1.0）に。呼び出し側は変更なし。テストは引数で短くする（「後で 1.0 へ戻す」約束は不要）
- `_next_token`（採番）は廃止。予約は `RefCounted` の新しい参照を `LOCK_TOKEN_META` に入れ、`_is_alive` が `is_same` で「最新の予約か」を見る
- 許可リスト: V1 の `error_view.gd` 2 を削除（V1 は空。`RegEx` のキャッシュは規則で可）
- 挙動の差: なし（更新間隔は既定 1 秒のまま。予約はボタンごとの参照で、同時表示でも最新だけが更新する）
- テスト: `error_view_test.gd` を引数方式に。ボタンごとの予約が別であることを追加

## クライアントの構成見直し（client-architecture）の結果のまとめ（S8。2026-12）

設計: [docs/design/client-architecture/client_design.md](../docs/design/client-architecture/client_design.md)、判断の記録は Nexus の ADR 0009。範囲を絞る案（規約が書いてあるのに検査が無く守られていなかったものだけを直す）を、見た目・挙動を変えない、S0（試走・PR なし）を除く 10 PR（S1・S2・S6・S3・S5a・S5b・S5c・S7・S4・S8）で実施した。

| 段 | 内容 | PR |
| --- | --- | --- |
| S1 | 検査の土台（許可リスト方式・規則 P3・U1・U2・H1・V1・V2・F1） | #46 |
| S2 | presenter が Repository を持たない（P3 6 → 0） | #47 |
| S6 | 命名の統一（R1・N2 を違反ゼロで追加） | #48 |
| S3 | Toast の通信・購読を data 層・UseCase へ（H1・V2 → 0） | #49 |
| S5a | `updated_resources` を型付きに | #51 |
| S5b | `SysPlayer`・`PlayerSnapshot`・`PlayerState` を型付きに | #52 |
| S5c | `InformationItem` → `SysInformation`（U1・U2 の一時行が消える） | #53 |
| S7 | `AppContext` を `app/modules/` に分割（F1 の `app_context.gd` を削除） | #54 |
| S4 | `ErrorView` の可変 static の解消（V1 → 0） | #55 |
| S8 | 仕上げ（md のみ） | この PR |

- 許可リストの最終: 5 行だけ。恒久 1（U2 `master_storage_repository.gd`。`table_hashes()` はテーブル名 → ハッシュの対応表）と、見送り 4（F1 の presenter 4 件。mailbox 753・login_bonus 493・information 458・notification 414）。段の途中で一時行（S5a のつなぎ）を置いたが S5b で消した。`python3 tools/check_dependencies.py` で「許可リストで許容 5 件」を確認した
- 前後比較（設計 7 節）: しきい値 0.99 は実測と矛盾しない（タイトル画面以外）。タイトル画面だけは未決（各段で揺れとして別報告した。#47 本文の提案「より低いしきい値か目視で扱う必要がある」）。揺れはトースト（マスターデータ）の位置で 0.91〜0.98（#48 の info のタイトルが 0.978。何も変えない main 同士でも最小 0.912）。それ以外は、#51〜#55 は最小 0.9987 以上、#49 は最小 0.998、#48 は「ほかの 40 枚は 0.99 以上」
- 見送り（ADR 0009）: Repository のテーブル単位の分割・UseCase ごとの結果型の分割・presenter の分割・Mst の 1 テーブル 1 Repository・ローカル保存の共通化。再検討は、許可リストの残りと変更のしやすさを見て人が決める
- 未確認: Reverb の実動作（S3）は単体テストと e2e では通らない。`docs/DEVICE_CHECKS.md` の C8・N2 を実サーバーで行うまで「未」

## 製品ビルドの通信の安全 PR 1: 実行時の強制（release-transport-security。2026-12）

設計: [docs/design/release-transport-security/client_design.md](../docs/design/release-transport-security/client_design.md)（判断は Nexus の ADR 0010）。実装は 3 本（PR 1 実行時の強制、PR 2 複製の検査と本番値の注入、PR 3 docs）の 1 本目。

- `core/data/config/TransportPolicy`（純粋関数）: https / wss は常に可、http / ws は `allow_insecure`（debug ビルドで真）のときだけ。スキームは小文字完全一致、ホストは空でないこと。localhost も特別扱いしない。`allow_insecure_default()`（`OS.is_debug_build()`）の定義を core に置き、`MasterBaseUrl.allow_insecure_default()` はそれを呼ぶ（core → master_data の依存は作らない。`make check-deps` で確認）
- `ApiClient._send_http` を「検査 → `_transmit`（実送信）」の 2 段にした。検査は `_send_http` の冒頭 1 か所で、`request`・`_refresh`・`download` が通る。違反は送らず `Kind.LOCAL`（文言は仮置き「接続先の設定が正しくありません（https が必要です）」。URL は出さない）。通信していないので、`NOT_TRIED_KINDS` に `LOCAL` を足し、refresh の違反でセッションを破棄しない。`allow_insecure` はメンバーで注入できる（テストが製品相当を作る）。`FakeApiClient` は従来どおり `_send_http` を差し替える（検査は通らない）
- `ReverbClient`: `_do_connect`（ws_url）と、チャンネル認証の 2 点（`_authenticate_channel`・`subscribe_guild`。`_build_auth_request` に検査を寄せ、違反なら空の辞書）。違反は画面に出さず `push_error` を 1 回（URL を出さない）。接続しないときは再接続もしない。`reverb_scheme()` の不正値が ws になる挙動は変えず、解決後の `ws_url` を検査するので、製品では不正値も拒否される。接続中のログは製品では URL（app_key を含む）を出さない
- debug ビルド（エディタ・ヘッドレス・e2e・録画・前後比較）では `http://localhost` が従来どおり通る
- テスト: `transport_policy_test.gd`（純粋関数・環境変数と `[nexus]` の解決後の URL）、`api_client_transport_test.gd`（`request`・`_refresh`・`download`・`DocumentUrl` の http 絶対 URL）、`reverb_client_transport_test.gd`（ws・通常認証・ギルド認証）
- 許可リスト `tools/dependency_pending.txt` は変更なし

## ApiClient から応答の分類とヘッダーを切り出す（クライアント再評価 A2 観点③。2026-12）

`core/data/http/api_client.gd`（510 行）を 376 行にした。挙動は変えない純粋な移動。

- 新規 `api_response_classifier.gd`（`ApiResponseClassifier`・`RefCounted`、114 行）: 旧 `_classify`・`_classify_service_unavailable`・`_transport_rejected_result` を static 関数 `classify`・`transport_rejected_result` にした。定数 `HTTP_BUSINESS_ERROR`・`ERROR_CODE_SERVER_BUSY`・`KEY_TRANSPORT_REJECTED` の定義もここ
- 新規 `api_headers.gd`（`ApiHeaders`・`RefCounted`、65 行）: 旧 `_build_headers`（token・master_hash・platform は呼び出し側が渡す `build`）と、`has_master_update_required`・`find_header`、`LANGUAGE_HEADER`
- `ApiClient` の公開 API（`configure`・`set_platform`・`request`・`download`・シグナル 3 つ・定数・static の `has_master_update_required`・`find_header`）は名前・シグネチャのまま（定数・static は新しい部品への別名・委譲）。呼び出し元は変えていない
- refresh（`_refresh`・`_do_refresh`・`_expire_session`・並行時の待機）とエラー記憶（`last_error`）は `ApiClient` に残した。シグナル `refresh_finished`・状態フラグと一体で、切ると挙動の同一性の確認が重くなるため触っていない
- テスト: 新規 `api_response_classifier_test.gd`（分類の全分岐）、`api_headers_test.gd`。既存テストは変更なし
- 許可リスト: 変更なし

## ReverbClient から Pusher メッセージの解析と組み立てを切り出す（クライアント再評価 A2 後半・案 1。2026-12）

`contexts/notification/data/realtime/reverb_client.gd`（566 行）を 519 行にした。挙動は変えない純粋な移動。

- 新規 `reverb_protocol.gd`（`ReverbProtocol`・`RefCounted`、状態なしの static 関数）: `data` の二重デコード `decode_data`（3 か所の重複を 1 つに）、通知の項目の取り出し `notification_fields`、認証応答の解析 `parse_auth_response`（error は `AUTH_ERROR_*`）、subscribe・unsubscribe・pong の JSON、認証の POST のヘッダー・本文、チャンネル名、受信 JSON の解析 `parse_message`、イベント名の定数と `KNOWN_EVENTS`・`is_known_event`
- 送信（`send_text`）・`print`・`push_*`・状態の更新は `ReverbClient` に残した。警告の文言・出るタイミングは変えていない。`ReverbClient.KNOWN_EVENTS` は `ReverbProtocol.KNOWN_EVENTS` への別名
- 公開 API・シグナル・`HaltReason`・非公開変数・`_subscribe_channel` のシグネチャは変えていない。再接続・世代管理（`_connection_epoch`）・認証の closure は触っていない（チャンネル認証・世代管理の部品化は別 PR）
- 挙動の差（異常入力のみ）: JSON として正しいが辞書でない受信メッセージ・認証応答・`data` は、従来は型エラーで落ちうる側だった。受信メッセージと認証応答は「パース失敗」の警告、`data` は空の辞書として扱う（改善の側）
- テスト: 新規 `reverb_protocol_test.gd`。既存の `reverb_client_*_test.gd` は無改変
- 許可リスト: 変更なし（`contexts/*/data/` は F1 の対象外）

## ReverbClient からチャンネル認証の送信と世代管理を切り出す（クライアント再評価 A2 後半・案 2。2026-12）

`contexts/notification/data/realtime/reverb_client.gd`（519 行）を 480 行にした。挙動は変えない純粋な移動（#85 の旧い認証応答を世代で捨てる挙動を含む）。

- 新規 `reverb_channel_auth.gd`（`ReverbChannelAuth`・`RefCounted`、106 行）: 世代 `epoch`・個人宛の応答待ち `personal_http`・ギルド宛の `guild_https`、個人宛・ギルド宛の送信（HTTPRequest の生成・`ReverbClient` の子へ追加・世代と保持中の HTTPRequest の一致判定つき closure・POST）、`discard_pending`・`discard_guild`・`release_personal`。応答が現行のときだけ、生の結果を呼び出し側の Callable へ渡す
- `ReverbClient` に残したもの: 認証の組み立てと通信の安全の検査（`_build_auth_request`。接続前の検査と同じログ 1 回のフラグを使う）、応答の解釈（`_on_auth_completed`・`_on_guild_auth_completed`。個人宛は失敗で `_mark_subscribe_failed`、ギルド宛は呼ばない。警告文言も別）、`_subscribe_channel`・`HaltReason` の遷移・再接続・`_ws`。`_auth_http`・`_connection_epoch`・`_guild_https` は `_auth` へ委譲するプロパティで、同名・同意味のまま
- 形を `RefCounted` にしたのは、HTTPRequest を `ReverbClient` の直接の子のまま保ち（ツリーの形が変わらない）、`queue_free` は従来どおり次のフレームまで Node を残すので、同じフレームに届く応答は世代と一致判定で捨てるため
- テスト: 新規 `reverb_channel_auth_test.gd`（11 件）。既存の `reverb_client_*_test.gd`・`app_context_test.gd` は無改変

## ReverbClient から再接続・再開の管理を切り出し、F1 の対象に足す（クライアント再評価 A2 後半・案 3。2026-12）

`contexts/notification/data/realtime/reverb_client.gd`（483 行）を 400 行にした。挙動は変えない（再接続の上限 5 回・間隔 3 秒・画面復帰での再開・停止後の古い応答の破棄・世代管理はそのまま）。人の決定（2026-12-09）: 「`reverb_client` の再接続・再開を切り出して F1 の対象に足す」。

- 新規 `reverb_reconnect.gd`（`ReverbReconnect`・`RefCounted`）: `HaltReason`・上限 `MAX_ATTEMPTS`・間隔 `DELAY_SEC`・状態（`attempts`・`halt_reason`・`waiting`・`timer`）と、遷移の判断（`start`・`stop`・`refuse_transport`・`on_connected`・`on_disconnected`〔上限なら止まって偽、でなければ待機に入って真〕・`advance`〔待機を進め、終わったら真〕・`can_resume`・`resume`・`mark_subscribe_failed`・`mark_subscribed`）。WebSocket・認証・Node は持たない（接続・切断・ソケットを閉じるのは `ReverbClient`）
- `ReverbClient` に残したもの: `_ws` の接続・切断、`_process` の poll と ping、`_notification` での復帰の受け取り、`resumed` シグナル、チャンネル認証の流れ。`MAX_RECONNECT_ATTEMPTS`・`RECONNECT_DELAY_SEC` は `ReverbReconnect` の定数への別名。`HaltReason` は別名にできない（lint の定数名の規則）ので、参照は `ReverbReconnect.HaltReason`（テストの参照先も置き換えた）
- 非公開の変数（`_halt_reason`・`_reconnect_attempts`・`_is_reconnecting`・`_reconnect_timer`）は `_reconnect` の `halt_reason`・`attempts`・`waiting`・`timer` へ、前回の別名（`_auth_http`・`_connection_epoch`・`_guild_https`）は `_auth` の `personal_http`・`epoch`・`guild_https` へ移した。既存テストは、この参照先の置き換えだけ変えた（期待値は変えていない）
- 400 行以下にするため、ファイル冒頭のコメントの整理、受信ハンドラ 2 つの重複する取り出しの 1 行化、`_discard_pending_auth`・`_mark_subscribe_failed` の薄い包みの削除（呼び出しを直接に）、節の区切りコメントの削除も行った（挙動は同じ）
- 検査: `tools/check_dependencies.py` に `F1_EXTRA_FILES` を足し、`reverb_client.gd` を F1 の対象にした（presenter・`app/`・`core/presentation/` 以外で行数を見る唯一のファイル）。許可リストは足していない
- テスト: 新規 `reverb_reconnect_test.gd`、`tools/tests/test_check_dependencies.py` に `test_f1_extra_files`
- 実機: 未確認のまま（`DEVICE_CHECKS.md` は変えていない）

## メール・ホームの Presenter テストを責務ごとのファイルに分ける（クライアント再評価 A4。2026-12）

`mailbox_presenter_test.gd`（834 行）と `home_presenter_test.gd`（808 行）を、テストの内容は変えずに責務ごとのファイルへ再配置した（テスト件数は前後とも 1279 件）。

- メール: 共通の準備（定数・偽の Repository・画面の組み立て・操作の補助）を `mailbox_presenter_suite.gd`（`MailboxPresenterSuite`）に置き、`mailbox_presenter_{list,detail,receive,receive_all,leave}_test.gd` が継承する（一覧・絞り込み／詳細・既読・ロック／受け取り単体／一括受け取り／画面を離れたあと）
- ホーム: 共通の準備を `home_presenter_suite.gd`（`HomePresenterSuite`）に置き、`home_presenter_test.gd`（スタミナ・通貨の表示）と `home_presenter_{layout,nav,notification}_test.gd` が継承する。`home_stamina_popup_test.gd`・`home_nav_layout_test.gd` は従来のまま
- 共通部品を継承の親にする形は `ReverbResumeSuite` と同じ。各ファイルは 190〜270 行で、公開メソッド数の上限（20）に収まるため gdlint の例外指定は外した
- 許可リスト: 変更なし（F1 は tests/ を対象にしない）
