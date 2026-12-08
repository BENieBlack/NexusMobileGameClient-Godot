# 通知（notification）クライアント設計

> 注（client-architecture S6）: `NotificationApiHttpRepository` は `NotificationApiRepository` に改名した（ファイル名も）。型・名前は [client-architecture](../client-architecture/client_design.md) 4 節で変わった。以下の記述は設計当時の名前のまま残す（履歴）。

> 注（client-architecture S3）: Toast は表示だけになり、Reverb の接続・認証・受信は notification の `ReverbClient`、購読の開始は `StartRealtimeUseCase`（`NotificationRealtimeRepository.start`）に移った（`Toast.connect_to_reverb()` と `Toast` の `_on_notification_created` は無くなり、`EventBus.toast_requested` → `notification_received` の順に `AppContext` が出す。`/broadcasting/auth` は `ReverbClient` が自前の `HTTPRequest` で行う）。型・名前は [client-architecture](../client-architecture/client_design.md) 2-3 で変わった。以下の記述は設計当時の名前・構成のまま残す（履歴）。

> 注（client-architecture S7）: `AppContext._on_session_expired` が各状態を空にする処理は、`app/modules/` の各モジュールの `clear_session()` を旧と同じ順に呼ぶ形になった（通知は未読を空にしてから購読を止める）。型・名前は [client-architecture](../client-architecture/client_design.md) 2-4 で変わった。以下の記述は設計当時の名前・型のまま残す（履歴）。


- 要件（正。ここには複製せず記号で指す）: `Nexus/docs/requirements/notification.md`（F = 機能要件、Q = 確認事項）、`Nexus/docs/requirements/home-player-info.md`（F8・F11）
- 全体設計（入力。マージ済み）: `Nexus/docs/design/notification/overview.md`（N1〜N8 = 論点、C1〜C6 = 人の回答）、`Nexus/docs/design/home-player-info/overview.md`、台帳 `Nexus/docs/progress/notification/progress.md`
- サーバー設計（入力。S2 はマージ済み。実装は S3 で並行して進行中）: `NexusMobileGameServer-Laravel/docs/design/notification/{db,api,sequence}.md`。**API の項目名・型・null・エラー・並び・件数・冪等キーの正はサーバーの api.md（4〜7 節）、録画用シーダーは db.md 8 節**。ここには、クライアントが何を読み、どう扱うかだけを書く。S3 の実装がマージされたら、差分（`payload` の形・100 件の上限）を確かめて直す
- 前提にするクライアント設計: [information](../information/client_design.md)・[mailbox](../mailbox/client_design.md)（画面・状態・確認手順の流儀。この文書はそれに揃える）、[home-player-info](../home-player-info/client_design.md)（ホーム。**導線を 4 つのアイコンにする変更は、そちらの 10 節に書いた**。この文書はそれを参照する）
- 規約: `.claude/architecture.md`（3 層・依存ルール）、`.claude/coding-standards.md`、`.claude/api.md`

> 状態: 設計（S4）。人の確認事項は 2026-12-06 に回答済み（既定案を採用）。残るのは S5 の実測・静止画で確かめる値。**この文書はコードも他の設計 md も変えない**（ホームへの変更は home-player-info の 10 節に「何をどう変えるか」だけを書き、実際の変更は実装 PR〔S5〕と同時に行う）。実コード（`contexts`・`core`・`app`・`debug`・`tests`）とサーバー設計を読んで書いた。**画面の見た目は、人が静止画（ワイヤー）で確定する前提**（`Nexus/docs/workflow/recording.md`）なので、1 節に配置・要素・文言・状態ごとの見た目を具体的に書いた。数値（サイズ・色・余白）は**すべて仮置き（人の確認待ち）**。実行して確かめていないことは「未確認」と書く。
>
> **決定と仮置きの書き分け**: 「決定」は人の指示・回答（2026-12-05/06）に出どころがあるものだけに付ける。**2026-12-06 の人の回答で、確認事項は NC-U2（未読の件数表示。100 件を上限に切り捨て）を含めて「既定案を採用」になった（決定）**。人の回答が無いものは「仮置き」（既定案と理由を書く）のままで、S5 の実測で確かめる値（幅の収まり・アイコンの実寸）もここに残る。9 節に一覧する。記号は、この設計で新しく出たものが `NC-P`（仮置き・採用）、`NC-U`（未解決点・採用）。

## 0. 現状の確認結果（設計の前提。コードを読んで確かめた）

| # | 確認したこと | 場所 |
| --- | --- | --- |
| a | 通知の一覧・既読の画面・コンテキストは無い。`notification/list`・`read`・`read_all` を呼ぶコードも無い。`SceneRouter` に通知の遷移も無い | `contexts/`（`notification` なし）、`app/scene_router.gd` |
| b | ホームの導線は `NavRow`（`HBoxContainer`）に `MailButton`・`NoticeButton`・`LoginBonusButton` の 3 つ。**文字のボタンで、通知用のボタンは無い**。`NavRow` は `Margin/Root`（`VBoxContainer`）の**最後の子（画面の下）**。バッジは `MailBadge`（輪郭だけの円・常時表示）・`NoticeBadge`（未読のとき塗りの赤い丸。既定は非表示）。**人の指示（2026-12-06）で、`NavRow` は無くなり、アイコンだけのボタンが左右の縦の列になる**（home-player-info 10 節） | `contexts/player/presentation/home/home.tscn`（`NavRow` は 223 行目付近） |
| c | `HomePresenter` は `_mail_button`・`_notice_button`・`_login_bonus_button` の `pressed` を `_ready` で接続し、`_is_leaving`（39 行目）を 3 つで共有して連打を 1 回にする。`reload()`（122 行目）が `_has_unread_information.handle()` でお知らせのバッジを決める（通信しない）。`setup(...)` は末尾の省略可能な引数で UseCase を足す形（`null` なら触らない） | `home_presenter.gd`（65・89・122・131 行目） |
| d | ホームは**開くたびに通信しない**（login の値から作り直す。home-player-info の決定）。お知らせ・メールの一覧は、それぞれの画面を開いたとき取る | `home_presenter.gd` 冒頭コメント、home-player-info 1-1 |
| e | `Toast`（オートロード）は Reverb で `notification.created` を受け、`_on_notification_created`（378 行目）が `show_toast(title, body, type)` するだけ。**受信を他へ伝える仕組みは無い**。ギルド全員宛（`_handle_guild_notification`、422 行目）も同じ。絵文字の対応表 `NOTIFICATION_ICONS`（36 行目）と既定 `DEFAULT_ICON`（53 行目）は `toast.gd` にある | `core/presentation/toast.gd` |
| f | `EventBus` のシグナルは `session_expired`・`master_update_required` の 2 つ。「シグナルを出すのは AppContext だけ」の注記は、`core/data` がオートロード名を参照できないことが理由。`core/presentation`（`Toast`）はオートロード名の参照が許される（architecture.md 2 節） | `core/domain/event_bus.gd`、`.claude/architecture.md` |
| g | `AppContext._on_session_expired`（487 行目）が、トークン・所持データ・ログインボーナス・お知らせの一覧（メモリ）を空にする。通知のメモリの状態もここで空にする必要がある | `app/app_context.gd` |
| h | 書き込み系の冪等キーは **presenter が操作ごとに持つ**（`IdempotencyKey.generate()`／`can_reuse(error.kind)`）。`ApiClient.request` は `options.idempotency_key` を渡したときだけヘッダーを付ける | `core/domain/idempotency_key.gd`、information 4-1、mailbox 4-2 |
| i | 失敗の表示は `ErrorView.show_error(label, retry_button, error)` と `ErrorMessages.text(error)`（共通）。セッション切れは文を見せて 2 秒後にタイトルへ（information・mailbox と同じ） | `core/presentation/error_view.gd`、`error_messages.gd` |
| j | アイコンは自作の SVG（`tools/icons/generate_icons.py` → `assets/icons/`、`make icons`／`make check-icons`）。`ItemIconTable`（生成物）に `preload` して引く。`ui/stamp_check` の前例があり、`CalendarCell` は `ItemIconTable.texture_of("ui/stamp_check")` で直接引く。**ホームの値の横の絵は `ItemIcon.setup("item", id, ...)`（`items/<id>`）**で、スタミナは `stamina_50`（薬びん）、コインは `coin`（橙色）、ダイヤは `free_diamond` | `docs/ASSETS.md`、`item_icon_table.gd`、`calendar_cell.gd:57`、`home_presenter.gd` の `_setup_icons` |
| k | フォントの絵文字が端末で出るかは未確認（mailbox 0 節 j）。メール・お知らせの一覧は絵文字を使わず、色の帯とラベルの文字で種別を見せている | mailbox 0 節 j、information 1-3 |
| l | ホームの画面のテストは、導線ボタンの**ノードのパス `Margin/Root/NavRow/<Button>`**・**ボタンの文字**・**最上段に当たるラベルのパス**（`StaminaPanel`・`CurrencyRow`・`PlayerPanel` 内。`PlayerPanel`〔名前・ID〕はホームから無くなる）に依存する。e2e ドライバーは `NavRow/<Button>` と `NoticeBadge` のパスを定数で持つ。**再配置でパスが大きく変わる**（影響の洗い出しは home-player-info 10-6） | `tests/unit/contexts/player/presentation/`、`debug/e2e_*driver.gd` |
| m | 日時は、メール・お知らせとも、サーバーの `Y-m-d H:i:s`（UTC）の文字列を切り出して出す（時差の変換はしない）。`ServerDatetime`（`core/domain`）は UNIX 秒に読むだけ | mailbox 1-3、information 1-3、`server_datetime.gd` |

## 1. 画面・シーン構成と遷移

### 1-1. 画面と遷移

```
ホーム ─(左の列の 2 番目の鈴アイコン)→ [通知画面（一覧）] ─(戻る)→ ホーム
```

| 項目 | 決めたこと | 理由・却下した案 |
| --- | --- | --- |
| 画面の数 | **通知画面 1 シーン**（`notification.tscn`）。本文の詳細画面は無い | 決定（C3）: 通知を押しても遷移せず既読にするだけ。却下: 詳細の重ね表示（遷移しないと決まっており、一覧の行に本文まで出す） |
| 入口 | ホームの通知ボタン（鈴）。`SceneRouter.goto_notification()` を足す | 決定（ホームに通知用のボタン。お知らせの N7 (a)） |
| 戻り先 | 「戻る」→ `SceneRouter.goto_home()`。ホームは `_ready` で作り直すので、既読の結果（バッジ）は戻ったとき見える（5 節） | |
| 画面を開くたび | **開くたびに `POST /notification/list`**（`only_unread` なし）。前回の一覧は持ち越さず、取得が済むまで「読み込み中…」（4-2・NC-P3） | 仮置き（overview N4。一覧を持ち越さない案は単純さ優先） |
| 行を押す | 未読の行なら `POST /notification/read`。成功したら、その行を既読の見た目にし、**画面は動かない**（遷移・詳細なし）。既読の行を押しても何もしない（通信しない） | 決定（C3）。既読の行で通信しないのは仮置き（NC-P4） |
| 「すべて既読」 | ヘッダーのボタン。`POST /notification/read_all`。成功したら表示中の全行を既読にする。確認ダイアログは出さない | 決定（C 回答: 「すべて既読」あり）。確認なしも**人が既定案を採用（決定）**（NC-P5。取り消せないが害は小さい） |
| Android の戻る操作 | 「戻る」と同じ（仮置き。実機は未確認） | information・mailbox と同じ |
| セッション切れ | `SESSION_EXPIRED` は、文を見せて 2 秒後にタイトルへ。待つ間は操作を受けない | information と同じ |
| トースト | 画面の上に重なって出るだけ。**一覧は更新しない**（NC-P6。4-2） | overview N3 の既定案 |

### 1-2. シーン構成（`contexts/notification/presentation/notification/`）

```
Notification (Control, notification_presenter.gd)
├─ BgVideo (VideoStreamPlayer)                  … 既存の背景動画
├─ BackgroundMoon                                … 既存の月（UI の下）
└─ Margin (MarginContainer)                      … 安全領域＋基本余白（1-6）
   └─ Root (VBoxContainer, 間隔 12)
      ├─ Header (PanelContainer 暗い紺, 最小高さ 96)
      │  └─ HeaderRow (HBoxContainer)
      │     ├─ BackButton     「戻る」（最小 160x68）
      │     ├─ TitleLabel     「通知」
      │     └─ ReadAllButton  「すべて既読」（最小 220x68。右端）
      ├─ SubHeader (HBoxContainer, 最小高さ 48)
      │  ├─ UnreadLabel   「未読 3 件」（左。取得できるまでは空）
      │  └─ RefreshLabel  「更新中…」（右。通信中だけ。空のときは幅だけ確保）
      ├─ Banner (PanelContainer, 通常は非表示, 最小高さ 72)  … 既読の失敗（一覧は残したまま）
      │  └─ BannerRow (HBoxContainer) └ BannerLabel / BannerRetryButton
      └─ ListArea (Control, 縦に伸びる)
         ├─ ListScroll (ScrollContainer) └ RowList (VBoxContainer, 間隔 12) … notification_row.tscn の並び
         ├─ StatusBox (VBoxContainer, 中央寄せ) └ StatusLabel / RetryButton  … 読み込み中・取得の失敗（1-4）
         └─ EmptyBox (VBoxContainer, 中央寄せ) └ EmptyLabel               … 空（1-4）
```

| 部品 | 責務 |
| --- | --- |
| `notification_row.tscn`（`NotificationRow`） | 一覧の 1 件。`NotificationItem` を渡すと描く。押すと `pressed(trx_notification_id)` を出す（`press()` でも出せる）。ルートは `PanelContainer`、全面に透明な `PressButton` を重ねて押下を受ける（変更の理由は 1-3 の行の注）。`item` と `is_read` を外から読める（e2e ドライバーが行を探す。7-2）。`mark_read()` で既読の見た目に切り替える |
| `notification_text.gd`（`NotificationText`、RefCounted） | 文言・種別のラベルと帯の色・日時の整形・「未読 N 件」の文の純粋関数（単体テストする） |

既存の部品を使う: `ErrorView`・`SafeAreaMargins`・`ErrorMessages`（`core/presentation/`）。パネルの色・角丸は、information・mailbox と同じ値を `NotificationText` に**持ち直す**（二重管理。他コンテキストの presentation は参照できない）。

### 1-3. 見た目（ワイヤー用。縦長 1080x1920。数値は仮置き）

流儀（information に揃える）: 背景は既存の背景動画＋月。全画面の枠は暗い紺（背景 `Color(0.07, 0.11, 0.2, 0.92)`・角丸 28・縁 3 の `Color(0.45, 0.6, 0.85, 0.7)`）をヘッダー・行・帯に使う。黄色い縁のパネルは使わない（報酬を扱う面ではない）。ボタンはテーマ（`assets/ui/casual_theme.tres`）のまま。フォントは M PLUS Rounded 1c。文言はすべて日本語の固定文字。**絵文字は使わない**（0 節 k。NC-P7）。

```
 0 ┌──────────────────────────────────────────┐
   │ (安全領域の上 + 余白 48)                  │
   │ [ 戻る ]        通知       [すべて既読]   │ 高 96
   │ 未読 3 件                      更新中…   │ 高 48
   │ ┌──────────────────────────────────────┐ │
   │ │ （ErrorMessages.text の文）  [再試行]   │ │ 高 72  （既読の失敗のときだけ。一覧は残る）
   │ └──────────────────────────────────────┘ │
   │ ┌─┬──────────────────────────────────┐ │
   │ │青│ ● フレンド申請が届きました          │ │ 行 約 150〜
   │ │ │ ○○さんからフレンド申請が届きました   │ │ （本文は折り返して全部出す）
   │ │ │ フレンド｜12/05 21:30               │ │
   │ └─┴──────────────────────────────────┘ │
   │ ┌─┬──────────────────────────────────┐ │
   │ │橙│   ギルドへの申請が承認されました     │ │ （既読: ● なし・やや薄い）
   │ │ │ …                                  │ │
   │ └─┴──────────────────────────────────┘ │
   │  …（縦にスクロール。残りの高さ全部が一覧）  │
   │ (安全領域の下 + 余白 48)                  │
1920└──────────────────────────────────────────┘
```

縦の見積り（仮置き。S5 で実画面で直す）: 余白 48×2 ＋ 安全領域（上 約 127・下 約 98。information と同じ目安）＋ ヘッダー 96 ＋ サブヘッダー 48 ＋ 間隔 12×3 ＝ 約 500。**残り約 1420（帯が出ているときは 1340）が一覧**。1 行は本文 1〜2 行で約 150〜200 なので 7〜9 件が収まる。最大 100 件は縦にスクロールする。

| 要素 | 見た目・動作（仮置き） |
| --- | --- |
| 戻る | 幅 160・高さ 68。押すとホームへ。通信中も押せる（応答が来たとき画面が無ければ何もしない）。**連打しても `goto_home()` は 1 回だけ**（`_is_leaving`） |
| タイトル | 「通知」。フォント 46 Bold。中央 |
| すべて既読 | 幅 220・高さ 68。**無効（押せない・薄い見た目）にする条件**: 一覧を取得できていない（読み込み中・取得の失敗）、一覧が 0 件、取得した `unread_count` が 0、通信中（`_busy`）。**一覧に出ていない古い未読があっても（`unread_count > 0`）有効**（サーバーの `read_all` は一覧に出ない未読も既読にする。api.md 4.3・7.2 節） |
| 未読の件数 | サブヘッダー左に「未読 N 件」（フォント 32）。**N は応答の `unread_count` を、一覧の上限（100）で切り捨てた値**（`min(unread_count, 100)`。クライアントは数え直さない）。**決定（NC-U2。人の回答 2026-12-06）: 100 件が上限なので、未読の件数表示も 100 件を上限に切り捨てる**。サーバーの `unread_count` が 105 でも画面は「未読 100 件」。**「100+」「99+」のような表記は出さない**（人の指示に無い）。理由: 一覧の行の数（最大 100）を超える数を出さず、一覧と件数の食い違いを見せない。代償: 100 件を超える未読があるとき、画面の数は実際より少ない（正確な数は出さない。これも人が了承した）。未読が 0 のとき「未読はありません」。取得できるまでは空。切り捨ては**表示だけ**で、メモリの `unread_count`（ホームの点・「すべて既読」の有効判定）は応答の値のまま。上限 100 は `NotificationText` の定数で、サーバーの `NotificationConst::LIST_LIMIT` と一致させる二重管理（コメントにサーバーの定義の場所を書く） |
| 更新中 | 右寄せ「更新中…」（フォント 32）。通信している間だけ（取得・既読のどれも） |
| 一覧 | サーバーが返した順（新しい順）のまま並べる。クライアントは並べ替えない・絞り込まない。行の間隔 12。**100 件を超える古い通知は出ない。件数の注記も、「もっと見る」も出さない**（**決定: 人が既定案を採用 NC-P14**〔2026-12-06〕。切り捨てるだけ。見せ方は決めていない。サーバーは `has_more` を返さない〔api.md 11 節 #4。人の決定〕ので、クライアントは「古い通知が切られた」ことを判断しない） |
| 既読の失敗の帯 | 既読の通信に失敗したときだけ、サブヘッダーの下に出す（1-4）。左に文、右に「再試行」。**一覧は消さない** |

#### 一覧の 1 行（`NotificationRow`）

幅 984（画面幅 1080 − 左右の余白 48×2）・最小の高さ 144・内側余白 20・角丸・暗い紺のパネル。

| 位置 | 内容 |
| --- | --- |
| 左端の帯 | 幅 12 の縦の帯。色は種別の分類ごとの固定色（`NotificationText.type_color`。フレンド `#3E8EF7`・ギルド `#F59E0B`・ミッション `#14B8A6`・メール `#A06BFF`・システム・不明 `#6C757D`。仮置き）。帯は `IGNORE` |
| 1 行目 | **未読のとき**先頭に「●」（水色。フォント 26。information・mailbox と同じ）。続けてタイトル（フォント 40・1 行・はみ出しは省略記号）。タイトルが空のときは「（タイトルなし）」 |
| 2 行目 | 本文（フォント 30・折り返す・**行数の上限なし**。長い本文もすべて出す。録画用シーダーに長い本文がある）。空のときは省く |
| 3 行目 | フォント 28・半透明の白。`<分類のラベル>｜<MM/DD HH:mm>`（「｜」でつなぐ）。日時は `created_at`（UTC）の先頭から切り出すだけで**時差の変換はしない**（mailbox と同じ。日本時間と 9 時間ずれて見える。NC-U3）。読めない・空の項目は区切りごと省く |

種別（`type`）と分類（`NotificationText.type_group`。**種別ごとの個別の文は持たず、分類のラベルと色だけ**。タイトル・本文はサーバーの文面をそのまま出す）:

| 分類 | ラベル | 対象の `type` |
| --- | --- | --- |
| friend | フレンド | `friend_apply_received`・`friend_apply_accepted` |
| guild | ギルド | `guild_apply_received`・`guild_apply_accepted`・`guild_apply_rejected`・`guild_member_joined`・`guild_member_left`・`guild_level_up` |
| mission | ミッション | `mission_completed`・`mission_reward_ready` |
| mailbox | メール | `mailbox_received` |
| system | お知らせ | `login_bonus_ready`・`system_announcement`・`maintenance_notice` |
| 未知・空 | 通知 | 上記以外（**落とさず、このラベルで出す**。サーバーは未知の種別を返すと一覧全体が 500 になる〔api.md 3・9 節。変更しない〕ので、実際には来ない保険の扱い） |

16 種のうち、現行で保存されて一覧に出るのは個人宛の 5 種（フレンド 2・ギルド 3）で、ギルド全員宛の 3 種は保存されず一覧に出ない（要件 F5）。表は将来の種別の追加に備えて、`toast.gd` の対応表と同じ 14 個の値（`NotificationType` の 16 種のうち絵文字の表にあるもの）を持つ。

状態ごとの見た目:

| 状態 | 判定 | 見た目 |
| --- | --- | --- |
| 未読 | `is_read` が偽 | 「●」あり・タイトル Bold・パネルの不透明度 0.95 |
| 既読 | `is_read` が真 | 「●」なし・タイトル Regular・不透明度 0.8 |

行はボタン相当（`pressed`）。**実装での訂正（Client #38）**: ルートは `Button` ではなく `PanelContainer` で、全面の透明な `PressButton` を重ねて `pressed(trx_notification_id)` を出す。理由: 本文を行数の上限なしで折り返すため、`Button` では高さが本文に追従しない。1-2 の部品の責務（`pressed`・`item`・`is_read`・`mark_read()`）は満たす。ドラッグでスクロールしたあとに指を離しただけで既読にならないか（`scroll_deadzone`）は**実機で確かめる**（information・mailbox と同じ。未確認）。

### 1-4. 各状態の表示（網羅）

| 状態 | 画面全体 | 一覧の領域 | 操作 |
| --- | --- | --- | --- |
| **開いた直後（取得中）** | ヘッダーは出す。「更新中…」 | 中央に「読み込み中…」 | 戻るだけ有効。「すべて既読」は無効 |
| **一覧あり** | 通常。「未読 N 件」（N は 100 で切り捨て） | 行の並び | 行・すべて既読・戻るが有効（未読があるとき） |
| **一覧あり・未読 0** | 「未読はありません」 | 行の並び（全部既読の見た目） | 「すべて既読」は無効 |
| **空（0 件）** | 「未読はありません」 | 中央に「通知はありません」 | 「すべて既読」は無効 |
| **取得の失敗** | 通常 | 中央に `ErrorView.show_error`（`ErrorMessages.text` の文＋「再試行」） | 再試行で `POST /notification/list` をやり直す（429 は待ち）。「すべて既読」は無効。0 件と「取れていない」を区別するため、空の文は出さない |
| **既読（1 件）の通信中** | 「更新中…」 | 行は現在の見た目のまま | 通信中は他の行・すべて既読を受けない（`_busy`） |
| **既読（1 件）の成功** | 「未読 N 件」を応答の値（100 で切り捨て）に更新 | その行だけ既読の見た目 | |
| **すべて既読の成功** | 「未読 N 件」を応答の値（100 で切り捨て）に更新（通常 0） | **表示中の全行を既読の見た目にする**（応答の `unread_count` が 0 でなくても行は既読にする。処理中に届いた通知は次に開いたとき出る） | 「すべて既読」は無効（未読 0 のとき） |
| **既読・すべて既読の失敗** | 通常 | **一覧は残し、行は未読のまま**。帯に `ErrorMessages.text` の文＋「再試行」 | 再試行は**同じ操作を同じ冪等キーで**やり直す（4-2）。別の行を押す・「すべて既読」を押すと、帯は消えて新しい操作になる |
| **メンテナンス（503）・排他（409）・通信断・429・500** | 同上（帯または中央の失敗） | 同上 | `ErrorMessages.text` の既存の文言。通知専用の文は作らない。429 は `ErrorView` が 1 秒ごとに残り秒数を更新する（[title-to-home 1-3](../title-to-home/client_design.md)）。中央の失敗の「。」のあとの改行は、`ErrorView.show_error` の整形（任意引数）として渡し、毎秒の書き換えでも残す |
| **セッション切れ** | 文を出し、2 秒後にタイトルへ | - | 待つ間は操作を受けない（戻るも含む。`_is_leaving` を立てる） |

「通信中」は、`list`・`read`・`read_all` を**合わせて同時に 1 本だけ**にする（`_busy`）。サーバーも `player.lock` で同じプレイヤーの操作を直列にする（待ち 5 秒で 409）ので、並行に送らない。行の押下は `_busy` のあいだ受けずに捨てる（NC-P4。連打で 2 本目を送らない）。

### 1-5. 文言一覧（`NotificationText`。固定文字・日本語）

| 場所 | 文言 |
| --- | --- |
| ヘッダー | 「戻る」「通知」「すべて既読」「更新中…」 |
| 未読の件数 | 「未読 N 件」（N は 100 で切り捨て）「未読はありません」 |
| 分類のラベル | 1-3 の表（フレンド・ギルド・ミッション・メール・お知らせ・通知） |
| 一覧 | 「読み込み中…」「通知はありません」「（タイトルなし）」 |
| 再試行 | 「再試行」（帯・中央の文は固定せず `ErrorMessages.text(error)`） |
| エラー（共通） | `ErrorMessages.text(error)`。**通知固有のエラーコードは無い**（api.md 2 節。想定する失敗は通信・メンテナンス・排他・認証・入力検証の共通のもの） |

### 1-6. レイアウト・安全領域・モバイル特有の事情

- `Margin` の基本の余白: 左右 48、上下 48（information と同じ）に、`SafeAreaMargins` の安全領域を足す（モバイルのみ）
- `mouse_filter`: 一覧の `ScrollContainer` と行は `STOP`（既定）。装飾（帯・ラベル）は `IGNORE`
- 長いタイトルは 1 行で省略、本文は折り返す。文字は縮めない
- バックグラウンドから戻ったときの自動再取得はしない
- ホームのボタンが 4 つのアイコンになる変更（配置・大きさ・バッジ）は home-player-info 10 節。**この画面の「戻る」「すべて既読」は文字のボタン**（アイコンだけにしない。決定の対象はホームの導線のみ）

## 2. ホームの通知ボタン・導線の変更

通知機能は、ホームに次の 2 つを足す。**ホームの導線の見た目・配置・アイコンの作り方・既存テストと e2e への影響は home-player-info の 10 節**に書く（ホームの設計の直しで、この文書は複製しない）。

| 項目 | 通知機能の持ち分 |
| --- | --- |
| 通知ボタンの接続 | `NotificationButton`（鈴）の `pressed` を `_on_notification_pressed` に接続。`_is_leaving` は 4 つのボタンで共有。`SceneRouter.goto_notification()` を足す |
| 通知のバッジ | `NotificationBadge`（赤い点・数字なし）。出す条件と更新の契機は **5 節**。HomePresenter は `HasUnreadNotificationUseCase`（メモリを見るだけ）と `EnsureNotificationBadgeUseCase`（login のあと 1 回だけ通信。5-2）を呼ぶ |

マージ順（overview N6。**NC-P8。人が既定案を採用（決定）**）: ホームの変更が**レイアウトの作り直し**（`home.tscn` の再構成、`NavRow`・`StaminaPanel`・`CurrencyRow` の廃止、パスの全面変更、既存テスト 2 ファイルと e2e ドライバー 3 つの書き換え、アイコン 7 点の生成）になったので、**既定案は 2 つの実装 PR に分ける**。

| PR | 内容 | 理由 |
| --- | --- | --- |
| 1（先） | **ホームの再配置とアイコン化**（home-player-info 10 節）。`NotificationButton`（鈴）は置くが、**押下は接続しない**（遷移先が無い。`MailButton` の初期の P3 と同じ前例）。通知の点・`EnsureNotificationBadgeUseCase`・`EventBus` のシグナルは含めない | 差分が大きく、見た目（静止画）を人が早く確定できる。通知の画面の実装が遅れても、ホームの見た目の確認は進められる。ホームの既存テストの書き換えと、通知の追加の差分を混ぜると、レビューで退行と新規を見分けにくい |
| 2（後） | **通知の画面・UseCase・API・`goto_notification()`・`NotificationButton` の接続・通知の点・`EventBus` のシグナル**（この文書の 1・3〜5 節） | 画面の PR を 1 の上に積む。ボタンの位置は 1 で決まっているので、2 は「接続と中身」だけになる |

代替（1 つの PR）: 「押せるのに遷移しない」ボタンを一時的にでも作らない利点がある。代償は、再配置の大きな差分と通知の新規が 1 つに混ざり、静止画での見た目の確定が通知の画面の実装・確認の後になる。PR 1 の間に出る**押しても何も起きない鈴のボタン**は、PR 1 の確認欄に明記する（見えるのが嫌なら PR 1 では `NotificationButton` を `visible = false` にして、PR 2 で出す案もある。静止画に鈴が出なくなる点だけ注意）。

## 3. スクリプトの分担と層

### 3-1. コンテキストと共有部品の置き方

**新しいコンテキスト `contexts/notification/` を作る**（サーバーの `Domain/Notification` と同じ名前）。理由: 一覧・既読・専用の画面を持つ独立した機能で、`player`（ホーム）にも `information` にも属さない（information・mailbox と同じ判断）。

**他コンテキスト・共有部品との接点**:

| 相手 | 使うもの | 規則 |
| --- | --- | --- |
| `player`（ホーム） | ホームの presenter が `notification` の公開 UseCase `HasUnreadNotificationUseCase`・`EnsureNotificationBadgeUseCase` を呼ぶ | P2（presentation は他コンテキストの `domain/use_cases/` だけ） |
| `core/domain` の `EventBus` | **新しいシグナル `notification_received(type: String)`**（個人宛の通知をトーストとして受けたとき）。受け手は `AppContext`（`MarkNotificationReceivedUseCase` を呼ぶ）と `HomePresenter`（点を付け直す） | 5-3。シグナルの出し手は `Toast`（core/presentation はオートロード名の参照が許される）。`event_bus.gd` の冒頭コメント（「シグナルを出すのは AppContext だけ」）を「`core/data` から出すときは AppContext が中継する。`Toast`（presentation）は直接出す」に直し、新しいシグナルにも既存の 2 つと同じ **`@warning_ignore("unused_signal")`** を付ける（`EventBus` 内で `emit` しないため。付けないと lint が警告する） |
| `core` | `ApiClient`・`IdempotencyKey`・`ErrorView`・`ErrorMessages`・`SafeAreaMargins`・`JsonReader`・`Result`・`AppError` | core は誰でも使える |
| `Toast`（`core/presentation/toast.gd`） | **変更は 1 行だけ**: `_on_notification_created` の最後（`show_toast` の後）で `EventBus.notification_received.emit(type)` を出す。ギルド全員宛（`_handle_guild_notification`）は**出さない**（保存されず一覧に出ない。未読にならない）。絵文字の表は共通化しない（NC-P7） | トーストの接続・購読・再接続・表示は変えない（要件 F6〜F12 は実装済み） |

### 3-2. 追加するファイル

```
contexts/notification/
├─ domain/
│  ├─ entities/
│  │  ├─ notification_item.gd                 NotificationItem（一覧の 1 件。from_dict が 4-4 の対応）
│  │  ├─ fetch_notification_list_result.gd    一覧の結果（items・unread_count。失敗は error）
│  │  ├─ read_notification_result.gd          1 件既読の結果（unread_count。失敗は error）
│  │  └─ read_all_notifications_result.gd     すべて既読の結果（unread_count。失敗は error）
│  ├─ repositories/
│  │  ├─ notification_repository.gd           NotificationRepository（契約。list / read / read_all の 3 つの API）
│  │  └─ notification_unread_repository.gd    契約（メモリの未読の状態。5 節）
│  └─ use_cases/
│     ├─ fetch_notification_list_use_case.gd      一覧の取得（API → メモリの未読数を更新）
│     ├─ read_notification_use_case.gd            1 件既読（API → メモリの未読数を更新。冪等キーを受ける）
│     ├─ read_all_notifications_use_case.gd       すべて既読（同上）
│     ├─ has_unread_notification_use_case.gd      未読の点を出すか（メモリを見るだけ。ホームが呼ぶ公開 UseCase）
│     ├─ ensure_notification_badge_use_case.gd    login のあと 1 回だけ未読を取る（ホームが呼ぶ公開 UseCase。`badge_updated` シグナルを持つ。5-2）
│     └─ mark_notification_received_use_case.gd   トースト受信で「未読あり」にする（AppContext が呼ぶ。5-3）
├─ data/
│  ├─ api/
│  │  └─ notification_list_response.gd        一覧の応答の型（腐敗防止層。4-4）
│  └─ repositories/
│     ├─ notification_api_http_repository.gd  NotificationApiHttpRepository（ApiClient で POST。3 つ）
│     └─ local_notification_unread_repository.gd  LocalNotificationUnreadRepository（メモリ）
└─ presentation/notification/
   ├─ notification.tscn / notification_presenter.gd
   ├─ notification_row.tscn / notification_row.gd
   ├─ notification_list_view.gd               行の一覧（行の生成・既読の見た目・表示中の件数）
   ├─ notification_operation.gd               既読の操作（種類・id・冪等キーの保持と UseCase の呼び分け）
   └─ notification_text.gd
```

命名は既存の規則どおり（`*_use_case.gd` は `domain/use_cases/`、`*_http_repository.gd`・`local_*_repository.gd` は `data/repositories/`、`*_presenter.gd` は `presentation/`。依存チェック N1）。契約は、テストで偽物に差し替えるものにだけ作る（API とメモリの 2 つ）。

| 層 | 責務 |
| --- | --- |
| presentation | 画面状態（取得中・空・失敗・帯）、`_busy`・`_is_leaving`、冪等キーの保持（4-2）、文言（`NotificationText`）。UseCase だけを呼ぶ。`setup(...)` で UseCase を渡せる（無ければ `_ready` で `AppContext` から取る） |
| domain | 一覧・既読の手順、メモリの未読数の更新、`NotificationItem.from_dict`（辞書の読み取りだけ）。Node・`FileAccess` に依存しない（D2） |
| data | API の呼び出し（`ApiClient`）、応答の型、メモリの保持。**ファイルは使わない**（端末の既読は持たない。既読の正はサーバー） |

### 3-3. 依存方向の確認（`make check-deps` の規則に当てた見込み）

**本物のファイルでの検査は S5 の `make check-deps` で行う。ここでは規則に当てた見込みで、実行はしていない（未確認。information 3-3 のようなスクラッチでの雛形検査はしていない）。**

| 参照（設計どおり） | 該当する規則 | 見込み |
| --- | --- | --- |
| `player/presentation/home` → `notification/domain/use_cases/{Has…,Ensure…}` | P2 | 違反なし（`HasUnreadInformationUseCase` と同じ形） |
| `notification` の presentation → `AppContext`・`SceneRouter`・`EventBus`（オートロード名）、`core/presentation` の部品 | P2・A1 | 違反なし |
| `notification` の data → `core/data/http/ApiClient`、自コンテキストの domain の契約 | Da1・C1 | 違反なし（他コンテキストを参照しない） |
| `core/presentation/toast.gd` → `EventBus`（オートロード名）で `emit` | A1・L1 | **見込みは違反なし**（`Toast` は既に `EventBus.session_expired.connect` を使っている）。ただし「出し手は AppContext だけ」のコメントを直す。**S5 で `make check-deps` を実行して確かめる** |
| `core/domain/event_bus.gd` にシグナルを足す | D2 | 違反なし（既存のオートロード登録のまま） |

### 3-4. AppContext・SceneRouter・login・session

- `AppContext`（`app/`）に、`LocalNotificationUnreadRepository`・`NotificationApiHttpRepository` と 6 つの UseCase を組み立てて持たせ、取得メソッド（`fetch_notification_list_use_case()`・`read_notification_use_case()`・`read_all_notifications_use_case()`・`has_unread_notification_use_case()`・`ensure_notification_badge_use_case()`）を足す
- **`AppContext._ready` で `EventBus.notification_received` を購読**し、`MarkNotificationReceivedUseCase` を呼ぶ（`_ready` では他のオートロードの**メソッドを呼ばない**規則どおり、購読の登録だけ。`EventBus` は 1 番目のオートロードで使える）
- **`AppContext._on_session_expired` に、メモリの未読の状態を空にする処理を足す**（`_notification_unread_repository.clear()`。トークン・所持データ・お知らせの一覧と同じ。「login のあと 1 回取った」の印も消える）
- `SceneRouter` に `NOTIFICATION_SCENE`・`goto_notification()`（冒頭コメントの「流れ」にも足す）
- **デバッグ用の取得メソッド `debug_notification_unread_repository()` を足す**（e2e ドライバーが `is_fetching` を読む。7-2。製品の画面は使わない）
- **`ReverbClient` が再開を始めたときのシグナル `resumed`（5-5）を `AppContext` が購読**し、`EnsureNotificationBadgeUseCase` の再開用メソッドを `await` せずに呼ぶ（`notification_arrived` の中継と同じ場所。`ReverbClient` が UseCase を呼ばないのは、data 層が domain・オートロードに依存しないため）
- **login の応答・login の UseCase は変えない**（決定: サーバーは login に未読数を載せない。api.md 10 節 (a)）

## 4. API 呼び出し

### 4-1. 3 つの API（サーバー設計 api.md の確定値）

すべて **POST・認証必須**（`ApiClient` が Authorization を付け、401 は refresh して 1 回だけ再送。`X-Platform`・`X-Master-Hash` も共通の仕組み）。

| UseCase | API | 本文 | 冪等キー | 応答から使うもの |
| --- | --- | --- | --- | --- |
| `FetchNotificationListUseCase` | `POST /notification/list` | **画面用: `{}`**（`only_unread` を付けない）。**ホームの未読の確認用（5-2）: `{"only_unread": true}`**（応答の一覧は捨て、`unread_count` だけ使う） | **付けない。送ってはならない**（付けると 2xx の応答が 24 時間保存され、同じキーの再送に**古い一覧・古い `unread_count`** が返る。api.md 5 節）。`options` に渡さなければ付かない（information と同じ） | `notification_list`（画面用だけ）・`unread_count` |
| `ReadNotificationUseCase` | `POST /notification/read` | `trx_notification_id`（整数・1 以上） | **付ける**（決定: 人が既定案を採用。api.md 11 節 #2） | `unread_count` |
| `ReadAllNotificationsUseCase` | `POST /notification/read_all` | なし（`{}`） | **付ける**（同上） | `unread_count` |

- 3 つとも `updated_resources` は返らない（api.md 6・7 節）。所持データへの反映は無い
- 通知固有の業務エラー（HTTP 299）は**無い**。失敗は通信断・401・409・422・429・503 などの共通のもの

### 4-2. タイミング・失敗時・冪等キー

| 項目 | 決めたこと |
| --- | --- |
| 画面を開いたとき | `_ready` で `FetchNotificationListUseCase`（`{}`）を 1 回呼ぶ。応答が来たとき**画面が無ければ何もしない**（`is_inside_tree()`）。成功で行を作り、サブヘッダーを更新し、**メモリの未読数を応答の `unread_count` にし**、「login のあと取った」印を立てる。取得の失敗は中央の失敗表示（1-4）。自動では繰り返さない |
| 一覧の再取得 | **しない**（NC-P6）。トーストの受信・バックグラウンドからの復帰では**一覧を**更新しない（復帰で Reverb が再開したときの**未読の点の確認だけは例外**。点のメモリだけ更新し、一覧は触らない。5-5）。取り直したいときは、ホームへ戻って開き直す。画面に更新ボタンは置かない（NC-U4。必要なら足す） |
| 1 件既読 | 行の押下で、**未読の行だけ**（既読の行は通信しない）。`ReadNotificationUseCase.handle(id, key)`。成功で、その行を既読にし、応答の `unread_count` をサブヘッダーとメモリに反映する。**応答の対象が自分の通知かは判断しない**（Q8 の既定案: 他人・存在しない ID でも成功が返り、未読数だけ描き直す。画面の行は自分の通知しか出ないので実害は無い） |
| すべて既読 | `ReadAllNotificationsUseCase.handle(key)`。成功で表示中の全行を既読にし、応答の `unread_count`（通常 0）をサブヘッダーとメモリに反映する |
| 冪等キーの持ち主と寿命 | **presenter が操作ごとに持つ**（title-to-home 3-4 の規約）。**1 件既読**: 操作（行の押下）の開始で `IdempotencyKey.generate()`、成功したら捨てる。**すべて既読**: 1 回の操作ごとに 1 つ。持ち方は**操作を 1 つだけ持つ `_pending = {kind, id, key}`**（種別・対象の ID・キー）。新しい操作を始めると前の失敗の操作は捨てる仕様なので、行ごと・操作ごとに辞書で持つ必要が無く、挙動は同じ（実装での訂正。Client #38）。キャッシュのキーは API のパスごとに別（api.md 5 節）なので、`read` と `read_all` でキーを共用してもよいが、**共用しない** |
| 再試行 | 失敗して帯の「再試行」を押すとき、`IdempotencyKey.can_reuse(error.kind)` が真（通信断・409・503・429・500 など）なら**同じキー**、偽（BUSINESS）なら新しいキー。通知には業務エラーが無いので、実際は常に同じキーになる。**同じキーの再送には、1 回目の応答（`unread_count`）が保存済みで返る**ことがある（api.md 5 節）。再送の間に届いた通知は数に入らず、画面の数が実際より少なく見えうる。次に画面を開いたとき（`list`）で最新になる（許容。NC-U5） |
| 帯が出ている間の別操作 | 別の行を押す・すべて既読を押すと、帯を消して**新しい操作**（新しいキー）として始める。前の失敗した操作のキーは捨てる（その行は未読のまま。もう一度押せる） |
| 同時実行 | `list`・`read`・`read_all` を**合わせて 1 本だけ**（`_busy`）。通信中の行の押下・すべて既読の押下は捨てる。「戻る」は通信中も押せる |
| 排他・メンテナンス | サーバーは 3 つとも `player.lock` を通る（読み取りの `list` も）。同じプレイヤーの別リクエストが処理中だと最大 5 秒待ち、取れなければ 409（40900）。メンテナンス・ロック基盤の不達は 503。いずれも**失敗**として扱う（帯＋再試行、または中央の失敗。`ErrorMessages.text` の既存の文言） |
| ホームの未読の確認（`EnsureNotificationBadgeUseCase`）の失敗 | **黙って捨てる**（画面に出さない。点も付けない）。「login のあと取った」印は立てず、次にホームを開いたときもう一度試す（5-2）。`SESSION_EXPIRED` のときだけ、既存のとおり `ApiClient` が `EventBus.session_expired` を出す（ホームの presenter は何も表示しない。タイトルへの遷移は既存の仕組み。**未確認**: ホームでセッション切れが起きたときの既存の挙動） |
| マスターの更新要求 | 200 の応答の `X-Master-Update-Required` は `ApiClient` が検出して裏で更新する共通の仕組み。通知専用の処理は無い |
| 失敗の返し方 | UseCase は例外にせず、結果の `ok`・`error`（`AppError`）で返す。`SESSION_EXPIRED` は presenter が文を見せてタイトルへ（ホームの確認用だけは見せない） |

### 4-3. 押したあとの描き直し（NC-P9）

行の既読は**応答を待ってから**見た目を変える（先に変えない）。理由: サーバーの成功を見てから行と未読数を揃えるため（失敗したときに戻す処理を持たない）。代償: 押してから約数百 ms は変わらない。「更新中…」を出して `_busy` にするので、押したことは分かる。却下: 押した瞬間に既読の見た目にして、失敗したら戻す（行・未読数・メモリの 3 つを巻き戻す処理が要り、複雑）。

### 4-4. Response からモデルへの対応と null の扱い

サーバー設計 api.md 4.4・6.3・7.3 節の表を正とする。ここは**クライアントの読み方**だけ。Godot は JSON の数値を float で持つので ID・件数は `int()` に直す。

**`POST /notification/list` → `NotificationListResponse`（data/api）→ `FetchNotificationListResult`**

| 応答 | モデル | null・欠落・型違いの扱い（サーバーは下のとおりに返す。クライアントは仕様が破れても落ちない） |
| --- | --- | --- |
| `notification_list`（配列） | `Array[NotificationItem]` | キー無し・null・配列でない → 空配列（0 件は `[]`）。**要素が辞書でない・ID が数値でない行は、その行だけ捨てる**（他は出す。捨てた件数は警告に出す）。**同じ ID が重複したら最初の 1 件だけ**（既読の更新と行の対応を壊さないため） |
| `unread_count` | `unread_count: int`（結果に持つ） | サーバーは null にしない（全体の未読数）。キー無し・null・数値でない・負 → **「分からない」（-1）として扱う**: サブヘッダーの件数は出さず、メモリの未読数も**更新しない**（クライアントで数え直さない）。画面用の取得では「未読 N 件」を空にする |

**`notification_list` の 1 件 → `NotificationItem`**（`NotificationItem.from_dict(dict)` に一本化。`JsonReader` を使う）

| 応答 | モデル | null・欠落・型違いの扱い |
| --- | --- | --- |
| `trx_notification_id` | `id: int` | 必須。無い・数値でない → 行を捨てる。`read` にそのまま渡す |
| `type` | `type: String` | サーバーは null にしない。null・欠落・文字列でない → 空文字（分類は「通知」）。**未知の値はそのまま持つ**（ラベルは「通知」・帯は灰色。落ちない） |
| `title` | `title: String` | null・欠落 → 空文字（画面は「（タイトルなし）」） |
| `body` | `body: String` | null・欠落 → 空文字（本文の行を省く） |
| `is_read` | `is_read: bool` | null・欠落・真偽値でない → **偽（未読）**（0/1 の整数は真偽に読む）。未読として出しても、押せば `read` で整うので安全側 |
| `created_at` | `created_at: String` | null・欠落 → 空文字（日時を省く） |
| `payload` | **読まない** | 決定（C3）: 一覧は payload を使わない。S3 で `{}`（オブジェクト）に揃うが、読まないので形の違い（`[]`・`{}`）は影響しない |
| `read_at` | **読まない** | 未読のとき null。表示に使わない（既読の行の日時は出さない。NC-P10） |

**`POST /notification/read`・`read_all` → `ReadNotificationResult`・`ReadAllNotificationsResult`**: `unread_count` だけ。読み方は上と同じ（読めなければ -1 ＝ 画面の件数を触らず、メモリも更新しない。**成功の扱いは変えない**: 操作自体は成功）。

**`unread_count` が -1（分からない）のときの扱い**（実装での補足。Client #38。設計に明記が無かった）: `Fetch`・`Read`・`ReadAll`・`Ensure` のどれでも**メモリの未読数を更新せず、`has_fetched` も立てない**（`Ensure` は `badge_updated` も出さない）。点の判定（5-1）は -1 を点なしとして扱うので整合する。画面の「すべて既読」は、`unread_count` が -1 でも**表示中の行に未読があれば有効**（0 以上のときは `unread_count > 0` で決める）。

**メモリの未読の状態（`NotificationUnreadRepository`）**: `unread_count: int`（-1 ＝ 分からない。既定）と `has_fetched: bool`（login のあと 1 回でも `list` が成功したか）、`is_fetching: bool`（Ensure が通信中か）、`generation: int`（`clear()` で +1）、`received_hint: bool`（トースト受信の印。5-2）。**`list`・`read`・`read_all` の成功のたびに、応答の `unread_count` で置き換える**（クライアントで足し引きしない）。例外は 5-3 のトースト受信（最低 1 にする）だけ。

## 5. ホームの通知バッジ（未読の点）

決定: **通知の未読バッジは数字を出さない（赤い点）**。サーバーは login に未読数を載せず、軽量な未読数 API も足さない（api.md 10 節 (a)。人の決定）。`unread_count` は `list`・`read`・`read_all` の応答からだけ取る。**login 時点では分からない**ので、「いつ・どう点を出すか」をここで決める。**決定ではなく仮置き**（NC-P1）。

### 5-1. 点を出す条件

`HasUnreadNotificationUseCase.handle()` = **メモリの `unread_count` が 1 以上**。-1（分からない）・0 は点なし。ホームの `reload()`（開いたとき・マスター更新のとき）で決める（お知らせと同じ。通信しない）。

### 5-2. 取得の契機（既定案）

| 契機 | 動き |
| --- | --- |
| **ホームを最初に開いたとき（login のあと）** | `EnsureNotificationBadgeUseCase` が、`has_fetched` が偽のときだけ `POST /notification/list`（`only_unread: true`）を 1 回呼ぶ。応答の `unread_count` をメモリに入れ、`has_fetched` を立てる。応答のあとの点の付け直しは、UseCase の `badge_updated` シグナルをホームが購読して行う（下の M2。presenter が `await` して待たない）。**通信中も画面は使える**（ボタンは押せる。待たない）。失敗は黙って捨て、次にホームを開いたときもう一度試す |
| 通知画面を開いたとき・既読の操作のとき | 画面の応答の `unread_count` がメモリに入る（4-2）。`has_fetched` も立つ。ホームへ戻ったとき `reload()` が点を決め直す（**ホームは通信しない**） |
| ホームを 2 回目以降に開いたとき | `has_fetched` が真なので**通信しない**（メモリの値で決める） |
| トーストの受信 | 5-3 |
| Reverb が止まったあと画面に戻って再開したとき | `EnsureNotificationBadgeUseCase` の**別メソッド**が `only_unread: true` の `list` を 1 回呼び、`unread_count` をメモリに入れる（`has_fetched` の印は見ない。5-5。NC-P16。承認済み・実装済み） |
| セッション切れ | メモリを空にする（`has_fetched` も偽に戻る。次の login のあとで 1 回取り直す） |

**Ensure の同時実行・古い値の上書き対策（NC-P15。仮置き）**:

| 状況 | 対策 |
| --- | --- |
| `reload()`（ホームを開いたとき・`master_data_loaded` のマスター更新）が複数回走る | **`EnsureNotificationBadgeUseCase` は `reload()` の中では呼ばない**。`_ready` の最後に 1 回だけ呼ぶ。`reload()` はメモリの値から点を決め直すだけ（通信しない）。マスター更新で `reload()` が再実行されても通信は増えない |
| Ensure が通信中に、ホームが再度開かれる・別の経路で呼ばれる | メモリの状態に **`is_fetching: bool`** を持ち、Ensure は `has_fetched` が真**または** `is_fetching` が真なら**何もせず返る**（二重送信しない）。通信が終わったら（成功・失敗とも）`is_fetching` を戻す |
| Ensure の応答が、通知画面の `list`・`read`・`read_all` の応答より**後に着いた**とき、古い `unread_count` で上書きしない | Ensure の応答の書き込みは、**書き込む時点で `has_fetched` が既に真なら捨てる**（画面側の応答が先に成功してメモリを更新済み）。画面側の成功は常にメモリを上書きする |
| Ensure の通信中に、通知画面を開いて `list` を送る | サーバーは同じプレイヤーを `player.lock` で直列にする（待ち 5 秒）ので、順番はサーバーが決める。通常は Ensure が先に処理され、画面の応答が後に着く（上の規則で画面の値が残る）。待ちが長いと画面側が 409 になりうる → 中央の失敗表示と再試行（NC-U7）。画面は Ensure の完了を待たない |
| Ensure が失敗 | 黙って捨てる。`has_fetched` を立てず、`is_fetching` を戻す。次にホームを開いたとき（`_ready`）に再び呼ぶ |
| ホームを離れたあとに応答が着く | UseCase はメモリを更新するだけ（画面を触らない）。presenter は応答のあと `is_inside_tree()` を確かめてから点を付け直す |

**通信中にホームが作り直されたとき（M2）**: ホーム→メール→戻る、のように Ensure の通信中にホームが作り直されると、古いホームの presenter は `_exit_tree` で消え、新しいホームの Ensure は「通信中」で何もせず返る。**応答時に点を付け直す presenter が居なくなる**（`has_fetched` は真になり、次の `_ready` でも通信しない）。**既定案: UseCase が更新を知らせるシグナルを持ち、ホームが購読する**（`CheckMasterDataUseCase.master_data_loaded` を `HomePresenter` が購読する既存の前例と同じ形）。

- `EnsureNotificationBadgeUseCase` に **`signal badge_updated`** を持たせる。Ensure の通信が終わったとき（メモリを更新した・捨てた〔世代違い・`has_fetched` が既に真〕のどれでも）に出す。**通信が失敗したときは出さない**（点は変わらない）
- `HomePresenter` は `_ready` で `badge_updated` を購読し、受けたら点を決め直す（`HasUnreadNotificationUseCase`。`is_inside_tree()` を確かめる）。`_exit_tree` で切る。`_ready` では `reload()` のあと Ensure を **`await` せずに**呼ぶ（古いホームのコルーチンが、解放後に再開されるのを避ける。UseCase のコルーチンは UseCase の側で動く）
- **後から来た Ensure は待たない**（通信中なら即座に返る）。応答が来たとき `badge_updated` が、**その時点で購読している最新のホーム**に届く
- 却下: (b) 後から来た呼び出しも完了を待って結果を返す（呼び出し元の presenter が `_exit_tree` で解放されたあとにコルーチンが再開して、解放済みのインスタンスを触る危険があり、`await` の連鎖が複雑）

**世代番号（R1）**: メモリの状態に **`generation: int`**（`clear()` のたびに +1）を持たせる。**すべての書き込みの UseCase（Ensure・`list`・`read`・`read_all`）が、通信の開始時に世代を控え、応答の書き込み時に世代が違えば捨てる**（セッション切れで `clear()` されたあとに、古いセッションの応答がメモリに入って別のアカウントの点を付けない）。`clear()` は `is_fetching`・`has_fetched` も初期化する。捨てたときは `badge_updated` を出さない。

**トースト受信との順序（R2）**: トースト受信（5-3）は `has_fetched` が偽・通信中でも**優先する**。`MarkNotificationReceivedUseCase` が、`has_fetched` が偽、または `is_fetching` が真のとき、メモリに**「受信の印」（`received_hint: bool`）**を立てる。Ensure は応答を書き込むとき、**印が立っていれば `unread_count = max(応答の値, 1)`** にして印を下ろす（サーバーが数えたあとに作られた通知のトーストで、点が消えるのを防ぐ）。画面の応答（`list`・`read`・`read_all`）の成功では、印を下ろして応答の値で置き換える（画面の応答は受信より新しいとは限らないが、正しい全体の数なので優先する）。トーストの受信が、`has_fetched` が真で通信中でないときは、これまでどおり最低 1 にするだけ。

単体テストで確かめる: 二重の呼び出しが通信 1 本・`has_fetched` が真なら通信しない・画面の応答が先なら Ensure の応答を捨てる・失敗で `is_fetching` が戻り再試行できる・`reload()` を繰り返しても通信が増えない・**通信中に作り直したホームでも、応答後（`badge_updated`）に点が付く**（古いホームは購読が切れ、新しいホームが受ける）・**`clear()` のあと（世代が違う）の応答は捨てる**（Ensure・`list`・`read`・`read_all` のどれも）・**受信の印があれば Ensure の応答が 0 でも点が残る**（`max(応答, 1)`）・応答が通信失敗なら `badge_updated` は出ない。

**理由（NC-P1）**: 主な利用場面は「アプリを閉じている間に溜まった未読に気づく」ことなのに、login 時点では未読が分からず、通知画面を開くまで点が出ないと、点の意味がほぼ無くなる。そのため「login のあと 1 回だけ」軽い取得をする。サーバーは変えず（決定）、ホームの「開くたびに通信しない」の決定（home-player-info Q2）は保つ（開くたびではなく、login のあと 1 回）。`only_unread: true` にする理由は、既読を多く持つ利用者でも、返す件数が未読の分（最大 100）で済むため（NC-U6）。

| 代替案 | 内容 | 採らない理由 |
| --- | --- | --- |
| (a) 通信しない | 点は、通知画面を開いたあと・トーストの受信でだけ付く（overview N2 の (a) の素直な読み。決定済みの「数字を出さず一覧を開いたとき更新」に最も近い） | login 直後に未読があっても点が出ず、溜まった通知に気づけない。**人が (a) を望むなら、`EnsureNotificationBadgeUseCase` を外すだけで済む**（他は変わらない） |
| (b) ホームを開くたびに `list` | 開くたびに最新の点 | 通信が毎回発生し、ホームの決定と食い違う。ホームの表示が遅れる |
| (c) ホームを開いたとき、前回取得から一定時間以上なら取る | 古さの上限を決められる | 時間の基準・端末時計に依存し、複雑。最初の案で足りない（長時間ホームを開いたまま）なら足す |

### 5-3. トーストの受信（アプリを開いている間）

`Toast` が個人宛の `notification.created` を受けるたびに `EventBus.notification_received(type)` を出し、**`AppContext` が `MarkNotificationReceivedUseCase` を呼んでメモリの `unread_count` を最低 1 にする**（-1・0 のとき 1。すでに 1 以上ならそのまま。**正確な数は分からないので数え直さない**。次の `list` で正しい値になる）。

- `HomePresenter` もこのシグナルを購読し、ホームが開いている間は**点を付け直す**（`HasUnreadNotificationUseCase` を呼び直すだけ）。**購読の順**: `AppContext` が先（オートロードの `_ready` で接続）、`HomePresenter` が後なので、点を付け直すときにはメモリが更新済み（**単体テストで順序に依存しないことを確かめる。実機の順序は未確認**）。`_exit_tree` で切る
- 通知画面が開いている間にトーストを受けても、**一覧・サブヘッダーは更新しない**（NC-P6）。メモリだけ「未読あり」になり、ホームへ戻ると点が付く
- `Toast` が受信するのは、ログイン後に Reverb へ接続できているとき（実装済み。再接続の再試行 5 回がすべて失敗して止まると、そのあいだは受信できない〔Q5〕。止まったあとは、アプリが画面に戻ったときに再接続を再開し、未読の点を確認する〔5-5。F13。承認済み C7・C8。実装済み〕。再開までに届いた通知は、その確認か、通知画面を開いたときに整う）

### 5-4. 点の見た目・位置・読み上げ

home-player-info 10 節（位置は**決定**: アイコンの右上。ボタンは左の列の下〔お知らせの下〕。大きさ・色は仮置き）。ここでは条件だけ: 通知の点は 5-1 の条件で出し入れし、数字・文字は入れない。

### 5-5. Reverb の再開（画面復帰。要件 F10・F13・Q5。実装済み〔クライアント #65・#66〕）

**仕様の正本は要件 F10・F13・Q5・Q11 と全体設計 4.2・台帳 C7・C8・R9**（ここには複製せず、クライアントでどう作るかだけ書く）。決定（人。2026-12-07）: 止まったあと画面復帰で再開する・再開時は未読の点だけ確認し一覧は取り直さない・復帰は `ReverbClient` が自分で受ける。**台帳 C7（(a)(b)(c)）・C8（API）は承認済み（人。2026-12-08 の会話。台帳 C7・C8）**。これ以外にこの設計が足した 7 点（台帳に元は無い。NC-P16 の ①〜⑦）は、台帳 C7 に「設計 #64 のマージによる承認で、個別の議論はしていない」と記録されている（承認済み。個別に議論した決定ではない）。**実装済み**: WebSocket 層の差し替え（クライアント #65）・再開（クライアント #66。`reverb_client.gd`・`ensure_notification_badge_use_case.gd`・`app_context.gd`）。

「止まる」の数え方: F10 の「5 回」は**再試行 5 回がすべて失敗して止まる**こと（最初の失敗から数えて 6 回目の切断で停止。`_handle_disconnect` は `attempts >= 5` で停止）。

#### (i) 「再接続しない」の印を分ける（NC-P16 ①②。承認済み〔設計 #64 のマージ。台帳 C7〕。実装済み）

現状の `_reconnect_attempts = MAX_RECONNECT_ATTEMPTS` は、`stop()`・wss 以外の接続の拒否・再試行 5 回の失敗の 3 か所で「再接続しない」を兼ねており、「再試行が尽きて止まった（再開してよい）」と「`stop()` した（再開してはいけない）」を区別できない。**止まった理由を持つ別の状態を足し、`_reconnect_attempts` は回数だけに戻す**。型・名前は実装が決める（以下は案）。

- 案: `enum HaltReason { NOT_STARTED, NONE, STOPPED, TRANSPORT_REFUSED, RETRY_EXHAUSTED, SUBSCRIBE_FAILED }` と `var _halt_reason`。初期値は `NOT_STARTED`。`start()` が `NONE`（**endpoint が null で `start()` が何もせず返るときは状態を変えない**）、`stop()` が `STOPPED`、接続前の wss 検査の拒否が `TRANSPORT_REFUSED`、再試行 5 回が尽きたとき `RETRY_EXHAUSTED`、チャンネル認証の失敗（下の (v)）が `SUBSCRIBE_FAILED`。切断が起きて再接続の流れに入るときは `NONE` に戻す
- **再開してよいのは `RETRY_EXHAUSTED` と `SUBSCRIBE_FAILED` だけ**。`NOT_STARTED`・`STOPPED`（C7 の (c)）と `TRANSPORT_REFUSED` は無視する。`TRANSPORT_REFUSED` を再開しない理由は**クライアント設計での判断**（台帳に元は無く、#64 のマージで承認。再開しても同じ検査で拒否され、意味が無い。ログも増やさない）
- 実装の自由度: enum 1 つでも、接続の段階（接続中・接続済み・待機・停止）まで含めた状態に作り替えてもよい。**守るのは下の表の振る舞い**。既存の `_is_reconnecting`・`_ws` で接続中・待機中を判定してもよい
- 範囲外の注記: `ACTIVE` のまま `start()` をもう一度呼ぶと、現状は既存の `_ws` を閉じずに新しく作る。再開の追加では変えなかった（呼ぶのは login のあとの `StartRealtimeUseCase` だけで、`stop()` を挟む。気づいたら別に直す）

| 復帰（`NOTIFICATION_APPLICATION_RESUMED`）を受けたときの状態 | 振る舞い |
| --- | --- |
| 再試行が尽きて止まっている（`RETRY_EXHAUSTED`） | **再開する**: 試行回数を 0 に戻し（C7 の (a)）、`NONE` に戻して `_do_connect()`。`resumed` を 1 回出す |
| 接続したが購読できていない（`SUBSCRIBE_FAILED`。WebSocket は OPEN のまま） | **再開する**: 既存の WebSocket を閉じて同じ手順で繋ぎ直す（試行回数 0・`NONE`・`resumed` 1 回）。認証を最新のトークンでやり直すのが目的（(v)） |
| 接続中（`_ws` が `CONNECTING`・`OPEN`。購読の応答待ちを含む）・再接続の待機中（`_is_reconnecting`） | **何もしない**（C7 の (b)。二重に接続しない。復帰の連打もこれで抑える） |
| `stop()` 後（`STOPPED`）・ログイン前（`NOT_STARTED`） | 何もしない（C7 の (c)。`session_expired` のあとに繋がない） |
| wss 以外の接続を拒否して止まっている（`TRANSPORT_REFUSED`） | 何もしない（NC-P16 ②。承認済み〔設計 #64 のマージ〕） |

再開の 1 回目が失敗しても、通常の再接続（3 秒間隔・最大 5 回）に入り、また尽きれば `RETRY_EXHAUSTED` に戻る（次の復帰でまた再開できる）。**復帰の検知は `ReverbClient._notification(what)`**（`HomePresenter` に前例。ただし `NOTIFICATION_APPLICATION_RESUMED` だけで、`FOCUS_IN` は受けない。F13 は画面復帰）。`ReverbClient` は `Node` で `AppContext` の子なので受け取れる。data 層はオートロード名を参照しない（依存チェック A1）。ここは自分の `_notification` だけで、UseCase も `EventBus` も呼ばない（呼ぶのは `AppContext`）。

#### (ii) 未読の点の確認は `EnsureNotificationBadgeUseCase` の別メソッド（NC-P16 ④⑤⑥。承認済み〔設計 #64 のマージ。台帳 C7〕。実装済み〔`refresh_after_resume()`〕）

`handle()`（「login のあと 1 回だけ」。`has_fetched` が真なら通信しない）は**変えない**。同じクラスに**再開用の公開メソッド**（案: `refresh_after_resume()`）を足す。別の UseCase にしない理由: 世代番号（R1）・`is_fetching`・受信の印（R2）・`badge_updated` の仕組みを**そのまま共有する**ため（別クラスにすると同じ状態を二重に扱う）。`handle()` の印を例外にする（`has_fetched` を無視させる）案も、1 つの関数に 2 つの意味が入るので採らない。

| 項目 | 振る舞い |
| --- | --- |
| 通信 | `list(true)`（`only_unread: true`。一覧は捨て、`unread_count` だけ使う。4-1。冪等キーなし）。**1 回だけ**。軽量な未読数 API は無く、既存で足りる（C8。人の承認済み。サーバー変更は不要。足りなくなったらサーバー設計の `design-change` を別に起こす） |
| 起動しない条件 | `is_fetching` が真なら何もせず返る（Ensure・前の再開の通信中。復帰が連続しても通信は 1 本） |
| 世代 | 通信の開始時に控え、応答時に違えば何も書かず返る（R1。再開中に `stop()`・`session_expired` で `clear()` 済みなら捨てる） |
| 失敗 | 黙って捨てる（`list` の失敗・409 とも。画面に出さず、点も変えず、`badge_updated` も出さない）。`SESSION_EXPIRED` は既存どおり `ApiClient` が `EventBus.session_expired` を出す。**自動で繰り返さない**（次の再開か、次にホームを開いたときの `has_fetched` が偽の Ensure に任せる） |
| 書き込み | 成功して `unread_count` が読めたとき、**`has_fetched` に関わらず**メモリを応答の値にし、受信の印があれば `max(応答, 1)` にして印を下ろし、`has_fetched` を立てる。`badge_updated` を出す。画面の `list`・`read`・`read_all` と同じ「正しい全体の数」。画面で既読にした直後に再開の古い応答が着くと、点が戻りうる（再開の `list` は既読より前にサーバーで処理されたため）。**許容する**（次の画面の操作・開き直しで正しくなる。サーバーは `player.lock` で直列なので、逆転は短い窓だけ。未確認） |
| 一覧 | **取り直さない・触らない**（NC-P6 は変えない）。点のメモリだけ |

**確認を走らせる時点（NC-P16 ③。承認済み〔設計 #64 のマージ。台帳 C7〕。実装済み）**: **再開の開始時に 1 回**（接続・購読の成功を待たない）。理由: 接続がまた失敗するときこそ点だけは分かるようにしたい（購読成功を待つと、繋がらない間は確認も走らない）。取りこぼし: `list` の応答から購読が成立するまでの間（数百ミリ秒〜数秒）に届いた通知は、トーストも点も出ず、**次の復帰かホームの開き直し（`has_fetched` が真なので点は再取得されない）か通知画面を開くまで整わない**（許容。この窓は短い）。採らなかった代替案: 購読の成功時に確認する（窓は無くなるが、購読できない・認証が失敗する間は確認が走らず、状態が増える）、または両方（開始時と購読成功時。通信が増える）。

#### (iii) 反映先: 既存のホームの点の仕組みを再利用する

新しい反映の仕組みは作らない。**`badge_updated`**（5-2 の M2）を再利用する: 再開用メソッドも書き込んだ・捨てたあとに出し、そのとき開いているホームの `HomePresenter` が受けて点を決め直す（`is_inside_tree()` を確かめる。**ホームの変更は無し**）。

| 復帰したときの画面 | 反映 |
| --- | --- |
| ホーム | `badge_updated` で点を付け直す |
| ホーム以外（メール・お知らせ・ログインボーナス・タイトルなど） | メモリだけ更新する。ホームを開いたとき `reload()` が決める（通信しない） |
| 通知画面 | **一覧・サブヘッダーは更新しない**（NC-P6）。メモリだけ更新し、ホームへ戻ると点が付く。トーストの受信（5-3）と同じ扱い |

#### (v) 再開後のアクセストークンと購読の失敗（NC-P16 ⑦。承認済み〔設計 #64 のマージ。台帳 C7〕。実装済み）

問題: `ReverbClient` はアクセストークンを `start()` で 1 回受け取るだけ（`StartRealtimeUseCase` → `NotificationRealtimeApiRepository.start` → `ReverbClient.start`。タイトルの完了時）。長く背面にいたあとの復帰が再開の主な場面で、その間にトークンが切れていると、再開後のチャンネル認証（`POST /broadcasting/auth`）が非 200 になる。現状は警告ログだけで終わり、WebSocket は OPEN のまま購読されず、以後の復帰も「接続中」として無視される（再開が成功したように見えて通知が来ない）。トークンは `ApiClient` が 401 のとき refresh して更新する（`ReverbClient` の認証は `ApiClient` を通らないので refresh されない）。

採用（**両方を採る**）:

1. **再開時に最新のトークンを渡す**。`ReverbClient` は `resumed` を出してから `_do_connect()` する。`AppContext` は `resumed` の受け手で、**現在のセッションの最新のアクセストークン**（`AppContext.get_access_token_use_case().handle()`。`StartRealtimeUseCase` が使っているのと同じ公開 UseCase）を契約 `NotificationRealtimeRepository` の新しいメソッド（案: `update_access_token(token)`。`ReverbClient.set_access_token` を呼ぶ）で渡す。`resumed` は同期で出るので、接続後のチャンネル認証より前に渡せる。依存規則: `ReverbClient` は値を受け取るだけで、オートロード・UseCase を参照しない（取り出すのは app 層の `AppContext`）。トークンが保存先に無い（`session_expired` 後）ときは渡さず、`ReverbClient` も（`STOPPED` なので）再開しない。限界: トークン自体が期限切れでも、`ApiClient` の refresh は未読の確認（`list`）が 401 になったとき**非同期に**走るので、`resumed` の時点では古いままのことがある。その場合は 2 で拾う
2. **チャンネル認証が失敗したら「購読できていない」状態にする**（`SUBSCRIBE_FAILED`）。`_on_auth_completed` の失敗（通信失敗・非 200・パース失敗・`auth` が空）で立て、購読の成功（`_on_subscription_succeeded`）・切断・`stop()` で下ろす。この状態の復帰は再開する（上の表）。次の復帰のときには、先の確認（`list`）の 401 の refresh で保存先のトークンが新しくなっており、1 で最新が渡る。**WebSocket が OPEN のまま購読できない状態を、無視される「接続中」に入れない**のが目的（購読成功を待つ状態を持つ）

採らなかった案: トークンの refresh を `ReverbClient` が自分で行う（`ApiClient` の仕組みを複製する。architecture.md 11 節の例外を広げる）。認証の失敗で即座に再試行する（401 の失敗は、トークンが直らない限り同じ。自動の繰り返しは増やさない）。1 だけにする（refresh が間に合わない場合が残る）。

#### 状態遷移

```mermaid
stateDiagram-v2
    [*] --> NOT_STARTED
    NOT_STARTED --> ACTIVE: start()
    NOT_STARTED --> STOPPED: stop()
    ACTIVE --> ACTIVE: 切断 → 3 秒待って再接続（再試行 5 回まで）
    ACTIVE --> RETRY_EXHAUSTED: 再試行 5 回がすべて失敗
    ACTIVE --> TRANSPORT_REFUSED: 製品で wss 以外
    ACTIVE --> SUBSCRIBE_FAILED: チャンネル認証の失敗
    ACTIVE --> STOPPED: stop()
    SUBSCRIBE_FAILED --> ACTIVE: 画面復帰（繋ぎ直す・最新のトークン。未読の点を確認）
    SUBSCRIBE_FAILED --> ACTIVE: 切断（通常の再接続）
    SUBSCRIBE_FAILED --> STOPPED: stop()
    RETRY_EXHAUSTED --> ACTIVE: 画面復帰（回数を 0 に戻す。未読の点を確認）
    RETRY_EXHAUSTED --> ACTIVE: start()（再 login）
    RETRY_EXHAUSTED --> STOPPED: stop()
    STOPPED --> ACTIVE: start()（次の login）
    TRANSPORT_REFUSED --> ACTIVE: start()
    TRANSPORT_REFUSED --> STOPPED: stop()
    note right of ACTIVE
        接続中・待機中・購読済み・購読の応答待ち。
        ここでの画面復帰は何もしない
    end note
```

`ACTIVE` は図のための束ね（実装が分ける必要は無い）。`NOT_STARTED`・`STOPPED`・`TRANSPORT_REFUSED` での復帰は何もしない。`start()` は endpoint が null なら状態を変えない。

#### シーケンス

```mermaid
sequenceDiagram
    participant OS as アプリ（OS）
    participant R as ReverbClient
    participant A as AppContext
    participant U as EnsureNotificationBadgeUseCase
    participant S as サーバー（list）
    participant H as HomePresenter
    OS->>R: NOTIFICATION_APPLICATION_RESUMED
    alt RETRY_EXHAUSTED または SUBSCRIBE_FAILED
        R->>R: 試行回数 0（SUBSCRIBE_FAILED は WebSocket を閉じる）
        R-->>A: resumed
        A->>R: 最新のアクセストークンを渡す
        A->>U: 再開用メソッド（await しない）
        R->>R: 接続を始める（接続後にチャンネル認証。失敗なら SUBSCRIBE_FAILED）
        U->>S: list(only_unread: true)
        alt 成功
            S-->>U: unread_count
            U->>U: メモリを更新
            U-->>H: badge_updated（ホームが開いていれば点を付け直す）
        else 失敗・409
            S-->>U: エラー
            U->>U: 黙って捨てる
        end
    else それ以外の状態
        R->>R: 何もしない
    end
```

**復帰が連続したとき**: 1 回目で状態が再開可能な状態から接続中に変わるので、2 回目以降は「接続中は何もしない」で無視される（`resumed` も出ない）。再開の接続も尽きて止まれば、次の復帰でもう一度再開する（そのたびに `list` が 1 回。**復帰のたびに最大 100 件の一覧ごと返る**。C8）。未読の点の確認が通信中に再開が起きても、`is_fetching` で 1 本に抑える。

## 6. マスターデータ・アセット

- **マスターデータは使わない**（overview 7 節。種別のラベル・色はコード側の定義）
- **アセット**: 通知画面そのものは新しい絵を要しない（行の帯・「●」は図形。絵文字は使わない）。**ホームの導線・情報枠のアイコン（新規の SVG）は home-player-info 10-3 に書く**（作り方・形式・置き場は、そちらでまとめて決める）
- 文言・色は `NotificationText` に持つ（コード）。サーバーの文面（タイトル・本文）は日本語のまま表示し、翻訳しない（決定: C4）

## 7. 確認手順（S5 で動画に撮る）

### 7-1. 前提

撮影の基本は `Nexus/docs/workflow/recording.md`（Movie Maker・1080x1920・540 幅に変換・PR は人がドラッグ&ドロップ）。**鍵（`NEXUS_CLIENT_SECRET`）が動画・コンソールに映らないようにし、PR の確認欄に 1 行入れる**。**サーバーの S3（`list` の 100 件・payload・録画用シーダー）のマージが前提**。

1. サーバーを `make up`。`make seed`、`make seed-recording` を済ませる
2. **通知を入れる**: サーバーのリポジトリで `make seed-recording-one SEEDER=RecordingNotificationSeeder RECORDING_PLAYER_MY_ID=<録画する端末のプレイヤーの my_id>`（db.md 8 節。**受け手はその 1 人だけ**）。入るもの: **未読 3 件・既読 2 件（個人宛の 5 種を 1 件ずつ）・長い本文 1 件**。何度流しても同じ。撮り終えたら `make seed-recording-reset`。**既定の `make seed-recording` には入らない**（ホームの点に影響するため）
3. 100 件の確認は `RecordingNotificationManySeeder`（未読 105 件。`unread_count` は 105、一覧は 100 件）。0 件は `seed-recording-reset` の後
4. 通知は**サーバーに保存される**（クライアントに端末の既読は無い）。ケースの頭でシーダーを流し直す（既読にした状態を戻すため）
5. `--e2e-reset`（新規ユーザー）は撮影の最後にまとめる（recording.md）。`RECORDING_PLAYER_MY_ID` は端末のプレイヤーに合わせる（新規ユーザーを作ると my_id が変わる）

**撮る前の確認（R4）**: ケース B・C の件数（未読 3・2）は、**長い本文の行の既読・未読に依存する**（db.md 8 節は「未読 3・既読 2・長い本文 1」とだけ書き、長い本文の既読状態を決めていない）。**シーダーを流したあと、撮る前に `POST /notification/list` の応答（またはサーバーの DB）で、行数・未読数・長い本文の既読状態・並びを確かめ、ケース B・C の期待（`rows=`・`header=`・「●」の行）をその実測値に書き換える**。S3 の README に表が書かれたら、それと突き合わせる。

**サーバー設計が決めた状態**（db.md 8 節）: 未読 3・既読 2・長い本文 1 の計 6 件（長い本文の既読・未読は S3 の実装で確かめる。未確認）。ホームで点が出るのは、未読が 1 件以上のとき。

### 7-2. e2e ドライバーに足す引数（案）

`debug/e2e_driver.gd` の流儀に合わせ、**解釈と操作を別ファイルに分ける**（`debug/e2e_notification_plan.gd`・`debug/e2e_notification_driver.gd`）。行は、表示順の番号 `#<n>`（1 始まり）かタイトル全文で指す（行は `item` を外から読める）。

| 引数 | 動き |
| --- | --- |
| `--e2e-open-notification` | ホームの通知ボタン（鈴）を押して通知画面を開く。**ホームの未読の確認（Ensure）の通信が終わる（成功・失敗）のを待ってから押す**（ドライバーがメモリの `is_fetching` が偽になるのを見る。上限は数秒。待たないと、Ensure と画面の `list` が `player.lock` で並び、画面側が 409 になりうる〔5-2・NC-U7〕。本番の挙動の確認ではなく、録画を安定させるための待ち）。以下の通知の引数はこれが必要。`--e2e-open-mailbox`・`--e2e-open-information`・`--e2e-open-login-bonus` とは併用不可 |
| `--e2e-notification-read=<指定>[,<指定>...]` | その行をクリックして既読にし、dwell 待つ。カンマ区切りは順に繰り返す（`#<n>` かタイトル全文） |
| `--e2e-notification-read-all` | 「すべて既読」をクリックし、dwell 待つ |
| `--e2e-notification-retry` | 帯、または取得失敗の中央の「再試行」を 1 回クリックする（出ていなければ何もしない） |
| `--e2e-notification-back` | 操作が済んだあと「戻る」をクリックしてホームへ戻る（ホームの点を `E2E_RESULT` で確かめる） |
| `--e2e-notification-wait=<秒>` | 次の操作の前に待つ（Ensure の完了を待つ前提は上の行。追加で待ちたいときに使う） |
| `--e2e-notification-reenter` | 通知画面の操作が済んだあと「戻る」でホームへ戻り、dwell 後に**もう一度鈴を押して通知画面を開き直す**（ケース I の「開き直し」用。**順序: 他の操作（`--e2e-notification-read-all` など）がすべて済んだあと**に「戻る」→ dwell → 鈴を押す。`--e2e-notification-back` とは併用不可。**開き直すたびに画面の `E2E: notification rows=…` を出す**〔ドライバーの「出力済み」の印を画面を開くたびに下ろす〕ので、2 回目の画面の状態も出力で確かめられる） |
| `--e2e-notification-fake-received[=<秒>]` | ホームを開いてから指定の秒数後に、**`EventBus.notification_received` を出す**（デバッグ専用。**Reverb・`Toast` は通らない**。5-3 の「受信 → 点」だけを確かめる。本物の受信は別途、手作業のケース H で確かめる） |
| `--e2e-notification-fail=<種別>@<対象>` | 指定の対象の応答だけを偽の失敗にする。種別は 503 / 409 / 429 / network。**対象は 4 つに分ける**: **`list_home`**（ホームの未読の確認。`only_unread: true` の `list`）／**`list`**（通知画面の `list`。`only_unread` なし）／`read`／`read_all`。`list_home` と `list` は、**差し替えの口が endpoint しか渡さない**ため本文では見分けられない（下の「`list_home` と `list` の見分け方」）。**対象ごとに別々に数える**（失敗させる回数・通す回数を対象ごとの状態に持つ）ので、**ホームの確認が画面の `list` の偽の失敗を先に使い切らない**（`--e2e-fail-count` の既定 1 が、先に呼ばれる Ensure に消費される問題を避ける）。`<対象>` が無い・不明は起動直後に `E2E_RESULT: FAIL bad-notification-arg <理由>`。回数は既存の `--e2e-fail-count`（既定 1）、通す回数は `--e2e-fail-skip`（**対象の中での回数**）。`--e2e-fail-count` は login・ログインボーナス・メール・お知らせと共有なので、**通知の偽の失敗は単独で使う**。login は対象に含めない |
| （出力） | 画面が落ち着いたら `E2E: notification rows=<件数> order=<タイトルをカンマ区切り> unread_rows=<未読の行数> header=<サブヘッダーの文> read_all=enabled\|disabled banner=on\|off` を出す。ホームに戻る・ホームで終了するときの `E2E_RESULT: OK ...` の末尾に ` notif_badge=on\|off`（`NotificationBadge.visible`）を足す（`info_badge` と同じ形） |

**`list_home` と `list` の見分け方（M1。実コードを開いて選んだ）**:

実コードの事実: `ApiClient._send`（`core/data/http/api_client.gd:247`）は `debug_override.call(method, endpoint)` と **method と endpoint の 2 引数だけ**を渡す（本文は渡さない）。`E2EDriver._override_request(_method, endpoint)`（`debug/e2e_driver.gd:915`）と、`E2eMailboxPlan.take_fault`・`E2eInformationPlan.take_fault`（endpoint だけを受ける）が、この形に依存している。`api_client_test.gd:308` の偽の `debug_override` も 2 引数。

| 案 | 内容 | 判断 |
| --- | --- | --- |
| (a) `debug_override` に本文を渡す | `ApiClient`（`core/data`）の呼び出しを `call(method, endpoint, body)` に変え、既存の 2 引数の `_override_request`・mailbox・information・login の差し替え・`api_client_test.gd` を 3 引数に直す | 採らない。製品のコード（`core/data`）を、デバッグのために変える。既存の 3 機能のドライバーとテストにも波及し、退行の面が広い |
| **(b) 呼び出し側の印で見分ける（採る）** | `list` の endpoint のとき、**メモリの `is_fetching`（Ensure が通信中だけ真。5-2）が真なら `list_home`、偽なら `list`** とドライバーが判定する。ドライバーは `AppContext` の **`debug_notification_unread_repository()`**（足す。`debug_clock()`・`debug_auth_token_repository()` と同じ扱い。製品の画面は使わない）で `is_fetching` を読む | **採る**。`core/data`・既存のドライバー・既存のテストを変えない。変更は通知のドライバーと `AppContext` のデバッグ用の取得メソッド 1 つだけ。**制約**: Ensure と画面の `list` が同時に飛ぶと見分けを誤る。これは「Ensure の完了を待ってから通知画面を開く」（7-2 の `--e2e-open-notification`）ので起きない前提 |

`E2EDriver` への足し込み（8-3 にも載せる）: ① `_override_request` の先頭の並び（information → mailbox → login → bonus）に、**通知の判定を足す**（`_notification.fault_kind(endpoint)`。`/notification/` で始まる endpoint だけを見る）② **`debug_override` の登録条件（`debug/e2e_driver.gd:241` 付近の `_mailbox.has_fault() or _information.has_fault()`）に `or _notification.has_fault()` を足す**（足さないと偽の失敗が一切効かない）③ **`--e2e-fail-skip` の検査**（`debug/e2e_mailbox_plan.gd:92-98` の `fail-skip-without-mailbox-fail`。今はメールとお知らせの偽の失敗だけが例外）に、**`--e2e-notification-fail` も例外として足す**（足さないと `--e2e-fail-skip` を通知で使うと起動直後に FAIL になる）。お知らせの plan に同種の検査があれば同様に直す（S5 で確認）。

### 7-3. ケース（動画 1 本 1 ケース。期待結果は要件の体験の番号に対応）

サーバーの前提は 7-1（シーダーを流した直後）。引数は `--e2e-dwell=2` を共通で付ける。

| # | 前提・操作（引数） | 期待結果 |
| --- | --- | --- |
| A | ホームの導線と点（**配置の静止画。人が見た目を確定する**）: `RecordingNotificationSeeder` の直後に起動してホームで止まる（`--e2e-home-hold=3`） | 最上段に左から**レベル・スタミナ（左寄せ）／コイン・ダイヤ（右寄せ）**（アイコン＋数値。文字ラベルなし）。**右の列に上からログインボーナス→メール、左の列に上からお知らせ→通知**（アイコンだけ・文字なし）。**通知（鈴）の右上に赤い点**（`notif_badge=on`。未読があるため。login 直後の確認で付く）。縦の列と最上段が重ならない。**名前・ID は表示されない**（決定）。未決の縦の列の高さは home-player-info 10-1。人が静止画で決める。**PR 1 の段階（通知の接続前）は点・鈴の押下が無いので、この確認は PR 2 で行う**（NC-P8） |
| B | 一覧（体験 3）: `--e2e-open-notification` | 6 件の行（`rows=6`）。**新しい順**（`order=` をサーバー設計の期待の順と照合）。未読の行（3）に「●」。分類の帯とラベル（フレンド・ギルド）。サブヘッダー「未読 3 件」。長い本文の行は**折り返して全部出る**。「更新中…」が取得の後に消える。「すべて既読」が有効 |
| C | 1 件を既読（体験 4）: `--e2e-open-notification --e2e-notification-read=#1`（`#1` が未読であること。順は `order=` で確かめる） | その行の「●」が消え、見た目が既読になる。サブヘッダーが「未読 2 件」。**画面は遷移しない**。サーバーで `is_read = 1`（DB で確認）。**既読の行をもう一度押しても通信しない**（サーバーのアクセスログで `read` が増えない） |
| D | すべて既読と点の消灯（体験 4）: `--e2e-open-notification --e2e-notification-read-all --e2e-notification-back` | 全行が既読の見た目、サブヘッダーが「未読はありません」、「すべて既読」が無効。「戻る」でホームへ戻ると**通知の点が消えている**（`notif_badge=off`。**ホームは再取得していない**ことをアクセスログで確かめる） |
| E | 空: `seed-recording-reset` の後（通知の行が無い）に `--e2e-open-notification` | 中央に「通知はありません」。「すべて既読」が無効。サブヘッダー「未読はありません」。ホームに点が無い |
| F | 取得の失敗（**画面の `list` だけ**を失敗させる。ホームの確認は本物が通る）: `--e2e-open-notification --e2e-notification-fail=network@list --e2e-notification-retry`（別の動画で `503@list`・`409@list`） | 中央に `ErrorMessages.text` の文＋「再試行」（行・空の文は出ない。「すべて既読」は無効）。再試行で成功し、一覧が出る。503 ではメンテナンスの文、409 では「処理中です…」の文。**ホームの点は、ホームの確認（`list_home`）が成功していれば出ている**（`notif_badge=on`）。偽の失敗が `list_home` に使われないことを、サーバーのアクセスログで確かめる（`only_unread` 付きの `list` が 1 回成功） |
| G | 既読の失敗（一覧は残り、同じキーで再送）: `--e2e-open-notification --e2e-notification-fail=network@read --e2e-notification-read=#1 --e2e-notification-retry`（別の動画で `503@read_all`。`read_all` の確認は `--e2e-notification-read-all` に替える） | 行の既読が失敗して帯（文＋「再試行」）が出る。**行は未読のまま・一覧は消えない**。再試行で成功し、帯が消え、行が既読になる。**再送が同じ冪等キー**であることは単体テストで確かめる（動画では見えない）。`read_all` の失敗でも同じ形。偽の失敗は `read`（または `read_all`）だけに効くので、先に走る `list_home`・`list` を消費しない |
| H | トーストの受信と点（体験 2・NC-P1。**手作業を含む**）: 通知が 0 件のプレイヤーでホームを開き、**別のアカウントからそのプレイヤーへフレンド申請を送る**（手作業） | 画面上部にトースト（既存）。**ホームの通知アイコンに点が付く**（通信なし）。通知画面を開くと一覧に新しい 1 件が出る。**自動化できない見込み**（2 つ目のアカウントが要る）。撮れなければ PR に「未確認」と書き、`--e2e-notification-fake-received` で「受信 → 点」の部分だけ撮る |
| I | 100 件の上限（C1・決定: 最大 100 件）と、未読の件数の表示（**決定: 100 件を上限に切り捨て**。NC-P14・NC-U2）: `RecordingNotificationManySeeder` の直後に `--e2e-open-notification --e2e-notification-read-all --e2e-notification-reenter`（一覧の状態は 1 回目の `E2E:` の行、開き直した 2 回目の `E2E:` の行で確かめる） | **`rows=100`**。サブヘッダーは**「未読 100 件」**（サーバーの `unread_count` は 105 だが、上限 100 に切り捨てる。「100+」は出ない）。古い通知（101 件目以降）は出ず、注記・「もっと見る」も出ない（決定）。縦にスクロールできる。「すべて既読」で 100 件が既読の見た目・「未読はありません」になり、**見えていなかった未読 5 件も既読になる**（サーバーの DB で確認）。開き直す（`--e2e-notification-reenter`）と全部既読の 100 件 |
| J | ホームの未読の確認の失敗と再試行（5-2。黙って捨てて、次にホームを開いたとき再試行）: `--e2e-notification-fail=network@list_home --e2e-open-mailbox --e2e-mailbox-back`（メール画面を開いて戻り、ホームを 2 回目に開く。通知画面は開かない。**`list` が成功してしまうと `has_fetched` が立つので、通知画面は経由しない**） | 1 回目のホームは崩れない・エラーを出さない・点なし（`notif_badge=off`）。メール画面から戻った 2 回目のホームで、**確認がもう一度走り**（サーバーのアクセスログに `only_unread` 付きの `list` が 2 回。1 回目は偽の失敗でサーバーに届かないことに注意: 届くのは 2 回目の 1 回）、点が付く（`notif_badge=on`。未読があるため） |
| K | 縦長・サイズ: 録画・`--e2e-shot` を `1080x1920`。B・I の状態と、1 つ小さい解像度（720x1280）でも撮る | はみ出し・切れ・折返しがない。ヘッダーの 2 つのボタンが重ならない。長い本文が行の幅に収まる |

- **セッション切れは動画のケースにしない**（`E2EDriver` がトークンを壊すのは規約画面の入場で、通知画面に着く前に login が 401 になる。information と同じ）。単体テスト（偽のルーター・偽の UseCase）で確かめる
- **録画で、画面の値をコマで 1 つずつ目視する**（review-checklists S5。ラベルが幅 0 に潰れない・「●」が出る行と既読の状態が合う・帯の色とラベルが合う・日時が行の値と合う・サブヘッダーの件数が応答と合う・ホームの点が出る/消える）。`ffmpeg -ss` で A・B・D・F・I のコマを抜く
- **PR の画面の静止画**は、人が見た目を確定するワイヤーの確認用に、ホーム（A。4 つのアイコンと点）・一覧（B）・既読後（C・D）・空（E）・取得失敗（F）・既読失敗の帯（G）・100 件（I）を撮る（tool の PR と同じく、画面の静止画を PR に貼る）

### 7-4. その他の確認（動画以外）

- **単体テストで確かめる**（e2e のドライバーがヘッダー・ファイルの中身を見られないため）: ① `POST /notification/list` の呼び出しに**冪等キーが無い**（`NotificationApiHttpRepository` のテスト。偽の `ApiClient` が `options` を記録する。本文は `{}`／ホーム用は `{"only_unread": true}`）② `read`・`read_all` に**冪等キーが付く**・本文は `{"trx_notification_id": n}`／`{}` ③ 再試行で**同じキー**（`can_reuse`）④ 1 回の操作の成功でキーを捨てる（次の操作は新しいキー）⑤ `_busy` の間は行の押下を捨てる（通信が 1 本）⑥ 既読の行は通信しない
- `make check-quiet`（依存方向 → lint → format → テスト → 複製の起動）。`make check-release-quiet`
- 実機の確認（**未確認のまま PR に書く**）: スクロールとタップの見分け（行）、Android の戻る操作、実機の安全領域、60fps（最大 100 件の一覧。全行を作る方式。NC-P11）、トースト受信のとき点が付くこと（Reverb の実機。Q3・Q5・Q10）、アイコンだけのボタンの読み上げ（home-player-info 10-2）

## 8. テスト・実装の段取り・ドキュメント

### 8-1. 追加・変更するテスト（GdUnit4。観点。`make check-quiet` を通す）

| 対象 | 観点 |
| --- | --- |
| `NotificationItem.from_dict`・`NotificationListResponse` | 4-4 の表の全行（null・欠落・型違い・未知の `type`・重複 ID・非辞書の要素・`is_read` の 0/1・`unread_count` が無い／負）。`payload` が `[]`・`{}`・無しのどれでも落ちない |
| `NotificationText` | 分類のラベルと色（14 個の値と未知・空）、日時の切り出し（空・短い・不正）、「未読 N 件」「未読はありません」、**未読の件数の切り捨て（99・100・105 → 「未読 99 件」「未読 100 件」「未読 100 件」。「100+」にならない）** |
| 各 UseCase | 一覧が成功したらメモリの未読数と `has_fetched` が更新される・失敗では触らない・`unread_count` が分からない（-1）ときメモリを更新しない・`Ensure` は `has_fetched` が真なら通信しない／偽なら `only_unread: true` で 1 回・失敗で印を立てない・`MarkReceived` は 0／-1 → 1、1 以上はそのまま・`read` が冪等キーを渡す |
| `NotificationApiHttpRepository` | 7-4 ①②（キー・本文）。応答の型への変換。偽の `ApiClient` で |
| `NotificationPresenter` | 1-4 の全状態（取得中・一覧・未読 0・空・取得失敗・既読成功・すべて既読成功・既読失敗の帯・セッション切れ）、`_busy` の間の押下を捨てる、既読の行で通信しない、「すべて既読」の有効・無効の条件、連打で `goto_home()` が 1 回、再試行で同じキー、帯の間に別の操作をすると新しいキー、ルーターなしで落ちない |
| `NotificationListView`・`NotificationOperation` | 行の入れ替え・行の押下の伝播・`#n` とタイトルでの行の指定・既読の見た目、再送のキー（再利用できる失敗なら同じ・できなければ新しい）・`clear` |
| `NotificationRow` | 未読・既読の見た目、`mark_read()`、タイトル・本文の空、長い本文の折り返し |
| ホームの presenter | 4 つのボタンと `_is_leaving` の共有・通知の押下で `goto_notification()`・点の出し入れ・`Ensure` の呼び出しと応答後の更新（画面が消えていれば触らない）・`EventBus.notification_received` で点を付け直す・`_exit_tree` で切断・`setup` の既存の呼び方がそのまま動く。**その他の変更（アイコンのボタン・パス・大きさ）は home-player-info 10-6** |
| `ReverbClient` の再開（5-5。実装済み。クライアント #66） | WebSocket 層を差し替えて（8-2）: 再試行 5 回が尽きて止まったあとの復帰で再接続を始める・**試行回数が 0 に戻る**（再び 5 回まで試す）・**再開でまた尽きて止まり、次の復帰でまた再開する**・接続中と再接続の待機中の復帰は無視（接続を二重に始めない）・`stop()` 後・`start()` 前の復帰は無視・**`STOPPED` から `start()` で再び再開できる**・wss 以外の拒否のあとの復帰は無視・endpoint が null の `start()` は状態を変えない・復帰が連続しても 1 回だけ・再開で `resumed` が 1 回出る（無視する状態では出ない）・**チャンネル認証の失敗で `SUBSCRIBE_FAILED` になり、次の復帰で WebSocket を閉じて繋ぎ直す**（購読成功・切断・`stop()` で下りる）・再開で渡された最新のトークンが認証に使われる。`EnsureNotificationBadgeUseCase` の再開用メソッド: `has_fetched` が真でも `only_unread: true` で 1 回だけ通信・通信中は通信しない・応答でメモリと `badge_updated`・**失敗（409 を含む）は黙って捨てる**（`badge_updated` を出さない）・世代違いは捨てる（**再開中に `stop()`・`clear()` が呼ばれても `resumed` 後の `list` の応答が捨てられる**）・**画面で既読にした直後に再開の古い応答が着いたとき、メモリが応答の値になる（許容した挙動を固定）**・`handle()` の既存の振る舞い（has_fetched が真なら通信しない）が変わらない・`AppContext` が `resumed` で最新のトークンを渡し、再開用メソッドを呼ぶ |
| `EventBus`・`Toast` | `Toast._on_notification_created` が `notification_received` を出す・ギルド全員宛では出さない・`AppContext` の購読が `MarkNotificationReceivedUseCase` を呼ぶ・`_on_session_expired` でメモリが空になる |
| e2e の偽の失敗（`E2eNotificationPlan`・ドライバー） | **対象が `list_home`・`list`・`read`・`read_all` の 4 つに分かれ、対象ごとに別々に数える**（`list_home` を 1 回失敗させても `list` の回数が減らない）。`list` の endpoint を `is_fetching` で `list_home`／`list` に振り分ける（偽のメモリの状態で）。`--e2e-fail-skip` が通知の偽の失敗と併用でき、`fail-skip-without-mailbox-fail` にならない |
| e2e の引数の解釈 | `E2eNotificationPlan` の引数の解釈（不正な値で `FAIL bad-notification-arg`）を単体テストする（information の plan と同じ） |

### 8-2. 実装の段取り（S5。NC-P8 の既定案: 2 つの PR）

**Reverb の再開（5-5）は別の PR（台帳 R9。実装済み）**。順序: ① （実装済み。クライアント #65）**`ReverbClient` の WebSocket 層を差し替え可能にする PR（挙動を変えない。既存の単体テストがそのまま通ること）**。案: WebSocket の生成（`WebSocketPeer.new()`）を Callable（既定は本物）の注入に切り出し、`connect_to_url`・`poll`・`get_ready_state`・`get_available_packet_count`・`get_packet`・`send_text`・`close` を持つ偽を渡せるようにする。② （実装済み。クライアント #66）再開の実装とテスト（5-5。C7・C8 の人の承認後）。e2e への波及: `--e2e-notification-fake-received` は Reverb を通らない（7-2）ので**影響しない**。再開の e2e は足さず、実機の確認（`DEVICE_CHECKS.md` C8・N2）で見る。

**PR 1（ホームの再配置とアイコン化）**
1. アイコンの SVG を足す（home-player-info 10-3。`make icons`・`make check-icons`）
2. `ItemIcon.setup_key`、`home.tscn` の再構成、`home_presenter.gd`・`home_text.gd` の変更（`NotificationButton` は置くが押下は未接続）
3. ホームの既存テスト（`home_presenter_test.gd`・`home_nav_layout_test.gd`）と e2e ドライバー 3 つのパスの書き換え（home-player-info 10-6）
4. 静止画（配置・最上段の最大桁・720x1280）→ 人が見た目と未決の高さ・大きさを確定。**PR 1 の確認は静止画だけ**（通知の点・鈴の押下・ケース A の動画は PR 2 でしか撮れない。7-3 のケース A は PR 2 で撮る）

**PR 2（通知）**
5. `EventBus` のシグナル・`Toast` の 1 行・`notification` の domain/data（テスト付き）
6. 通知画面（presenter・row・text）と `SceneRouter`・`AppContext`
7. ホームの `NotificationButton` の接続・点・`Ensure`・購読（home-player-info 10-4）
8. e2e ドライバーの引数（7-2）→ 録画・静止画 → PR

### 8-3. 変更するドキュメント（実装 S5 で行う。ここでは一覧だけ）

| ファイル | 直す内容 |
| --- | --- |
| `docs/design/home-player-info/client_design.md` | 10 節（この PR で追記済み）の実装（PR 1）が済んだら、1-2・1-3・K2・8-3 のケース 1 の記述を現状に合わせ、変更履歴に 1 行 |
| `docs/design/mailbox/client_design.md`・`docs/design/information/client_design.md` | 2 節のホームの導線の記述（文字のボタン・`NavRow` のパス・並び）に、左右の縦の列への注記（この PR で追記済み）。実装後に実際のパスで確かめる |
| `.claude/architecture.md` | 1 節の階層図に `contexts/notification/`。**3 節（163 行目付近。ApiClient のシグナルを AppContext が `EventBus` に中継する説明）に、`Toast`（presentation）が直接 `EventBus.notification_received` を出す例外を 1 行足す**（出し手は AppContext だけ、という読み方を直す） |
| `debug/e2e_driver.gd` | `debug_override` の登録条件（241 行付近の `_mailbox.has_fault() or _information.has_fault()`）に `_notification.has_fault()`、`_override_request` に通知の判定（7-2） |
| `debug/e2e_mailbox_plan.gd` | `--e2e-fail-skip` の検査（92〜98 行目の `fail-skip-without-mailbox-fail`）に、通知の偽の失敗（`e2e-notification-fail`）も例外として足す。お知らせの plan に同種の検査があれば同様 |
| `core/domain/event_bus.gd` | 冒頭コメント（出し手は AppContext だけ）と `@warning_ignore("unused_signal")`（3-1） |
| `docs/design/login-bonus-calendar/client_design.md` | 0 節 f・2 節の表の `NavRow`・値のノードのパスの記述に、再配置への注記（この PR で追記済み）。実装後に現状に合わせる |
| アイコン生成まわり（home-player-info 10-5） | `tools/icons/generate_icons.py`（`STAMP_KEY` 前提の一般化・`UI_SPECS`・冒頭コメント）、生成物 `item_icon_table.gd`、`check_icons.py`、`test_check_icons.py`、`item_icon_table_test.gd`、`docs/ASSETS.md` |
| `.claude/implementation-history.md` | この機能の実装を追記 |
| `docs/ASSETS.md` | ホームのアイコン（`ui/` の新しいキー）の一覧と、`make icons` の対象が増えたこと（home-player-info 10-3） |
| `tools/prepare_release_project.py` | 変更不要の見込み（新規ファイルは `contexts/`・`core/` の下で分類済み。`debug/` の追加は `EXCLUDE` 済み）。S5 で `make check-release` を通して確かめる |

## 9. 未解決点と仮置き

### 9-0. サーバー設計（S2）との対応と、残る依頼

| 項目 | 状況 |
| --- | --- |
| `list` の 100 件・新しい順・`unread_count` は全体 | api.md 4.2 節で確定。**S3 の実装は並行して進行中**。S3 がマージされたら、`list` の上限・`payload` の `{}`・冪等キーの扱いをサーバーのテストと突き合わせる |
| `read`・`read_all` の冪等キー | api.md 5 節・11 節 #2 で確定（付ける）。`list` は付けない |
| `has_more` | 足さない（api.md 11 節 #4。人の決定）。100 件を超える古い通知の見せ方は、クライアントの設計（NC-P14。**人が既定案を採用 2026-12-06**: 切り捨てるだけ） |
| login に未読数 | 載せない（api.md 10 節 (a)。人の決定）。この設計の 5 節は、それを前提に「login のあと 1 回の `list`」で補う |
| 録画用シーダー | db.md 8 節で確定（`RecordingNotificationSeeder`・`RecordingNotificationManySeeder`）。**S3 の実装が済むまで 7 節の件数・並びは仮**（S3 への依頼: 受け手の指定・各行の既読/未読と並びを README に表で書く） |
| 未知の種別で `list` が 500 | 直さない（api.md 11 節 #3。人の決定）。クライアントは未知の種別を落とさず「通知」で出す（保険） |

### 9-1. 人が既定案を採用したもの（決定。2026-12-06「他は全て既定案で OK」）

| # | 内容 | 既定案・出どころ |
| --- | --- | --- |
| NC-P1 | **ホームの通知の点を、いつ・どう出すか**。login 時点では分からない（サーバーは login に載せない決定）ので、設計で決めた | **決定（人が既定案を採用）**: ホームを最初に開いたとき 1 回だけ `list`（`only_unread: true`）を呼び、以後は画面の応答とトーストの受信で更新する（5 節）。理由は 5-2。代替 (a) 通信しない／(b) 開くたびに取る／(c) 一定時間で取る（5-2 の表）は採らない |
| NC-P2 | ホームの導線・最上段の配置（**決定**: 最上段は左から レベル・スタミナ／コイン・ダイヤ、左右の縦の列、バッジはアイコンの右上、アイコンのみ。**決定**: 名前・ID は表示しない、通知は左の列の 2 番目。縦の列の高さ・アイコンの大きさ・レベルの表記は**人が既定案を採用（決定）**。**回復タイマーは、人の追加の指示（2026-12-06）でデフォルト非表示・スタミナのタップでポップアップに置き換わった**（ダイヤ 6 桁・コイン 9 桁も同じ指示。home-player-info 10-2a・10-1）。実寸は S5 の実測・静止画で直す）は home-player-info 10 節。決定と仮置きの区別はそちらの 10-0 | 10-1・10-2 |
| NC-P8 | 実装を **2 つの PR に分ける**（1: ホームの再配置とアイコン化〔鈴は置くが押下は未接続〕、2: 通知）。レイアウトの作り直しが大きいため（N6） | **決定（人が既定案を採用）**。代替の 1 つの PR は採らない。2 節 |

### 9-2. この設計で新しく出た仮置き（人の回答が無いものと、人が既定案を採用したもの）

| # | 内容 | 既定案・理由 |
| --- | --- | --- |
| NC-P3 | 画面を開くたび `list` を取り、取得が済むまで「読み込み中…」。前回の一覧を持ち越さない | overview N4 の既定案。持ち越すと、古い一覧が一瞬見え、既読の食い違いを扱う状態が増える |
| NC-P4 | 既読の行を押しても通信しない。通信中（`_busy`）の押下は捨てる | 既読へは何も変わらない（冪等でも無駄な通信）。連打・同時の押下で 2 本目を送らない（サーバーは `player.lock` で直列、待ち 5 秒で 409） |
| NC-P5 | **決定（人が既定案を採用）**: 「すべて既読」に確認ダイアログを出さない | 取り消せないが、既読にするだけで失うものが無い。メールの一括受け取りと違い、報酬の付与が無い |
| NC-P6 | **決定（人が既定案を採用。NC-U4 と同じ）**: 画面を開いている間、トースト・バックグラウンド復帰で一覧を更新しない。更新ボタンも置かない | overview N3 の既定案。取り直すにはホームへ戻って開き直す。足りなければ NC-U4 |
| NC-P7 | **決定（人が既定案を採用）**: 一覧に絵文字を使わず、分類のラベルと左の帯の色で種別を見せる。`toast.gd` の絵文字の表は共通化しない | フォントの絵文字が端末で出るかが未確認（mailbox 0 節 j）。表を共通化すると、未確認のまま絵文字を一覧に広げることになる。実機で絵文字が出ると確かめられたら、人に出す |
| NC-P9 | 既読の見た目は**応答を待ってから**変える | 4-3。失敗時の巻き戻しの処理を持たない |
| NC-P10 | 既読の行に既読日時（`read_at`）を出さない。`payload` も読まない | 要件・決定（C3）は payload を使わないこと。`read_at` は要件に表示の指定が無い |
| NC-P11 | 最大 100 件を全行作る（遅延生成にしない） | information の件数（最大 40 件）より多いので、実機で重ければ遅延生成を検討（未確認） |
| NC-P12 | 日時は `created_at`（UTC）を切り出して「MM/DD HH:mm」（時差の変換なし） | mailbox・information と同じ。NC-U3 |
| NC-P13 | ホームの未読の確認は `only_unread: true`（画面は `{}`） | 5-2。サーバーは両方を受ける（api.md 4.1 節）。未読が 100 件を超えても `unread_count` は全体の数 |
| NC-P14 | 100 件を超える古い通知は、**切り捨てるだけ**（注記・件数・「もっと見る」を出さない） | **決定（人が既定案を採用。2026-12-06）**。最大 100 件は C1 の決定、見せ方は既定案の採用。サーバーが `has_more` を返さない（人の決定）ので最小の実装。ページング等が要るなら別途（台帳 N7） |
| NC-P16 | **Reverb の再開（5-5）。承認済み・実装済み（クライアント #65・#66）**。**台帳 C7・C8（承認済み。人。2026-12-08 の会話）**: (a) 再開で試行回数を 0 に戻し再び 5 回。(b) 接続中・待機中の復帰は無視。(c) ログイン前・`stop()` 後は再開しない。C8: 未読の点の確認は既存の `list`（`only_unread: true`）の `unread_count`（サーバー変更は不要。承認済み）。**クライアント設計で足した 7 点（台帳に元は無い。設計 #64 のマージによる承認で、個別の議論はしていない。台帳 C7）**: ① 止まった理由の別の状態を持つ（`RETRY_EXHAUSTED`・`SUBSCRIBE_FAILED` だけ再開する）。② `TRANSPORT_REFUSED` でも再開しない。③ 確認は再開の開始時に 1 回（接続・購読の成功を待たない。購読成立までの短い窓の通知の取りこぼしは許容）。④ 確認が失敗しても自動で繰り返さない。⑤ 再開用メソッドは `has_fetched` に関わらず書き込み、`has_fetched` を立てる。⑥ (ii) の既定案: `EnsureNotificationBadgeUseCase` の別メソッド（`handle()` は不変）。⑦ 再開時に最新のアクセストークンを渡し、チャンネル認証の失敗を「購読できていない」（`SUBSCRIBE_FAILED`）として次の復帰で再開できるようにする（5-5 (v)）。**決定（人。2026-12-07）**: 復帰の検知は `ReverbClient` 自身 | 状態を分けないと (a) と (c) が区別できない（`_reconnect_attempts` が印を兼ねているため）。UseCase を分けると世代・`is_fetching`・受信の印・`badge_updated` が二重になる。⑦ は、再開の主な場面（長い背面のあと）でトークンが切れており、認証の失敗で OPEN のまま購読されない状態が「接続中」として無視されるのを防ぐ |

### 9-3. 未解決点だったもの（人が既定案を採用して決定。2026-12-06）と、S5 の実測が要るもの

| # | 内容 | 扱い |
| --- | --- | --- |
| NC-U1 | ホームの配置の未決部分（縦の列の高さ、アイコンの大きさ、回復タイマーの表示、レベルの表記） | **決定（人が既定案を採用）**: 縦の列は最上段の直下から上寄せ、アイコンは最上段 48・導線 144×144、レベルは「Lv.N」。**最上段の数値の文字は、スタミナ 3 桁 / 3 桁・桁あふれの「+」（決定。2026-12-06）で全部が最大のとき溢れるため、36 → 32・要素の間隔 16 → 12 に見直した**（home-player-info 10-1。仮置き。実測は S5）。**回復タイマーは、のちの人の指示（2026-12-06）で「mm:ss を値の下に常時表示」から「デフォルト非表示・スタミナのタップでポップアップ」に置き換わった**（home-player-info 10-2a。ポップアップの部品・内容・閉じ方は仮置き）。名前・ID は表示しない（決定）。**実寸・幅の収まりは S5 の実測と静止画で確かめる**（home-player-info 10-1・10-2・10-7）。配置の決定部分は 10-0 |
| NC-U2 | 未読が一覧の 100 件を超えるときの「未読 N 件」の表示 | **決定（人の回答 2026-12-06）: 100 件が上限なので切り捨て**。画面は `min(unread_count, 100)`（例: サーバーが 105 → 「未読 100 件」）。「100+」は出さない（人の指示に無い）。表記・理由は 1-3 |
| NC-U8 | 100 件を超える古い通知の見せ方 | **決定（人が既定案を採用）**: 切り捨てるだけ・注記なし・「もっと見る」なし（NC-P14） |
| NC-U3 | 日時が UTC のままで、日本時間と 9 時間ずれて見える | **決定（人が既定案を採用）**: mailbox・information と同じ扱い（時差を変換しない）。端末のタイムゾーンへの変換は別の変更（3 つの画面をまとめて） |
| NC-U4 | 通知画面に更新の操作が無い | **決定（人が既定案を採用）**: 置かない（必要になったらヘッダーに更新ボタンを足す。`list` の再取得だけ） |
| NC-U5 | 冪等キーの再送で、保存済みの古い `unread_count` が返ることがある | **決定（人が既定案を採用）**: 許容（次に画面を開くとき整う）。api.md 5 節 |
| NC-U6 | `only_unread: true` のホームの確認は、サーバーが `unread_count`（全体の数）を返す前提 | api.md 4.2 節に明記（絞り込みに関わらず全体）。**S3 のテストで確かめる**（実測・確認の項目として残る） |
| NC-U7 | ホームの確認の応答が遅く、通知ボタンを先に押したとき、通知画面の `list` が `player.lock` で待たされる（最大 5 秒。取れなければ 409） | **決定（人が既定案を採用）**: そのままにする（409 のときは中央の失敗表示と再試行）。気になれば、通知画面の取得でも 409 を 1 回だけ自動で再試行する案は、実装で問題が見えたときに別途 |

### 9-4. 確かめたこと・確かめられなかったこと

確かめたこと（コード・文書を読んだ）: 0 節のとおり。ホームのパス・テスト・e2e ドライバーの依存（0 節 l と home-player-info 10-6）。

確かめられなかったこと:

- 依存チェック（`make check-deps`）の実行。`Toast` からの `EventBus.emit`、`player` → `notification` の参照は規則に当てた見込み
- ホームでセッション切れが起きたときの既存の挙動（5-2。ホームの確認が 401 → refresh 失敗のとき）
- `AppContext` と `HomePresenter` の `EventBus` 購読の順序（実機）。テストで順序に依存しない作りを確かめる
- トースト受信 → 点の実機での動作（Reverb。Q3・Q5・Q10）、アイコンだけのボタンの読み上げ、Android の戻る、実機の安全領域、スクロールとタップの見分け、100 件の描画の重さ
- S3（サーバー実装）の最終形。`payload` の形・100 件の上限・シーダーの内容は、S3 のマージ後に突き合わせる
- フォントの絵文字の描画（NC-P7）

## 変更履歴

- 2026-12-06: 実装（Client #38）に合わせて訂正。契約を `notification_repository.gd`（`NotificationRepository`）に改名（依存チェックが `*_api_repository.gd` を data 層にしか置けないため。mailbox の命名に合わせた）、`NotificationRow` のルートを `PanelContainer` ＋ `PressButton` に、冪等キーの持ち方を `_pending` 1 つに、`unread_count` が -1 のときの扱いを 4-4 に補足。
- 2026-12-07: **design-change（Reverb の再接続を画面復帰で再開する。要件 Q5・F13・Q11、台帳 C7・C8・R9。出どころ: クライアント評価 2026-12-07 の④推奨 1・上位項目 2 に対する人の回答。Nexus #111 でマージ済み）の下流**。5-5 を新設（「再接続しない」の印を分ける別の状態・復帰の検知・未読の点の確認〔`EnsureNotificationBadgeUseCase` の別メソッド〕・反映先・状態遷移・シーケンス）。4-2（一覧の再取得）・5-2（取得の契機）・5-3（接続に失敗し続けると受信できない）の言い回しを直し、3-4・8-1（テスト方針）・8-2（WebSocket 層の差し替えを先に出す別 PR）・9-2（NC-P16）を足した。細部と API は台帳 C7・C8 の人の承認待ちの仮置き。コード・テストは実装 PR。
- 2026-12-08: **Reverb の再開（5-5）の承認と実装を反映（台帳 R9 の (0)）**。台帳 C7（(a)(b)(c)）・C8 を「承認済み（人。2026-12-08 の会話）」に、NC-P16 の ①〜⑦ を「承認済み（設計 #64 のマージによる。個別の議論はしていない。台帳 C7）」に直し、「承認待ち」「承認前に実装しない」「実装 PR で書く」「人の判断を求める」を外した。WebSocket 層の差し替え（#65）と再開（#66）は実装済みと書き、8-1 のテスト表の再開の行から「実装 PR で書く」を外した。設計の内容は変えていない。
