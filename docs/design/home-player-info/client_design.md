# ホーム＋プレイヤー情報 クライアント設計

> 注（client-architecture S3）: Toast は表示だけになり、Reverb の接続・認証・受信は notification の `ReverbClient`、購読の開始は `StartRealtimeUseCase`（`NotificationRealtimeRepository.start`）に移った（`Toast.connect_to_reverb()` と `Toast` の `_on_notification_created` は無くなり、`EventBus.toast_requested` → `notification_received` の順に `AppContext` が出す。`/broadcasting/auth` は `ReverbClient` が自前の `HTTPRequest` で行う）。型・名前は [client-architecture](../client-architecture/client_design.md) 2-3 で変わった。以下の記述は設計当時の名前・構成のまま残す（履歴）。

> 注（client-architecture S5b・S7）: `PlayerState` は辞書でなく型付きで持つ（`sys_player: SysPlayer`、`items`・`wallets`・`staminas: Array[...]`、`diamond: TrxDiamond`。`SysPlayer`・`Trx*` は `core/domain/models/`）。`LoginDataResult` の player 部分は `player: PlayerSnapshot` 1 つにまとまり、`TRX_LIST_KEYS`・`trx_list()`・`is_row_deleted()`・`to_int()` は無くなった。`trx_unit_list`・`trx_equipment_list` は読む処理が無いので保持をやめた。`PlayerState.is_empty()` は「`sys_player` が null か」。`app/app_context.gd` は `app/modules/` に分割した（取得メソッドの名前は変えていない）。型・名前は [client-architecture](../client-architecture/client_design.md) 2-2・2-4 で変わった。以下の記述は設計当時の名前・型のまま残す（履歴）。

- 要件: `Nexus/docs/requirements/home-player-info.md`
- 全体設計: `Nexus/docs/design/home-player-info/overview.md`（決定 Q1〜Q5・Q10〜Q13・D1〜D3、仮置き P1〜P6・U3・U5・U6、未解決 U2・U7）
- サーバー設計（正）: `NexusMobileGameServer-Laravel/docs/design/home-player-info/{db,api,sequence}.md`（login の応答項目は api.md 2 節、X-Platform は 10 節、MstConfig の配信は 6 節、サインアップ時の初期付与は 4 節）
- 前提: [title-to-home のクライアント設計](../title-to-home/client_design.md)（`ApiClient`・login・`master_data` の仕組み。ここには複製せず、差分だけ書く）
- 決定: `Nexus/docs/adr/0002-client-clean-architecture-ddd-lite.md`（3 層・master_data 共有モジュール）

> 改訂（2026-12-06、design-change）: **ホームは、最上段に [レベル][スタミナ（左寄せ）] … [コイン][ダイヤ（右寄せ）]（名前・ID は表示しない）、左右に導線の縦の列（右: 上からログインボーナス→メール、左: 上からお知らせ→通知）、スタミナ・コイン・ダイヤはアイコン＋数値だけ（文字ラベルなし）、導線はアイコンだけ、という形に変わる**（決定: 人の指示。配置の未決部分・ノードのパス・既存テストと e2e への影響は **10 節**）。**1-2 の図・1-3 の各行・K2・8-3 のケース 1 の「縦に積む 3 つの枠・下に文字の導線 3 つ」の記述は 10 節が置き換える**（実装 PR で本文も直す）。

> 改訂（2026-11-14、人の指示）: login 応答のダイヤ（有償）は `trx_diamond_list`（一覧）ではなく **`trx_diamond`（X-Platform の platform の 1 行のオブジェクト）**。行が無いときは `null`（サーバー設計の更新 PR に従う。仮置き）。このため「端末の platform の行を選ぶ処理」と「全行の合計」は無く、platform はダイヤの行の選択には使わない（`X-Platform` ヘッダー用にだけ決める）。

## 0. 現状の確認結果（設計の前提）

| # | 確認したこと | 場所 |
| --- | --- | --- |
| a | ホームはプレイヤー ID だけを出す（`HomePresenter` は `GetPlayerIdUseCase` だけを使う）。`home.tscn` は `CenterContainer` の中央寄せのパネル 1 つ（幅 800）。名前・レベル・スタミナ・通貨は保持のみで出していない | `contexts/player/presentation/home/` |
| b | `PlayerState` は `sys_player`（辞書）と `trx_lists`（6 種。`trx_diamond_list` を含む）を辞書のまま持つ。`ApplyLoginDataUseCase` が 6 種を空配列で補って置き換える。`LoginResponse` は `JsonReader` で null・欠落を `[]` / `{}` にする | `player/domain/`、`login/data/api/login_response.gd` |
| c | `ApiClient` は `_build_headers()` で `Authorization`・`X-Master-Hash`・`X-Unique-Request-Identifier` だけを付ける。`X-Platform` は無い。OS の判定は `auth_api_repository.gd` が `OS.get_name()` を device_info に使うだけ | `core/data/http/api_client.gd` |
| d | **U3 の答え（実行で確認）**: 成功応答の `ApiResult.headers` は `"Name: value"` の配列として保持され、`Date` ヘッダーも失われない（`_classify` → `make_ok(status, data, headers)`）。開発サーバー（nginx）の `GET /auth/version` は `Date: Sat, 14 Nov 2026 02:41:23 GMT` を返す（`curl -I`。読み取りのみ）。login（POST）の応答でも同じ nginx が付ける見込みだが、login 自体の実測は S5 で確かめる（確認手順 8-3 のケース 2）。**サーバー変更は要らない** | 実行（curl）、`api_client.gd:_classify` |
| e | Godot の `Time.get_unix_time_from_datetime_string("2026-11-14 02:03:19")` は空白区切りの `Y-m-d H:i:s` を解釈し、UTC の UNIX 秒（1794621799）を返す（Godot 4.7.2 で実行して確認）。**解釈できない文字列は 0 を返す**（例外にならない）ので、書式を先に検査する | 実行（headless スクリプト） |
| f | `master_data` の `MasterDatabase.REQUIRED_TABLES` は `mst_gacha` / `mst_unit` / `mst_equipment` の 3 つ。同梱 `data/master.db` も同じ 3 テーブル（と `__l10n`）だけで、`mst_player_level`・`mst_config` は無い。更新 DB は version の `tables` をすべて開くので、配信に両方があれば追加の実装なしで同じ接続の仕組みに載る。`select_rows` は、テーブルを持つ DB が無いとき空配列を返す | `master_data/data/local/master_database.gd` |
| g | `Toast`（Reverb）の `/broadcasting/auth` は `ApiClient` を通らず、サーバーの `maintenance` グループ外（X-Platform 不要）。規約の本文取得と配信ファイルの取得は `ApiClient.download()`（`_send_http` を直接呼ぶ。API のホストではないものを含む） | `core/presentation/toast.gd`、`api_client.gd:download` |
| h | e2e ドライバーはホームに入って 2 秒（+ `--e2e-dwell`）で終了し、`E2E_RESULT: OK player_id=...` だけを出す。ホームの値は検証していない | `debug/e2e_driver.gd` |

## 1. 画面・シーン構成と遷移

### 1-1. 遷移

遷移は変えない（タイトル → 規約 → ログインボーナス → ホーム。title-to-home 1-1）。ホームは `SceneRouter.goto_home()` で開き、**開くたびに通信しない**（Q2。login の値とローカルのマスターだけで描く）。**メールのボタンは mailbox 機能でメール画面へ遷移する**（`SceneRouter.goto_mailbox()`。`docs/design/mailbox/client_design.md` 2 節）。**お知らせのボタンは information 機能でお知らせ一覧へ遷移する**（`SceneRouter.goto_information()`。`docs/design/information/client_design.md` 2 節）。未読バッジは、login で受け取った一覧と端末の既読から**有無だけ**（数字なし）を出す。メールの未読バッジの数字は別機能のまま（メールの未読数を取る軽い API が無い。mailbox 要件の対象外・R4）。

### 1-2. シーン構成（縦長 1080x1920。`project.godot` の `window/size` と一致）

`home.tscn` を作り直す（ルートの `Control` に `HomePresenter` を付けるのは今と同じ。`BgVideo` も残す）。中央寄せの小さなパネルをやめ、**上から「プレイヤー」「スタミナ」「通貨」、下に導線**の縦並びにする。見た目の作り込み（アイコン・演出）は対象外なので、既存の `casual_theme.tres` とラベル・`PanelContainer` だけで組む。

```
Home (Control, HomePresenter)
├─ BgVideo (VideoStreamPlayer)                      背景（今のまま）
├─ StaminaTimer (Timer, 1.0 秒, one_shot=false)     スタミナ表示の更新（3-4）
└─ Margin (MarginContainer)                         全面。左右 48px、上下は 96px + 端末のセーフエリア
   └─ Root (VBoxContainer, separation 32)
      ├─ PlayerPanel (PanelContainer)               プレイヤー
      │  └─ VBox
      │     ├─ NameLabel          font 56   「名前なし」を含む
      │     └─ Row (HBox)
      │        ├─ IdLabel         font 36   「ID: ABCD1234」（左、expand）
      │        └─ LevelLabel      font 48   「Lv.12」（右）
      ├─ StaminaPanel (PanelContainer)              スタミナ
      │  └─ VBox
      │     ├─ StaminaTitle       font 36   「スタミナ」
      │     ├─ StaminaValueLabel  font 72   「42 / 50」
      │     └─ （回復タイマーは常時表示しない。10-2a: タップのポップアップ `StaminaPopupLayer/StaminaPopup/StaminaRemainLabel`）
      ├─ CurrencyRow (HBoxContainer, 等幅 2 つ)     通貨
      │  ├─ CoinPanel     └ CoinTitle「コイン」(36) / CoinValueLabel(56)
      │  └─ DiamondPanel  └ DiamondTitle「ダイヤ」(36) / DiamondValueLabel(56)
      ├─ Spacer (Control, size_flags_vertical = EXPAND)  余白（将来のメイン領域）
      └─ NavRow (HBoxContainer, 等幅 2 つ, 各ボタン 高さ 160 以上)
         ├─ MailButton (Button「メール」)   └ MailBadge (PanelContainer 56x56, 右上に重ねる。数字なし)
         └─ NoticeButton (Button「お知らせ」) └ NoticeBadge (同上。未読のときだけ出す赤い丸)
```

- 数値・ID・名前は 1080 幅でも折り返さず、はみ出すときは**フォントを下げずに省略記号で省略（`text_overrun_behavior = TRIM_ELLIPSIS`）**にする（名前は 8 文字想定、コインは 8 桁・ダイヤは 6 桁〔どちらも頭打ち「+」付き。2026-12-14。10-0〕の桁区切り付きまで確認手順 10-8 のケース 13 で見る）。
- タッチ対象のボタンは高さ 160 以上（親指で押せる大きさ。**ここは旧の記述で、導線のボタンは 144×144〔10-2〕、最上段の「+」は見た目の直径 40 で押す領域を別に決める〔10-7 の H-U22〕**）。下端は端末のセーフエリア（ホームバー）を避ける。セーフエリアは `DisplayServer.get_display_safe_area()`（**物理ピクセルの `Rect2i`**）から presenter が `Margin` のオフセットに反映する。`project.godot` は 1080x1920・`stretch/mode=canvas_items` で、レイアウトの値はビューポート座標なので、**ウィンドウサイズ（`DisplayServer.window_get_size()`）に対するビューポートサイズ（`get_viewport().get_visible_rect().size`）の比**で物理ピクセルからビューポート座標へ変換してから余白に足す（上の余白 = 変換した `safe.position.y`、下の余白 = 変換した `window.y − safe.end.y`。そのまま足すと余白が実際の何倍にもずれる）。変換は presenter ではなく純粋関数（`SafeAreaMargins.to_viewport(safe, window_size, viewport_size)` のような小さなヘルパー）にして単体テストする。エディタ・デスクトップでは安全領域が全面と同じで余白は 0。値は仮置きで、実機・シミュレーターで調整する（9 節 E6）。
- 未読バッジ（Q10）: 数字は出さない。**輪郭だけの小さな円**を右上に置く（バッジの位置と大きさを決めるための枠）。後続の機能が数字を入れるときは `MailBadge` の中に `Label` を足す。
- **メールのボタンを押すと `goto_mailbox()`、お知らせのボタンを押すと `goto_information()`**（ログインボーナスのボタンと `_is_leaving` を 3 つで共有して連打を 1 回にする）。`NoticeBadge` は未読のとき塗りの赤い丸（数字なし）、無いとき非表示（`reload()` のたびに `HasUnreadInformationUseCase` で決める。通信しない）。`MailBadge` は枠のまま。押下の見た目はテーマのまま。

### 1-3. 項目ごとの表示と状態

表示の文字列を作るのは presenter（`HomeText` のような `presentation` の小さなヘルパーに分けてよい。単体テストしやすくする）。値の決定は domain（2 節）。

| 項目 | 通常 | 欠けているとき |
| --- | --- | --- |
| 名前 | `sys_player.name` | null・空文字 → **「名前なし」**（Q7） |
| ID | 「ID: ＋ `my_id`」 | 未ログイン → 「ログインしていません」を名前の位置に出し、ID・レベル・スタミナ・通貨は「-」（この画面にログイン前に来るのは直接起動の検証だけ。D4 により通常の経路では起きない） |
| レベル | 「Lv.＋整数」 | `level` が無い → 「Lv.-」 |
| スタミナ | 「現在値 / 最大値」。回復タイマー（残り時間）は**常時表示しない**。スタミナをタップするとポップアップで「次の回復まで mm:ss」（1 時間以上は h:mm:ss。最大値のときは「スタミナは満タンです」。10-2a） | 下の表 |
| コイン | `trx_wallet_list` の `mst_item_id` が `coin` の行の `free_amount`（Q13。`gold` は出さない）。桁区切りあり（「1,000」。仮置き） | **行が無い → 0**（api.md 2.4。残高なしは行が無い） |
| ダイヤ | **有償 + 無償の合計**（4 節）。桁区切りあり | `trx_diamond` が null・欠落 → 有償 0・暫定の無償 0。`free_diamond` の行が無い → 0 |
| 導線 | メール・お知らせのボタンとバッジ（お知らせは未読のときだけ赤い丸。メールは枠） | - |

**スタミナの状態**（P1: `trx_stamina_list` の `type` が `normal` の行だけを使う。`raid` / `pvp` / `event` は無視）:

| 状態 | 条件 | 現在値 / 最大値 | 残り時間（ポップアップに出す。10-2a。「なし」は満タン・不明の文） | 回復の計算 |
| --- | --- | --- | --- | --- |
| スタミナ行なし | `normal` の行が無い（既存プレイヤー。Q9・Q18） | 「-」 | なし | しない |
| 読み込み前 | 未ログイン（`PlayerState` が空） | 「-」 | なし | しない |
| 通常 | 最大値・回復間隔・倍率が使える | 計算した現在値 / 最大値 | あり（最大値未満） | する |
| 最大値 | 現在値 >= 最大値 | 「50 / 50」 | なし | しない（3 節。最大値判定が先） |
| **最大値超過** | 現在値 > 最大値（レベルアップ時の加算。Q11） | **丸めず「55 / 50」** | なし | しない |
| **最大値が分からない**（U2） | `mst_player_level` が読めない（配信なし・更新失敗・該当レベルの行なし。最大レベル 100 超を含む） | 「42 / --」（現在値だけ。login 時点の値のまま） | なし | **しない**（最大値で止められないため。起点の現在値を勝手に増やさない） |
| **回復間隔が分からない**（P5） | `mst_config` に `stamina_recovery_interval_seconds` が無い・整数でない・1 未満 | 「現在値 / 最大値」（login 時点の値のまま） | なし | しない |
| 起点が読めない | `last_recovery_at` が `Y-m-d H:i:s` でない・`recovery_rate_multiplier` が数値でない・0 以下 | 「現在値 / 最大値」（login 時点の値のまま） | なし | しない |

通信の失敗・読み込み中の表示は発生しない（ホームは通信しない）。読み込み前は未ログインだけ。

## 2. 構成と変更するファイル

構成の方針は `.claude/architecture.md`。内部設計は層の分担と責務まで書き、細部は S5 で決める。

### 2-1. 層の分担（要点）

| 層 | 責務 |
| --- | --- |
| presentation（`player/presentation/home/`） | `HomePresenter` が UseCase 2 つを呼び、ラベルへ反映する。`StaminaTimer`（1 秒）の tick と復帰通知で `GetStaminaDisplayUseCase` を呼び直す。`master_data_loaded`（マスター更新）で `GetHomeSummaryUseCase` を呼び直す。計算・判定はしない |
| domain（`player/domain/`） | 表示用の値（`HomeSummary`・`StaminaSource`・`StaminaDisplay`）、**回復の純粋関数**（`StaminaRecovery`）、ダイヤ合計の純粋関数（`DiamondTotal`。ともに `domain/services/`。K9）、UseCase 2 つ。`Node`・`HTTPRequest`・`FileAccess` に依存しない |
| domain（`master_data/domain/`） | `MstPlayerLevel`・`MstConfig` の読み取りモデルと Repository の契約。**読み取りのみ**（ルール・計算は置かない） |
| data | `master_data/data/` に SQLite の実装。`player/data/` は変更なし（メモリ保持）。`login/data/` が login 応答から `trx_diamond` とサーバー時刻のオフセットを取り出す。`core/data/` が `X-Platform` の付与と `Date` の解釈 |

F9（クライアントは独自の計算を足さない）の例外は 2 つだけ: **スタミナの自然回復の表示**（H5・Q4・Q5）と**ダイヤの合算**（D3）。どちらも表示専用で、結果をサーバーへ送らず、保持データも書き換えない。

### 2-2. 追加・変更するファイル

| 区分 | 場所 | 内容 |
| --- | --- | --- |
| 追加 | `master_data/domain/entities/mst_player_level.gd`、`mst_config.gd` | 読み取りモデル。`MstPlayerLevel`: `level`・`required_exp`・`max_stamina`（整数）。`MstConfig`: `id`・`value`（文字列のまま）・`value_type`、`value_as_int() -> int`（`value_type` が `int` で整数に読めるときだけその値、他は -1。**配信される型の読み取りだけで、「0 以下は無効」の判断は UseCase が行う**） |
| 追加 | `master_data/domain/repositories/mst_player_level_repository.gd`、`mst_config_repository.gd`（契約） | `get_by_level(level: int) -> MstPlayerLevel`（無ければ null）、`get_by_id(id: String) -> MstConfig`（無ければ null）。DB が開けない・テーブルが無いときも null（例外にしない）。UseCase のテストで偽物に差し替えるので契約を作る |
| 追加 | `master_data/data/repositories/local_mst_player_level_repository.gd`、`local_mst_config_repository.gd` | `MasterDatabase.select_rows()` で読む（`mst_unit` の実装と同じ作り。キャッシュは持たない）。列は `mst_player_level`: `deploy_key, level, required_exp, max_stamina`、`mst_config`: `deploy_key, id, value, value_type`（api.md 6.5）。NULL は既定値（D3 と同じ考え方） |
| **変更しない** | `MasterDatabase.REQUIRED_TABLES`・同梱 `data/master.db` | 7 節。両テーブルは**必須にしない・同梱しない**（U2 の仮置き） |
| 追加 | `player/domain/entities/stamina_source.gd`（`StaminaSource`） | 回復計算の起点（login 時点の値。不変）: `current`・`recovered_at_unix`（`last_recovery_at` の UNIX 秒。読めなければ -1）・`rate_x100`（`recovery_rate_multiplier` を 100 倍した整数。読めなければ 0）・`max_stamina`（分からなければ -1）・`interval_seconds`（分からなければ 0）・`is_present`（`normal` の行があるか） |
| 追加 | `player/domain/entities/stamina_display.gd`（`StaminaDisplay`） | 表示値: `current`・`max_stamina`（-1 は不明）・`seconds_to_next`（-1 は出さない）・`is_present`。計算の結果で、保持しない |
| 追加 | `player/domain/services/stamina_recovery.gd`（`StaminaRecovery`） | **回復の純粋関数**（3 節）`static func calculate(source: StaminaSource, now_unix: int) -> StaminaDisplay`。状態を持たず `now` を引数で受ける（単体テストが時計に依存しない） |
| 追加 | `player/domain/services/diamond_total.gd`（`DiamondTotal`） | **ダイヤ合計の純粋関数**（4 節）`static func calculate(trx_diamond: Dictionary, trx_item_list: Array) -> int`。`is_delete` を真偽値・0/1 のどちらでも読む |
| 追加 | `player/domain/entities/home_summary.gd`（`HomeSummary`） | ホームの表示値の束: `is_logged_in`・`player_name`（null は空文字）・`player_id`・`level`（無ければ -1）・`coin`・`diamond_total`・`stamina_source`。画面の文字列は持たない |
| 追加 | `player/domain/entities/player_resource_ids.gd`（`PlayerResourceIds`） | U6 の定数: `COIN = "coin"`、`FREE_DIAMOND = "free_diamond"`、`STAMINA_TYPE_NORMAL = "normal"`、`STAMINA_RECOVERY_INTERVAL_KEY = "stamina_recovery_interval_seconds"`。サーバーの `mst_item.id`・`MstConfigKey` と一致させる二重管理（仮置き。コメントにサーバーの定義の場所を書く） |
| 追加 | `player/domain/use_cases/get_home_summary_use_case.gd` | `handle() -> HomeSummary`。`PlayerRepository.current()` と `MstPlayerLevelRepository`・`MstConfigRepository` から組み立てる（マスターは**ここで 1 回読む**。tick ごとに SQLite を引かない）。ホームを開いたときと `master_data_loaded` のときに呼ぶ |
| 追加 | `player/domain/use_cases/get_stamina_display_use_case.gd` | `handle(source: StaminaSource) -> StaminaDisplay`。`Clock` と `PlayerState` のサーバー時刻オフセットから `now_unix` を作り、`StaminaRecovery.calculate` を呼ぶだけ。tick・復帰のたびに呼ぶ |
| 追加 | `core/domain/clock.gd`（契約 `Clock`）、`core/data/clock/system_clock.gd`（`SystemClock`） | `now_unix() -> int`（端末の UTC の UNIX 秒）。実装は `Time.get_unix_time_from_system()`。デバッグ専用に `skew_seconds` を足せる（e2e の `--e2e-clock-skew`。製品では 0）。e2e が触れるよう `AppContext` に `debug_clock() -> SystemClock` を足す（`debug_auth_token_repository()` と同じ扱い。製品の画面は使わない） |
| 変更 | `player/domain/entities/player_state.gd` | `TRX_LIST_KEYS` から `trx_diamond_list` を外して **5 種**にし、**単数の `trx_diamond: Dictionary`**（無いとき `{}`）を足す。`server_time_offset_seconds: int`（既定 0）と `has_server_time: bool`（既定 false）を足す。`user_id()` などは変えない。**`is_empty()` は `sys_player` と `trx_lists` だけを見る（`trx_diamond` は含めない）**: ログイン後は `sys_player` が非空で足りる |
| 変更 | `player/domain/use_cases/apply_login_data_use_case.gd` | 入力に `trx_diamond: Dictionary`・`server_time_offset_seconds: int`・`has_server_time: bool` を足す（6 節）。再取得はしない（Q2） |
| 変更 | `player/presentation/home/home_presenter.gd`・`home.tscn` | 1-2・1-3 のとおり。`setup()` は 2 つの UseCase と `master_data_loaded` の購読元を受ける形にする（テストは偽物を渡す）。**`_exit_tree` でシグナルを切断し、`StaminaTimer` を止める** |
| 変更 | `login/data/api/login_response.gd`、`login/domain/entities/login_data_result.gd` | `trx_diamond`（`JsonReader.get_dict`）と、サーバー時刻のオフセット（`server_time_offset_seconds`・`has_server_time`）を足す。**`LoginDataResult._init` の引数に `trx_diamond: Dictionary`・`server_time_offset_seconds: int`・`has_server_time: bool` を足す**（既定値を付けて既存の呼び出し・テストを壊さない）。`TRX_LIST_KEYS` から `trx_diamond_list` を外す |
| 変更 | `login/data/repositories/login_api_repository.gd` | `Clock` を受け取り、応答の `Date` から `offset = サーバー時刻 − 端末時刻` を作る（3-3）。`login_use_case.gd` は値を `ApplyLoginDataUseCase` へ渡す |
| 追加 | `core/data/http/http_date.gd`（`HttpDate`） | `static func parse_to_unix(text: String) -> int`（RFC 7231 の `Sat, 14 Nov 2026 02:41:23 GMT` を UNIX 秒に。読めなければ -1）。`ApiClient` に `static func find_header(headers, name) -> String`（大文字小文字を区別しない。`has_master_update_required` と同じ走査）を足す |
| 変更 | `core/data/http/api_client.gd` | `X-Platform` の付与（5 節）。version など除外ルートを含め、`_build_headers()` の 1 か所で付ける |
| 変更 | `core/data/config/api_config.gd` | `platform()` を足す（5 節）。環境変数 `NEXUS_PLATFORM` → `[nexus] platform` → OS 既定 |
| 変更 | `app/app_context.gd` | 新しい Repository・UseCase・`Clock` の生成と、取得メソッド（`get_home_summary_use_case()` など）。`GetPlayerIdUseCase` は通知の購読（Toast）が使っているので残す |
| 変更 | `debug/e2e_driver.gd` | 8-2 の引数を足す。`E2E_RESULT: OK` にホームの値を出す |
| 変更 | `tests/` | 8-3。既存の `api_client_test.gd`・`login_response_test.gd`・`apply_login_data_use_case_test.gd`・`home_presenter_test.gd`・`debug/verify_auth_login.gd`（`PlayerState.TRX_LIST_KEYS` を使う）を新構成に合わせる |
| 変更 | `tools/prepare_release_project.py` | **変更不要の見込み**: 新規ファイルは `contexts/`・`master_data/`・`core/` の下で、製品の複製に含まれる分類に既に入る。`debug/` 側の追加（e2e の引数）は `EXCLUDE` 済み。S5 で `make check-release` を通して確かめる（9 節） |

依存の向き: `player` → `master_data/domain`（読み取りの契約）は許可、presenter が `check_master_data_use_case().master_data_loaded` を購読するのは「他コンテキストの公開 UseCase」の使い方で許可（architecture.md 2 節）。`player` は `login` の中身を知らない（login が `ApplyLoginDataUseCase` へ値を渡す今の形のまま）。

## 3. スタミナの表示

### 3-1. 式と置き場所（`StaminaRecovery.calculate`）

サーバーの式（api.md 8 節・overview 8 節 Q4・Q5 の影響）と同じ値を使い、**整数だけで計算する**（浮動小数の誤差で 1 点ずれないように。倍率 `"1.00"` を 100 倍の整数にする）。

入力: `StaminaSource`（起点。login 時点の `current_stamina`・`last_recovery_at`・倍率・最大値・回復間隔）と `now_unix`（サーバー時刻に補正した現在の UNIX 秒。3-3）。

1. **回復できない条件を先に判定する**（ここで返す）: `is_present` が偽 / 最大値が分からない（-1）/ 回復間隔が 0 / 倍率が 0 / 起点の時刻が読めない（-1）→ 現在値は起点のまま、`seconds_to_next = -1`（1-3 の表）
2. **最大値以上なら回復しない**（`current >= max_stamina`）: 現在値は起点のまま（丸めない。Q11）、残り時間なし。**この判定が経過時間の計算より先**。サーバーは最大値のとき `last_recovery_at` を進めない（経過が大きいまま）ので、先に判定しないと存在しない回復を足してしまう（api.md 2.3）
3. `elapsed = max(0, now_unix − recovered_at_unix)`（端末時計が過去へずれても負にしない）
4. `points = elapsed × rate_x100 ÷ (interval_seconds × 100)`（整数の切り捨て。サーバーの `floor(経過秒 × 倍率 ÷ 間隔)` と同じ）
5. `current = min(起点の current + points, max_stamina)`（途中で最大値に達したらそこで止める）
6. `current >= max_stamina` なら `seconds_to_next = -1`（最大値で残り時間を消す）。そうでなければ `seconds_to_next = ceil((points + 1) × interval_seconds × 100 ÷ rate_x100) − elapsed`（次の 1 点が入る時刻までの秒。整数の切り上げ。必ず 1 以上）

**二重加算にならない理由**: サーバーが login 応答の時点までの回復を `current_stamina` に足し、`last_recovery_at` をその分だけ進めて返す（余りの秒が残る。overview 8 節 Q4・Q5 の影響 1）。クライアントは**その 2 値を起点として一度だけ保持し、毎回その起点から `now` までを計算する**。計算結果を起点に書き戻さない（`StaminaSource` は不変）ので、tick を何回繰り返しても、画面を開き直しても同じ値になる。保持した `PlayerState` も書き換えない。

端数・倍率の丸め: 倍率は小数 2 桁の文字列（`"1.50"`）を `roundi(to_float() × 100)` で整数にする（`"1.00"` → 100）。残り時間は秒の整数で、`mm:ss`（1 時間以上は `h:mm:ss`）に直すのは presenter。倍率が 1 でも回復 1 点の秒数が割り切れない（例 間隔 300・倍率 1.50 → 200 秒）場合は上の切り上げで足りる。「満タンまでの時間」は出さない（Q4 は次の回復までだけ）。

### 3-2. 値の出どころ

| 値 | 出どころ | 読む時点 |
| --- | --- | --- |
| 現在値・`last_recovery_at`・倍率 | `PlayerState.trx_list("trx_stamina_list")` の `type == "normal"` の行（P1。`is_delete` が真なら無いものとして扱う） | `GetHomeSummaryUseCase`（ホームを開いたとき） |
| 最大値 | `MstPlayerLevelRepository.get_by_level(sys_player.level).max_stamina`（行が無ければ -1）。式 `50 + (level − 1) × 2` は持たない（Q3） | 同上と `master_data_loaded` のとき |
| 回復間隔 | `MstConfigRepository.get_by_id("stamina_recovery_interval_seconds").value_as_int()`。1 未満・-1 なら 0（Q12。定数で持たない。P5 のクライアント側） | 同上 |

`last_recovery_at` は先に正規表現 `^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$` で書式を確かめてから `Time.get_unix_time_from_datetime_string()` に渡す（0 を返す失敗と区別するため。0-e）。値は **UTC として読む**（api.md 3.2 のとおり印が付かない）。JSON の数値は float で来るので `current_stamina` は `int()` に直す。

### 3-3. 時刻の基準（U3）

`now_unix = 端末の UTC の UNIX 秒（Clock）+ server_time_offset_seconds`。端末時計がずれていても、ログイン時点のサーバー時刻に合わせる。

- **オフセットの作り方**: login の応答の `Date` ヘッダーを `HttpDate.parse_to_unix` で UNIX 秒にし、`offset = サーバー時刻 − 応答を受け取った時点の端末時刻（Clock）`。`Date` は秒の精度（切り捨て）で、通信の遅延も含むので、誤差は 1〜数秒。回復間隔（既定 300 秒）に対して許容する（仮置き。回復の「1 点が入る瞬間」が数秒ずれうる）。
- **`Date` が無い・読めない**: `has_server_time = false`・オフセット 0 とし、端末時計だけを使う（U3 の仮置き）。ログに警告を 1 回出す。
- **端末の時計を使う理由**: ホームを開いている間とバックグラウンド中の経過を同じ時計で測るため。単調時計（`Time.get_ticks_msec`）はモバイルのスリープ中に止まりうるので使わない（P4 の復帰時の経過が欠ける）。
- **ログ**: オフセットを作れたときも 1 行出す（`サーバー時刻のオフセット: N 秒`。秒数だけで、トークン・本文は出さない）。e2e は同じ値を `E2E_RESULT` の `offset=` にも出す。
- **オフセットは login のたびに更新**する（`PlayerState` と同じ寿命。メモリのみ・`session_expired` で消える）。他の API の応答の `Date` では更新しない（本機能では login の値だけ。必要が出たら別機能で `ApiClient` 側で一括更新する）。
- 開発では端末とサーバーが同じマシンなので、ずれは 0 になる。ずれの補正は `--e2e-clock-skew`（8-2）で確かめる。

### 3-4. 更新の頻度とバックグラウンド復帰（P4）

- **1 秒に 1 回**（`StaminaTimer`、`wait_time = 1.0`）で `GetStaminaDisplayUseCase` を呼び、スタミナのラベルだけを更新する（スタミナのポップアップが開いている間は、その文も同じ呼び出しで更新する。10-2a。毎フレームにしない。残り時間が秒刻みなので 1 秒で足りる）。通貨など他のラベルは tick で触らない。
- **止める条件**: `StaminaDisplay.seconds_to_next == -1`（最大値・計算できない・行なし）のときは `StaminaTimer` を止める（無駄に起こさない）。復帰やマスター更新で状態が変わったら再計算し、必要なら再開する。ホームを離れたら（`_exit_tree`）止める。
- **復帰時（P4）**: `NOTIFICATION_APPLICATION_RESUMED`（アプリがバックグラウンドから戻った）と `NOTIFICATION_APPLICATION_FOCUS_IN` を `_notification` で受け、**端末の現在時刻でその場で計算し直す**（経過した分を一度に反映する）。バックグラウンド中は更新しない（タイマーは止まっているか、動いても画面に出ない）。この復帰処理の通知名・発火は実機・シミュレーターで確かめる（9 節。デスクトップのヘッドレスでは再現できない）。
- 表示値は毎回「その時点の `now`」から求める（`StaminaTimer` の遅れがあっても積み上がらない）。

### 3-5. マスターが更新されたとき

`master_data_loaded`（マスターの切り替え後）を受けて `GetHomeSummaryUseCase` を呼び直し、`StaminaSource` の最大値・回復間隔を差し替える。「最大値が分からない」から「分かる」へ変わる経路（初回に更新が間に合わなかった場合の回復）もこれで拾う（title-to-home 5 節の `X-Master-Update-Required` の更新が起動後に完了したとき）。版ずれ（U5）による login 応答とのずれは、次の login で直る（許容）。

## 4. 通貨の表示

### 4-1. Coin

`trx_wallet_list` の `mst_item_id` が `PlayerResourceIds.COIN`（`"coin"`）の行の `free_amount`（Q13）。`is_delete` が真の行は無いものとして扱う。行が無ければ 0。`paid_amount` は足さない（`gold` など他の行は見ない）。数量は `int()` に直す。

### 4-2. ダイヤの合計（D1〜D3・Q14・P6）

> **追従（free-diamond-item 実装済み）**: 暫定項 `trx_diamond.free_amount` は廃止され、合計は「有償 `trx_diamond.paid_amount` + 無償 `trx_item_list` の `free_diamond`」だけになった（`free_amount` のキーが来ても足さない）。正は [free-diamond-item のクライアント設計 2 節](../free-diamond-item/client_design.md)。以下の暫定項・二重カウントの記述は移行期間の経緯。

ダイヤの元は 3 か所に分かれる。login の応答（api.md 2.5・2.6・4 節）:

| 元 | 中身 | 現在 | 別機能 free-diamond-item の完了後 |
| --- | --- | --- | --- |
| `trx_diamond.paid_amount` | 有償 | **端末の platform の 1 行**（`X-Platform` の値の行。他 platform の行は返らない。無ければ `trx_diamond` が `null`） | 変わらない |
| `trx_diamond.free_amount` | 無償（暫定）。ログインボーナスの `free_diamond` などの付与先（サーバーは付与の既定 platform を `X-Platform` の値にするので、端末の行に入る） | あり | **廃止され、キーが応答から消える**（D4） |
| `trx_item_list` の `mst_item_id == "free_diamond"` の行の `free_amount` | 無償。サインアップ時の初期付与 50 がここに入る（`trx_diamond` には入らない） | 初期付与の分だけ | すべての無償がここに集約 |

**足す規則（これだけ）**:

```
有償   = trx_diamond.paid_amount                      （trx_diamond が null・{}・キー無し → 0）
無償   = trx_diamond.free_amount                      （キーが無い・null → 0。暫定の項）
       + Σ trx_item_list[mst_item_id == "free_diamond"].free_amount   （is_delete が真の行は除く。行が無い → 0）
合計   = 有償 + 無償
```

- `trx_item_list` の `free_diamond` の行の **`paid_amount` は足さない**（有償は `trx_diamond` だけ。同じ値を 2 経路で足さない）。`trx_diamond` に platform は無関係（応答がすでに端末の行だけ。**クライアントは platform でダイヤの行を選ばない**）。
- **二重カウントにならない理由**: 無償の 2 つの置き場（`trx_diamond.free_amount` と `trx_item_list` の `free_diamond`）は、サーバーの書き込み経路が分かれていて**同じ無償ダイヤを両方に載せない**（初期付与の 50 は `trx_item` だけ・ボーナスなど既存の付与は `trx_diamond.free_amount` だけ。api.md 4 節・db.md 8.6、D4）。別機能 free-diamond-item は既存の無償を `trx_item` へ**移して**から `trx_diamond.free_amount` の列を削除する（D4）ので、移行の後は暫定の項が自然に 0 になり、**コードの変更なしで正しい合計のまま**（暫定の項の削除は掃除）。overview 8 節の 4（切り替えは小さな追従）の実体は「暫定の項を消す」だけ。
- 「`trx_item` の `free_diamond` だけを足す」と現在は既存・ボーナスの無償が消え、「`trx_diamond` だけ」と新規ユーザーの初期 50 が出ない。**どちらかの置き換え方式にせず、キーが在るかで足す**のが安全。
- **別機能 free-diamond-item への申し送り（二重カウント回避の前提。人の決定 D4）**: 既存の無償の移行は **`trx_item` の `free_diamond` へ移して `trx_diamond.free_amount` の列を削除する。コピーして残さない**。残すと同じ無償を 2 回足す。この前提が崩れる設計になったら、クライアントの合算規則（4-2）を先に直す。
- **P6 との関係（人の決定 D1）**: overview の P6 の「暫定の無償は `trx_diamond` の `free_amount`」は、サーバー設計 db.md 8.6・api.md の暫定の注記（`trx_diamond.free_amount` ＋ `trx_item` の `free_diamond`）に従って読む。無償ダイヤは `trx_item` の `free_diamond` で管理し（D1）、サインアップ時の初期 50 もそこに入るため、暫定でも `trx_item_list` の `free_diamond` を足す。
- 表示は合算で、サーバーのダイヤ消費の判定（`DiamondService` は `trx_item` を見ない。db.md 8.6）とは食い違う。新規ユーザーはダイヤ 50 と表示されても、ガチャの消費は残高 0 になる。クライアントでは直さない。

## 5. X-Platform ヘッダー（サーバー api.md 10 節）

### 5-1. 付与

`ApiClient._build_headers()` の 1 か所で、**`ApiClient` を通る全リクエストに `X-Platform: <値>` を付ける**。

| 呼び出し | 付ける | 理由 |
| --- | --- | --- |
| ゲーム API（`request()` の全部: sign_up / sign_in / login / agreement など） | 付ける | 必須（欠落は 299 / 99003）。サーバーの `POST /auth/version`（認証済み）も必須だが、**クライアントは使わない**（version は GET のみ） |
| `/auth/refresh_token`（`ApiClient` が `_send` で送る） | 付ける | `maintenance` グループ内で必須。`_send` を通るので同じ場所で付く |
| `GET /auth/version`（`master_data` のバージョン確認） | **付ける**（任意だが付けて害は無い。分岐を増やさないため一律） | 除外ルートだが付けるのは自由（api.md 10.2） |
| 配信ホストのダウンロード・規約本文（`ApiClient.download()`） | **付けない**（今のまま `_send_http` を直接呼び、独自のヘッダーだけ） | API ではない（配信ホストは ADR 0001 のクライアント設定の別ホスト）。platform を他ホストへ送らない |
| Toast の `/broadcasting/auth` | 付けない（変更なし） | `maintenance` グループ外で不要。`ApiClient` を通らない |

- **署名には含めない**（Q23）。sign_up の署名は今のまま（`AuthApiRepository` の署名関数は変えない）。`extra_headers` の署名ヘッダーと `X-Platform` が重ならない。
- `X-Platform` は 1 起動の間で変わらないので、`ApiClient` は `ApiConfig.platform()` を**組み立て時に 1 回**受け取って持つ（`configure()` と同じ要領。テストは値を差し替えられる）。

### 5-2. 値の決め方（`ApiConfig.platform()`）

`ApiConfig` の他の設定と同じ順（上が優先）:

1. 環境変数 `NEXUS_PLATFORM`
2. `project.godot` の `[nexus]` の `platform`
3. OS の既定: `OS.get_name()` が `"iOS"` → `Apple`、`"Android"` → `Google`、**それ以外（macOS・Windows・Linux・エディタ・Web）→ `Apple`**（デスクトップの開発・e2e の既定。サーバーの付与の既定と開発シードが `Apple` なので揃える。仮置き）

- 許可値は `Apple` / `Google`（完全一致）。上書きの値は前後の空白を除き**大文字小文字を区別せず**正規形に直す（`google` → `Google`）。それ以外（`iOS`・空文字など）は**警告を出して OS の既定に戻す**（誤った値を送って全 API が 99003 になるのを避ける。サーバーは不正値を拒否する）。OS 名から決める部分は引数で OS 名を受ける純粋関数（`platform_from_os_name(name)`）にして単体テストする。
- リリースビルドでの上書きは `[nexus]` の `platform`（製品は iOS・Android で OS の既定が正しいので、通常は設定しない）。
- U7 の答え: クライアントは自分の OS を知っているので、`BuyRequest` の `platform`（課金）と同じ値にできる。**ダイヤの行の選択には使わない**（4-2。サーバーが端末の行だけを返す）。

### 5-3. 欠落・不正値のエラー（299 / 99003）

- `ApiClient` は既存どおり HTTP 299 を `BUSINESS`（`error_code` = 99003）に分類する。**特別な画面は作らない**（クライアントの実装の誤りで、利用者は直せない。リトライしても直らない）。利用者には汎用の「エラーが発生しました (コード: 99003)」が出る（title-to-home 1-3）。
- 開発者が気づけるよう、`ApiClient` は 299 の `error_code` が 99003 のとき `push_error("X-Platform がサーバーに拒否されました（設定: <値>）")` を 1 回出す（値は `Apple` / `Google` のどちらかなので出してよい。トークン・本文は出さない）。コード 99003 はサーバー設計で仮置きなので、分類（`BUSINESS`）はコードの値に依存させない。
- 冪等キー: 99003 は冪等ミドルウェアより外で返り保存されないが、`BUSINESS` なので title-to-home 3-4 のとおり再試行時に新しいキーを作る（挙動は変えない）。

### 5-4. 旧版互換

サーバーの Q22 の決定（旧版は考慮せず S3 と同時に必須化）に従う。**クライアントの S5 は、サーバーの S3 と同じリリースで出す**前提（片方だけ先に出ると全 API が失敗する）。配布状況の確認はサーバー側の S3 前提作業（api.md 10.10）。

## 6. 登録・login 応答の取り込み

login の応答（api.md 2 節・4 節）を `LoginResponse` で型付きにし、`ApplyLoginDataUseCase` で `PlayerState` に置く（title-to-home 4 節の流れのまま）。**再取得しない**（Q2）。差分だけ:

| 項目 | 取り込み |
| --- | --- |
| `sys_player` | 今のまま辞書。`name` は null になりうる（`str(null)` が `"<null>"` になる落とし穴があるので、`GetHomeSummaryUseCase` は `sys_player.get("name")` が `String` のときだけ採用し、それ以外は空文字） |
| `trx_stamina_list`・`trx_wallet_list`・`trx_item_list` | 今のまま `JsonReader.get_array`（null・欠落 → `[]`）。新規ユーザーは空ではなく 1 行ずつ入る（stamina `normal` 1 行、wallet `coin` 1,000、item `free_diamond` 50）。**空配列も正常**（既存プレイヤーは行が無い。1-3 の表） |
| **`trx_diamond`（単数）** | `JsonReader.get_dict(data, "trx_diamond")`（null・欠落・型違い → `{}`）を `PlayerState.trx_diamond` に置く。旧キー `trx_diamond_list` は**読まない**（サーバー設計の更新と同時に切り替える） |
| `is_delete` | **真偽値（Q8）**。移行の間は 0/1 の整数も来うる（api.md 3.1）ので、`is_delete` を読む箇所（スタミナ・ウォレット・アイテム・ダイヤの行の除外）は `true` と 0 以外の数値を「削除」、`false` と 0・キー無しを「有効」として扱う小さな関数 1 つ（`PlayerState` の共有ヘルパー）に集める。サーバーは削除済みの行を返さないので、実際は保険 |
| 数量 | JSON の数値は float で来る。`int()` に直して使う（保持は元のまま） |
| サーバー時刻 | 応答ヘッダーの `Date`（3-3）。本文には無い |
| 保持と破棄 | メモリのみ。`session_expired` で `PlayerState` とオフセットを空にする（今の仕組み。`LocalPlayerRepository.clear()`） |

`login_response_test.gd`（`trx_diamond_list` を前提）と `PlayerState.TRX_LIST_KEYS` を使う箇所（`apply_login_data_use_case_test.gd`・`debug/verify_auth_login.gd`）は、5 種 + 単数の形に直す。

## 7. マスターデータ（`master_data`）

追加するのは **`mst_player_level` と `mst_config` の読み取り**（2-2 の Repository と読み取りモデル）。配信ファイルの用意（デプロイ・エクスポート）はサーバー側の運用作業で、S5 の前提（確認手順 8-1）。

| 項目 | 方針 |
| --- | --- |
| 同期 | 変更なし。`CheckMasterDataUseCase` は version の `tables` の全テーブルを差分取得するので、配信に両方が入れば自動で取り込まれる（0-f） |
| `REQUIRED_TABLES` | **変えない（必須にしない）**。必須にすると、配信が無い環境（開発の初期状態・録画環境）で更新全体が `FAILED` になり、`mst_gacha` など既存の更新まで止まる。両テーブルは「あれば読む」 |
| 同梱 `data/master.db` | **入れない**（U2 の仮置き）。同梱するとサーバーの `mst_player_level` を二重管理し、回復間隔は「定数で持たない」（Q12）の趣旨に反する。代わりに、読めないときは 1-3 の表のとおり**現在値だけを出し、回復を計算しない** |
| 配信が無い／更新失敗のとき（U2） | 同梱 DB（または前回取得済みの DB）には両テーブルが無く、Repository が null を返す → 最大値「--」・回復なし（1-3）。title-to-home 5 節のとおり**止めずに続行し、タイトルで通知済み**（原因ごとの文。取得失敗なら「マスターデータを取得できませんでした」。title-to-home 5 節）。ホームでは追加の通知を出さない。初回起動で更新に失敗したまま入った端末は次回起動まで読めない（title-to-home 5 節・未解決 13 と同じ） |
| 読み方 | `MasterDatabase.select_rows("mst_player_level", ...)`。テーブルを持つ DB が無いときは空配列（0-f）なので、Repository は null を返すだけで例外・エラーにしない |
| 更新の反映 | `master_data_loaded` でホームが `GetHomeSummaryUseCase` を呼び直す（3-5） |
| 版ずれ（U5） | 回復間隔・最大値は最後に更新したマスターの値。サーバーとの差は表示の差で、次の login・マスター更新で直る（許容） |
| 同梱 DB の更新手順 | 不要（変更しない）。`docs/MASTER_DATA.md` に「`mst_player_level` と `mst_config` は同梱せず、配信から読む」を追記する（6 節の表） |

## 8. 確認手順（S5 で動画に撮る操作と期待結果）

### 8-1. 前提

- サーバー: `NexusMobileGameServer-Laravel` で `make up`（API :8090、配信 :8091）。**S3 完了**（`mst_config` の新設、回復間隔の MstConfig 化、`X-Platform` 必須、サインアップ時の初期付与、`is_delete` の真偽値化、login の `trx_diamond`（単数））。`make migrate-fresh && make seed`（`MstConfigSeeder`・`MstPlayerLevelSeeder`・`mst_item` の `free_diamond` を含む）。
- **マスターの配信（S5 の前の運用作業）**: 運営ツール（:8091）の `POST /master-import/export` を開発環境で実行し、`sys_deploy_master_table` に `mst_player_level`・`mst_config` の行があり、`GET /auth/version` の `master.tables` に両方があることを確認する（api.md 6.4。実行は主担当の運用作業）。**動画用シード（`RecordingDeploySeeder`）は配信ファイルを作らない**（別の Server タスク。overview 8 節 Q12 の影響 4）ので、それが済むまでの動画は開発環境のエクスポート済みサーバーで撮る。
- 値の作り方（開発 DB。S5 で実際に通る SQL を確認する。仮置き）:
  - **短い回復間隔**: `mst_config` の `stamina_recovery_interval_seconds` を 300 → 20 に更新して再エクスポートし、クライアントを再起動（version の `needs_update` で `mst_config` を取得）。**確認後に 300 へ戻して再エクスポート**。サーバーの login の回復計算も同じ値を使うので、サーバーとクライアントで食い違わない。
  - **スタミナを減らしたプレイヤー**: 新規作成後、そのプレイヤーのシャード DB（`trx1`〜）の `trx_stamina`（`type = 'normal'`）の `current_stamina` と `last_recovery_at`（UTC の `Y-m-d H:i:s`）を直接更新する。
  - ダイヤ・コイン・アイテムの値は、同じく `trx_diamond`・`trx_wallet`・`trx_item` を直接更新する。
- クライアント: 縦長 1080x1920。録画は `godot --path <client> --write-movie <out.avi> --fixed-fps 30 --resolution 1080x1920 -- --e2e-case=<名前> --e2e-dwell=2 [引数]`（`docs/workflow/recording.md`）。
- **レート制限（sign_up は IP あたり 10 回/時間。title-to-home 7-1）**: 新規ユーザーの作成は **ケース 1 と 11 の 2 回だけ**（ケース 1 で作ったプレイヤーを、`--e2e-reset` を付けずに DB を書き換えて使い回す: ケース 2〜6・8・10・12。ケース 7 は端末のマスターだけを消す。ケース 9 は最後に、そのプレイヤーの行を削除して使う）。撮り直しは Redis のカウンターを消す（recording.md）。
- **マスターの前提の整理**: 上の「両テーブルをエクスポート済み」はケース 1〜6・8〜13 の前提。**ケース 7 は配信を消さず**、端末側の `user://master`・`master_state.json` を消して配信ホストだけを不達にして再現する（version は API ホストから取れるので `needs_update` が真になり、ダウンロードが失敗する。端末に取得済みの DB があると、または `needs_update` が偽だとダウンロード自体が起きないため）。
- 期待結果は画面の文字列で確認し、動画から 1 枚ずつ抜いて見る。

### 8-2. e2e ドライバーの追加（`debug/e2e_driver.gd`。製品の複製から除外される）

| 引数 | 内容 |
| --- | --- |
| `--e2e-home-hold=<秒>` | ホームで止まる秒数。**`HOME_QUIT_DELAY`（2 秒）+ `--e2e-dwell` に加算**する（置き換えない。既定 0）。スタミナの回復を画面に出し続けて撮るため（`--e2e-dwell` は全画面に効くので別にする） |
| `--e2e-clock-skew=<秒>` | `AppContext.debug_clock().skew_seconds` に設定し、端末時計がずれた状況を作る（3-3 のオフセット補正の確認） |
| `--e2e-omit-platform` | `AppContext.api_client().set_platform("")` で `X-Platform` を付けない状態にする（99003 の表示の確認）。`ApiClient` は「platform が空文字なら付けない」とし、`set_platform()` を足すだけにする（フラグを増やさない。製品は `ApiConfig.platform()` の値が必ず入る） |
| （出力の追加） | `E2E_RESULT: OK` にホームの値を足す: `player_id=… name=… level=… stamina=現在値/最大値 remain=… coin=… diamond=… login_stamina=<login 応答の current_stamina> open_stamina=<ホームの最初の表示値> offset=<サーバー時刻のオフセット秒。無ければ none>`。画面の文字ではなく、`GetHomeSummaryUseCase` と `GetStaminaDisplayUseCase` の結果を出す（目視と照合する） |

`NEXUS_PLATFORM=Google` などの環境変数は `ApiConfig` が読む（引数にしない）。

### 8-3. ケース

| # | 前提状態 | 操作 | 期待結果 |
| --- | --- | --- | --- |
| 1 | 新規ユーザー（`--e2e-reset`）、規約なし。ログインボーナス 1 日目の報酬の種類を事前に確認しておく（`gold` など。`free_diamond` / `coin` / スタミナなら下の値に報酬分が加わる。S5 で seed を確認） | 起動 → 自動 → ホームで `--e2e-home-hold=5` | ホームに: 名前（ランダム 8 文字）、`ID: <8 文字>`、`Lv.1`、**スタミナ「50 / 50」（レベル 1 の `max_stamina`）で残り時間なし**、コイン「1,000」、**ダイヤ「50」**（有償 0 + 無償 50。無償は `trx_item` の `free_diamond`）、「メール」「お知らせ」のボタンと数字なしのバッジ枠（お知らせは、未読があると赤い丸、無いと非表示。新規ユーザーで、お知らせの録画用データを入れていなければ、バッジは出ない）。お知らせのボタンはお知らせ画面へ遷移する（information の確認手順で確かめる）。メールのボタンはメール画面へ遷移する（mailbox の確認手順で確かめる）。`E2E_RESULT` に同じ値。**サーバーのログに `X-Platform: Apple` が付いた sign_up / login が見える**（リクエストログがあれば。無ければ DB の `trx_diamond.platform = Apple`） |
| 2 | 1 と同じ端末で 2 回目の起動、同日 | 起動 → 自動 | 同じ ID・名前。値は login の値（ログインボーナスは受取済み）。ダイヤは 50 のまま（二重に 100 にならない）。`Date` ヘッダーが login で読めている（ログに「サーバー時刻のオフセット N 秒」。開発では 0〜1） |
| 3 | 回復間隔 **20 秒**（8-1）。ケース 1 のプレイヤーのスタミナを `current = 46`・`last_recovery_at = 現在（UTC）` にしてから起動（起動の所要時間は数秒〜10 秒以上で変わる） | 起動 → ホームで `--e2e-home-hold=120` | ホームの最初の表示は **login 時点の値（46〜起動の所要時間ぶん進んだ値。`open_stamina` = `login_stamina`）**。そこから **50 まで 1 点ずつ**、約 20 秒ごとに増え、**残り時間が減り（20 → 0 秒）、増えるたびに戻る**。50 で増加と残り時間が止まる（残り時間の行は消える）。tick は 1 秒刻み |
| 4 | **二重加算の確認**: 回復間隔 20 秒。`current = 40`・`last_recovery_at = 現在の 50 秒前`（に設定してから起動） | 起動 → ホームで `--e2e-home-hold=60` | サーバーが login で `floor((50 + 起動の所要秒) ÷ 20)` 点（所要 10 秒未満なら 2 点 → 42、10〜30 秒なら 3 点 → 43）を反映して返す。**期待は `open_stamina` が `login_stamina`（サーバーが返した値）と一致すること**（二重加算なら、それより 2 点以上多い。例 44 以上）。残り時間は 20 秒以内で、その後 1 点ずつ増える |
| 5 | 最大値超過: `current = 55`（レベル 1・最大 50） | 起動 | 「55 / 50」（丸めない）、残り時間なし、時間が経っても変わらない |
| 6 | **端末時計のずれ**: 3 のプレイヤー（`current = 46`・`last_recovery_at = 現在` に戻す） | `--e2e-clock-skew=3600`（端末が 1 時間進んでいる）を付けて起動、`--e2e-home-hold=120` | `offset` が約 -3600 秒（`E2E_RESULT` とログ）。**ケース 3 と同じ増え方**になる（補正が無いと即 50 になる）。`--e2e-clock-skew=-3600` でも同様 |
| 7 | **マスター未配信（端末側で再現）**: ケース 1 のプレイヤーのスタミナ `current = 42`。**端末の `user://master/` と `user://master_state.json` を消し**（保存データの場所は title-to-home 7-1）、`NEXUS_MASTER_BASE_URL=http://localhost:9`（配信ホストだけ不達。version は API ホストから取れて `needs_update` が真）で起動する。（配信自体に両テーブルが無い状態は、`sys_deploy_master_table` が空の開発の初期状態で別途確認できる。同じ表示になる） | 起動 | タイトルで「マスターデータを取得できませんでした…」（既知。`DOWNLOAD_FAILED`）。ホームは**クラッシュせず**、スタミナ「42 / --」・残り時間なし・増えない。ほかの項目（名前・ID・レベル・コイン・ダイヤ）は出る |
| 8 | `mst_player_level` はあるが `mst_config` の行が無い（`mst_config` の行を消して再エクスポート。サーバーは既定の 300 秒で続ける）。**行を消して再エクスポートしたとき、配信ファイル・`master.tables` に `mst_config` が空のテーブルとして載るか、テーブルごと載らないかは S5 で確認する**（どちらでも `get_by_id` が null → 同じ表示になる設計） | 起動 | 「42 / 50」だが残り時間なし・増えない（P5）。サーバーの値とずれるが次の login で直る |
| 9 | スタミナ行なし・`coin` の行なし・`trx_diamond` が null（サインアップ時に作られるので、**S3 前に作った既存プレイヤーを使う**か、ケース 1 のプレイヤーの `trx_stamina`・`trx_wallet` の `coin`・`trx_diamond` の行を削除して使う。他のケースの後に行う） | 起動 | スタミナ「-」、コイン「0」、ダイヤは `trx_item` の分だけ（無ければ 0）。クラッシュしない |
| 10 | **ダイヤの合算**: ダイヤの行の `paid_amount` = 30・`free_amount` = 100、`trx_item` の `free_diamond` の `free_amount` = 50。他 platform（`Google`）の `trx_diamond` の行に `paid_amount` = 999 を入れておく | 起動（Apple） | ダイヤ「180」（30 + 100 + 50）。**999 は出ない**（応答は端末の行だけ） |
| 11 | `NEXUS_PLATFORM=Google` | 新規ユーザーで起動 | sign_up・login が成功し、DB の `trx_diamond.platform = Google`。ホームのダイヤは 50（無償の初期付与）。`NEXUS_PLATFORM=iOS`（不正値）では警告が出て `Apple` に戻る |
| 12 | `--e2e-omit-platform` | 起動 | タイトルで「エラーが発生しました (コード: 99003)」と再試行（直らない）。ログに X-Platform の `push_error`。`GET /auth/version` は通る（マスターの確認は進む） |
| 13 | 縦長・サイズ: 録画・`--e2e-shot` を `1080x1920`。コインを 99,999,999 以上・ダイヤを 999,999 以上にした状態（10-8 のケース 13 が置き換える）と、1 つ小さい解像度（720x1280）でも撮る | ホーム | はみ出し・切れ・折返しがない。ボタンが画面下のセーフエリアに隠れない。ラベルにキーの文字列（`stamina` など）が出ていない。名前が長くても省略記号で収まる |
| 14 | バックグラウンド復帰（P4）: 3 のプレイヤー（回復間隔 20 秒。`current = 40`・`last_recovery_at = 現在`） | シミュレーター・実機でホームを開き、アプリを 50 秒バックグラウンドにして戻す | 戻った瞬間に、経過した分（2〜3 点）が一度に反映される。**自動化できない見込み（手動。撮れなければ PR に「未確認」と書く）** |

単体テスト（GdUnit4）で確かめる: `StaminaRecovery`（最大値判定が先・倍率 1.5・端数・負の経過・最大値超過・起点が読めない・間隔 0）、`DiamondTotal`（`trx_diamond` が null / `{}`・`free_amount` キー無し・`free_diamond` の行が無い・`is_delete` 真・`paid_amount` を足さない）、`HttpDate`、`ApiConfig.platform`（OS 名・上書き・不正値）、`ApiClient` のヘッダー（`X-Platform` が `request` に付き、`download` に付かない）、`GetHomeSummaryUseCase`（マスターが null のとき）、`HomePresenter`（各状態の文字列・`_exit_tree` の後始末）、`LoginResponse`（`trx_diamond` の null・欠落）。

## 9. 未解決点

### 確認事項

なし。C1〜C3 は既存の人の決定から答えが出たので反映済み（下の表）。

| # | 内容 | 結論 |
| --- | --- | --- |
| C1 | 暫定でも `trx_item_list` の `free_diamond` を足す | 4-2 のとおり（人の決定 D1。P6 は db.md 8.6・api.md の注記に従う） |
| C2 | free-diamond-item の移行は「移して列を削除」（コピーしない） | 4-2 に申し送りを明記（人の決定 D4） |
| C3 | 同梱 `data/master.db` に `mst_player_level`・`mst_config` を入れない | 仮置き。配信が無い環境では最大スタミナ「--」・回復なし（U2。1-3・7 節） |

### 仮置き（既定案で進める）

| # | 内容 | 既定案 |
| --- | --- | --- |
| K1 | 読めないときの表示（U2・P5）: 最大値が分からない → 「42 / --」・回復なし。回復間隔が分からない → 回復なし。倍率・時刻が読めない → 回復なし | 1-3 の表 |
| K2 | 導線ボタンの文言と順序（「メール」「お知らせ」）・バッジ（メールは輪郭だけの円の枠、お知らせは未読のときだけ赤い丸）。お知らせの押下はお知らせ画面へ遷移する（information の確認手順で確かめる）。メールの押下は mailbox | 1-2 |
| K3 | 桁区切りあり。名前なしの文言「名前なし」（Q7）。ID は「ID: ＋ my_id」 | 1-3 |
| K4 | スタミナの更新は 1 秒刻み（`Timer`）、最大値などで止める。復帰時はその場で計算し直す（P4） | 3-4 |
| K5 | サーバー時刻のオフセットは login の `Date` だけで作り、login のたびに更新（他の応答では更新しない）。誤差は数秒を許容。`Date` が無いときは端末時計 | 3-3 |
| K6 | 端末の時計は `Time.get_unix_time_from_system()`（単調時計を使わない） | 3-3 |
| K7 | `X-Platform` の既定（デスクトップ・エディタ・Web は `Apple`）、不正な上書きは警告して OS の既定に戻す、`GET /auth/version` にも付ける、`download()` には付けない、99003 は汎用表示 + `push_error` | 5 節 |
| K8 | Coin・無償ダイヤ・スタミナの種類・回復間隔のキーはクライアントの定数（U6） | `PlayerResourceIds`（2-2） |
| K9 | 計算の純粋関数（`StaminaRecovery`・`DiamondTotal`）は **`player/domain/services/`**（新しい置き場。案 A、採用）。`architecture.md` は「entities は独自の計算・判定を足さない」「ドメインサービスは採用しない」とあるので、**そのどちらにも例外を設ける**（下の 6 の表）。案 B: `entities/` に置く（architecture.md の entities の記述を直す。計算を値の近くに置ける反面、読み取りモデルの原則が崩れる）。`Clock` は `core/domain` の契約。S5 で `make check-deps`（`tools/check_dependencies.py`）が `domain/services/` を許すことを確かめ、許さなければチェッカーを直す | 2-2 |
| K10 | 行が無いときの `trx_diamond` を `null` で受ける（サーバー設計の更新 PR に従う。仮置きは値が無いとき `null`）。項目なし（キー欠落）でも同じ扱い | 6 節 |
| K11 | クライアントの S5 はサーバーの S3 と同時にリリース（旧版互換なし。サーバー Q22） | 5-4 |
| K12 | 動画の e2e ドライバー追加引数（`--e2e-home-hold` `--e2e-clock-skew` `--e2e-omit-platform`） | 8-2 |

### 実行で確かめる点

| # | 内容 | 状況 |
| --- | --- | --- |
| E1 | `Date` ヘッダーが `ApiClient` の結果に残る | **確認済み（読んだ）**。`GET /auth/version` に `Date` が付くのも**確認済み**（curl）。**login（POST）の応答に付くか**は S5 のケース 2 で確認 |
| E2 | `Y-m-d H:i:s` を UTC として読む（Godot 4.7.2） | **確認済み**（0-e）。失敗は 0 を返す → 書式検査が要る |
| E3 | サーバーが `X-Platform` を受理する・login が `trx_diamond`（単数）を返す・`is_delete` が真偽値で来る・新規ユーザーに初期値が入る | S3 の完了後、ケース 1・10・11 で確認（サーバー設計の更新 PR・S3 に依存） |
| E4 | `mst_player_level`・`mst_config` が実際に配信に載る | 運用作業の後、`GET /auth/version` と 8-1 の確認 |
| E5 | バックグラウンド復帰の通知（`NOTIFICATION_APPLICATION_RESUMED` / `FOCUS_IN`）が実機・シミュレーターで来て、経過が一度に反映される | ケース 14（手動。未確認になりうる） |
| E6 | セーフエリア（`DisplayServer.get_display_safe_area()` の物理ピクセル → ビューポート座標への変換。1-2）で上下の余白が崩れない。ノッチ付きの端末で、変換前後の値をログに出して確かめる | 実機・シミュレーター（ケース 13） |
| E7 | `make check-release` が通る（新規ファイルの分類） | S5 |
| E8 | ログインボーナス 1 日目の報酬の種類（ケース 1 の期待値に影響） | S5 で seed を確認 |

### ドキュメント更新（S5 で行う。ここでは一覧だけ）

| ファイル | 直す内容 |
| --- | --- |
| `.claude/api.md` | login の応答に `trx_diamond`（単数）。`X-Platform` ヘッダー（全リクエスト・`download` は除く・値の決め方・99003）。`Date` からのサーバー時刻の補正 |
| `.claude/README.md` | login の取得項目の例（`trx_diamond_list` → `trx_diamond`）、ホームの表示項目、`NEXUS_PLATFORM` と `[nexus] platform` |
| `.claude/architecture.md` | `core/domain/clock.gd`。**entities の「独自の計算・判定を足さない」と 4 節の「ドメインサービスは採用しない」に例外を設ける**: 表示専用の計算（F9 の例外。スタミナの自然回復の表示とダイヤの合算だけ）の純粋関数に限り、`contexts/{context}/domain/services/`（状態を持たない静的関数）を置いてよい。階層図・3 節の表にも `domain/services/` を足す（案 B なら entities の記述を直す。K9） |
| `docs/MASTER_DATA.md` | `mst_player_level`・`mst_config` を配信から読む（同梱しない。`REQUIRED_TABLES` に入れない） |
| `.claude/implementation-history.md` | この機能の実装を追記 |
| `CLAUDE.md` | `[nexus]` の設定に `platform` / `NEXUS_PLATFORM` を追記 |

## 10. ホームの再配置（左右の縦の導線・最上段の情報帯・アイコン化）（design-change。通知機能 S4 で追記）

- 出どころ: `Nexus/docs/design/home-player-info/overview.md`（I1・I3・N8）、`Nexus/docs/design/notification/overview.md` 6 節、台帳 `Nexus/docs/progress/notification/progress.md`（C5・C5b・C6）、人の指示 2026-12-06（導線のアイコン化・情報枠のアイコン化・左右の縦の列・最上段の並び・レベルを最上段の一番左に）。通知のクライアント設計 [notification](../notification/client_design.md)
- **この節は 1〜9 節の「縦に積む 3 つの枠（プレイヤー・スタミナ・通貨）と、下に文字の導線 3 つ」の記述を置き換える**（1-2 の図・1-3 の各行・K2・8-3 のケース 1 は、実装 PR〔S5〕で現状に合わせて直す。実装までは、この節が新しい正。**ポップアップ化に伴う `StaminaRemainLabel` の記述〔1-2・1-3・状態表・3-4〕は、実装 PR で直した**）
- **前の版（右上に横一列・配置の案 A・B・C）は、人の指示で置き換わった。A・B・C は削除した**
- 実コードで確かめた（現状）: `Margin/Root`（`VBoxContainer`、間隔 32）の子が上から `PlayerPanel`（名前・ID・Lv）、`StaminaPanel`（「スタミナ」の題・値 72・残り時間の行）、`CurrencyRow`（`CoinPanel`・`DiamondPanel`。それぞれ題 36・値 56）、`Spacer`、`NavRow`（文字のボタン 3 つ・高さ 160）（`home.tscn`）。スタミナの残り時間は `StaminaRemainLabel`（最小高さ 48 で固定。`HomeText.remain_text` が「次の回復まで mm:ss」。残り時間が無いときは空文字で高さだけ残す）。値の横の絵は `ItemIcon.setup("item", id, "", 48)`。`HomePresenter` はこれらを `@onready` のパスで取る（`home_presenter.gd`）

> 改訂（2026-12-06、人の追加の指示。**前の決定を置き換える**）: ① **ダイヤの表示の最大桁は 6 桁（999,999）、コインは 9 桁（999,999,999）**（コインは 2026-12-14 に 8 桁へ変更。次の改訂）。② **スタミナの回復タイマー（残り時間）はデフォルトで非表示。スタミナをタップするとポップアップで表示する**（前の決定「値の下に mm:ss を常時表示」は置き換わる。10-0・10-2・10-2a）。ポップアップのうち、部品・ノード構成・内容・閉じ方（スタミナ表示）は 2026-12-14 に人が決定した（10-7 の H-U10〜H-U13）。位置・アクセシビリティなど、人の指示に無い部分は**仮置き**で、10-7 に確認事項として挙げた。**実装 PR #31 はこの前の版で作られているので、追従のしかたは 10-9**。

> 改訂（2026-12-14、design-change。人の決定。上流は Nexus の `docs/requirements/home-player-info.md`〔F8・F13・F14・N8・N9〕、`docs/design/home-player-info/overview.md`〔5 節・I5・I6・P3・N8・N9〕、`docs/progress/home-player-info/progress.md`〔残件 R1〜R3〕。仕様はここに複製せず、そちらを正とする）: ① スタミナ・ダイヤ・コインのそれぞれに、**丸で囲った「+」ボタン**を付ける（**並びは [アイコン][+][値]。2026-12-15 に、旧の「値の右」から変更**。直径 40。**今回は見た目だけで、押しても何も起きない**。ストアへの遷移の実装は上流の残件 R1）。② スタミナは「+」以外の部分（**アイコンと値の両方**）のタップで回復時間のポップアップ。ダイヤ・コインの値の部分のタップでは何も起きない（従来の挙動からの**仮置き**。人の決定ではない）。③ **コインの最大桁を 9 桁→8 桁**（99,999,999。超えたら「99,999,999+」）。ダイヤ 6 桁・スタミナ 3 桁は据え置き。④ 幅に収めるため、**外側の左右の余白 48→24、最上段パネルの左右の余白 24→12、要素の間隔 12→8、値の絵 48→40**（文字は 32 のまま。最上段の外側の幅の基準は 984→1032）。⑤ **H-U11（タップ領域の構成）は見直し、H-U14（押せることを見た目で見せない）は①の「+」に置き換わる**。H-U10・H-U12・H-U13・H-U16・H-U19 は変えない。**決められたのは①〜⑤と寸法（直径 40・間隔 8）で、「+」のノード名・押す領域・読み上げ名・色・押下の見た目・ダイヤ/コインの値のタップの扱いは仮置き**（10-0・10-7 の H-U21〜H-U23。上流 R3）。**2026-12-15 の人の決定（「+」の位置を [アイコン][+][値] に、スタミナのタップ領域はアイコンと値の両方）で、`StaminaBox` の中の構成とタップ領域の作り方を作り直した（10-2a の H-U11）。上流の Nexus には「+」の位置の記述が無いので、この設計だけを直した**。**この改訂は設計だけで、コードは設計のマージ後の別 PR で直す**（一覧は 10-10）。以前の記述のうち、幅 984・左右の余白 48・間隔 12/16・値の絵 48・コイン 9 桁を前提にしたものは、この改訂が置き換える（本文は直した。旧 1〜9 節の図は 10 節が正）。

### 10-0. 決定と仮置きの区分

| 項目 | 区分 | 内容・出どころ |
| --- | --- | --- |
| 導線は 4 つ（メール・お知らせ・通知・ログインボーナス）、**アイコンだけ・文字ラベルなし** | **決定** | 人の指示 2026-12-05/06（I1・C5） |
| 図柄: メール＝メール、お知らせ＝i、通知＝鈴、ログインボーナス＝カレンダー。スタミナ＝雷、コイン＝金色のコイン、ダイヤ＝ダイヤ | **決定** | I1・C6 |
| アイコンは外部素材を使わず簡易的に自作 | **決定** | C5b・I3 |
| 未読バッジの位置は**アイコンの右上** | **決定** | N8 の回答 2026-12-06（再配置後も変更なし） |
| スタミナ・コイン・ダイヤは**アイコン＋数値**。文字ラベル（スタミナ・コイン・ダイヤ）は消す | **決定** | 人の指示 2026-12-06 |
| **最上段は左から [レベル][スタミナ（左寄せ）] … [コイン][ダイヤ（右寄せ）]** | **決定** | 人の指示 2026-12-06（レベルは最上段の一番左） |
| 導線は左右の縦の列: **右側に上からログインボーナス→メール、左側に上からお知らせ→通知** | **決定** | 人の指示 2026-12-06 |
| **名前・ID の枠はホーム画面に表示しない** | **決定** | 人の回答 2026-12-06（レベルだけが最上段の一番左に残る） |
| 通知のボタンの位置（左の列の 2 番目＝お知らせの下） | **決定** | 人の回答 2026-12-06「通知のボタンの位置：OK」 |
| 縦の列を置く高さ | **決定**（人が既定案を採用 2026-12-06） | 10-1。最上段の直下から上寄せ |
| アイコンの大きさ（最上段の絵・導線のボタン） | **決定**（人が既定案を採用）。**2026-12-14 に最上段の絵は 48→40 に変更（人の決定。I6）**。導線 144×144 は変えない。**実寸は S5 の実測・静止画で確かめる** | 10-2 |
| **スタミナの回復タイマー（残り時間）はデフォルト非表示。スタミナをタップするとポップアップで表示する** | **決定** | 人の指示 2026-12-06（前の決定「mm:ss を値の下に常時表示」を置き換える） |
| **ダイヤの表示の最大桁は 6 桁（999,999）、コインは 8 桁（99,999,999）。超えた値は最大値に「+」を付けて頭打ちで表示する（ダイヤ「999,999+」、コイン「99,999,999+」）** | **決定** | ダイヤ 6 桁・頭打ち: 人の指示・回答 2026-12-06。**コイン 9 桁→8 桁: 人の決定 2026-12-14（I6）** |
| **スタミナは 3 桁**（現在値・最大値とも最大 3 桁。最大の表示は「999 / 999」） | **決定** | 人の回答 2026-12-06「スタミナは3桁」 |
| スタミナのタップ領域の高さ（既定案: 最上段を高くしない。アイコン・値の領域の高さに収める） | **決定** | 人の回答 2026-12-06「スタミナをタップする領域の高さ：既定案でOK」（H-U18）。**アイコン・値の領域の高さの見込みは、絵が 40 になった 2026-12-14 に約 56→約 48 へ直した**（見込み。実測は S5） |
| **最上段の寸法（外側の左右の余白 48→24、最上段パネルの左右の余白 24→12、要素の間隔 12→8、値の絵 48→40。文字は 32 のまま。「+」は直径 40。「+」とアイコン・値の間隔 8 は仮置き）** | **決定**（寸法。間隔 8 は除く）。**収まるかは上流の見積り（必要幅 約 1008 / 1032。余り 約 +24。未検証・実測ではない。クライアント側の概算は約 980 で一致しない。10-1）で、実測は S5** | 人の決定 2026-12-14（I6）。10-1。旧 H-U20 の「文字 36→32・間隔 16→12」は、この決定で置き換わった |
| **最上段パネルの上下の余白（現行の実値 12 のまま。旧設計の「20」は実コードの誤記で、`home.tscn` の `StyleBoxFlat_topbar` は左右 24・上下 12）・スタミナの箱の左右の余白（8→0。アイコン・「+」・値の間隔を 8 にそろえるため）・各値の箱の中の絵と値の間隔（8）** | 仮置き | 人の決定に無い。10-1・10-2a。数値は S5 の実測と静止画で直す |
| ポップアップの部品（自前のパネル。**決定**: 人の回答 2026-12-14。H-U10）・ポップアップの内容の文（3 つの文言と、行なしは開かない。**決定**: 同日。H-U12）・閉じ方（スタミナ表示は 5 秒で自動・背面にタップを通さない。**決定**: 同日。H-U13）・位置（スタミナの箱の下。**決定**: 同日。H-U16）・開いている間の毎秒更新（**決定**: 同日。H-U19）。**H-U11（タップ領域のノード構成）は 2026-12-14 の人の決定で見直した（下の 2 行）** | 決定 | 10-2a・10-7 |
| **最上段の「+」ボタン: スタミナ・ダイヤ・コインのそれぞれ [アイコン][+][値] の並びで 1 つずつ。丸で囲った形（丸の輪郭で、頭打ち表示の末尾の「+」と見分ける）。直径 40。今回は見た目だけで、押しても何も起きない** | **決定** | 人の決定 2026-12-14（I6）。**並びを「値の右」から [アイコン][+][値] へ: 人の決定 2026-12-14、2026-12-15 に確認**。10-2・10-2a。ストアへの遷移は上流の残件 R1 |
| **スタミナは「+」以外の部分（アイコンと値の両方）のタップでポップアップ。「+」はそのタップ領域の外に置く（H-U11 の見直し）** | **決定** | 人の決定 2026-12-14（I6）。「アイコンと値の両方」は 2026-12-15 の具体化。10-2a |
| **「+」とアイコン・値の間隔 8（[アイコン 40][8][「+」40][8][値]）。合計幅は旧の [アイコン][8][値][8][+] と同じ見込み** | 仮置き | 旧の「値との間隔 8」を引き継いだ。人の決定に無い。**見込み（実測は S5）**: 並びを入れ替えただけで、要素の数・大きさ・間隔の数は同じなので、幅の合計は旧と同じ。10-1 |
| **`StaminaBox` の中の構成とタップ領域の作り方（アイコン側・値側の 2 つの `Button` で覆い、間の「+」には被せない）・ノード名・`pressed` の扱い・読み上げ・フォーカスの順** | 仮置き | 書く担当の案。10-2a の H-U11。代替と理由もそこ |
| 「+」のノード名・置き場（各値の箱の中で、アイコンと値の間）・`pressed` を接続しない・作り（`Button`・文字「+」・丸い `StyleBoxFlat`）・色・押下の見た目・有効/無効を区別しない・**押す領域の広げ方（H-U22）**・**ダイヤ・コインの値の部分のタップで何も起きないこと（従来の挙動からの推測）** | **仮置き** | 人の決定に無い。上流 R3。10-2・10-7 の H-U21〜H-U23 |
| 導線のボタンが画面の端から 24 になる（外側の余白を詰めた結果）。誤タップ・角丸・Android の曲面画面 | **未確認**（実機で確かめる。上流 R2） | DEVICE_CHECKS の H8 |
| アクセシビリティの文（スタミナのタップ領域の読み上げ・読み上げとフォーカスの順〔アイコン → 「+」 → 値〕。**「+」の読み上げ名は 3 つとも仮置き**: 「スタミナを増やす」「ダイヤを増やす」「コインを増やす」） | 仮置き | 10-2・10-2a。人の指示に無いので既定案。10-7 の H-U14・H-U23。上流 R3 |
| レベルの表記 | **決定**（人が既定案を採用）: 「Lv.N」の文字 | 10-2 |
| 色（「+」を含む）・余白・バッジの大きさ・押下の見た目（「+」を含む）・読み上げの方法 | 仮置き | 10-2。数値はすべて静止画で直す |
| アイコンの形式・置き場・作り方（SVG・`assets/icons/ui/`・生成器） | 仮置き | 10-3 |
| 通知の点を出す条件・更新の契機 | **決定**（人が既定案を採用） | [notification 5 節](../notification/client_design.md)（NC-P1） |

### 10-1. 配置

決定済みの並び（最上段と左右の列。**名前・ID は表示しない**）と、人が既定案を採用した縦の列の高さ（最上段の直下から上寄せ）を足した配置。

```
 0 ┌──────────────────────────────────────────┐
   │ (安全領域の上 + 余白 96)                  │
   │ ┌─ TopBar ─────────────────────────────┐ │ 高 約 72（見込み）
   │ │Lv.12 ⚡(+)42/50     🪙(+)1,000 💎(+)50 │ │ 左から レベル・スタミナ［絵][+][値］（左寄せ）
   │ │                                       │ │ …（右寄せ）コイン［絵][+][値］・ダイヤ［絵][+][値］
   │ └──────────────────────────────────────┘ │
   │     ┌ StaminaPopup（タップしたときだけ）┐ │ ← スタミナの下。回復中の例
   │     │ 次の回復まで 04:32               │ │
   │     └──────────────────────────────┘ │
   │ [お知らせ]                      [ログボ] │ ← 縦の列は TopBar の下から
   │  (左・上)                       (右・上) │
   │ [ 通知  ]                      [メール] │
   │  (左・下)                       (右・下) │
   │                                          │
   │            （空き。将来のメイン領域）       │
1920└──────────────────────────────────────────┘
```

（図の絵文字は位置の説明用で、実物は 10-3 の自作の絵。**「(+)」は丸で囲った「+」ボタン**。左の列は上からお知らせ→通知、右の列は上からログインボーナス→メール。決定）

ノード構成（既定案）:

```
Margin/Root (VBoxContainer, 間隔 32)
├─ TopBar (PanelContainer)                       … 最上段。暗い紺のパネル 1 つ（左右の余白 12）
│  └─ Row (HBoxContainer, 間隔 8)
│     ├─ LevelLabel                              「Lv.12」（左端）
│     ├─ StaminaBox (HBoxContainer, 間隔 8, 透明)  スタミナの [アイコン][+][値]。アイコン側と値側がタップの領域（10-2a。仮置き）
│     │  ├─ StaminaIconArea (PanelContainer, 透明)
│     │  │  ├─ StaminaIcon (40)
│     │  │  └─ StaminaIconTapButton (Button, flat, 文字なし)  アイコンの全面を覆う（押す領域）
│     │  ├─ StaminaPlusButton (Button, 丸, 40×40)  スタミナの「+」。どのタップ領域とも重ならない。押しても何も起きない（10-2）
│     │  └─ StaminaValueArea (PanelContainer, 透明)
│     │     ├─ StaminaValueLabel  「42 / 50」（常時表示。mouse_filter = IGNORE）
│     │     └─ StaminaTapButton (Button, flat, 文字なし)  値の全面を覆う（押す領域）
│     ├─ Spacer (expand)                         ここで左寄せと右寄せを分ける
│     ├─ CoinBox (HBoxContainer, 間隔 8): CoinIcon (40) + CoinPlusButton (同上) + CoinValueLabel   コインの [アイコン][+][値]
│     └─ DiamondBox (HBoxContainer, 間隔 8): DiamondIcon (40) + DiamondPlusButton (同上) + DiamondValueLabel   ダイヤの [アイコン][+][値]
├─ Middle (HBoxContainer)                        … 左右の縦の列だけ（名前・ID の枠は無い）
│  ├─ LeftNav (VBoxContainer, 上寄せ, 間隔 16)   NoticeButton（上）→ NotificationButton（下）
│  ├─ Spacer (expand)                            左右の列を両端に分ける
│  └─ RightNav (VBoxContainer, 上寄せ, 間隔 16)  LoginBonusButton（上）→ MailButton（下）
└─ Spacer (expand)

Home（ルートの Control）の直下（Margin の兄弟。コンテナの外なので位置をコードで決める）:
└─ StaminaPopupLayer (OverlayHost, HINT, 全面, 通常は非表示)   背面のタップを受けて閉じる。5 秒の自動で閉じるタイマーはホストの内部（ノードとしては置かない）
   └─ StaminaPopup (PanelContainer)  └ StaminaRemainLabel (Label, 文字 32)
```

| 項目 | 内容（決定した既定案と、S5 の実測で確かめる値） | 理由・代替 |
| --- | --- | --- |
| 名前・ID（**決定: 表示しない**） | ホーム画面に出さない。`PlayerPanel`・`NameLabel`・`IdLabel` は**シーンから外す**（空のノードも残さない）。presenter・テストからも外す（10-5・10-6）。ドメインの `HomeSummary`（`player_name`・`player_id`）・`GetHomeSummaryUseCase`・`GetPlayerIdUseCase` は変えない（e2e の `E2E_RESULT` とトーストの購読が使う）。**Q7 の「名前なし」・「ID: ＋ my_id」の表示、未ログイン時に名前の位置へ出す「ログインしていません」は画面から無くなる**（未ログインは、最上段が「Lv.-」「-」になるだけ。通常の経路では起きない。D4） | 左右の列の間は何も置かない（余白） |
| 縦の列を置く高さ（**決定: 人が既定案を採用**） | 最上段（TopBar）の**すぐ下**から（上寄せ）。左右の列は同じ高さから始める | 人の指示は「右側・左側に縦に並べる」まで。上から続けると、名前・ID の枠が無くなったので、最上段の下から左右の端に 2 つずつ並ぶだけの形になる。代替: 画面の下半分に寄せる（親指が届きやすいが、上の空きが広がり、バッジ・文字の見え方が変わる）。静止画で決める |
| 最上段の幅の収まり（**H-U9・H-U20。2026-12-14 の寸法の決定で置き換え**） | **基準: 外側の幅 1032**（`Margin` の内側＝画面幅 1080 − 左右の余白 24×2。最上段のパネルの左右の余白 12×2 を含む合計幅を比べる）。**最大の場合**: レベル「Lv.100」・スタミナ「999 / 999」（3 桁）・コイン「**99,999,999+**」（8 桁＋頭打ちの「+」）・ダイヤ「999,999+」。**並びの変更（2026-12-15）**: 各値は [アイコン 40][8][「+」40][8][値] で、旧の [アイコン][8][値][8][+] と**要素・大きさ・間隔の数が同じなので、幅の合計は旧と同じ見込み**（並びを入れ替えただけ。見積り。実測は S5。下の約 1008 / 1032 の見積りはそのまま使う）。**寸法（人の決定 2026-12-14。「+」とアイコン・値の間隔 8 は仮置き）**: 値の絵 40、「+」ボタンは直径 40、要素の間隔 8、最上段パネルの左右の余白 12、文字 32（据え置き）。**見積り（実測ではない。出典: 上流の調査担当の見積り。Nexus の `docs/progress/home-player-info/progress.md` の I6）**: フォントの文字幅（advance）からの計算で、最大桁・各ラベルの最小幅の床（`custom_minimum_size`。今は レベル 108・スタミナの値 140・コインの値 228・ダイヤ 160。コインは 8 桁になるので S5 で測り直す）ありで **必要幅 約 1008 / 1032（余り 約 +24）**、床なしで約 987（余り 約 +45）。Regular で計算した見積りと Bold で計算した見積りで数 px ずれる。**余りは 24 前後の見積りとして扱い、約 2% と薄いので、数 px の誤差で省略記号が出うる**。**クライアント側の確認（概算。実測ではない）**: 現行の床（レベル 108・スタミナ 140・コイン 228・ダイヤ 160）から概算すると、中身は約 956、パネルの左右の余白 24 を足して約 980 で、**上流の約 1008 と一致しない**（旧設計の逆算では約 945）。**差の原因は未確認**（床・パネル余白の計上の違いかもしれないが、分からない）。**余り +24 は上流の見積りで、検証していない**。前例: 旧の見積り（約 913）は実測（約 927）より約 14 低かった。**旧 10-1 の方法（旧実測 979 から数字 1 桁の幅 u を逆算）と、代替案 A〜D の比較は、寸法が人の決定で変わったので使わない**。旧 H-U20 の溢れ対策（文字 36→32・間隔 16→12）は、この決定で寸法ごと置き換わった（文字 32 は残り、間隔は 8、絵は 40）。**実測は S5**: 最大の値を実際に出して `font.get_string_size`（文字 32）か実機で測り、床の値を決める（ケース 13）。余りが負・省略記号が出たときは、数 px なら床を詰める。**余りが負なら、実装側で寸法を曲げず設計に戻す**（寸法は人の決定）。足りないときも同じ | 床は「桁が変わってもアイコンの位置が動かない」ための最大桁の幅（DEVICE_CHECKS の H2）。実測で決める |
| 安全領域 | 最上段は `Margin` の中なので、上の余白（96＋端末の上の安全領域）の下に置かれる（既存の `_apply_safe_area` のまま）。左右の列も `Margin` の左右の余白（**24**＋安全領域。旧 48）の内側。**導線のボタンが画面の端から 24 になる**（誤タップ・角丸・Android の曲面画面は実機で確かめる。**未確認**。上流 R2。DEVICE_CHECKS の H8）。**モバイルでは `home_presenter.gd` が `Margin` の左右を `BASE_MARGIN_SIDE`（今 48）＋セーフエリアで上書きする**ので、`.tscn` の 24 だけでは効かない（実装で `BASE_MARGIN_SIDE` も 24 に直す。10-10）。ポップアップの右端の抑え（`_place_popup`）も同じ定数を使う | |

### 10-2. 各部の仕様

**最上段（TopBar）**

| 項目 | 既定案（仮置き） |
| --- | --- |
| レベル（**表記は決定: 「Lv.N」**） | 既定案: 「Lv.N」の文字（`HomeText.level_text` を流用。`level` が無いときは「Lv.-」）。最上段の一番左。文字ラベルを消すのは、スタミナ・コイン・ダイヤの題（カタカナ）が対象で、レベルは数値の表記なので文字のまま残す。代替: アイコン（星や盾など）＋数値にする（アイコンが 1 つ増え、図柄を人が決める必要がある） |
| スタミナ・コイン・ダイヤ | **[アイコン][+][値] の並び**（文字ラベルは無し。「+」は下の行。**2026-12-15 に「値の右」から変更**）。題のラベル（`StaminaTitle`・`CoinTitle`・`DiamondTitle`）のノードは無くなる。絵は **40**（**決定 2026-12-14。旧 48**。実寸は S5 の実測で確かめる）。**読み上げ用の名前**: コイン・ダイヤは値のノード（または箱）に `accessibility_name`「コイン」「ダイヤ」を付ける（読み上げの順序は アイコン → 「+」 → 値。下の H-U14 の行）（画面の文字は無いが読み上げは残る）。**スタミナは押せる部品（`StaminaIconTapButton`〔アイコン側〕に付け、押せることを説明に含める。値側の `StaminaTapButton` の扱いは 10-2a）**。`tooltip_text` も同じ。**ダイヤ・コインの値の部分のタップでは何も起きない**（仮置き。従来の挙動から。人の決定ではない。H-U23）。**桁数の前提: ダイヤ 6 桁＋「+」・コイン 8 桁＋「+」・スタミナ 3 桁 / 3 桁（決定）。最上段の寸法: 数値の文字 32（据え置き）、要素の間隔 8、最上段パネルの左右の余白 12、外側の左右の余白 24（10-1。決定 2026-12-14）** |
| **「+」ボタン**（**決定: 丸で囲った形・直径 40・[アイコン][+][値] の並び・押しても何も起きない**。以下の間隔 8（アイコン・値との間）・ノード名・作り・色・押下の見た目・読み上げ名は**仮置き**。H-U21〜H-U23。上流 R3） | スタミナ・ダイヤ・コインの**アイコンと値の間**に 1 つずつ（アイコンの右・値の左。間隔は両側 8。仮置き。旧の「値との間隔 8」の引き継ぎ）。ノード名 `StaminaPlusButton`・`CoinPlusButton`・`DiamondPlusButton`（**各 `…Box` の直下の子**で、アイコンの次・値の前。旧は `Row` の直下の兄弟だった）。**スタミナの「+」はアイコン側・値側のどちらのタップ領域とも重ならない**ので、「+」を押してもポップアップは開かず、アイコン・値のタップは「+」に届かない（10-2a の H-U11）。作りは `Button`（`custom_minimum_size` 40×40・文字「+」・`StyleBoxFlat` の角丸 20＝丸・縁 3 の輪郭。塗りは最上段より少し明るい紺。色は仮置き。**文字サイズ・余白は S5 で 40×40 に収まる値にする**）。**頭打ちの末尾の「+」（`HomeText` の文字）とは、丸の輪郭で見分ける**。**`pressed` は接続しない**（空のハンドラは置かない。ストアへの遷移を足す残件 R1 で接続する。導線ボタンの「遷移先ができるまで何もしない」先例〔P3〕と同じ扱いで、押しても `_is_leaving` も画面も変わらない）。`disabled` にはしない（灰色にして「使えない」と見せない。押下の見た目はテーマのまま。仮置き）。**読み上げ名（仮置き）**: `accessibility_name` と `tooltip_text` を「スタミナを増やす」「ダイヤを増やす」「コインを増やす」（`HomeText` の定数。説明は付けない）。**押しても何も起きないのに「増やす」と読む食い違いは、R1 まで残る**（実機の読み上げは未確認）。**押す領域は H-U22** |
| スタミナの回復タイマー（**決定: デフォルト非表示。スタミナをタップするとポップアップで表示**） | 前の版の「値の下に mm:ss を常時表示する行」は**なくなる**（`StaminaRemainLabel` を最上段の箱から外し、ポップアップの中へ移す）。**最上段の高さが 1 行ぶん低くなる**（残り時間の行の固定の高さが無くなる）。タイマー（`StaminaTimer`）・計算・止める条件は変えない。ポップアップの仕様は **10-2a** |
| 並び・寄せ | HBox で、スタミナの箱の次に `Spacer`（`size_flags_horizontal = EXPAND`）を置き、左寄せ（レベル・スタミナ）と右寄せ（コイン・ダイヤ）に分ける。コイン・ダイヤの並び（コインが左、ダイヤが右）は人の指示の順（[コイン:右寄せ][ダイヤ:右寄せ]） |

**導線のボタン（左右の縦の列）**

| 項目 | 既定案（仮置き。静止画で直す） |
| --- | --- |
| ノード名 | **既存の名前を残す**: `MailButton`・`NoticeButton`・`LoginBonusButton`。**足す**: `NotificationButton`。バッジは `MailBadge`・`NoticeBadge`・**`NotificationBadge`（足す）**。**所属の親だけが変わる**: `NoticeButton`・`NotificationButton` は `Margin/Root/Middle/LeftNav`、`LoginBonusButton`・`MailButton` は `Margin/Root/Middle/RightNav`（`NavRow` は無くなる） |
| 作り | `Button`（文字は空）。アイコンは `Button.icon`（`expand_icon = true`、`icon_alignment = CENTER`）に、`ItemIconTable.texture_of("ui/nav_mail")` などで入れる（presenter の `_setup_nav_icons()`。動的な `load` はしない） |
| 大きさ（**決定: 既定案を採用。実寸は S5 の静止画・実測で確かめる**） | ボタン 144×144（押す領域。端末の約 48 dp 相当の下限）。絵は 88 程度で中央。間隔 16。縦の列は 4 つのボタンが縦に 2 つずつなので、小さくしても横幅への影響は小さい（横幅は、左右の列の間が空くだけで制約にならない）。実寸は静止画・実測で確かめる |
| 見た目 | 暗い紺の角丸（既存のパネルと同系の色。通常・押下・無効で明るさを変える）。文字・ラベルなし。**数字は入れない** |
| バッジ（**位置は決定: アイコンの右上**） | 赤い塗りの丸 36×36・縁 4 の白 0.9・**数字なし**。ボタンの**内側の右上**に固定（ボタンの外へはみ出さない。縦の列の隣のボタンとの間隔 16 に食い込まない）。子の `PanelContainer`・`mouse_filter = IGNORE`。出し入れは: お知らせ＝既存の `HasUnreadInformationUseCase`、**通知＝`HasUnreadNotificationUseCase`（notification 5 節）**、メールは下の注 |
| 読み上げ・名前（N1。仮置き） | 各ボタンに **`accessibility_name`**（Godot 4.5 以降。この版は 4.7）として「メール」「お知らせ」「通知」「ログインボーナス」を付ける。未読の点があるときは「お知らせ（未読あり）」「通知（未読あり）」に切り替える。`tooltip_text` も同じ文字。文字列は `HomeText` の定数。**実際の読み上げ（VoiceOver・TalkBack）での動作は未確認**（S5 で実機。確かめられなければ PR に「未確認」と書く） |
| 押下の接続 | 4 つとも `pressed` を接続し、**`_is_leaving` を 4 つで共有**（連打しても 1 回の遷移）。通知は `_router.goto_notification()` |
| メールのバッジ（既存） | 今は輪郭だけの円が常時出ている（未読の取得経路が無い。mailbox の対象外・R4）。**既定案: 現状の輪郭の円のまま移す**（決定済みの Q10 を変えない）。**決定（人が既定案を採用）**: 残す（10-7 の H-U3） |

### 10-2a. スタミナのポップアップ（回復タイマー）

**決定**（人の指示）: 回復タイマーはデフォルト非表示。スタミナをタップするとポップアップで表示する。**以下のうち、部品（H-U10）・タップ領域の構成（H-U11。2026-12-14 に見直し）・内容の文（H-U12）・閉じ方（H-U13）・位置（H-U16）・毎秒更新（H-U19）は 2026-12-14 に人が決定した。残りの「アクセシビリティ」は人の指示に無いので、既定案（仮置き）**。10-7 に確認事項として挙げた（H-U14 は 2026-12-14 に「+」へ置き換わった。H-U11 は同日に見直した。「+」まわりの仮置きは H-U21〜H-U23）。

| 項目 | 既定案（仮置き） | 理由・代替 |
| --- | --- | --- |
| ポップアップの部品（H-U10。**決定**: 人の回答 2026-12-14。この行と H-U11〜H-U13・H-U16・H-U19 の行は決定で、列見出しの「既定案（仮置き）」には当たらない） | **自前のパネル**（`PanelContainer`）を `Home` の直下に置き、通常は非表示にする。Godot の `Popup`・`PopupPanel`・`AcceptDialog`（ウィンドウ）は使わない | 実コードの前例: 重ねる部品はすべて自前のパネル（`ConfirmDialog`・`ReceiveResult`・`InformationBody`・`Toast`）で、`Popup`・`AcceptDialog` は `contexts`・`core` のどこにも使われていない（検索した）。ウィンドウ系はモバイル・埋め込みウィンドウでの挙動が未確認で、`stretch/mode` とも相性が読めない。自前なら位置・見た目（既存のパネルの色）・テストを他の部品と揃えられる |
| タップ領域・ノード構成（H-U11。**決定（2026-12-14。2026-12-15 に具体化）**: スタミナは「+」以外の部分、すなわち**アイコンと値の両方**がタップでポップアップを開く。「+」は開かない。実機での押しやすさは H3 で確かめる。**以下の構成・ノード名・`pressed` の扱いは仮置き**） | **既定案（仮置き）: アイコンと値をそれぞれ別の `Button` で覆う（2 つ）**。`StaminaBox` は **`HBoxContainer`（間隔 8・透明・左右の余白なし）**で、子は左から ① `StaminaIconArea`（`PanelContainer`・透明。中に `StaminaIcon` 40 と、全面を覆う **`StaminaIconTapButton`**〔`Button`・flat・文字なし〕）、② `StaminaPlusButton`（40×40）、③ `StaminaValueArea`（`PanelContainer`・透明。中に `StaminaValueLabel`〔`mouse_filter = IGNORE`〕と、全面を覆う **`StaminaTapButton`**〔`Button`・flat・文字なし〕）。`PanelContainer` は子の最小の大きさに合わせて広がるので、各 `Button` は自分の領域の全面を覆い、値の幅に追従する。**ノード名**: 値側は従来の名前 `StaminaTapButton` を残し（名前は残るのでクリックの作りは同じ。ただしパスは変わるので、e2e の `TAP_PATH` は直す。10-10）、アイコン側を `StaminaIconTapButton` とする（仮置き）。**`pressed` の扱い**: 2 つとも同じ `_on_stamina_pressed`（「開く」専用。10-2a の閉じ方の行）に接続する。**「+」を押してもポップアップが開かないことの担保は、矩形が重ならないこと**（アイコン側の右端と「+」の左端、「+」の右端と値側の左端が、それぞれ間隔 8 だけ離れる。重ね順・`mouse_filter` に頼らない）。**`StaminaBox` の左右の余白は 0**（旧の 8→0 を維持。アイコン・「+」・値の間隔 8 は `HBoxContainer` の間隔で作る。仮置き）。**押す領域の高さは `StaminaBox` の見た目の高さ（アイコン・値の領域。絵 40 と文字 32 から約 48 の見込み。旧は約 56）に収め、最小高さの強制はしない**。アイコン側の押す領域は幅 40 と狭い（値側は桁で広がる）。**`StaminaIconArea`・`StaminaValueArea` は `PanelContainer` なので、空の `StyleBox`（`StyleBoxEmpty`。余白 0）で `panel` を上書きして、透明・余白 0 にする**（既定のテーマの余白が付くと、幅の見込みとアイコン側 40 幅の前提が崩れる）。**`StaminaBox/StaminaIconArea/StaminaIcon`・`StaminaBox/StaminaValueArea/StaminaValueLabel`・`StaminaBox/StaminaValueArea/StaminaTapButton` のパス（旧 `StaminaBox/ValueRow/...`・`StaminaBox/StaminaTapButton`）は変わる**（10-10）。**最上段の外側の高さは約 72（アイコン・値の領域の高さ約 48＋パネルの上下の余白 12×2。見込み。約 48 は絵 40・文字 32 からの見込みで、実測は S5）**で、最小高さを強制して最上段を高くはしない（既定案）。**押しやすさの目安（iOS 44 pt・Android 48 dp。1080 幅で約 122〜144）との差は仮置きで、H-U18 に挙げた**（人が静止画・実機で見る）。| `Button` は `pressed`・押下の見た目・フォーカス・読み上げの役割を持つ。**「+」をタップ領域の中に入れる案は、「+」を押したときにポップアップが開いてしまうので採らない（並びが [アイコン][+][値] になったので、領域を 1 つの矩形で作れず、2 つに分けるか穴を空けるかになる。上の X）**（人の決定は「+」以外のタップでポップアップ）。**代替（今回）**: (X) **全面を覆う 1 つの `StaminaTapButton` に、「+」の部分だけ穴を空ける**（`StaminaBox` に全面の `StaminaTapButton` を重ね、その上に `StaminaPlusButton` を後ろの兄弟として置き、重ね順と `mouse_filter = STOP` で「+」が先に受ける）。`Button` が 1 つで読み上げ・フォーカスが 1 つにまとまり、アイコン側が狭い問題も無いが、**矩形が重なる**ので「+」を押してもポップアップが開かないことが重ね順に依存する（H-U22 の押す領域を広げる実装とも相性が悪い。広げた領域の取り合いになる）。採らない理由: 担保が重ね順で、テストが「矩形が重ならない」で書けない。(Y) `Button` を使わず `StaminaBox` の `gui_input` で「+」以外の x 範囲を判定する: 押下の見た目・読み上げの役割が無い。却下。旧からの代替: (A) `StaminaBox` 自体を `Button` にする（幅を固定値で持つ必要があり、桁数で崩れる）、(B) `gui_input` で検出する（押下の見た目・読み上げの役割が無い） |
| 内容（H-U12。**決定**: 人の回答 2026-12-14「この 3 つの文言で OK」。下の 3 つの文言と、行なしは開かないことを指す） | 「**次の回復まで mm:ss**」（1 時間以上は h:mm:ss。**`HomeText.remain_text` をそのまま使う**。前の版で mm:ss だけにしていた変更は**元に戻す**）。**満タン**（現在値が最大値以上）のとき「**スタミナは満タンです**」。**残り時間なし**（回復間隔・最大値が分からない・起点が読めない）のとき「**回復までの時間は表示できません**」。**スタミナの行が無い**（`is_present` が偽）ときは**ポップアップを開かない**（タップしても何も起きない） | 満タンの文は Nexus の既定案（overview N8 (f)）どおり。3 つの文言は人が了承した。`HomeText` に `stamina_popup_text(display)` を足す（`remain_text` が空でないならそれ、空なら最大値／不明の文） |
| 閉じ方（H-U13。overview N8 (g)。**決定**: 人の回答 2026-12-14「スタミナ表示に関してであれば 5 秒、背面にタップを通さない挙動でよい」。範囲はスタミナ表示のポップアップだけで、他の画面のポップアップの閉じ方までは決めていない） | ① **全面の `StaminaPopupLayer` が受けたタップで閉じる**。**スタミナ上のタップも同じ**（レイヤーはスタミナのボタンより前面にあるので、ポップアップが開いている間は `StaminaTapButton.pressed`・`StaminaIconTapButton.pressed` には到達しない）。**そのタップは背面に通さない**＝メールなどのボタンを誤って押さない。② **5 秒で自動**（`OverlayHost` の自動クローズのタイマー。開くたびに 5 秒から数え直す）。③ **閉じる経路は `OverlayHost` の中**（全面のタップ・自動タイマー）。**タッチ（`InputEventScreenTouch` の押下）でもマウス左でも閉じる**（エミュレートされたマウス押下は無視）。ホームを離れるとき、タイマーは**ホストが止める**（presenter の `_exit_tree` では止めない）。**戻る操作は処理しない**（画面の戻るへ流す。軽い案内の型）。**重ね表示の規約（`.claude/coding-standards.md`「画面に重ねる部品」）に従い、`OverlayHost` の `HINT` 型で載せる（#72。API は `.claude/architecture.md` の「OverlayHost」）**。**`_on_stamina_pressed`（`StaminaTapButton.pressed` と `StaminaIconTapButton.pressed` の両方が接続する）は「開く」専用**（開いているときは呼ばれない。念のため、見えているなら何もしない。遷移中〔`_is_leaving`〕も開かない。開いている間にスタミナの行が無くなったら `refresh_stamina()` が `close()` する。presenter の閉じる処理はこの `close()` のみ）。遷移中は 5 秒の自動と、行が消えたときの `close()` が保留・無効（下の `_is_leaving` の連動） | 5 秒はトースト（3 秒）より少し長く、数字が減るのを見られる長さ。人の指示は「ポップアップ」までで、閉じ方は仮置き（Nexus の既定案は「どこかをタップ、または数秒で自動」）。代替: 自動で閉じない（タップだけ）／3 秒 |
| 開いている間の更新（H-U19。**決定**: 人の回答 2026-12-14「更新する」） | **新しいタイマーは足さない**。既存の `StaminaTimer`（1 秒）が呼ぶ `refresh_stamina()` の中で、**ポップアップが見えているときだけ**ラベルを `stamina_popup_text(display)` に更新する（開いた瞬間にも 1 回更新）。最大値に達したら `StaminaTimer` が止まるが、ポップアップの文は、止まる直前の更新で「スタミナは満タンです」になる。バックグラウンド復帰・マスター更新での `refresh_stamina()` も同じ。**見えていないときはラベルを更新しない** | 計算は今のまま（`GetStaminaDisplayUseCase` から `StaminaRecovery`）。時刻はその時点の `now` から求めるので、遅れが積み上がらない（既存の方針） |
| 位置（H-U16。**決定**: 人の回答 2026-12-14「スタミナの下に出すで OK」。左の縦の列の 1 番目〔お知らせ〕の上に重なる点は、この設計の記述どおり。実機での位置は H3・H4 で確かめる） | **スタミナの箱の下**（箱の左端に揃え、箱の下端から 8 下げる）。`Home` の直下に置くので、`StaminaBox` のグローバルの矩形からコードで決め、画面の左右からはみ出さないように右端を抑える。**左の縦の列の 1 番目（お知らせ）の上に重なる**（開いている間は背面のタップを受けないので問題ない） | コンテナの外に置くので、位置はコード。代替: 最上段のパネルの中に伸ばす（最上段の高さが変わって下の列がずれる）。却下 |
| 見た目 | 既存のパネルと同系（暗い紺・角丸 28・縁 3）。文字 32。余白は上下 12・左右 20。**数値・色は仮置き**で静止画で直す | 他の画面のパネルと揃える |
| アクセシビリティ（H-U14。**「押せることを見た目で見せない」は 2026-12-14 に「+」ボタンへ置き換わった**。スタミナのアイコンと値は、今も見た目の目印は無いまま〔`flat`〕で、読み上げで押せることを伝える） | **読み上げの順序（仮置き）は アイコン → 「+」 → 値**（画面の左から右。ツリー順がそのまま読み上げ・フォーカスの順になる）。**アイコン側 `StaminaIconTapButton` に** `accessibility_name`「スタミナ」と `accessibility_description`「タップすると次の回復までの時間を表示します」を付ける（文は旧と同じ）。`tooltip_text` は同じ文字。**値側 `StaminaTapButton` は `focus_mode = FOCUS_NONE`**（フォーカスの順に入れない。読み上げの二重を避ける。指でのタップには効く。値の文字は `StaminaValueLabel` の文字として読まれる見込み）。**コイン・ダイヤ**: アイコンと値のラベルに「コイン」「ダイヤ」の名前（10-2）、「+」はその間。「+」の読み上げ名は 10-2（仮置き）。ポップアップを開いたときの読み上げの通知は**しない**（実機での動作が未確認のため、まず足さない） | **実際の読み上げ（VoiceOver・TalkBack）での動作は未確認**（S5 で実機。確かめられなければ PR に「未確認」）。フォーカスの順は **アイコン → 「+」（値側はフォーカスに入れない）**の見込み。キーボード・外付けのフォーカス移動での 2 つの `Button` の扱いも未確認 |
| 桁あふれ（H-U15。overview **N9**） | 表示の最大桁（ダイヤ 6 桁・**コイン 8 桁。2026-12-14 に 9 桁から変更。I6**）は人の指示（I5・I6）。**超えた値は、最大値に「+」を付けて頭打ち**（決定）: ダイヤ > 999,999 → 「999,999+」、コイン > 99,999,999 → 「99,999,999+」。ちょうど最大値のときは「+」を付けない。**`HomeText.coin_text`・`diamond_text` が表示専用に行う**（定数 `COIN_DISPLAY_MAX = 99999999`（今は 999999999。10-10）・`DIAMOND_DISPLAY_MAX = 999999`。`HomeSummary` の値・合算（`DiamondTotal`）は変えない＝計算と保持は実際の値のまま）。**スタミナは 3 桁（決定。最大 999 / 999）**。スタミナの値は頭打ちしない（最大値超過は「55 / 50」のように丸めない決定のまま。4 桁以上は想定しない）。**省略記号の保険（`TRIM_ELLIPSIS`）は残す**（頭打ちで文字数が有限になったので通常は出ない。**幅の余りが薄い〔10-1〕ので、出たら見積りの不足として S5 で直す**）。**サーバー側の所持数の上限があるかは未確認**（根拠は N9。S2 で確認予定） | 頭打ちは実際の所持数と食い違う表示だが、「+」で「それ以上」であることを示す（人の決定）。代替だった「省略記号だけ」「単位の省略」は採らない |
| 既存の処理への影響 | **`HomePresenter._is_leaving`・導線のボタンの接続は変えない**（`_is_leaving` の setter が `OverlayHost.is_leaving` へ連動する。遷移中はシーンごと破棄されるので実害なし）。ポップアップが開いている間は `StaminaPopupLayer` が全面でタップを受けるので、導線のボタンは押せない（誤遷移の防止）。閉じたあとは通常に戻る。**最上段の「+」も同じで、ポップアップが開いている間は押せない**（レイヤーが受けて閉じる。背面に通さない）。`StaminaTimer`・`refresh_stamina()` の呼び方は変えず、ポップアップの更新を 1 か所足すだけ | |

### 10-3. アイコンの自作（形式・置き場・作り方）

**既定案: 既存のアイコンの流儀に乗せる**（`docs/ASSETS.md`。自作の SVG を `tools/icons/generate_icons.py` が生成し、`ItemIconTable` に `preload` して引く）。理由: 外部素材を使わない決定（C5b）に合い、生成物の検査（`make check-icons`）・複製の検査（`make check-release`）・規格（128×128・限定パレット・4KB 以下）がそのまま使える。却下: ① コード（`_draw`）で描く（見た目の確認・差し替えがコードの変更になり、テーマの色と二重管理。規格の検査も効かない）② 実行時にテクスチャを生成する（毎回の生成コスト・テストが重い。SVG なら import 済み）。

| 項目 | 内容 |
| --- | --- |
| 置き場 | `assets/icons/ui/<名前>.svg`（既存の `stamp_check` と同じ置き場）。表のキーは `ui/<名前>` |
| 追加するアイコン（7 点） | `ui/nav_mail`（封筒）、`ui/nav_info`（円の中に「i」＝点と縦棒の図形。**文字・フォントは使わない**）、`ui/nav_bell`（鈴）、`ui/nav_calendar`（カレンダー。上に 2 つの輪、枠と升目。**数字・文字は入れない**）、`ui/stamina`（雷。既存の `bolt` テンプレート）、`ui/coin`（**金色**のコイン。既存の `coin` テンプレートの色を `gold` にする）、`ui/diamond`（ダイヤ。既存の `diamond` テンプレート） |
| 色（仮置き） | 既存の限定パレット（`PALETTE`）から選ぶ。導線の 4 つは同じ系統の明るい色で統一（例: 封筒＝`cream` 系、i＝`sky`、鈴＝`gold`、カレンダー＝`rose` の見出し帯＋`cream`）。雷は既存のスタミナの色（`lime`）に揃える。コインは `gold`（**現行の `items/coin` は橙の `amber` で「金色」ではない**ので、UI 用に別のキーを作る）。ダイヤは `sky`（既存の `free_diamond` と同じ） |
| 生成 | `generate_icons.py` に、新しいテンプレート `envelope`・`info`・`bell`・`calendar` の 4 つと、`UI_SPECS`（キー → テンプレートと引数）を足す。`build_all()` が出力に含め、`build_table()` が `ItemIconTable` に `ui/...` を足す。`make icons` で再生成し、`make check-icons` を通す。`tools/tests/test_check_icons.py` にキーの追加を反映する |
| 引き方 | 導線: `ItemIconTable.texture_of("ui/nav_mail")` を `Button.icon` へ。最上段の 3 つ: 今の `ItemIcon.setup("item", id, ...)` を、**`ItemIcon.setup_key(key, size)`（足す。`items/` 以外のキーで直接引く。`resolved_key` も持つ）**に変えて `ui/stamina`・`ui/coin`・`ui/diamond` を引く。絵が無いキーは `fallback/unknown`（空表示にしない） |
| 報酬の絵との分離 | 報酬・所持品の一覧は引き続き `items/<id>`（`stamina_50` は薬びん・`coin` は橙・`free_diamond`）。**ホームの最上段だけが `ui/` の絵を使う** |
| 容量 | 追加 7 点で数 KB（既存 41,792 B の約 1 割未満の見込み。実測は S5 で `docs/ASSETS.md` の表に追記） |
| 確認 | `godot --path . res://debug/icon_gallery.tscn` に新しいキーも並べる（静止画。見た目は人が静止画で確定する前提） |

### 10-4. 通知の点（ホーム側）

出す条件・取得の契機・トースト受信での更新は [notification 5 節](../notification/client_design.md)。ホームの presenter は、`HasUnreadNotificationUseCase`（メモリを見るだけ）と `EnsureNotificationBadgeUseCase`（login のあと 1 回だけ通信）を、`setup(...)` の**末尾の省略可能な引数**で受ける（`null` なら触らない。既存の `setup` の呼び方はそのまま動く）。`reload()` で点を決め、`EventBus.notification_received` と `EnsureNotificationBadgeUseCase.badge_updated`（Ensure の応答。通信中にホームが作り直されても最新のホームが受ける。`master_data_loaded` と同じ形）を購読して付け直し、`_exit_tree` で切る。Ensure は `_ready` の最後に **`await` せずに**呼ぶ。**ホームは開くたびには通信しない**という決定（Q2）は保つ（login のあと 1 回だけ。**人が既定案を採用 = 決定**）。

### 10-5. 変更するファイル（実装 S5。ここでは一覧だけ）

| 場所 | 変更 |
| --- | --- |
| `contexts/player/presentation/home/home.tscn` | **レイアウトの作り直し**: `PlayerPanel`（名前・ID）・`StaminaPanel`・`CurrencyRow`・`NavRow` を無くし、`TopBar`・`Middle`（`LeftNav`・`Spacer`・`RightNav`）を作る（10-1 の構成）。題のラベル 3 つを無くす。ボタン 4 つ（`NotificationButton` を足す。左の列の 2 番目）を 144×144・文字なしに。バッジ 3 つ（`NotificationBadge` を足す）を 36×36・内側の右上に。最上段の絵を `setup_key` に |
| `home.tscn`（ポップアップ・追加分） | `StaminaBox` を `HBoxContainer`（間隔 8・透明）に変え、`StaminaIconArea`（`StaminaIcon`＋`StaminaIconTapButton`）・`StaminaPlusButton`・`StaminaValueArea`（`StaminaValueLabel`＋`StaminaTapButton`）にする（2026-12-15。10-2a の H-U11）。`StaminaRemainLabel` を最上段から外し、`Home` 直下の `StaminaPopupLayer`（`OverlayHost` のスクリプトを付ける。ノード名・一意名・パスは不変）・`StaminaPopup` に移す（10-1 の構成。`StaminaPopupTimer` ノードは置かない） |
| `home_presenter.gd`（ポップアップ・追加分） | `_stamina_tap_button`・`_popup_host: OverlayHost`（`%StaminaPopupLayer`）・`_popup` の `@onready`（`%` の一意名）。`_ready` で `_popup_host.register(&"stamina", _popup, HINT, true, POPUP_AUTO_CLOSE_SEC)`（`POPUP_AUTO_CLOSE_SEC := 5.0`）。`StaminaTapButton.pressed` を `_on_stamina_pressed`（開く専用。スタミナの行が無ければ何もしない）に接続。開閉は `_popup_host.open()`／`is_open()`／`close()`（全面タップと自動タイマーはホストが処理）。`refresh_stamina()` に、見えているときだけポップアップの文を更新する 1 か所と、行が消えたときの `close()` を足す。`_is_leaving` の setter でホストの `is_leaving` に連動。タイマーを止める処理は presenter から消えた（ホストが止める）。`_stamina_remain_label` の参照先を新しいパスに |
| `home_presenter.gd` | `NameLabel`・`IdLabel` の `@onready` と、`reload()` の `_name_label.text`・`_id_label.text` の設定を**削る**。`@onready` のパスを新しい構成に（**シーン内の一意名 `%Name` を使うと、今後の再配置でパスが変わっても壊れない**。既定案: presenter は `%` で取る）。`_notification_button`・`_notification_badge` を取り、`pressed` を `_on_notification_pressed` に接続（`_is_leaving` 共有）。`_setup_nav_icons()`・`accessibility_name` の設定・点の出し入れ・`Ensure` の呼び出し・`EventBus` の購読と切断。`_setup_icons()` を `ui/` のキーに。残り時間のラベルは短い形（10-2） |
| `home_text.gd` | **`name_text`・`id_text` を削る**（使う画面が無くなる。ほかの用途が無いことは S5 で検索して確かめる）。**`remain_text` は元の「次の回復まで mm:ss」のまま**（前の版の「mm:ss だけ」にする変更は取りやめ）。**`stamina_popup_text(display)` を足す**（10-2a）。**`coin_text`・`diamond_text` に頭打ち（最大値を超えたら「99,999,999+」「999,999+」（コインは 2026-12-14 に 8 桁へ。旧は「999,999,999+」）。ちょうど最大値は「+」なし）を足す**（10-2a の桁あふれ。上限は `HomeText` の定数）。ボタン・最上段の名前（読み上げ用）の定数 |
| `core/presentation/item_icon/item_icon.gd` | `setup_key(key, size)` を足す |
| アイコン生成（10-3） | `tools/icons/generate_icons.py`: 新しいテンプレート 4 つ・`UI_SPECS`（ui 系のキーの表）を足し、**`STAMP_KEY` 1 つだけを前提にした `build_all()`・`expected_files()`・`build_table()` を ui 系の複数キーに一般化**する。**冒頭コメント（出力の一覧に `stamp_check` だけが書いてある）を直す**。`core/presentation/item_icon/item_icon_table.gd`（生成物。`ui/` のキーが 7 つ増え、キーの説明コメントも変わる。手で編集しない）。`tools/icons/check_icons.py`（「表と実在」の検査の説明が `stamp` 前提。`ui/` の複数キーに合うか確かめる）。`tools/tests/test_check_icons.py`（「items 29・fallback 9+1・stamp 1・表 1 = 41 ファイル」の期待が増える）。`tests/unit/core/presentation/item_icon_table_test.gd`（`ui/` の 7 点の存在）。`docs/ASSETS.md`（置き場・キー・容量の表） |
| `app/scene_router.gd`・`app/app_context.gd` | 通知（notification 3-4） |

### 10-6. 既存のホームのテスト・e2e ドライバーへの影響（洗い出し。配置の作り直しでパスが大きく変わる）

**ノードのパスは、`NavRow`・`StaminaPanel`・`CurrencyRow`・`PlayerPanel` 内のレベルのすべてが変わり、`PlayerPanel`（名前・ID）は無くなる**（前の版の「パスは変わらない」は成り立たない）。変わるパスの対応:

| 旧 | 新（既定案） |
| --- | --- |
| `Margin/Root/NavRow/NoticeButton`（と `/NoticeBadge`） | `Margin/Root/Middle/LeftNav/NoticeButton`（と `/NoticeBadge`。左の列の 1 番目） |
| `Margin/Root/NavRow/MailButton`（と `/MailBadge`） | `Margin/Root/Middle/RightNav/MailButton`（と `/MailBadge`） |
| `Margin/Root/NavRow/LoginBonusButton` | `Margin/Root/Middle/RightNav/LoginBonusButton` |
| （無い） | `Margin/Root/Middle/LeftNav/NotificationButton`（と `/NotificationBadge`。左の列の 2 番目） |
| `Margin/Root/PlayerPanel/VBox/Row/LevelLabel` | `Margin/Root/TopBar/Row/LevelLabel` |
| `Margin/Root/PlayerPanel/VBox/NameLabel`・`.../Row/IdLabel`（`PlayerPanel` ごと） | **無くなる**（ホーム画面に表示しない。決定） |
| `Margin/Root/StaminaPanel/VBox/ValueRow/StaminaIcon`・`.../StaminaValueLabel` | `Margin/Root/TopBar/Row/StaminaBox/StaminaIconArea/StaminaIcon`・`.../StaminaBox/StaminaValueArea/StaminaValueLabel`（2026-12-15。10-2a。旧の `StaminaBox/ValueRow/...` から変わる） |
| `Margin/Root/StaminaPanel/VBox/StaminaRemainLabel` | **最上段から外れ、`Home` 直下の `StaminaPopupLayer/StaminaPopup/StaminaRemainLabel` へ移る**（ポップアップを開いたときだけ見える。10-2a） |
| （無い） | `Margin/Root/TopBar/Row/StaminaBox/StaminaValueArea/StaminaTapButton`（値側のタップの領域）・`.../StaminaBox/StaminaIconArea/StaminaIconTapButton`（アイコン側）、`StaminaPopupLayer`（`OverlayHost`） |
| `Margin/Root/CurrencyRow/CoinPanel/VBox/ValueRow/CoinIcon`・`CoinValueLabel` | `Margin/Root/TopBar/Row/CoinBox/CoinIcon`・`CoinValueLabel`（`CoinBox` は `HBoxContainer`。「+」`CoinPlusButton` はアイコンと値の間） |
| `Margin/Root/CurrencyRow/DiamondPanel/VBox/ValueRow/DiamondIcon`・`DiamondValueLabel` | `Margin/Root/TopBar/Row/DiamondBox/DiamondIcon`・`DiamondValueLabel`（「+」`DiamondPlusButton` はアイコンと値の間） |
| `StaminaTitle`・`CoinTitle`・`DiamondTitle` | **無くなる** |
| （無い。2026-12-14） | `Margin/Root/TopBar/Row/StaminaBox/StaminaPlusButton`・`.../CoinBox/CoinPlusButton`・`.../DiamondBox/DiamondPlusButton`（「+」。各 `…Box` の直下でアイコンと値の間。10-2。2026-12-15 に `Row` の直下から移した） |

| 場所 | 影響 | 直し方 |
| --- | --- | --- |
| `tests/unit/contexts/player/presentation/home_presenter_test.gd` の定数（`LEVEL`・`STAMINA`・`REMAIN`・`COIN`・`DIAMOND`。10〜16 行目付近） | **壊れる**（パスが変わる） | 新しいパスに更新 |
| 同 `…_test.gd` の**名前・ID に触れるテスト**: 定数 `NAME`・`ID`（10・11 行目）、ログイン済みの表示（76・77 行目付近。名前「taro」・「ID: ABCD1234」）、未ログイン（86〜90 行目付近。名前の位置に「ログインしていません」、ほかは「-」）、名前が null・空・level なし（95〜99 行目付近。「名前なし」）、144 行目付近（名前「x」） | **壊れる／意味を失う**（ラベルが無い） | **名前・ID の assert を削る**。残す観点は、レベル（「Lv.N」「Lv.-」）・スタミナ・コイン・ダイヤの表示と、未ログインで「-」になること（名前の位置の文は無くなる）。名前の組み立て（null・空 → 「名前なし」）の観点は、`HomeText.name_text` を削るので不要。`HomeSummary` が名前・ID を持つこと（`home_use_cases_test.gd` の「名前・ID・レベル…が入る」）は**変えない**（ドメインはそのまま） |
| 同 `…_test.gd` の導線のテスト（「メール」「お知らせ」の `text`・高さ 160 以上） | **壊れる**（文字が無い・大きさ 144） | `text` が空・`accessibility_name`・押す領域の大きさ（144 以上）・4 つのボタンに置き換える |
| 同 `…_test.gd` のログインボーナスのボタンの `text`（「ログインボーナス」）と、「メール・お知らせの隣（同じ行）」の確認 | **壊れる**（文字が無い。並びが縦の列に変わる） | `accessibility_name`と、「ログインボーナスとメールが同じ列（右）、お知らせと通知が同じ列（左）で、上から決定の順」の確認に置き換える |
| 同 `…_test.gd` のアイコンの検査（パスと `resolved_key` が `items/stamina_50`・`items/coin`・`items/free_diamond`） | **壊れる**（パスとキーが変わる） | 新しいパスと `ui/stamina`・`ui/coin`・`ui/diamond` に更新（大きさは 40（2026-12-14。旧 48）） |
| 同 `…_test.gd` の画面内に収まる検査のパス一覧（`PlayerPanel`・`StaminaPanel`・`CurrencyRow/...`・`NavRow/...`、`size.y >= 160`）と、ラベルとアイコンが同じ行（値の幅が収まる）の検査（320〜345 行目付近） | **壊れる** | 新しいパス（`TopBar`・`Middle/...`）に更新。**最上段の中の要素が重ならず、パネルに収まる**（レベル・スタミナ・コイン・ダイヤ）、**縦の列が最上段・画面の端と重ならない**、4 つのボタンが画面内に収まることを足す。コイン 99,999,999+（8 桁）・ダイヤ 999,999+ の桁でも最上段が収まる検査を足す（**2026-12-14 に寸法が変わったので、これらの検査の期待値は 10-10 のとおり直す**） |
| 同 `…_test.gd` の残り時間のテスト（`REMAIN` が「次の回復まで 03:20」・最大値のとき空文字。`test_recovering_shows_remaining_time_and_runs_timer`・`test_tick_updates_and_stops_at_max` など） | **変わる**（`REMAIN` のパスが変わり、ラベルはポップアップの中で、**見えていないときは更新されない**） | 定数 `REMAIN` を `StaminaPopupLayer/StaminaPopup/StaminaRemainLabel` に。テストは**先に `StaminaTapButton.pressed.emit()` でポップアップを開いてから**文を確かめる。文の期待は**元のまま「次の回復まで 03:20」**（前の版の「03:20 だけ」への変更は取りやめ）。最大値のとき「スタミナは満タンです」。`StaminaTimer` の止まり方（最大値で止まる）の assert は変わらない（タイマーは最上段の値の更新のためで、ポップアップの有無に依らない） |
| **旧 1〜9 節の記述**（実装 PR で直す対象） | 1-2 の図（52 行目付近: `StaminaRemainLabel font 36「次の回復まで 04:32」。高さを固定`）、1-3 の「スタミナ」の行（76 行目付近: 「最大値未満のとき次の回復までは mm:ss。行は残して高さを保つ」）と状態の表の「残り時間」の列、3-4 の更新の記述 | **常時表示ではなくなる**（タップのポップアップ）。実装 PR で、これらを 10-2a の記述に合わせて直す（本節が置き換えている旨の注記は冒頭に付けた） |
| 同 `…_test.gd` の `REMAIN` の空文字の assert（`test_shows_full_player`＝80 行目付近、`test_tick_updates_and_stops_at_max`＝123 行目付近、`test_max_unknown`＝143 行目付近、`test_interval_unknown`＝155 行目付近） | **意味を失う**（常時表示のラベルが空であること＝残り時間が出ないこと、を見ていた。新設計ではラベルは見えていないとき更新されず、初期の空のまま通ってしまう） | **ポップアップを開いて文を確かめる形に直す**: `test_shows_full_player`（50 / 50）と `test_tick_updates_and_stops_at_max`（最大値に達した後）→「スタミナは満タンです」、`test_max_unknown`（最大値不明）と `test_interval_unknown`（回復間隔不明）→「回復までの時間は表示できません」。**開く前（ポップアップが非表示）はラベルを見ない**。タイマーが止まる assert はそのまま |
| `home_stamina_popup_test.gd`（ポップアップのテストは #72 でこのファイルに分けた）に**足すテスト**（ポップアップ） | 新規 | 開く（回復中・満タン・残り時間なし・行なし〔開かない〕の 4 状態の文）・閉じる（`StaminaPopupLayer` のタップ・**スタミナ上のタップもレイヤーが受けて閉じる＝開いている間は `StaminaTapButton.pressed` に届かない**・ホスト内部の Timer の 5 秒。**タッチでも閉じる・エミュレートされたマウス押下は無視・戻る操作は処理しない・遷移中は `is_leaving` が連動して 5 秒の自動が保留される**）・`_on_stamina_pressed` は開く専用（見えているときに呼んでも何も起きない）・開いている間の毎秒の更新（`refresh_stamina()` を進めて文が減る）・最大値に達して文が切り替わる・見えていないときはラベルが更新されない・閉じたときに内部 Timer が止まる・ポップアップが開いている間は `StaminaPopupLayer` が導線のボタンへのタップを受けない（`_is_leaving` に影響しない）・`StaminaIconTapButton` の `accessibility_name`・`StaminaTapButton` の `focus_mode`・**押す領域（`StaminaIconTapButton`・`StaminaTapButton`）がそれぞれアイコン・値の領域を覆い、2 つとも「+」の矩形と重ならないこと、かつ 2 つの間に「+」があること（アイコン → 「+」 → 値の並び。2026-12-15）**（高さはアイコン・値の領域の高さ以上。最小高さの強制はしない）・**`--e2e` なしの単体で、アイコン側・値側のどちらを押してもポップアップが開き、「+」を押すと開かない**・`HomeText.stamina_popup_text` の純粋関数のテスト（回復中・最大・不明・行なし） |
| `home_presenter_layout_test.gd` の最上段の収まり（H-U9・H-U20。全部が最大の検査はこのファイルにある） | 最大の値の前提・寸法が変わる（**2026-12-14 に置き換え**） | **全部が最大**（レベル「Lv.100」・スタミナ「999 / 999」・コイン「99,999,999+」・ダイヤ「999,999+」）で、最上段（レベル・スタミナ・各「+」・コイン・ダイヤ）が 1 行に収まり、重ならず、パネルの内側に収まり、**省略記号が出ていない**（`text` の幅が収まる）ことを 1080x1920 で検査する（外側の幅 1032。旧は 984）。**「+」の大きさ 40×40・アイコンの右端との間隔 8・値の左端との間隔 8（並びが アイコン → 「+」 → 値であること）** も見る。（導線ボタンの端 24 の期待も同じファイル。`home_nav_layout_test.gd` に x 端の 48 の期待は無い。10-10）。余りが薄い（見積り約 +24。10-1）ので、検査の許容は実測の余りに合わせて S5 で決める |
| `HomeText` の頭打ち（新規。`home_use_cases_test.gd` ではなく `HomeText` のテスト） | 新規 | コイン（**8 桁。2026-12-14**）: 99,999,998 →「99,999,998」、99,999,999 →「99,999,999」（「+」なし）、100,000,000 →「99,999,999+」。ダイヤ: 999,999 →「999,999」、1,000,000 →「999,999+」。0・負・巨大な値。`HomeSummary` の値と `DiamondTotal` は変わらない（頭打ちは表示だけ）。スタミナ「999 / 999」の文字列。「+」の読み上げ名の定数 3 つ |
| 同 `…_test.gd` の `_is_leaving` の共有のテスト（3 つ） | 4 つに広げる | 通知のボタンを足す |
| `tests/unit/contexts/player/presentation/home_nav_layout_test.gd`（バッジがボタンの**文字**に重ならない） | **意味を失う**（文字が無い。`NavRow` も無い） | **書き換える**: 4 つのボタンが重ならない・画面外に出ない・バッジがボタンの内側に収まり隣のボタンに食い込まない・縦の列が最上段・画面の端と重ならない・1080x1920 と 720x1280 の両方、に置き換える。**最上段（最大桁 コイン 99,999,999+・ダイヤ 999,999+。2026-12-14）の収まりの検査は 1080 のみ**（実装 PR の実測: 720 幅では最上段が収まらないが、`project.godot` が `viewport_width=1080`・`stretch/mode=canvas_items` のため実機の論理幅は 1080 になる）。導線の配置は 720 でも検査する |
| `debug/e2e_login_bonus_driver.gd` の `HOME_LOGIN_BONUS_BUTTON_PATH`（e2e_driver.gd から分割）、`debug/e2e_mailbox_driver.gd` の `HOME_BUTTON`、`debug/e2e_information_driver.gd` の `HOME_BUTTON`・`HOME_BADGE`（いずれも `Margin/Root/NavRow/...`） | **壊れる**（`NavRow` が無い） | 新しいパス（上の表）に更新。ボタンの中心をクリックする作りは変えない。S5 で本物の画面で確かめる（未確認） |
| `debug/e2e_driver.gd` の `E2E_RESULT` の `remain=`（`E2E: ` の出力。`e2e_driver_test.gd` の `remain=12`・`remain=none`） | **変わらない**（`GetStaminaDisplayUseCase` の秒数をそのまま出す。ラベルの文字ではなく、前の版の「mm:ss だけ」の変更の影響も受けない） | 変更なし。ポップアップの文を確かめる出力は 10-8 の `E2E: stamina_popup` を新しく足す |
| `debug/e2e_information_plan.gd` の `info_badge`、ホームの `E2E_RESULT` | 変更なし（バッジの可視を返すだけ。パスだけ更新）。通知の ` notif_badge=on\|off` を足す（notification 7-2） | |
| `tests/unit/core/presentation/item_icon_table_test.gd`・`item_icon_test.gd`、`tools/tests/test_check_icons.py` | アイコンの数・キーの期待が増える | `ui/` の 7 点の存在、`setup_key` のテストを足す |
| 他の設計の md | mailbox・information の 2 節と、**login-bonus-calendar の 0 節 f・2 節の表（`NavRow`・値のノードのパス）**は、文字のボタン・下の配置・`NavRow` のパスを書いている | それぞれに、新しい配置（左右の縦の列）への注記を足した（実装後に実際のパスで確かめる） |

### 10-7. 未解決点だったもの（人が既定案を採用して決定。2026-12-06「他は全て既定案で OK」）と、S5 の実測が要るもの

| # | 内容 | 既定案 |
| --- | --- | --- |
| H-U1 | （解消）名前・ID の枠の置き場 | **決定: ホーム画面に表示しない**（人の回答 2026-12-06）。10-1・10-6 に反映 |
| H-U2 | 縦の列を置く高さ | **決定（人が既定案を採用）**: 最上段の直下から上寄せ（代替の画面の下半分は採らない） |
| H-U3 | メールの輪郭だけの円のバッジを、アイコン化後も残すか | **決定（人が既定案を採用）**: 残す（Q10・現状のまま） |
| H-U4 | 通知の点の出し方（login のあと 1 回の取得） | **決定（人が既定案を採用）**: notification 5 節（NC-P1） |
| H-U5 | 「コインは金色のコイン」: 新しい `ui/coin`（金）と、報酬の `items/coin`（橙）が別の色になる | **決定（人が既定案を採用）**: ホームだけ金色。報酬の絵も金に揃えるかは別の変更 |
| H-U6 | アイコンの大きさ（最上段の絵 48・導線のボタン 144×144）・最上段の文字の大きさ | **決定（人が既定案を採用）**だった最上段の絵 48 と文字 36 のうち、**文字は 36 → 32 に見直す**（H-U20。仮置き）。**2026-12-14（人の決定）: 最上段の値の絵は 48→40。文字は 32 のまま**。導線 144×144 は変えない。**実寸は S5 の実測・静止画で確かめる** |
| H-U7 | スタミナの回復タイマー（残り時間）の扱い | **決定（人の指示 2026-12-06。前の「mm:ss を値の下に常時表示」を置き換える）**: デフォルト非表示、タップでポップアップ。部品は H-U10、タップ領域のノード構成は H-U11、内容の文は H-U12、閉じ方は H-U13、位置は H-U16、毎秒更新は H-U19 で決定（いずれも 2026-12-14）。見た目での押せることの見せ方は H-U14（人の決定で見直し中。H-U15 は 2026-12-06 に決定済み） |
| H-U8 | レベルの表記 | **決定（人が既定案を採用）**: 「Lv.N」の文字 |
| H-U9 | 最大桁（コイン 99,999,999+・ダイヤ 999,999+・スタミナ 999 / 999）で最上段が 1 行に収まるか | **仮置き（S5 で実測）**。コインは 8 桁（99,999,999+）に変わった（2026-12-14）。10-1 の新しい見積り（外側 1032 基準）は**必要幅 約 1008（上流の見積り。床あり。余り 約 +24。未検証・実測ではない）。クライアント側の概算は約 980 で一致せず、差の原因は未確認（10-1）**。H-U20 |
| H-U10 | ポップアップの部品（Godot の `Popup`／`PopupPanel` か自前のパネルか） | **決定（人の回答 2026-12-14）**: 自前のパネルのまま。`Popup` を継承する形にはしない（理由は書き手の補足で、人の言葉ではない: 開閉を `OverlayHost` に登録する H-U13 の仕組みと二重になり、背面へタップを通さない挙動も合わせ直しになる）。実装: `home.tscn` の `StaminaPopup`。前例: `ConfirmDialog`・`ReceiveResult`・`InformationBody`・`Toast`。`Popup` の使用例は無い。10-2a |
| H-U11 | タップ領域・ノード構成（`StaminaBox` を `PanelContainer`＋重ねた `Button` にするか、`Button` 自体か、`gui_input` か。**2026-12-15: [アイコン][+][値] の並びで、アイコンと値の両方を押す領域にする作り方**） | **決定（人の回答 2026-12-14）**: `PanelContainer`＋`StaminaTapButton`（理由は書き手の補足）。**2026-12-14（人の決定 I6・見直しを了承）: 「+」ボタンはタップ領域の外に置く。2026-12-15（人の決定）: 並びは [アイコン][+][値]。タップ領域はアイコンと値の両方（「+」だけを除く）**。**仮置き（既定案）: アイコン側・値側をそれぞれ別の `Button`（`StaminaIconTapButton`・`StaminaTapButton`）で覆い、`StaminaBox` を `HBoxContainer` にして間に「+」を置く（2 つ）。代替: 全面を覆う 1 つの `StaminaTapButton` に「+」の部分だけ穴を空ける（重ね順・`mouse_filter`）。採らない理由: 「+」で開かないことの担保が重ね順になり、矩形が重ならないことをテストで確かめられない。** `StaminaBox` の左右の余白 0（仮置き）。パスは `StaminaBox/StaminaIconArea/...`・`StaminaBox/StaminaValueArea/...` に変わる。10-2a・10-10 |
| H-U12 | ポップアップの内容（回復中・満タン・残り時間なし・行なし。overview **N8 (f)**） | **決定（人の回答 2026-12-14「この 3 つの文言で OK」。実装: `home_text.gd`）**: 「次の回復まで mm:ss」「**スタミナは満タンです**」（満タンの文は Nexus の既定案どおり）「回復までの時間は表示できません」、行なしは開かない。10-2a |
| H-U13 | 閉じ方・自動で閉じる秒数（overview **N8 (g)**） | **決定（人の回答 2026-12-14「スタミナ表示に関してであれば 5 秒、背面にタップを通さない挙動でよい」。範囲はスタミナ表示のポップアップだけ。実装: `home_presenter.gd`・`OverlayHost`）**: 全面のレイヤーが受けたタップ（スタミナ上も同じ。背面には通さない。タッチでも閉じる）、5 秒で自動。実体は `OverlayHost` のタイマー（#72）。10-2a |
| H-U14 | スタミナが押せることの見せ方（overview **N8 (j)**。旧の既定案は「見せない」） | **2026-12-14（人の決定 I6）: 「見せない」は置き換わった。スタミナ・ダイヤ・コインに、アイコンと値の間（[アイコン][+][値]）に丸で囲った「+」ボタンを付けて見せる**（H-U21）。スタミナのアイコンと値のタップは見た目の目印なしのまま（`flat`。ポップアップの導線）。読み上げは アイコン側 `StaminaIconTapButton` の説明を維持（順序は アイコン → 「+」 → 値。仮置き）。「+」の読み上げ名は仮置き（H-U23）。**実機の読み上げは未確認**（DEVICE_CHECKS の C4・H5）。10-2・10-2a |
| H-U15 | 桁数の上限（ダイヤ 6 桁・コイン 8 桁）を超えた値の表示（overview **N9**） | **決定（人の回答 2026-12-06。コインの桁は 2026-12-14 に 9→8 桁。I6）**: 最大値に「+」を付けて頭打ち（ダイヤ「999,999+」、コイン「99,999,999+」）。**省略記号の保険は残す**（既存の `text_overrun_behavior = TRIM_ELLIPSIS` を変えない。頭打ちで文字数が有限になったので通常は出ない。出たら見積りの不足として S5 で直す）。サーバーの所持数の上限の有無は**未確認**のまま（N9。S2 で確認予定）。10-2a |
| H-U16 | ポップアップの位置（スタミナの下。overview **N8 (i)**）が、左の縦の列の 1 番目（お知らせ）の上に重なること | **決定（人の回答 2026-12-14「スタミナの下に出すで OK」）**: 重ねる（開いている間は背面のタップを受けない。実装: `home_presenter.gd` の `_place_popup`・全面のレイヤー）。**実機での位置と押しやすさは未確認**（DEVICE_CHECKS の H3・H4）。10-2a |
| H-U19 | 開いている間の毎秒更新（overview **N8 (h)**。既定案は「更新する」） | **決定（人の回答 2026-12-14「更新する」。実装: `home_presenter.gd`）**: 既存の `StaminaTimer` の `refresh_stamina()` で、見えているときだけ文を毎秒更新する（10-2a） |
| H-U18 | スタミナのタップ領域の高さ（アイコン・値の領域の約 48〔旧は約 56〕。目安 約 122〜144 より小さい）と最上段の高さ（外側約 72〔旧は約 96。旧の「上下 20」は実コードの誤記で、実値 12 で旧の絵 48 を計算し直すと約 80〕。いずれも見込み。絵 40・文字 32 に基づく。実測は S5） | **決定（人の回答 2026-12-06「既定案でOK」）**: 押す領域は `StaminaBox` の見た目の高さに収め、最小高さは強制しない（最上段を高くしない）。目安との差は人が了承した（10-2a）。**数字の見込みだけ、2026-12-14 の寸法の決定に合わせて直した**。タップ領域は「アイコンと値」だけ（「+」は含まない。2 つの領域。2026-12-15） |
| H-U20 | 全部が最大のときの最上段の溢れの対策 | **2026-12-14 の人の決定で置き換わった**: 旧の仮置き（文字 36→32・間隔 16→12。代替 B・C・D）は、外側の左右の余白 48→24・パネルの左右の余白 24→12・間隔 12→8・絵 48→40（文字 32 は据え置き）に変わった。収まるかは**上流の見積り（必要幅 約 1008 / 1032。未検証・実測ではない。クライアント側の概算は約 980 で一致しない）**で、**実測は S5**（10-1）。余りが負なら設計に戻す |
| H-U17 | 実装 PR #31 を、この設計にどう追従させるか（10-9） | **仮置き（既定案）**: 設計 PR のマージ後に、#31 に追加のコミットで追従する。代替: #31 を先にマージして別 PR で足す／今すぐ追従 |
| H-U21 | 「+」ボタンのノード名・置き場・作り・`pressed` の扱い・色・押下の見た目（上流 R3） | **仮置き（既定案。人が静止画で確認）**。**決定済みなのは、丸で囲った形・直径 40・[アイコン][+][値] の並び（2026-12-15 に確認）・押しても何も起きない（人の決定）だけ。アイコン・値との間隔 8 は旧の「値との間隔 8」を引き継いだ仮置き**。既定案: `StaminaPlusButton`・`CoinPlusButton`・`DiamondPlusButton`（各 `…Box` の直下で、アイコンの次・値の前）、`Button`・文字「+」・丸い `StyleBoxFlat`（縁 3）、**`pressed` は接続しない**（空のハンドラを置かない。ストアへの遷移の残件 R1 で接続）、`disabled` にしない、押下の見た目はテーマのまま。代替: `pressed` を空のハンドラに接続しておく（R1 の差分が小さいが、死んだコードになる）／文字でなく `ui/plus` のアイコン（生成器の対象が増える）／「+」を `Row` の直下に置いたまま並べる（アイコンと値の間に入れられないので、並びを実現できず却下）。10-2 |
| H-U22 | 「+」の押す領域の大きさ。**見た目の直径 40 は iOS 44 pt・Android 48 dp の目安（1080 幅で約 122〜144）より小さい** | **仮置き（人が決める）**。既定案: **見た目の丸は 40 のまま、押す領域を広げる**（`Button` の矩形は 40×40 のまま、`_has_point` を上書きする小さなスクリプトで、上下は最上段パネルの内側いっぱい〔約 72。H-U18 の見込み〕、左右は隣との間隔 8 の半分ずつ〔4〕まで。約 48×72 の見込み）。**新しい並び（2026-12-15）での重なりの確認**: 「+」は左がアイコン側 `StaminaIconTapButton`・右が値側 `StaminaTapButton` に挟まれ、どちらとも間隔 8。左右 4 ずつ広げても、広げた領域の端と隣の領域の端の間に 4 ずつ残り、**重ならない**（広げてよい上限は片側 8 未満＝4 は有効。8 以上は接して重なる）。上下は押す領域が水平方向に離れているので関係しない。**既定案は変えない**（左右 4）。コイン・ダイヤの「+」も同じ（隣はアイコンと値のラベルで、押す領域ではない）。代替: 広げない（40×40。誤タップ・押し損ないが増える）／ボタンの矩形を大きくする（見た目の丸の外を透明にする。幅の見積り〔約 +24〕を食うので、余りが足りなくなる）。**目安の約 122〜144 には届かない**（最上段の高さと幅の余りが理由。人が了承するか決める）。実機の押しやすさは DEVICE_CHECKS の H3 |
| H-U23 | ダイヤ・コインの値の部分のタップ（何も起きない）と、「+」の読み上げ名（「スタミナを増やす」「ダイヤを増やす」「コインを増やす」）（上流 R3） | **仮置き**。ダイヤ・コインの値のタップは**従来の挙動からの推測で、人の決定ではない**（上流 I6）。読み上げ名は人の指示に無い既定案。押しても何も起きないのに「増やす」と読む食い違いは R1 まで残る。**実機の読み上げは未確認**（DEVICE_CHECKS の C4・H5）。10-2 |

### 10-8. 確認手順（ポップアップ・桁数。S5 で撮る。8-3 のケース 13 の桁数も直す）

前提は 8-1。スタミナを減らす・短い回復間隔にする手順は 8-1 のとおり（回復間隔 20 秒・`current = 46` など）。e2e ドライバーに、`debug/e2e_driver.gd` の `--e2e-home-hold` の隣へ次を足す（解釈は `E2eHome…` のような別ファイルに分けてよい）。

| 引数 | 動き |
| --- | --- |
| `--e2e-stamina-popup[=outside\|toggle\|auto\|repeat]` | ホームが落ち着いたあと（dwell 後）に、値側の `StaminaTapButton`（新パス `StaminaBox/StaminaValueArea/StaminaTapButton`。2026-12-15 に変わった。`e2e_stamina_popup.gd` の `TAP_PATH` を直す。10-10）の中心をクリックしてポップアップを開く（**開く経路は `StaminaTapButton.pressed`**）。続きは値で選ぶ: `auto`（既定）= 何もせず 5 秒の自動で閉じるのを待つ（**閉じる経路は `OverlayHost` の自動タイマー**）、`outside` = 開いている間に、背景（ボタンのない位置。画面の中央付近）をクリックして閉じる、`toggle` = 開いている間に**スタミナの位置をもう一度クリックして閉じる**（**この 2 回目のクリックは `StaminaTapButton` ではなく前面の `StaminaPopupLayer` が受けて閉じる**。`outside` と閉じる経路は同じで、クリックの位置だけが違う。「スタミナ上のタップでも閉じる」ことの確認）、`repeat` = 自動で閉じるたびに、もう一度スタミナをクリックして開き直す（`--e2e-home-hold` の間くり返す。**5 秒の自動クローズをまたいで、回復の進み〔20 秒間隔の増加と残り時間の戻り〕を 1 本の動画で撮る**ため）。`--e2e-home-hold` と併用して、閉じたあとも止まる |
| （出力） | 開いたとき・閉じたとき・1 秒ごとの文を `E2E: stamina_popup state=open\|closed text=<文>` で出す。`E2E_RESULT` の末尾に ` stamina_popup=open\|closed`（終了時の状態）を足す。`remain=` は今までどおり秒数 |

| # | 前提状態 | 操作 | 期待結果 |
| --- | --- | --- | --- |
| 15 | 回復間隔 20 秒・`current = 46`・`last_recovery_at = 現在` で起動（ケース 3 と同じ）。ホームで止まる | `--e2e-stamina-popup=auto --e2e-home-hold=10` | **ホームの最初の表示では回復タイマーは見えない**（最上段にスタミナの値だけ）。dwell 後にスタミナをタップすると、**スタミナの下**にポップアップが出て「次の回復まで mm:ss」。**開いている約 5 秒のあいだ、1 秒ごとに 1 ずつ減る**（`E2E: stamina_popup` の出力で、開いた直後と 1〜4 秒後の文を確かめる。**自動クローズが 5 秒なので、1 回の開閉では「増えるたびに戻る」までは見えない**）。**約 5 秒で自動的に閉じる**（`state=closed`）。静止画（開いているとき・閉じたあと）と動画。**回復の進み（20 秒間隔で増え、残り時間が戻る）を撮るなら `--e2e-stamina-popup=repeat --e2e-home-hold=40`**（自動で閉じるたびに開き直す） |
| 16 | 15 と同じ | `--e2e-stamina-popup=outside` | 開いたあと、背景のタップで閉じる。**そのタップは背面に通らない**（お知らせの上に重なっていても、お知らせ画面へ遷移しない）。`--e2e-stamina-popup=toggle`（スタミナの位置をもう一度タップ）でも、前面のレイヤーが受けて閉じる（`StaminaTapButton` は反応しない。ポップアップが開き直らない） |
| 17 | **満タン**: `current = 50`・最大 50。**満タンへの切り替え**を撮る場合は、`current = 49`・回復間隔 20 秒・`last_recovery_at` を**起動の約 17 秒前**にして、login の時点の残りを約 3 秒にする（**起動の所要時間〔数秒〜10 秒以上。ケース 3・4 の注記〕で、ホームを開いた時点で既に満タンになっていることがある**。撮る前に `E2E_RESULT` の `open_stamina` と `remain=` で残りを確かめ、足りなければ秒数を調整する。確かめる手順を飛ばさない） | `--e2e-stamina-popup`（切り替えの確認は `--e2e-stamina-popup=repeat`） | 満タン: 「**スタミナは満タンです**」。タイマーは止まったまま。切り替え: 回復中にポップアップを開いたまま 50 になると、文が「次の回復まで」から「スタミナは満タンです」に変わる（`E2E:` の出力で確かめる）。**開いたあと 5 秒の自動クローズまでに満タンに届く残り時間（5 秒未満）が前提**。届かないときは、満タンの確認（`current = 50`）と回復中の確認（ケース 15）を別々に撮る |
| 18 | スタミナの行なし（ケース 9 の状態）・マスター未配信で最大値が分からない状態（ケース 7）・回復間隔が分からない状態（ケース 8） | `--e2e-stamina-popup` | 行なし: **開かない**（`state=open` が出ない）。ケース 7・8: 「回復までの時間は表示できません」 |
| 13（直す） | **全部が最大**: コイン 100,000,000 以上（表示「99,999,999+」。**旧は 1,000,000,000 以上で「999,999,999+」**）・ダイヤ 1,000,000 以上（表示「999,999+」）・スタミナ `current = 999`・最大 999（レベルの最大スタミナを 999 に設定した検証用のプレイヤー。**`mst_player_level.max_stamina` を 999 にするのは検証用の操作で、通常のマスターには無い**）・レベル 100 | ホームを `1080x1920` で撮る（旧は `720x1280` も。最上段の収まりの検査は 1080 のみ。10-6） | 最上段（レベル・スタミナ・各「+」・コイン・ダイヤ）が 1 行に収まり、**省略記号が出ず、重ならない**。表示は「Lv.100」「999 / 999」「99,999,999+」「999,999+」。**最上段の右端と左右の縦の列・画面の端が重ならない**。**測るもの**: 各ラベルの描画幅と、パネルの内側の余り（`font.get_string_size`〔文字 32〕と実機で。**見積りは必要幅 約 1008 / 1032、余り 約 +24。10-1**）。ちょうど最大値（コイン 99,999,999・ダイヤ 999,999）では頭打ちの「+」が付かないことも別に撮る |
| 19（新規） | ケース 13 と同じ状態、およびスタミナが回復中の状態。「+」の見た目（丸の輪郭・直径 40・アイコンと値の間の間隔 8。並びが [アイコン][+][値]）。**e2e ドライバーに専用の引数を足すかは実装 PR で決める**（仮置き。クリックは既存の中心クリックと同じ作り） | ホームを撮る。3 つの「+」の中心をそれぞれクリックする。続けてスタミナのアイコンの中心・スタミナの値の中心・コインの値・ダイヤの値の中心をそれぞれクリックする | 各アイコンと値の間に、丸で囲った「+」が見える（[アイコン][+][値]）（頭打ち表示の末尾の「+」と、丸の輪郭の有無で見分けがつく）。**3 つの「+」を押しても何も起きない**（画面遷移なし・ポップアップなし・表示の変化なし）。**スタミナのアイコンをタップしても値をタップしても、ポップアップが開く**。**コイン・ダイヤの値の部分をタップしても何も起きない**（仮置き。H-U23）。スタミナの「+」のタップではポップアップが開かない |

静止画: ホーム（ポップアップなし）・ポップアップを開いた状態（回復中・満タン）。人が見た目（位置・大きさ・余白）を確定するワイヤーの確認用。

### 10-9. 実装 PR #31 への影響

PR #31（ブランチ `feature/home-icons-layout`。「ホームを左右の縦の列・アイコンのみに再配置する（通知 S5 PR 1）」）は**この追加の指示の前の設計**で作られている。実コードで確かめた食い違い（`origin/main` 上の設計にはまだ載っていない）:

| 場所（#31 の実装） | 今の実装 | 追加の指示のあとの設計 |
| --- | --- | --- |
| `home.tscn` の `StaminaBox` | `VBoxContainer` で、子に `ValueRow` と常時表示の `StaminaRemainLabel`（文字 28） | `HBoxContainer`（間隔 8・透明）で、子に `StaminaIconArea`（`StaminaIcon`＋`StaminaIconTapButton`）・`StaminaPlusButton`・`StaminaValueArea`（`StaminaValueLabel`＋`StaminaTapButton`）。`StaminaRemainLabel` は `Home` 直下のポップアップへ移る |
| `home_text.gd` の `remain_text` | 「mm:ss」だけ（前の版の決定で変更済み） | **元の「次の回復まで mm:ss」に戻す**。`stamina_popup_text` を足す |
| `home_presenter.gd` | `_stamina_remain_label` を `refresh_stamina()` で常に更新 | 見えているときだけポップアップのラベルを更新。タップ・閉じる・タイマーの処理を足す |
| テスト | `REMAIN` が最上段の中のパス。残り時間の assert が常時表示の前提。`home_nav_layout_test.gd` の最上段の収まりが双方 999,999,999（スタミナは短い値）・最上段の文字が 36 | **2026-12-14 に更新**: 10-6 のとおり（パス・開いてから確かめる・新規テスト・全部が最大〔コイン 8 桁＋「+」・ダイヤ 6 桁＋「+」・スタミナ 3 桁 / 3 桁〕・文字 32・間隔 8・外側 1032。2026-12-15: 「+」の位置は アイコン・「+」・値の順） |

**既定案（人から別の指示が無ければ）: 設計（この PR）がマージされたあとに、PR #31 に追加のコミットで追従する**。理由: ① #31 はアイコン化・再配置の差分が大きく、レビューがすでに進んでいる（途中で設計を変えると差分が揺れる）② この設計 PR が先にマージされれば、#31 の追加分は「設計に書いてある」ことを根拠に実装できる ③ 前の版（mm:ss 常時表示）の変更は、そのコミットで取り消す（`remain_text`・`StaminaRemainLabel`・テストの期待）。

代替: (a) **#31 を先にマージし、ポップアップと桁数の対応は別の PR で足す**（#31 が止まらない。代償は、いったん「mm:ss 常時表示」が main に入り、次の PR で取り消すこと）。(b) **#31 を今すぐこの設計に追従させる**（設計 PR のマージ前に実装を変えるので、設計と実装の食い違いが先に出る。CLAUDE.md の「マージ済みの設計と食い違う実装が要るときは、設計の修正を先に出す」に反しないよう、設計 PR のマージを待つほうが安全）。**どれにするかは人が決める**（H-U17）。

### 10-10. 実装への影響（2026-12-14 の design-change。コードは設計のマージ後の別 PR で直す）

この PR は設計と `docs/DEVICE_CHECKS.md` だけで、コード（`.gd`・`.tscn`・テスト）は変えていない。実装 PR で次を直す（実装のコードで確かめた現状: `home.tscn` の `Margin` 左右 48・`Row` の間隔 12・値のラベルの最小幅 レベル 108 / スタミナ 140 / コイン 228、`home_presenter.gd` の `BASE_MARGIN_SIDE := 48`、`home_text.gd` の `COIN_DISPLAY_MAX := 999999999`）。

| 場所 | 直すこと |
| --- | --- |
| `contexts/player/presentation/home/home.tscn` | `Margin` の左右 48→24。`TopBar` の左右の余白 24→12。`Row` の間隔 12→8（各値の箱の中の絵と値の間隔は 8 のまま）。最上段の絵（`StaminaIcon`・`CoinIcon`・`DiamondIcon`）48→40。`StaminaBox` の左右の余白 8→0。**`StaminaPlusButton`・`CoinPlusButton`・`DiamondPlusButton` を、各 `…Box` の直下でアイコンと値の間に足す**（10-2。40×40・丸。2026-12-15）。`StaminaBox` を `HBoxContainer` にして、`StaminaIconArea`・`StaminaValueArea` に分ける（10-2a）。**現在の実装（ブランチ `feature/home-plus-buttons` の WIP コミット。マージ前でコードは main に無い）の直し方（方針）: 「+」を `Row` の直下の兄弟から各 `…Box` の中へ移して並びを アイコン・「+」・値 にし、`StaminaBox` のタップ領域（全面を覆う 1 つの `StaminaTapButton`）を アイコン側・値側の 2 つに分ける。パス・`@onready`・テストの矩形の期待（下の行）を合わせて直す**値のラベルの最小幅の床（コインは 8 桁になるので 228 を測り直す。S5） |
| `contexts/player/presentation/home/home_presenter.gd` | **`BASE_MARGIN_SIDE` 48→24**（`_apply_safe_area` が `Margin` の左右をこの値＋セーフエリアで上書きするので、`.tscn` だけ直しても効かない。`_place_popup` の右端の抑えも同じ定数を使う）。`_setup_icons()` の最上段の絵の大きさ 48→40。「+」3 つの `@onready` と、`accessibility_name`・`tooltip_text` の設定（`HomeText` の定数から）。**`pressed` は接続しない**（コメントに残件 R1 を書く）。「+」の押す領域を広げる場合の小さなスクリプト（H-U22。人が決めたら）。**`StaminaIconTapButton` を足し、`pressed` を `_on_stamina_pressed` へ接続する。値側 `StaminaTapButton` の `focus_mode = FOCUS_NONE`、アイコン側に `accessibility_name`・説明（2026-12-15。H-U14）** |
| `contexts/player/presentation/home/home_text.gd` | `COIN_DISPLAY_MAX` 999999999→**99999999**（`coin_text` の頭打ちが「99,999,999+」に変わる。ダイヤ・スタミナは変えない）。「+」の読み上げ名の定数 3 つ（仮置き） |
| `tests/unit/contexts/player/presentation/home_text_test.gd` | コインの頭打ちの期待を 8 桁に（10-6 の `HomeText` の頭打ちの行）。読み上げ名の定数 |
| `tests/unit/contexts/player/presentation/home_presenter_layout_test.gd` | 最上段の絵の大きさ 40（`custom_minimum_size` の期待 48→40）。左右の余白の期待（最上段の左端 48・右端 幅−48）を 24 に（173〜175 行付近）。`NOTICE_BUTTON` の左端・`LOGIN_BONUS_BUTTON` の右端 48 の期待も 24 に（188〜189 行付近）。コイン 9 桁の期待「999,999,999+」（92・157 行付近）を「99,999,999+」に。「+」3 つが画面内に収まる・重ならない・40×40・アイコンの右端との間隔 8・値の左端との間隔 8（アイコン → 「+」 → 値の並び）。`StaminaIconTapButton`・`StaminaTapButton` が「+」と重ならない。最上段の高さ・タップ領域の高さの期待（約 48 / 約 72 の見込みを実測で確定） |
| `tests/unit/contexts/player/presentation/home_nav_layout_test.gd` | 最上段の収まりの検査で、コインの文字の例「999,999,999+」（118 行付近）を「99,999,999+」に。外側 1032 に合う期待に直す（x 端の 48 の期待はこのファイルには無い。端 24 の期待は `home_presenter_layout_test.gd` 側）。行番号は実装時に grep で確かめる |
| `tests/unit/contexts/player/presentation/home_presenter_test.gd`・`home_stamina_popup_test.gd` | コインの表示の桁（8 桁）。「+」を押しても `_is_leaving`・ポップアップ・表示が変わらないこと。`accessibility_name`。アイコン側・値側の押す領域がそれぞれの領域を覆い「+」と重ならないこと（アイコン側・値側のどちらを押してもポップアップが開く）。ほかのテストの最上段の絵 48 の期待 |
| `tests/unit/contexts/player/presentation/home_presenter_suite.gd`（18・20 行付近） | `STAMINA`（`TOP + "StaminaBox/ValueRow/StaminaValueLabel"`）と `TAP`（`STAMINA_BOX + "/StaminaTapButton"`）が旧パス | `STAMINA` を `StaminaBox/StaminaValueArea/StaminaValueLabel`、`TAP` を `STAMINA_BOX + "/StaminaValueArea/StaminaTapButton"` に（2026-12-15。`StaminaIconTapButton` 用の定数を足す） |
| `home_stamina_popup_test.gd`（14 行付近） | `TAP`（`STAMINA_BOX + "/StaminaTapButton"`）が旧パス | `STAMINA_BOX + "/StaminaValueArea/StaminaTapButton"` に。アイコン側を押しても開くテストの定数を足す |
| `home_presenter_layout_test.gd`（72〜82・202・225・238 行付近） | 72〜82 行の検査「`StaminaTapButton` が `ValueRow` の全面を覆う」は `ValueRow` が無くなるので成り立たない。202・238 行は `StaminaBox/ValueRow/StaminaIcon`、225 行のコメントは `ValueRow` | **意味も作り直す**: `StaminaIconTapButton` が `StaminaIconArea`（アイコン領域）の全面を、`StaminaTapButton` が `StaminaValueArea`（値領域）の全面を覆い、どちらも「+」の矩形と重ならない。**`StaminaBox` の子（`StaminaIconArea`・`StaminaValueArea` と、`StaminaValueLabel`・`StaminaIcon`）の `mouse_filter` の assert を足す**（ラベル・絵は `IGNORE`、2 つの `Button` は `STOP`）。202・238 行のパスを `StaminaBox/StaminaIconArea/StaminaIcon` に、225 行のコメントを新構成に |
| WIP ブランチ（`feature/home-plus-buttons`）の `home_plus_button_test.gd` | 9〜11 行の `STAMINA_PLUS`・`COIN_PLUS`・`DIAMOND_PLUS` が `TOP + "…PlusButton"`（`Row` の直下）。76〜78 行は「+」の次の兄弟の期待（`STAMINA_BOX` など）、90 行は `DiamondBox` の矩形との比較、135 行は `STAMINA_BOX + "/ValueRow"`（旧）、153〜156 行は `TAP` との重なり | 「+」のパスを各 `…Box` の中（`StaminaBox/StaminaPlusButton`・`CoinBox/CoinPlusButton`・`DiamondBox/DiamondPlusButton`）に。76〜78 行は「+」が箱の中でアイコンと値の間にある期待へ。135 行はアイコン領域・値領域との間隔 8（アイコン → 「+」 → 値）の検査に。153〜156 行は `StaminaIconTapButton`・`StaminaTapButton` の 2 つとの重ならない検査に（広げた押す領域との重ならないことも 2 つについて） |
| `debug/e2e_driver.gd` ほか（`--e2e-stamina-popup`） | **変更あり**: `debug/e2e_stamina_popup.gd` の `TAP_PATH`（旧 `Margin/Root/TopBar/Row/StaminaBox/StaminaTapButton`）を新パス `.../StaminaBox/StaminaValueArea/StaminaTapButton` へ。旧パスのままだと `get_node_or_null` が null になり、`_gave_up` で失敗する（`drive` の冒頭の部品の確認）。冒頭のコメントの文言（「`StaminaTapButton` の中心をクリック」）が新構成に合うかも確認する。開く経路は値側 `StaminaTapButton` の中心のクリックのまま。アイコン側 `StaminaIconTapButton` のクリックを足すかは実装 PR で決める（仮置き）。**確認（grep）: `debug/` 配下で旧パスの `StaminaBox`・`ValueRow`・`StaminaTapButton`・`StaminaIcon`・`StaminaValueLabel` を使うのは `e2e_stamina_popup.gd` だけ**（`tests/unit/debug/e2e_stamina_popup_test.gd` はこれらのパスを書いていない）。ケース 19 の引数を足すかは実装 PR で決める |
| 他の設計の md | `docs/design/information/client_design.md` などにある幅 984・`NavRow` の記述は、**他の画面の幅・旧パスの記述で、この改訂では直さない**（ホームの外側の余白と同じにするかは別の判断） |
| `docs/design/free-diamond-item/client_design.md` | 読んで判断した（触らない）: ケース 8 の「`free_diamond` = 999,999,999」はダイヤの桁数の検証で、**コインの 9 桁→8 桁（2026-12-14）には影響しない**。ダイヤの表示が頭打ち「999,999+」になる点は 2026-12-06 の決定による古い記述で、今回の変更とは別（直すなら別の変更） |
| `docs/DEVICE_CHECKS.md` | **この PR で直した**（C4・H2・H3・H4・H5 と、H7・H8 の追加。未確認のまま） |

## 変更履歴

- 2026-12-15（design-change。人の決定）: 「+」の位置を値の右から [アイコン][+][値] に、スタミナのタップ領域をアイコンと値の両方（「+」だけを除く）に変えた。`StaminaBox` の構成・タップ領域の作り方（2 つの `Button`・既定案。代替は穴を空ける 1 つ）・ノード名・パス・読み上げの順序（アイコン → 「+」 → 値）・H-U22 の重ならない確認（左右 4 で重ならない）・幅の合計は旧と同じ見込み（実測は S5）を反映した（設計のみ。10-0〜10-2a・10-6〜10-8・10-10）。上流の Nexus には「+」の位置の記述が無いので変えていない。
- 2026-12-14（design-change）: ホーム最上段の「+」ボタン（見た目だけ。H-U21〜H-U23）、スタミナのタップ領域を「+」以外に限る（H-U11 の見直し・H-U14 の置き換え）、コイン 8 桁（99,999,999+）、寸法の調整（外側 48→24・パネル 24→12・間隔 12→8・絵 48→40・文字 32 のまま・基準幅 1032）を反映した（設計のみ。10-0〜10-2a・10-6〜10-8・10-10）。上流: Nexus の I6・F13・F14・N8・N9・残件 R1〜R3。幅の見積り（必要幅 約 1008 / 1032）は実測ではなく、実測は S5。

- スタミナのポップアップ・通貨の頭打ち・最上段の文字 32／間隔 12 を実装した（S5）。旧 1〜9 節の `StaminaRemainLabel` の記述（1-2 の図・1-3・状態表・3-4）を、10-2a の記述に合わせて直した。実測（1080 幅・全部が最大）: 最上段の中身 約 927 / 984（余裕 約 57）。見積り約 913 より約 14 大きいが、溢れず省略記号も出ない（案 C には進まない）。

- ホームの追加の指示（2026-12-06）で、10 節にスタミナのポップアップ（回復タイマーのデフォルト非表示。10-2a）と、ダイヤ 6 桁・コイン 9 桁の幅の見積り（10-1）、確認手順（10-8）、実装 PR #31 への影響（10-9）を足した（設計のみ）。
- notification（S4）で、10 節（最上段の再配置・左右の縦の導線・アイコン化・通知の点）を追記した（設計のみ。実装は S5）。
- mailbox（S5）で、メールのボタンの押下を接続した（P3 の変更。`_is_leaving` はログインボーナスのボタンと共有。ホームの画面のテストも同時に変更）。
- information（S5-2）で、お知らせのボタンの接続（`goto_information()`。`_is_leaving` は 3 つで共有）と未読バッジ（塗りの赤い丸・未読が無いとき非表示）を足した（P3 の変更。ホームの画面のテストも同時に変更）。
- 2026-12-08（design-change）: スタミナのポップアップを共通部品 `OverlayHost`（`HINT`）へ載せ替えた実装（#72）に合わせて 10 節（10-1・10-2a・10-5・10-6・確認事項・e2e の表）を直した。`StaminaPopupTimer` ノードは無くなり（ホスト内部の Timer）、タッチでも閉じ、遷移中は自動が保留される。出どころ: 実装 #72 との食い違いの解消。人の決定「設計を実装に合わせる」。決定（軽い案内・5 秒・スタミナ上のタップも閉じる・背面に通さない）は変えない。

## 11. フッター（5 ボタン）（design-change。ガチャ画面の導線。2026-12-27）

- **ホームの下端に、フッター `HomeFooter`（HBoxContainer。`Margin/Root` の一番下）を置く。ボタンは左から [育成][編成][ホーム][ガチャ][ショップ]、5 等分。**
- **ガチャ**: 押すと `HomeFooter.gacha_pressed` が出て、`HomePresenter._on_gacha_pressed` が `SceneRouter.goto_gacha()` を呼ぶ（`_is_leaving` で連打を 1 回にする）。右の縦列の `GachaButton` は無い（入口は 1 つ）。
- **ホーム**: ホーム画面で押しても遷移しない（押した状態の見た目）。
- **育成・編成・ショップ**: 遷移先が無いため、押すと「準備中です」を 2 秒出す（固定ラベル。Toast ではない）。
- **仮置き**: 見た目の数値（ボタンの高さ 144・余白 8・表示 2 秒）、配色、下端からの余白、アイコン（育成 `ui/stamina`・編成 `ui/nav_info`・ホーム `ui/nav_calendar`・ガチャ `ui/diamond`・ショップ `ui/coin`。絵は人が決める）。
- 1-2 の導線（ガチャを含む右の列）は、この節で置き換わる。

