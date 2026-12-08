# お知らせ（information）クライアント設計

> 注（client-architecture S6）: `LoginBonusRepository` は `LoginBonusStateRepository` に改名した。型・名前は [client-architecture](../client-architecture/client_design.md) 4 節で変わった。以下の記述は設計当時の名前のまま残す（履歴）。

> 注（client-architecture S5c）: `InformationItem` は `SysInformation` に改名して `core/domain/models/` に移った（`from_dict`・`parse_list` の規則は同じ）。login の `information_list` は `LoginResponse` が `Array[SysInformation]` に変換し、`ApplyLoginInformationUseCase.handle(items: Array[SysInformation])` が受ける。**辞書を渡す理由（IN-P10）は、受け渡しの型を core に置いたことで無くなった**。型・名前は [client-architecture](../client-architecture/client_design.md) 2-2 で変わった。以下の記述は設計当時の名前・型のまま残す（履歴）。

- 要件（正。ここには複製せず記号で指す）: `Nexus/docs/requirements/information.md`（F = 機能要件、Q = 確認事項）
- 全体設計（入力。マージ済み）: `Nexus/docs/design/information/overview.md`（N1〜N13 = 設計で出た仮置き。5 節が画面への取り込み、9 節が S4 のやること）
- サーバー設計（入力。**マージ済み**）: `NexusMobileGameServer-Laravel/docs/design/information/{db,api,sequence}.md`。**API の項目名・型・null・エラー・並び・件数の正はサーバーの api.md（3・4 節）、シーダーは db.md 10 節**。ここには、クライアントが何を読み、どう扱うかだけを書く。下書きの仮の値は、この版で確定値に直した（9-0 に対応表）
- 前提にするクライアント設計: [mailbox](../mailbox/client_design.md)（画面・状態・確認手順の流儀。この文書はそれに揃える）、[home-player-info](../home-player-info/client_design.md)（ホームの導線）、[title-to-home](../title-to-home/client_design.md)（login・エラー）
- 規約: `.claude/architecture.md`（3 層・依存ルール）、`.claude/coding-standards.md`、`.claude/api.md`

> 状態: 設計（S4）。**サーバー設計（S2）の確定値に合わせて直した版**。人の確認待ち。**この文書はコードも他の設計 md も変えない**（ホーム・login・agreement への変更は 2・3 節に「何をどう変えるか」だけを書き、実際の変更は実装 PR〔S5〕と同時に行う）。実コード（`contexts`・`core`・`app`・`debug`・`tests`）とサーバー設計を読んで書いた。**画面の見た目は、人が静止画（ワイヤー）で確定する前提**（`Nexus/docs/workflow/recording.md`）なので、1 節に配置・要素・文言・状態ごとの見た目を具体的に書いた。数値（サイズ・色・余白）は**すべて仮置き（人の確認待ち）**。実行して確かめていないことは「未確認」と書く。

## 0. 現状の確認結果（設計の前提。コードを読んで確かめた）

| # | 確認したこと | 場所 |
| --- | --- | --- |
| a | お知らせの画面・コンテキストは無い。`SceneRouter` に遷移も無い。**ホームの「お知らせ」ボタン（`NoticeButton`）と未読バッジの枠（`NoticeBadge`）は在るが、`pressed` は未接続**（`_mail_button` と `_login_bonus_button` だけ接続）。メールの接続は済んでいる（`_on_mail_pressed`。`_is_leaving` をログインボーナスと共有） | `contexts/player/presentation/home/home_presenter.gd`、`app/scene_router.gd` |
| b | ホームの導線は `NavRow`（`HBoxContainer`）に `MailButton`・`NoticeButton`・`LoginBonusButton` の **3 つが等幅**（高さ 160・文字 48〔ログインボーナスだけ 44・2 行〕・間隔 32）。バッジは各ボタンの子の `PanelContainer`（48x48・ボタンの右上に固定・`mouse_filter = IGNORE`）で、**今は輪郭だけの白い円**（塗りなし。数字なし）。ホームは `_ready` で所持データから**作り直す**（開くたびに通信しない） | `contexts/player/presentation/home/home.tscn`（`StyleBoxFlat_badge`）、`home_presenter.gd` |
| c | バッジがボタンの文字に重ならない検査が既にある（1080x1920 と 720x1280。メール・お知らせ）。ホームのボタンの接続・連打のテストもある | `tests/unit/contexts/player/presentation/home_nav_layout_test.gd`、`home_presenter_test.gd`（`test_nav_buttons_and_badges`・`test_login_bonus_button_goes_to_from_home_once` ほか） |
| d | login の流れ: `TitlePresenter` → `LoginUseCase.handle(key)` → `LoginRepository.fetch_login`（`LoginApiRepository`）→ `LoginResponse.from_dict(...).to_domain()` → `LoginDataResult`。UseCase が `ApplyLoginDataUseCase`（player の公開 UseCase。**辞書のまま渡す**）で所持データを反映し、ログインボーナスを `LocalLoginBonusRepository`（メモリ）に置く。`LoginResponse` は `JsonReader` で null・欠落を空にする（D3）。応答に無いキーは読まない（`login_bonus_list` の後ろにキーを足す作りで、**新しいキーを足しても既存の読み方は壊れない**） | `contexts/login/domain/use_cases/login_use_case.gd`、`contexts/login/data/api/login_response.gd`、`contexts/login/domain/entities/login_data_result.gd`、`contexts/login/data/repositories/login_api_repository.gd` |
| e | セッション切れ（`EventBus.session_expired`）で、`AppContext._on_session_expired` がトークン・所持データ・ログインボーナスを空にする。**端末のファイルに書く状態（device_id）は消さない**前例（`LocalAuthTokenRepository` は device_id を残す） | `app/app_context.gd`、`contexts/auth/data/repositories/local_auth_token_repository.gd` |
| f | **ローカル保存の手本** `LocalAuthTokenRepository`: `_init(storage_dir = "user://")` でディレクトリを作り**起動時に読み込む**。書き込みは `.tmp` に書いて `rename_absolute` で確定（`_write_atomically`）。**失敗してもメモリには保持**して `push_warning`。読み込みはファイルが無い・JSON が辞書でないときは空のまま。テストは `storage_dir` を差し替えて実機の `user://` を汚さない。`FileAccess` を使うので data 層（domain は D2 で使えない） | 同上 |
| g | 規約の本文の取得: `AgreementDocumentHttpRepository.fetch_document(url)` が `resolve_url(url, ApiConfig.api_origin())`（`http://`・`https://` はそのまま、`/` 始まりは origin に付ける、`//` 始まり・空は空文字＝LOCAL の失敗）→ `ApiClient.download`（認証・`X-Master-*` なし。通信断は NETWORK、HTTP 200 以外は SERVER_ERROR）→ UTF-8 → 空白だけなら PARSE の失敗。`FetchAgreementDocumentUseCase` が薄く包む。**`resolve_url` は data の static** | `contexts/agreement/data/repositories/agreement_document_http_repository.gd`、`contexts/agreement/domain/use_cases/fetch_agreement_document_use_case.gd` |
| h | 規約の描画: `HtmlToBbcode.to_bbcode(html)`（状態なしの純関数。許可タグ以外は捨てる・`[` `]` はエスケープ・`a` は http/https の href だけ `[url]`）。閲覧画面は `RichTextLabel`（`bbcode_enabled`）に出し、**取得できたが BBCode が空なら失敗扱い**（`CONTENT_UNREADABLE_MESSAGE`）、本文のリンクは `meta_clicked` で **http / https だけ** `OS.shell_open`（テストでは Callable を差し替え）。失敗は `ErrorView.show_error`（文＋再試行）。`HtmlToBbcode` は **`contexts/agreement/presentation/terms_viewer/`（presentation）にある** | `contexts/agreement/presentation/terms_viewer/{html_to_bbcode,terms_viewer_presenter}.gd` |
| i | **コンテキストをまたぐ依存の規則**（`make check-deps`）: 他コンテキストを参照できるのは相手の `domain/use_cases/` だけ（X1。presentation は P2、data は Da1）。`core/` は誰でも使える。**3-3 で実際に検査した** | `tools/check_dependencies.py`、`.claude/architecture.md` 2 節 |
| j | `ApiClient.request(method, endpoint, body, options)`・`options.idempotency_key`・`ApiResult.to_app_error()`・`AppError.Kind`。list 系は冪等キーを付けない前例（`POST /mailbox/list`）。`ErrorMessages.text(error)`・`ErrorView.show_error(label, retry_button, error)`（再試行ボタンを出し、429 は待ち）。`SESSION_EXPIRED` は「文を見せて 2 秒後にタイトルへ」（mailbox・agreement） | `core/data/http/api_client.gd`、`core/presentation/error_{messages,view}.gd`、mailbox の設計 0 節 c〜e |
| k | メール画面の作り（見た目の流儀）: 背景動画＋月、`Margin`（左右 48・上下 48＋安全領域）、`Header`（暗い紺・角丸・縁 `Color(0.45, 0.6, 0.85, 0.7)`・高さ 96）、横スクロールのカテゴリタブ（トグルボタン・高さ 84）、一覧は `ScrollContainer`＋行の並び、状態は `StatusBox`・`EmptyBox`、重ねる部品は同じシーンの `Overlay`（`SceneRouter` が引数を渡せないため）。パネルの色は `MailboxText.PANEL_BG`＝`Color(0.07, 0.11, 0.2, 0.92)`、`PANEL_BORDER`＝`Color(0.45, 0.6, 0.85, 0.7)` | `contexts/mailbox/presentation/mailbox/mailbox.tscn`・`mailbox_text.gd` |
| l | `SceneRouter` は引数を渡せない（`change_scene_to_file`）。e2e ドライバーは画面を `scene_file_path` で見分け、ボタンを座標でクリックする。メールの引数は `debug/e2e_mailbox_plan.gd`（解釈）と `debug/e2e_mailbox_driver.gd`（操作）に分けてある。偽の失敗は `_override_request(method, endpoint)` で数える。**`ApiClient.download()` は `_send` を通らず、偽の失敗の対象にならない**（本文の取得失敗は偽の失敗では作れない） | `app/scene_router.gd`、`debug/e2e_driver.gd`、`core/data/http/api_client.gd` |
| m | 規約・mailbox と同じく、サーバーの API は `X-Master-Hash` が古いと 200 の応答に更新要求ヘッダーを付け、`ApiClient` が裏で更新する共通の仕組みがある。お知らせ専用の処理は要らない | mailbox の設計 4-2、`core/data/http/api_client.gd` |

## 1. 画面・シーン構成と遷移

### 1-1. 画面と遷移

```
ホーム ─(お知らせ ボタン)→ [お知らせ画面（一覧）] ─(戻る)→ ホーム
                              └ 本文（同じシーンの上に重ねる全面の部品）─(戻る)→ 一覧
```

| 項目 | 決めたこと | 理由・却下した案 |
| --- | --- | --- |
| 画面の数 | **お知らせ画面 1 シーン**（`information.tscn`）。本文は**同じシーンの上に重ねる部品**（別シーンにしない） | `SceneRouter` は引数を渡せない（0 節 l）ので「どのお知らせか」を遷移で渡せない。重ねる方式なら一覧の状態（タブ・スクロール位置）が戻っても保たれる（mailbox 1-1 と同じ判断）。却下: 本文を別シーンにする |
| 入口 | ホームの「お知らせ」ボタン（2 節）。`SceneRouter.goto_information()` を足す | 人の決定（ホームのボタンはお知らせの一覧に遷移） |
| 戻り先 | 一覧の「戻る」→ `SceneRouter.goto_home()`。本文の「戻る」→ 一覧。ホームは `_ready` で作り直す（0 節 b）ので、既読の結果（バッジ）は戻ったとき見える | |
| 画面を開くたび | 端末のメモリにある login の一覧を**すぐ出し**、同時に `POST /information/list` で取り直す（4-2）。ホームを開くだけでは通信しない | 人の決定（一覧画面は login の一覧を使い、ボタンを押したとき再取得。仮置き） |
| 本文を開くたび | `url` から取得する（キャッシュしない。4-3）。開く操作の前に通信は無い | 要件 F3 |
| Android の戻る操作 | 本文が開いていれば本文を閉じ、無ければ「戻る」と同じ（仮置き。実機は未確認） | mailbox 1-1 と同じ |
| セッション切れ | `SESSION_EXPIRED`（再取得で 401 の refresh 失敗）は、文を見せて 2 秒後にタイトルへ（mailbox と同じ） | |
| ログイン前 | 見られない（入口がホームだけ。ホームはログイン後） | 要件の対象外 |

### 1-2. シーン構成（`contexts/information/presentation/information/`）

```
Information (Control, information_presenter.gd)
├─ BgVideo (VideoStreamPlayer)                  … 既存の背景動画（ホーム・メールと同じ）
├─ BackgroundMoon                                … 既存の月（UI の下）
├─ Margin (MarginContainer)                      … 安全領域＋基本余白（1-6）
│  └─ Root (VBoxContainer, 間隔 12)
│     ├─ Header (PanelContainer 暗い紺, 最小高さ 96)
│     │  └─ HeaderRow (HBoxContainer)
│     │     ├─ BackButton   「戻る」（最小 160x68）
│     │     ├─ TitleLabel   「お知らせ」
│     │     └─ RefreshLabel 「更新中…」（取り直している間だけ。空のときは幅だけ確保）
│     ├─ CategoryScroll (ScrollContainer, 横のみ, 最小高さ 84)
│     │  └─ CategoryTabs (HBoxContainer)  … 4 カテゴリのタブ（「すべて」は無い。人の指示）（トグルボタン。コードで作る）
│     ├─ Banner (PanelContainer, 通常は非表示, 最小高さ 72)  … 取り直しの失敗（一覧は残したまま）
│     │  └─ BannerRow (HBoxContainer) └ BannerLabel / BannerRetryButton
│     └─ ListArea (Control, 縦に伸びる)
│        ├─ ListScroll (ScrollContainer) └ RowList (VBoxContainer, 間隔 12) … information_row.tscn の並び
│        ├─ StatusBox (VBoxContainer, 中央寄せ) └ StatusLabel / RetryButton  … 一覧が無い状態での取得失敗（1-4）
│        └─ EmptyBox (VBoxContainer, 中央寄せ) └ EmptyLabel               … 空（1-4）
└─ BodyOverlay (OverlayHost, FULLSCREEN, 全面, 通常は非表示) … 本文の部品の置き場（暗幕は使わず、一覧を覆う全面のパネル。重ね表示の規約に従い OverlayHost で載せる。#74。API は .claude/architecture.md）
   └─ InformationBody (information_body.tscn)
```

| 部品 | 責務 |
| --- | --- |
| `information_row.tscn`（`InformationRow`） | 一覧の 1 件。`InformationEntry`（お知らせ＋未読か）を渡すと描く。タップで `pressed(information_id)` を出す。`item` を外から読める（e2e ドライバーが `url` で行を探す。7-2） |
| `information_body.tscn`（`InformationBody`） | 本文。タイトル・カテゴリと日付・本文（`RichTextLabel`）・状態の文と「再試行」・「戻る」。取得は UseCase、描画は `HtmlToBbcode`。表示できたときだけ `displayed(information_id)` を出す（既読の合図。5 節） |
| `information_text.gd`（`InformationText`、RefCounted） | 文言・カテゴリのラベルと色・日付の整形・タブの並びの純粋関数（単体テストする） |

既存の部品を使う: `ErrorView`・`SafeAreaMargins`・`ErrorMessages`（`core/presentation/`）。メールの部品（`MailboxText` など）は**他コンテキストの presentation なので参照しない**（P2）。パネルの色・角丸は、メールと同じ値を `InformationText` に**持ち直す**（二重管理。IN-P11）。

### 1-3. 見た目（ワイヤー用。縦長 1080x1920。数値は仮置き）

見た目の流儀（メールに揃える）: 背景は既存の背景動画＋月。**全画面の枠は暗い紺**（背景 `Color(0.07, 0.11, 0.2, 0.92)`・角丸 28・縁 3 の `Color(0.45, 0.6, 0.85, 0.7)`）。ヘッダー・タブ・行・本文のパネル・取り直しの帯に使う。**黄色い縁のパネルは使わない**（報酬を扱う面ではない。ダイアログも無い）。ボタンはテーマ（`assets/ui/casual_theme.tres`）のまま。フォントは M PLUS Rounded 1c。文言はすべて日本語の固定文字。**絵文字は使わない**（mailbox 0 節 j と同じ。フォントの絵文字は未確認）。

#### 一覧

```
 0 ┌──────────────────────────────────────────┐
   │ (安全領域の上 + 余白 48)                  │
   │ [ 戻る ]       お知らせ        更新中…   │ 高 96
   │ [重要●][イベント●][メンテナンス●][不具合]→   │ 高 84  横スクロール（● = 未読あり）
   │ ┌──────────────────────────────────────┐ │
   │ │ （ErrorMessages.text の文）  [再試行]   │ │ 高 72  （失敗したときだけ。下の一覧は残る）
   │ └──────────────────────────────────────┘ │
   │ ┌─┬──────────────────────────────────┐ │
   │ │赤│ ● 【録画用】重要なお知らせ          │ │ 行 144
   │ │ │ 重要｜2026/12/05                   │ │
   │ └─┴──────────────────────────────────┘ │
   │ ┌─┬──────────────────────────────────┐ │
   │ │青│   【録画用】イベント開催のお知らせ    │ │
   │ │ │ イベント｜2026/12/04                │ │
   │ └─┴──────────────────────────────────┘ │
   │  …（縦にスクロール。残りの高さ全部が一覧）  │
   │ (安全領域の下 + 余白 48)                  │
1920└──────────────────────────────────────────┘
```

縦の見積り（仮置き。S5 で実画面で直す）: 余白 48×2 ＋ 安全領域（iPhone X の目安で上 約 127・下 約 98。mailbox の見積りと同じ。実機の値は S5 で確かめる）＋ ヘッダー 96 ＋ タブ 84 ＋ 間隔 12×3 ＝ 約 540。**残り約 1380（帯が出ているときは 1296）が一覧**。行 144＋間隔 12 で 8〜9 件が収まる。1 カテゴリ 10 件・全体で最大 40 件（人の決定）なので、イベント（最大 10 件）のタブは縦にスクロールする。

| 要素 | 見た目・動作（仮置き） |
| --- | --- |
| 戻る | 幅 160・高さ 68。押すとホームへ。通信中も押せる（応答が来たとき画面が無ければ何もしない）。**連打しても `goto_home()` は 1 回だけ**（`home_presenter.gd` の `_is_leaving` と同じ形の `_is_leaving` を持ち、押したら立てる。シーンの切り替えはフレームの後に行われ、その間の連打で二重に切り替えないため） |
| タイトル | 「お知らせ」。フォント 46 Bold。中央 |
| 更新中 | 右寄せ「更新中…」（フォント 32）。取り直している間だけ。ほかのときは空 |
| カテゴリタブ | 4 カテゴリ（重要・イベント・メンテナンス・不具合。ガチャは人の指示で廃止。**「すべて」のタブは無い**＝人の指示）のトグルボタン（単一選択。**常にどれか 1 つが選ばれている**）。はみ出す分は**横スクロール**（メールと同じ作り）。選択中は強調（背景 `Color(0.2, 0.4, 0.7, 0.95)`・太字）。**未読のお知らせがあるタブには、ラベルの後ろに「●」を付ける**（数字は出さない。人の決定）。タブは**クライアント側で絞り込む**（取得済みの一覧から、選んだカテゴリのお知らせだけを出す。サーバーへは再送しない。順序はサーバーの順のまま。**未知のカテゴリ（廃止した `gacha` を含む）のお知らせは、どのタブにも出ない**＝一覧に出さず落とす。サーバーは 4 つ以外を返さない〔db.md 2.1 節〕ので保険の扱い。ホームのバッジは一覧全体の未読を見るので、未知のカテゴリでも一覧（メモリ）にあれば未読として数える）。画面を開くたびに先頭の「重要」から（既定のタブ。保持しない。仮置き） |
| 取り直しの帯 | 取り直しに失敗したときだけ、タブの下に出す（1-4）。左に文、右に「再試行」。**一覧は消さない** |
| 一覧 | サーバーが返した順のまま並べる（クライアントは並べ替えない・公開中の再判定をしない。overview 2 節）。行の間隔 12。ページングなし（カテゴリごと 10 件までをサーバーが適用） |

#### 一覧の 1 行（`InformationRow`）

幅 984（画面幅 1080 − 左右の余白 48×2）・高さ約 144・内側余白 20・角丸・暗い紺のパネル。

| 位置 | 内容 |
| --- | --- |
| 左端の帯 | 幅 12 の縦の帯。色はカテゴリごとの固定色（`InformationText.category_color`。重要 `#E5484D`・イベント `#3E8EF7`・メンテナンス `#F59E0B`・不具合 `#14B8A6`・不明 `#6C757D`。仮置き）。帯は `IGNORE` |
| 1 行目 | **未読のとき**先頭に「●」（水色。フォント 26。メールと同じ）。続けてタイトル（フォント 40・1 行・はみ出しは省略記号）。タイトルが空のときは「（タイトルなし）」 |
| 2 行目 | フォント 30・半透明の白。`カテゴリのラベル｜公開日`（「｜」でつなぐ）。公開日は **`start_at`**（`Y-m-d H:i:s`・**UTC**。api.md 3 節）の先頭の日付を「YYYY/MM/DD」にする（文字列を切り出すだけで、時差の変換はしない。UTC の日付なので、日本時間の 0〜9 時台に公開されたものは 1 日前の日付に見える。IN-U4）。読めない・空の項目は区切りごと省く。カテゴリが未知のコードのときのラベルは「お知らせ」 |

状態ごとの見た目:

| 状態 | 判定 | 見た目 |
| --- | --- | --- |
| 未読 | お知らせの ID が端末の既読に無い | 「●」あり・タイトル Bold・パネルの不透明度 0.95 |
| 既読 | 端末の既読にある | 「●」なし・タイトル Regular・不透明度 0.8 |

行はボタン相当（`pressed`）。ドラッグでスクロールしたあとに指を離しただけで本文が開かないか（`scroll_deadzone`）は**実機で確かめる**（mailbox 1-7 と同じ。未確認）。

#### 本文（`InformationBody`。一覧の上に重ねる全面のパネル）

```
 0 ┌──────────────────────────────────────────┐
   │ [ 戻る ]                                  │ 高 96 （本文用のヘッダー。タイトルは下のパネルに出す）
   │ ┌──────────────────────────────────────┐ │
   │ │ 【録画用】メンテナンスのお知らせ         │ │ タイトル 44 Bold（折り返す）
   │ │ メンテナンス｜2026/12/05                │ │ 30
   │ │ ──────────────────────────────────── │ │
   │ │ （本文。縦にスクロール）                  │ │ 30
   │ │  見出し 1〜3（太字・大きさ違い）         │ │
   │ │  段落・箇条書き（• と 1.）・太字・斜体    │ │
   │ │  リンク（水色）・区切り線                │ │
   │ │                                          │ │
   │ │ （失敗のとき: 文と「再試行」）            │ │
   │ └──────────────────────────────────────┘ │
1920└──────────────────────────────────────────┘
```

| 要素 | 見た目・動作（仮置き） |
| --- | --- |
| パネル | 幅 984・残りの高さ全部・暗い紺（上の枠と同じ）。一覧の上に全面で重なり、**背面の一覧はタップを受けない**（`mouse_filter = STOP`） |
| タイトル・2 行目 | 一覧の行と同じ内容（取得前でも出る。一覧の値）。タイトルは折り返す |
| 本文 | `ScrollContainer`（縦のみ）の中に `RichTextLabel`（`bbcode_enabled`・`fit_content`・自前のスクロールなし・文字 30・`HtmlToBbcode.to_bbcode(html)`）。**許可タグは規約と同じ**（`h1`〜`h3`・`p`・`ul`・`ol`・`li`・`strong`・`em`・`a`・`br`・`hr`。`HtmlToBbcode` の仕様。F4）。画像（`img`）は描かない（変換が捨てる） |
| リンク | `meta_clicked` で **http / https だけ** `OS.shell_open`（それ以外は無視。規約の閲覧画面と同じ。0 節 h）。外部ブラウザへ出る |
| 戻る | 本文を閉じて一覧へ。**表示できていないとき（読み込み中・失敗）に閉じても既読にしない**（N5。5 節） |
| 外部ブラウザで開く | **出さない**（規約の閲覧画面にある「ブラウザで開く」は、規約の同意に必要な逃げ道。お知らせは要件に無い。IN-P8） |

### 1-4. 各状態の表示（網羅）

| 状態 | 画面全体 | 一覧の領域 | 操作 |
| --- | --- | --- | --- |
| **開いた直後（login の一覧あり）** | ヘッダー・タブは出す。ヘッダー右に「更新中…」 | **login の一覧を行で出す**（読み込み画面を挟まない）。取り直しは裏で 1 本 | 行・タブ・戻るは有効。取り直し中でも本文を開ける（本文は一覧の API と無関係な静的ファイル） |
| **一覧あり（取り直し済み）** | 通常 | 行の並び | すべて有効 |
| **空（一覧全体が 0 件。login の一覧が 0 件で、取り直しも成功または未完了）** | 通常（タブは出す。どのタブを選んでいても同じ） | 中央に「お知らせはありません」 | 取り直しが済んでいないうちは「更新中…」を出す。ホームのバッジは出ない |
| **空（一覧全体は 1 件以上あり、選んだカテゴリだけが 0 件）** | 通常 | 中央に「このカテゴリのお知らせはありません」 | 別のタブを選べる |
| **取り直しの失敗（一覧が 1 件以上ある）** | 通常 | **一覧は残す**。タブの下に帯（**`ErrorView.show_error` が `ErrorMessages.text(error)` の文を出す**。固定文は持たない。例「通信できませんでした。電波の良い場所でお試しください」）＋「再試行」（429 は待ち） | 再試行は `POST /information/list` をやり直す（成功で帯を消し、一覧を差し替える）。その間も一覧は押せる |
| **取り直しの失敗（一覧が 0 件）** | 通常 | 空の文は**出さず**、中央に `ErrorView.show_error`（`ErrorMessages.text` の文＋「再試行」） | 0 件が「本当に無い」のか「取れていない」のか分からないので、空の文より失敗を優先する（IN-P6）。再試行で同じ API をやり直す |
| **メンテナンス（503）・排他（409）・通信断・429・500** | 同上（帯または中央の失敗） | 同上 | `ErrorMessages.text` の既存の文言（「通信できませんでした。電波の良い場所でお試しください」「ただいまメンテナンス中です」など）。お知らせ専用の文は作らない |
| **セッション切れ**（取り直しの `SESSION_EXPIRED`） | 文を出し、2 秒後にタイトルへ。**本文の全面パネルが開いているときは、先にパネルを閉じてから文を出す**（文が出る一覧の領域はパネルの背面で見えないため）。本文の取得は認証なしの静的ファイルで 401 にならないので、この場合は取り直しの応答が本文の表示中に届いたときに起きる | - | 待つ間は操作を受けない（戻るも含む。`_is_leaving` を立てる） |
| **本文: 読み込み中** | 本文パネルが開く | タイトル・2 行目は出す。本文の領域の中央に「読み込み中…」 | 戻るだけ有効。**既読にしない** |
| **本文: 表示** | 同上 | 本文 | 戻る。**この時点で既読にする**（5 節）。一覧の行の「●」・タブの「●」は即時に更新する |
| **本文: 取得失敗**（通信断・HTTP 200 以外・URL が不正・本文が空・許可タグの外だけで表示できるものが無い） | 同上 | 本文の領域に `ErrorView.show_error`（文＋「再試行」）。URL が空・不正は LOCAL の文「お知らせの内容を表示できませんでした」 | 再試行は取得からやり直す（自動では繰り返さない）。**既読にしない**（N5）。一覧・ホームのバッジは変わらない |

「通信中」は、**取り直し（`POST /information/list`）を同時に 1 本だけ**にする（`_is_fetching`）。本文の取得はそれとは独立に 1 本（`_is_loading_body`）。再試行の連打で 2 本目は送らない。

### 1-5. 文言一覧（`InformationText`。固定文字・日本語）

| 場所 | 文言 |
| --- | --- |
| ヘッダー | 「戻る」「お知らせ」「更新中…」 |
| カテゴリ（**クライアントが固定で持つ**。人の決定。**内部の値はサーバーの定義で確定**〔api.md 3 節。応答にはコードだけでラベルは載らない〕） | `important` →「重要」、`event` →「イベント」、`maintenance` →「メンテナンス」、`bug` →「不具合」、未知・空の値 →「お知らせ」（サーバーは 4 つ以外を返さない〔db.md 2.1 節〕ので保険。廃止した `gacha` もここ。ラベル・色の定義は持たない。そのお知らせはどのタブにも出ないので、実際には画面に出ない〔「すべて」のタブが無い〕）。タブは 4 カテゴリだけ |
| タブ | 「<ラベル>」。未読があれば「<ラベル> ●」 |
| 一覧 | 「お知らせはありません」「このカテゴリのお知らせはありません」「（タイトルなし）」 |
| 取り直し | 「再試行」（帯の文は固定せず、`ErrorMessages.text(error)` の文。`ErrorView.show_error` がラベルの text を上書きするため） |
| 本文 | 「読み込み中…」「戻る」「再試行」「お知らせの内容を表示できませんでした」 |
| エラー（共通） | `ErrorMessages.text(error)`（通信断・503・409・429・500・セッション切れ・それ以外。お知らせ固有のエラーコードは**想定しない**。overview 3 節: 想定する失敗が無い） |

### 1-6. レイアウト・安全領域・モバイル特有の事情

- `Margin` の基本の余白: 左右 48、上下 48（メールと同じ）に、`SafeAreaMargins` の安全領域を足す（モバイルのみ）
- `mouse_filter`: 一覧・本文の `ScrollContainer` はドラッグでスクロールするので `STOP`（既定）。行はボタン相当（`STOP`）。装飾だけのラベル・帯・バッジは `IGNORE`。本文のパネルは `STOP`（背面の一覧にタップを通さない）
- 本文の `RichTextLabel` を `ScrollContainer` に入れる（`fit_content = true`）理由: ドラッグのスクロールは `ScrollContainer` が前例（メールの一覧）で、`RichTextLabel` の自前のスクロールのタッチ操作は規約の閲覧画面でしか使っておらず実機で確かめていない。**本文のリンクのタップが、ドラッグのスクロールと衝突しないかは実機で確かめる**（未確認。S5）
- 長いタイトルは一覧で 1 行に省略、本文で折り返す。文字は縮めない
- バックグラウンドから戻ったときの自動再取得はしない（開くたびに取り直す）
- **ホームのボタンが 3 つから増える（N7。個人宛の通知用のボタン。別の機能）ことへの注意**: 今の `NavRow` は 3 つが等幅（984 − 間隔 32×2 ＝ 920 を 3 等分で約 306）。**4 つになると 1 つ約 222** で、「お知らせ」（文字 48 で約 192）に ボタンの内側の余白とバッジ（右上 48）を足すと**収まらない見込み**（計算だけ。未確認）。この機能は次を守る: ① **お知らせのボタンの見た目（文字・サイズ）を変えない**。バッジはボタンの子で右上に固定の作りのまま、**表示の出し入れだけ**を足す（大きさを変えない）② `home_nav_layout_test.gd`（バッジが文字に重ならない検査）を通す。③ ボタンを増やす側が、`NavRow` を 2 行（`GridContainer` など）にするか文字を小さくするかを、その機能の設計で決める。**この設計では `NavRow` の構造を変えない**

## 2. ホームのボタンの接続と未読バッジ・home-player-info への追記

> 追記（通知 S4）: 以下のホームの導線（文字のボタン・画面の下の `NavRow`）は、**アイコンだけのボタンを画面の左右の縦の列に置く形**に変わる（右: 上からログインボーナス→メール、左: 上からお知らせ→通知。[home-player-info 10 節](../home-player-info/client_design.md)）。**`NavRow` は無くなり、ボタンのパスは `Margin/Root/Middle/LeftNav/…`・`…/RightNav/…` に変わる**（ノード名は同じ）。実装後に本節を現状に合わせる。

### 2-1. 実装での変更（S5。この文書では変えない）

| 場所 | 変更 |
| --- | --- |
| `app/scene_router.gd` | `INFORMATION_SCENE` と `goto_information()` を足す。冒頭コメントの「流れ」にお知らせを足す |
| `contexts/player/presentation/home/home_presenter.gd` | `_notice_button`（`$Margin/Root/NavRow/NoticeButton`）と `_notice_badge`（`.../NoticeButton/NoticeBadge`）を `@onready` で取り、`_ready` で `pressed` を `_on_notice_pressed` に接続する。`_on_notice_pressed` は `_on_mail_pressed` と同じ形（`_is_leaving` か `_router == null` なら何もせず、そうでなければ `_is_leaving = true` にして `_router.goto_information()`）。**`_is_leaving` は 3 つのボタンで共有**。`setup(...)` に**末尾の省略可能な引数** `has_unread_information: HasUnreadInformationUseCase = null` を足す（`null` ならバッジを触らない。既存のテストの `setup` はそのまま動く）。`_ready` の自動設定で `AppContext.has_unread_information_use_case()` を渡す。**`reload()` の中で `_notice_badge.visible = has_unread_information.handle()`**（ホームを開いたとき・マスター更新のとき。通信しない）。冒頭コメントの「お知らせは枠だけ」を直す |
| `contexts/player/presentation/home/home.tscn` | `NoticeBadge` を、**未読のときの見た目（塗りの赤い丸）**に変え、**既定は `visible = false`**。大きさ・位置・`mouse_filter` は変えない。`MailBadge` は触らない（メールの未読は別機能） |

未読バッジの見た目（仮置き）: 48x48（既存の大きさ）の丸・塗り `Color(0.9, 0.2, 0.2, 1)`・縁 4 の白 0.9（既存と同じ縁）。**数字なし**。未読が無いときは**非表示**（既存の「輪郭だけの円」は枠を決めるためのものだった。IN-P4）。`HasUnreadInformationUseCase` は、メモリの一覧と端末の既読から「一覧のどれかが未読か」を返す（3-2）。

### 2-2. home-player-info のクライアント設計への追記（実装 PR と同時に行う）

追記先: `docs/design/home-player-info/client_design.md`。

| 箇所 | 追記・修正の内容 |
| --- | --- |
| 1-1 の「お知らせは枠のまま（P3）」の記述 | 「**お知らせのボタンは information 機能でお知らせ一覧へ遷移する**（`SceneRouter.goto_information()`。`docs/design/information/client_design.md` 2 節）。未読バッジは、login で受け取った一覧と端末の既読から**有無だけ**（数字なし）を出す」に直す |
| 1-2 の「お知らせは押しても何も起きない（P3）」 | 「お知らせのボタンを押すと `goto_information()`（メール・ログインボーナスと `_is_leaving` を共有）」に直す。「バッジの枠」を「`NoticeBadge` は未読のとき赤い丸、無いとき非表示。`MailBadge` は枠のまま」に直す |
| 11 節 確認手順のケース 1・テストの K2（「お知らせの押下は何も起きない」） | 「お知らせの押下はお知らせ画面へ遷移する（information の確認手順で確かめる）」に直す |
| 末尾に変更履歴を 1 行 | 「information（S5）で、お知らせのボタンの接続と未読バッジを足した」 |

（導線ボタンが 3 つから 4 つになる件と「メール・通知」の記述は、overview・台帳の「後続の作業」のとおり、お知らせのマージ後の別の `design-change`。ここでは直さない。）

### 2-3. ホームの画面のテストの変更（実装 PR と同時に行う）

`tests/unit/contexts/player/presentation/home_presenter_test.gd`:

| テスト | 変更 |
| --- | --- |
| `test_nav_buttons_and_badges` | お知らせの `pressed.get_connections().size()` の期待を 0 → 1 に。`NoticeBadge` は既定で非表示（未読なしのとき）。`MailBadge` の子 0 件（数字なし）はそのまま |
| `test_login_bonus_button_goes_to_from_home_once`（お知らせを押してもルーターが呼ばれない部分） | 「お知らせを `pressed.emit()` してもルーターが呼ばれない」を削る |
| 新規 `test_notice_button_goes_to_information_once` | 偽のルーターで、お知らせを 2 回 `pressed.emit()`。期待: 呼び出しが `["information"]` の 1 回だけ |
| 新規 `test_nav_buttons_share_leaving_flag` | お知らせ → メール → ログインボーナスのどれを先に押しても、2 つ目以降は呼ばれない |
| 新規 `test_notice_button_without_router_is_safe` | ルーターなしで押しても落ちない |
| 新規 `test_notice_badge_follows_unread` | 偽の `HasUnreadInformationUseCase`（真）で `reload()` → `NoticeBadge.visible` が真（子は 0 件＝数字なし）。偽 → 非表示。`has_unread_information` 未設定（`null`）→ 触らない |
| 偽のルーター（`ScreenTestDoubles.FakeRouter`） | `goto_information()` を足す（`calls` に `"information"`） |

`home_nav_layout_test.gd` は、`NoticeBadge` が既定で非表示でも、**矩形の重なりを見る**ため影響を受けない見込み（バッジの大きさ・位置を変えないので。未確認。S5 で通す。非表示のときの矩形が 0 にならないか確かめる）。

### 2-4. 録画ドライバーが画面を開く入口

| 引数 | 動き |
| --- | --- |
| `--e2e-open-information`（値なし、または `=button`） | ホームで `ACTION_DELAY`＋dwell 待ち、**「お知らせ」ボタン（`Margin/Root/NavRow/NoticeButton`）をクリック**して画面を開く（`--e2e-open-mailbox` と同じ方式。`HOME_INFORMATION_BUTTON_PATH` を足す）。入口そのものを撮る |
| `--e2e-open-information=direct` | ホームでボタンを押さず、ドライバーが `SceneRouter.goto_information()` を直接呼ぶ（保険。ホームのボタンの動作の確認はしない） |

## 3. スクリプトの分担と層

### 3-1. コンテキストと共有部品の置き方

**新しいコンテキスト `contexts/information/` を作る**（サーバーの `Domain/Information`〔api.md 5.2 節の `App\Domain\Information`〕と同じ名前）。理由: 一覧・既読・本文・専用の画面を持つ独立した機能で、`player`（所持データ・ホーム）にも `login` にも `agreement` にも属さない（mailbox 3-1 と同じ判断）。却下: `agreement` に置く（規約の同意とは別の機能で、`agreement` の責務が混ざる）。

**他コンテキストとの接点**:

| 相手 | 使うもの | 規則 |
| --- | --- | --- |
| `login`（逆向き） | `login` の UseCase が `information` の公開 UseCase `ApplyLoginInformationUseCase` を呼ぶ（login の応答の一覧を渡す） | X1（相手の `domain/use_cases/` だけ）。`ApplyLoginDataUseCase`（player）と同じ形 |
| `player` | ホームの presenter が `information` の公開 UseCase `HasUnreadInformationUseCase` を呼ぶ | P2（presentation は他コンテキストの `domain/use_cases/` だけ） |
| `agreement` | **参照しない**（N4 の決定。下） | |
| `core` | `HtmlToBbcode`・`DocumentUrl`（**新しく core に置く**。下）、`ApiClient`、`ErrorView`、`ErrorMessages`、`SafeAreaMargins`、`JsonReader`、`Result`、`AppError` | core は誰でも使える |

**N4 の決定（仮置き。人の確認待ち）: 規約の部品は参照せず、共通の場所へ移す。** 3-3 で実際に検査した結果:

- `HtmlToBbcode` は `contexts/agreement/presentation/terms_viewer/`（presentation）にある。**`information` の presentation から参照すると P2・X1 の違反になる**（他コンテキストは `domain/use_cases/` だけ）。`resolve_url` は agreement の data の static で、**`information` の data から参照すると Da1・X1 の違反**
- 規約の取得の UseCase（`FetchAgreementDocumentUseCase`）は参照できる（X1 の範囲内）が、**失敗の文が「規約の URL が正しくありません」など規約向け**で、お知らせの画面に出ると誤り。却下
- そこで: ① `HtmlToBbcode` を **`core/presentation/html_to_bbcode.gd` へ移す**（状態なしの純関数で、`NumberText` と同じ種類。`class_name` は変えない。`git mv` で `.uid` も一緒に動かす）② URL の解決を **`core/data/http/document_url.gd`（`DocumentUrl.resolve(url, origin)`）に切り出し**、`AgreementDocumentHttpRepository.resolve_url` は**それに委譲する薄い static として残す**（既存のテストはそのまま通る）
- 規約への影響: `terms_viewer_presenter.gd` の `HtmlToBbcode` の参照先が core になるだけ（`class_name` で参照しているので**コードの変更は無い見込み**。S5 で `make check-deps` と規約のテストで確かめる）。`tests/unit/contexts/agreement/presentation/html_to_bbcode_test.gd` は `tests/unit/core/presentation/` へ移す（ミラーの規約）。`debug/verify_terms_viewer.gd` も参照するが、debug は規則の対象外
- 却下した案: ① `information` に `HtmlToBbcode` を複製（許可タグの規則が 2 つになり、片方だけ直される）② `agreement` に公開 UseCase（「HTML を BBCode にする」）を足して `information` がそれを呼ぶ（presentation の純関数を domain に押し込む。UseCase が 1 行の薄い包みになる）③ 規約の取得の UseCase を共用（上のとおり文が規約向け）

### 3-2. 追加するファイル

```
contexts/information/
├─ domain/
│  ├─ entities/
│  │  ├─ information_item.gd             InformationItem（一覧の 1 件。from_dict で 4-4 の対応）
│  │  ├─ information_entry.gd            InformationEntry（お知らせ＋ is_unread。画面が使う）
│  │  ├─ fetch_information_list_result.gd 取り直しの結果（items、失敗は error）
│  │  └─ fetch_information_body_result.gd 本文の結果（html、失敗は error）
│  ├─ repositories/
│  │  ├─ information_list_repository.gd  契約（POST /information/list）
│  │  ├─ information_body_repository.gd  契約（本文の取得）
│  │  ├─ information_repository.gd       契約（メモリの一覧。置く・読む・空にする）
│  │  └─ information_read_repository.gd  契約（端末の既読。読む・足す・整理する。5 節）
│  └─ use_cases/
│     ├─ apply_login_information_use_case.gd  login の一覧をメモリに置き、既読を整理する（login が呼ぶ公開 UseCase）
│     ├─ fetch_information_list_use_case.gd   取り直し（API → メモリに置く → 既読を整理）
│     ├─ get_information_list_use_case.gd     メモリの一覧と既読から InformationEntry の配列を作る
│     ├─ has_unread_information_use_case.gd   未読があるか（ホームが呼ぶ公開 UseCase）
│     ├─ fetch_information_body_use_case.gd   本文の取得
│     └─ mark_information_read_use_case.gd    既読にする
├─ data/
│  ├─ api/
│  │  └─ information_list_response.gd    取り直しの応答（腐敗防止層）
│  └─ repositories/
│     ├─ information_list_api_repository.gd      InformationListApiRepository（ApiClient で POST）
│     ├─ information_body_http_repository.gd     InformationBodyHttpRepository（DocumentUrl＋ApiClient.download）
│     ├─ local_information_repository.gd         LocalInformationRepository（メモリ）
│     └─ local_information_read_repository.gd    LocalInformationReadRepository（ファイル。5 節）
└─ presentation/information/
   ├─ information.tscn / information_presenter.gd
   ├─ information_list_view.gd                一覧とタブ（行の生成・絞り込み・既読の見た目・タブの「●」・表示中の件数）
   ├─ information_row.tscn / information_row.gd
   ├─ information_body.tscn / information_body.gd
   └─ information_text.gd
```

共有部品の変更（3-1）: `core/presentation/html_to_bbcode.gd`（`contexts/agreement/presentation/terms_viewer/` から移動）、`core/data/http/document_url.gd`（新規。`AgreementDocumentHttpRepository.resolve_url` は委譲）。

| 層 | 責務（既存の流儀に合わせる） |
| --- | --- |
| presentation | 画面状態（開いた直後・取り直し中・空・失敗・帯）、本文の開閉、`_is_fetching`・`_is_loading_body`、文言（`InformationText`）、`HtmlToBbcode` での描画、リンクを開く処理（`Callable` で受ける。テストは記録する偽物）。UseCase だけを呼ぶ。`setup(...)` で UseCase を渡せる（無ければ `_ready` で `AppContext` から取る） |
| domain | 取り直し・既読・未読判定の手順、`InformationItem.from_dict`（4-4。辞書の読み取りだけ）。Node・`FileAccess` に依存しない（D2） |
| data | API の呼び出し、本文の取得（`DocumentUrl`＋`ApiClient.download`）、メモリの保持、**ファイルの読み書き**（`FileAccess` は data だけ） |

### 3-3. 依存方向の確認（`make check-deps` の規則に当てた。実際に検査した）

置き方を確かめるため、リポジトリの複製（`app/ core/ master_data/ contexts/` と、**コミット済みの** `project.godot`）をスクラッチに作り、そこに `contexts/information/` の雛形（`class_name` と、設計どおりの参照だけを書いた空のファイル）を置いて `tools/check_dependencies.py --root` を実行した（元のリポジトリには何も置いていない）。複製の基準（雛形なし）は違反 0 件。

| 参照（設計どおり） | 該当する規則 | 結果 |
| --- | --- | --- |
| information の presentation → `FetchAgreementDocumentUseCase`（参考）、`core/presentation/HtmlToBbcode`（移した後）、オートロード名（`AppContext`・`SceneRouter`） | P2・A1 | **違反なし** |
| information の data → `core/data/http/DocumentUrl`・`ApiConfig`、自コンテキストの domain の契約 | Da1・C1 | **違反なし** |
| `login/domain/use_cases` → `information/domain/use_cases/ApplyLoginInformationUseCase` | X1 | **違反なし** |
| `player/presentation/home` → `information/domain/use_cases/HasUnreadInformationUseCase` | P2 | **違反なし** |
| 命名（`*_use_case.gd` は `domain/use_cases/`、`*_api_repository.gd`・`*_http_repository.gd`・`local_*_repository.gd` は `data/repositories/`、`*_presenter.gd` は `presentation/`） | N1 | **違反なし** |
| **移す前の置き方**（information の presentation が `agreement/presentation/terms_viewer/` の `HtmlToBbcode` を参照。information の data が `AgreementDocumentHttpRepository.resolve_url` を参照。`login/data/api` が `information/domain/entities/InformationItem` を参照） | P2・X1／Da1・X1／Da1・X1 | **違反が出た**（だから 3-1 の移動と、login から information へ**辞書のまま**渡す形にする。4-4） |
| 比較（わざと違反）: information の domain が `FileAccess` を使う | D2 | 検出された（既読のファイルの読み書きを data に置く理由） |

**本物のファイルでの検査は S5 の `make check-deps` で行う**（雛形での確認は置き方の妥当性まで）。

### 3-4. AppContext・SceneRouter・login・session

- `AppContext`（`app/`）に、`LocalInformationRepository`（メモリ）・`LocalInformationReadRepository`（`user://`。起動時に読む）・`InformationListApiRepository`・`InformationBodyHttpRepository` と 6 つの UseCase を組み立てて持たせ、取得メソッド（`apply_login_information_use_case()`・`fetch_information_list_use_case()`・`get_information_list_use_case()`・`has_unread_information_use_case()`・`fetch_information_body_use_case()`・`mark_information_read_use_case()`）を足す
- **`AppContext._on_session_expired` に `_information_repository.clear()` を足す**（メモリの一覧。トークン・所持データ・ログインボーナスと同じ）。**端末の既読（ファイル）は消さない**（お知らせは全員共通で、既読は端末の持ち物。device_id を残す前例と同じ。0 節 e。アカウントが替わっても同じ端末なら既読を引き継ぐ。IN-P9）
- `SceneRouter` に `INFORMATION_SCENE`・`goto_information()`（2-1）
- **login の応答を読む部分への変更の範囲**（3 ファイル＋組み立て。いずれも**足すだけ**で、既存の項目の読み方は変えない）:

| ファイル | 変更 |
| --- | --- |
| `contexts/login/data/api/login_response.gd` | `information_list: Array[Dictionary]` を足す。`from_dict` で `JsonReader.get_array(data, "information_list")` を読み、**辞書の要素だけ**を残す（キー無し・null・配列でない → 空。非辞書の要素は捨てて警告）。`to_domain()` が `LoginDataResult` に渡す。冒頭の「項目」のコメントに 1 行足す |
| `contexts/login/domain/entities/login_data_result.gd` | `information_list: Array[Dictionary]` を足す（既定は空）。**コンストラクタの末尾の省略可能な引数**として足す（既存の呼び出しはそのまま動く） |
| `contexts/login/domain/use_cases/login_use_case.gd` | コンストラクタに `apply_login_information: ApplyLoginInformationUseCase` を足す。`handle` の「反映」の最後（ログインボーナスの後）で `_apply_login_information.handle(fetched.information_list)` を呼ぶ。**login が失敗したときは何もしない**（既存と同じ。古い一覧を中途半端に書き換えない）。冒頭コメントの流れに 1 行足す |
| `app/app_context.gd` | `LoginUseCase.new(...)` に 4 つ目を渡す |
| テスト | `login_use_case_test.gd`・`title_presenter_test.gd`（`LoginUseCase.new` を使う）に偽の `ApplyLoginInformationUseCase` を渡す。`LoginResponse` のテストに `information_list` を足す（4-4） |

domain に辞書を渡す理由（IN-P10）: 他コンテキストの `information/domain/entities` と `information/data` は login から参照できない（3-3 の検査で違反）ので、login は**型を作らず辞書のまま**公開 UseCase に渡す。これは `ApplyLoginDataUseCase`（player）が `sys_player` と `trx_lists` を辞書のまま受ける前例と同じ形で、辞書から `InformationItem` に直すのは information の domain の `InformationItem.from_dict`（`JsonReader` を使う読み取りだけ）。却下: ① login の data に information のモデルを作る（X1 の違反。login が information の中身を知る）② `core/domain` に共有の型を置く（お知らせはゲーム非依存の基盤ではない）。

## 4. API 呼び出し

### 4-1. API（サーバー設計 api.md の確定値）

| 取得 | API | 本文 | 冪等キー | 応答から使うもの |
| --- | --- | --- | --- | --- |
| login 時 | `POST /auth/login`（既存。**新しい API ではない**） | なし（既存のまま） | **既存どおり付ける**（`LoginUseCase` は必ず付け、presenter が持つ）。**再送の注意**: 通信失敗後に同じキーで再送すると、**保存済みの応答（古い `information_list` を含む）が最大 24 時間返る**（api.md 2.2 節 N12）。クライアントは成功したらキーを捨てるので、起きるのは通信失敗後の再送のときだけで、一覧が数秒〜数分古いだけ（害は小さい）。**クライアントの変更は不要** | 応答のトップレベルの `information_list`。**他の項目は既存どおり** |
| 画面を開いたとき・再試行 | `POST /information/list` | **なし（`{}`）**。絞り込み・ページングの入力は足さない（人の決定。api.md 4.1 節） | **付けない。送ってはならない**（付けると 2xx の応答が 24 時間保存され、同じキーの再送に古い一覧が返る。api.md 2.2 節 N11）。`ApiClient.request` は `options.idempotency_key` を渡したときだけヘッダーを付ける（`core/data/http/api_client.gd` を読んで確かめた）ので、**`options` に渡さなければ付かない**。毎回新しいキーを作る案も採らない（保存されるだけ） | 応答の `information_list`。login と同じ項目 |
| 本文 | **API ではなく静的ファイルの GET**（`url`） | - | なし | HTML の文字列 |

すべて認証は既存の仕組み（`ApiClient` が Authorization を付け、401 は refresh して 1 回だけ再送。本文の GET は認証なし。0 節 g・j）。`X-Master-Hash` の更新要求は `ApiClient` の共通の仕組みに任せる。

### 4-2. タイミング・失敗時

| 項目 | 決めたこと |
| --- | --- |
| login | login 成功のたびに、応答の一覧でメモリを**置き換える**（`ApplyLoginInformationUseCase`）。キー無し・null は**空に置き換える**（古い一覧を残さない）。login が失敗した場合は触らない。ホームを開くたびには取得しない（人の決定） |
| 画面を開いたとき | `_ready` で `GetInformationListUseCase` の結果（メモリ）をすぐ出し、続けて `FetchInformationListUseCase`（`POST /information/list`）を 1 回呼ぶ。応答が来たとき**画面が無ければ何もしない**（`is_inside_tree()` を確かめる） |
| 取り直しの成功 | メモリの一覧を応答で置き換え（**応答が 0 件でも置き換える**。公開が終わった結果かもしれない）、一覧の行・タブの「●」を作り直す。**開いている本文は閉じない**（本文は選んだお知らせの値を持つ）。**既読の整理は応答が 1 件以上のときだけ**行う（5-3） |
| 取り直しの失敗 | 一覧は**残す**（メモリは変えない）。帯（一覧が 1 件以上）か中央の失敗（0 件）を出す（1-4）。再試行は同じ API をもう一度。自動では繰り返さない |
| 同時実行 | 取り直しは同時に 1 本。再試行の連打で 2 本目を送らない（`_is_fetching`）。本文の取得は独立（`player.lock` を通る API ではないため、取り直しと並行してよい） |
| 排他・メンテナンス（サーバーの仕様。api.md 2.1・4.4 節） | `POST /information/list` も `player.lock` を通る（読み取りでも。GET 以外が対象）。**同じプレイヤーの別リクエストが処理中だと最大 5 秒待ち、取れなければ 409（40900）**。ロックの置き場に繋がらなければ 503（50300）、メンテナンスは 503。いずれも**取り直しの失敗**として扱う（一覧は残し、帯＋再試行。`ErrorMessages.text` の既存の文言）。**お知らせ固有の業務エラー（HTTP 299）は無い**（0 件は空の配列）。401 の refresh は `ApiClient` の既存の仕組み |
| お知らせの読み取りが失敗したとき（N12。**人の決定 2026-12-05**） | **お知らせの読み取りが失敗しても login は成功し、`information_list` は空で返る**（エラーはサーバーのログに出る。サーバー設計 api.md 2.3 節の修正。台帳の確認事項 N12 の回答）。**クライアントの変更は不要**: 「`information_list` が `[]` の login」を既に空として扱う（4-4）。**障害中は一覧が空に見え、ホームのバッジは出ない**（利用者には原因が分からない。サーバーのログで気づく）。画面を開いたときの取り直し（`POST /information/list`）は障害中なら失敗するので、一覧が空のときは中央の失敗表示（1-4）になる |
| ログイン後に公開されたお知らせ | **一覧を開き直す（ホームへ戻って再びボタンを押す）まで反映されない**（人の決定。ホームのバッジも同じ。ホームは通信しない）。バッジは、取り直しで見つかった新しい未読を**ホームへ戻ったときに**反映する（ホームは `_ready` で読み直す） |
| 本文の取得 | 本文を開くたびに `url` から取得（キャッシュしない。仮置き）。`InformationBodyHttpRepository` は `DocumentUrl.resolve(url, ApiConfig.api_origin())`（空なら通信せず LOCAL の失敗）→ `ApiClient.download(resolved, DEFAULT_TIMEOUT)`。失敗は `AppError`（通信断・HTTP 200 以外）。本文が空白だけのときは PARSE の失敗（規約の取得と同じ） |
| セッション切れ | 再取得で `SESSION_EXPIRED` が返ったら、文を出して 2 秒後にタイトルへ（mailbox と同じ。メモリの一覧は `AppContext` が空にする） |
| 更新リソース | お知らせの応答は `updated_resources` を持たない（報酬を扱わない）。所持データへの反映は無い |

### 4-3. 本文の描画

`InformationBody` が `FetchInformationBodyUseCase.handle(url)` を呼び、成功した HTML を `HtmlToBbcode.to_bbcode(html)` に通して `RichTextLabel` に入れる（規約の閲覧画面と同じ手順。0 節 h）。

- 変換結果が空（許可したタグの外だけで何も表示できない）なら**失敗扱い**（文「お知らせの内容を表示できませんでした」＋再試行。**既読にしない**）。規約の `CONTENT_UNREADABLE_MESSAGE` と同じ考え方で、`InformationText` に自分の定数として持つ
- **「表示できた」の定義**: BBCode が空でなく `RichTextLabel.text` に入れた時点。その直後に `displayed(information_id)` を出す（5-2）
- 本文のリンクは http / https だけ開く（`meta_clicked`）。判定の 6 行ほどは規約の presenter と同じ内容を `InformationBody` に持つ（部品化するほどの量ではない。却下: 共通化して core に置く）。テストでは `shell_open` の `Callable` を差し替える
- 取得中に画面（本文）が閉じられたら、応答は捨てる（`is_inside_tree()` と、開くたびに増やす `_body_request_id` が一致するかを確かめる）。**捨てたときは既読にしない**
- 許可タグ以外（`img` など）は変換が捨てる。画像・動画・表は対象外（要件）

### 4-4. Response からモデルへの対応と null の扱い

サーバー設計 api.md 3・4.3 節の表を正とする（項目名はすべて**確定**）。ここは**クライアントの読み方**だけ。Godot は JSON の数値を float で持つので ID は `int()` に直す。

**一覧の 1 件（login の `information_list` も、`POST /information/list` の `information_list` も同じ項目）→ `InformationItem`**

| 応答 | モデル | null・欠落・型違いの扱い（サーバーは下の「サーバーの仕様」のとおりに返す。クライアントは仕様が破れても落ちない） |
| --- | --- | --- |
| `information_list`（配列） | `Array[InformationItem]` | キー無し・null・配列でない → 空配列（0 件は `[]`）。**要素が辞書でない・ID が数値でない行は、その行だけ捨てる**（他は出す。捨てた件数は警告に出す）。**同じ ID が重複したら最初の 1 件だけ**（既読の整理と行の対応を壊さないため） |
| `sys_information_id` | `id: int` | 必須。無い・数値でない → 行を捨てる |
| `title` | `title: String` | サーバーは null にしない。null・欠落 → 空文字（画面は「（タイトルなし）」） |
| `category` | `category: String` | サーバーは `important`・`event`・`maintenance`・`bug` のどれか（それ以外の行は一覧に出ない）。null・欠落・文字列でない → 空文字。**未知の値はそのまま持つ**（ラベルは「お知らせ」。落ちない。どのタブにも出ない。廃止した `gacha` も同じ） |
| `url` | `url: String` | サーバーは null にしない（`/` 始まりの相対パスか `http://`・`https://` の絶対 URL）。null・欠落 → 空文字（行は出す。本文を開くと LOCAL の失敗〔通信しない〕になり、既読にならない） |
| **`start_at`** | `start_at: String`（公開日。**`published_at` は使わない**） | サーバーは null にしない（`Y-m-d H:i:s`・UTC）。null・欠落 → 空文字（日付を省く） |
| `end_at`（null = 無期限）・`display_order` | **読まない** | クライアントは公開中の再判定も並べ替えもしない（**サーバーの順のまま**。overview 2 節）。応答に有っても使わない |

- **辞書から `InformationItem` に直す処理**は `InformationItem.from_dict(dict)`（`JsonReader` を使う）に一本化し、login 経由（`ApplyLoginInformationUseCase` が辞書を受ける。3-4）と取り直し（`InformationListResponse`。`get_array` で配列を取り、要素を `from_dict` に渡す）の**両方が同じ規則**を通る
- **並びはサーバーが決める**（応答全体が `display_order` 降順 → `start_at` 降順 → `id` 降順。カテゴリをまたぐ全体の並び。Q6 は仮置きのまま。api.md 4.2 節）。カテゴリごと最大 10 件・全体で最大 40 件。クライアントは並べ替えず、タブの絞り込みは**その順を保つ**
- 一覧が 40 件を超えて返ってきても（サーバーの上限は 1 カテゴリ 10 件。人の決定）**そのまま出す**（クライアントは件数を切らない）
- 一覧の応答が不正（`information_list` が配列でない）のときは**空と同じに読む**（取り直しの結果としては成功）。これは「失敗を空に見せる」ことになるので、型違いは警告をログに出す（`JsonReader` の既存の動き）

## 5. 端末の既読

### 5-1. 保存の方式（`LocalAuthTokenRepository` を手本にする）

| 項目 | 決めたこと |
| --- | --- |
| 保存先・ファイル | `storage_dir`（既定 `user://`）の下の **`information_read.json`**。1 ファイル |
| 形式 | `{"version": 1, "read_ids": [101, 102, 103]}`。`read_ids` は整数の配列（書くときは重複なし・昇順）。**秘密ではない**（トークンと違い、ログに出してよいが、出す必要も無い）。暗号化しない |
| 読み込み | `_init(storage_dir)` で**起動時に 1 回**読み、メモリの集合に持つ。以後の判定はメモリ（毎回ファイルを読まない）。UseCase・画面は常にメモリを見る |
| 書き込み | 変更があったときだけ、`.tmp` に書いて `rename_absolute` で確定（`_write_atomically`。書きかけで壊れない）。**失敗してもメモリには保持**して `push_warning`（この起動中は既読が効き、次回起動で未読に戻りうる） |
| ファイルが無い | 空の集合（すべて未読）。初回起動・アプリの削除後（引き継がない。要件の対象外） |
| **壊れたファイル** | JSON として読めない・辞書でない・`read_ids` が配列でない・`version` が 1 でない（将来の版）→ **空の集合として扱い、`push_warning` を 1 行出す**。**ファイルはその場で消さない**（次に既読を書くときに上書きされる）。落ちない。結果として、そのときは未読のバッジが出る（既読が失われた分。安全側。IN-P5）。配列の要素が数値でないもの・負数は**その要素だけ捨てる**（他は生かす） |
| 内容の上限 | 保存するのは一覧にあった ID だけ（5-3 の整理）。件数の上限は設けない（一覧は最大 40 件で、整理で減る。却下: 古い順に切り捨てる上限。整理があるので不要） |
| 端末単位 | アカウントを区別しない（お知らせは全員共通。別のアカウントでログインしても同じ端末なら既読を引き継ぐ。セッション切れでも消さない。3-4） |

契約（`InformationReadRepository`）: `is_read(id) -> bool`、`read_ids() -> Array[int]`、`mark_read(id) -> void`、`retain_only(ids: Array[int]) -> void`（一覧に無い ID を捨てる。変更があったときだけ書く）。テストは `storage_dir` を差し替える（`LocalAuthTokenRepository` のテストと同じ）。

### 5-2. 既読にする条件（N5）

- **本文が表示できたとき**（4-3 の定義）に、`InformationBody` が `displayed(id)` を出し、presenter が `MarkInformationReadUseCase.handle(id)` を呼ぶ。**取得中・失敗・本文が空・本文を閉じた後に来た応答では既読にしない**（N5。要件 F5 の「開いたとき」は「表示できたとき」と読む。人の確認は N5 で既定案どおり）
- 既読にしたら、一覧の該当行の「●」・該当タブの「●」を即時に更新する（取り直しは待たない）
- 一覧に無い ID（取り直しの競合などで既に一覧から消えたお知らせ）を既読にしても害は無い（次の整理で捨てられる）
- 既読の取り消し（未読に戻す）は無い（要件に無い）

### 5-3. 一覧に無い ID を捨てる条件（F7・仮置き）

`InformationReadRepository.retain_only(一覧の ID)` を、**一覧を置き換えるたび**（`ApplyLoginInformationUseCase`・`FetchInformationListUseCase`）に、**次の条件を満たすときだけ**呼ぶ:

- 置き換える一覧が **1 件以上**ある（**0 件の応答では捨てない**。サーバーの一時的な不具合で空が返ったとき、端末の既読を全部失って全部が未読に戻るのを避ける）
- 取り直しが成功した（失敗のときは何もしない）

捨てるのは「新しい一覧に無い ID」。**既知の割り切り（IN-P5）**: カテゴリごとに 10 件までの上限と公開期間の変更で、一度一覧から外れたお知らせが後で一覧に戻ることがありうる（例: 新しいお知らせの公開が終わって、古いものが 10 件に戻る）。その場合、整理で捨てた既読は戻らず**未読として再び出る**。起きる頻度は低いと見て許容する（仮置き。人の確認が望ましい）。却下: 整理をしない（要件 F7 は「適宜捨ててよい」で、捨てないとファイルが増える）、一覧から消えて 30 日後に捨てるなどの期限つき（サーバーの時刻に頼らず済ませたい。端末の時計は信用しない）。

### 5-4. 未読の判定

- お知らせの未読 = 一覧（メモリ）に在り、端末の既読に無い ID
- ホームのバッジ（`HasUnreadInformationUseCase`）= 一覧に未読が 1 件でもあるか。**数字は出さない**
- タブの「●」= そのカテゴリのお知らせに未読が 1 件でもあるか。「すべて」のタブは無い。未知のカテゴリのお知らせはどのタブの「●」にも効かない（ただしホームのバッジは一覧全体を見るので数える）

## 6. マスターデータ・アセット

- **マスターデータは引かない**（`master_data` に新しいテーブルの読み取りは足さない）。お知らせは sys DB の運用データで、マスターの版に載らない（overview 4.1）
- **ラベルはクライアントが固定で持つ**（人の決定。4 カテゴリ。1-5）。サーバーの値（コード）を `InformationText` の表で引く。コードの値はサーバーの定義で確定済み（`important`・`event`・`maintenance`・`bug`。`gacha` は廃止）。**応答にラベルは載らない**（コードだけ）ので、固定文字の表が唯一の出どころ（二重管理は無い。IN-P7）。未知のコードは「お知らせ」（落ちない）
- **新しいアセットは足さない**（既存の背景動画・月・テーマ・フォント・`casual_theme.tres`）。未読バッジは `StyleBoxFlat`（`home.tscn` 内）。絵文字は使わない
- `tools/prepare_release_project.py` の分類の変更は要らない（`contexts/`・`core/` は丸ごと INCLUDE。`core/presentation/html_to_bbcode.gd`・`core/data/http/document_url.gd` は `core/` の中）。S5 で `make check-release` を通す
- 本文の HTML は、サーバーの `api/public/information/`（開発・確認用）か CDN（本番）から取得する静的ファイル。クライアントに同梱しない

## 7. 確認手順（S5 で動画に撮る）

### 7-1. 前提

撮影の基本は `Nexus/docs/workflow/recording.md`（Movie Maker・1080x1920・540 幅に変換・PR は人がドラッグ&ドロップ）。**鍵（`NEXUS_CLIENT_SECRET`）が動画・コンソールに映らないようにし、PR の確認欄に 1 行入れる**（recording.md 1・3・4 節）。**サーバーの S3（実装・録画用シーダー・サンプル本文）のマージが前提**（overview 9 節）。

1. サーバーを `make up`。`make seed`、`make seed-recording` を済ませる（規約・ログインボーナスなど）。**お知らせは既定の `make seed-recording` に入らない**（サーバー設計 db.md 10 節。login の応答に一覧が載りホームのバッジが出て、他の撮影の画面が変わるため）
2. **お知らせを入れる**: サーバーのリポジトリで `make seed-recording-one SEEDER=RecordingInformationSeeder`（全員共通。プレイヤーの指定は不要。何度流しても同じ行数・同じ `id`）。撮り終えたら `make seed-recording-reset`（`[REC]` 付きの行が消える）。**他の撮影の前にはリセットする**
3. 本文の HTML はサーバーの `api/public/information/rec-sample-*.html`（3 種。許可タグだけ。S3 で置く）。**シーダーの行は 3 種を共用する**ので、行と本文の対応（どの行がどの種類か）は S3 のシーダーの README で確かめる（依頼 S3-2）
4. クライアントは端末の既読を持つので、**ケースの頭で既読を消す**（`--e2e-information-reset-read`。7-2）。`--e2e-reset`（新規ユーザー）は**撮影の最後にまとめる**（recording.md の注意）。お知らせは全員共通なので、ユーザーを替えても一覧は同じだが、端末の既読は残る点に注意

**サーバー設計（db.md 10.1 節）が決めた状態**（シーダーは `title` が `[REC]` で始まる行）:

| 種類 | 件数 | 内容 | 一覧に出るか |
| --- | --- | --- | --- |
| 公開中・`important` | 2 | `start_at` = 2020-01-01、`end_at` = NULL（無期限の 1 件を含む）。`display_order` は 100・50 | 出る |
| 公開前 | 1 | `important`。`start_at` = 2099-01-01 | 出ない |
| 公開終了 | 1 | `end_at` = 2020-01-02。**カテゴリはサーバー設計の db.md 10.1 節に合わせる**（元は `gacha`。廃止のため変わる。未確認） | 出ない |
| 上限超過 | 12 | `event`。公開中。`display_order` を 12〜1。タイトルは `[REC] イベント 01`〜`12` | **上位 10 件**（`display_order` 12〜3）だけ出る。残り 2 件は行が残るが出ない |
| 公開中・`maintenance` | 1 | `end_at` = NULL。**`url` が絶対 URL**（開発環境から外部に届かないので本文の取得に失敗する、という想定） | 出る（本文は取得できない想定） |
| 公開中・`bug` | 1 | `end_at` = NULL | 出る |

- 合計の行数はサーバー設計（db.md 10.1 節）に従う（ガチャの行を外した分だけ 20 行より減る。未確認）。**一覧に出るのは 14 件**（important 2 + event 10 + maintenance 1 + bug 1）。4 カテゴリすべてが出る。「0 件のカテゴリ」は無い。**全体 0 件の空表示は `seed-recording-reset` の後で撮る**
- **全体の並び**は `display_order` 降順 → `start_at` 降順 → `id` 降順（api.md 4.2 節）。シーダーは `display_order` をカテゴリをまたいで重ねる。**期待する全体の順は S3 のテストに表で書かれる**ので、クライアントのケースは行を**表示中のタブの行の番号（`#1` から。下の 7-2）**で指し、実際の順は `E2E:` の行（`order=`）で記録する（7-2。実行で確かめる。未確認）
- **シーダーに無く、クライアントの確認に必要な状態**は 9-3 の「S3 への依頼」にまとめた（絶対 URL の行が確実に失敗すること、ログイン後に足す行）

### 7-2. e2e ドライバーに足す引数（案）

`debug/e2e_driver.gd` の流儀に合わせる。**mailbox と同じく、解釈と操作を別ファイルに分ける**（`debug/e2e_information_plan.gd`・`debug/e2e_information_driver.gd`）。**お知らせは、一覧の表示順の番号 `#<n>`（1 始まり）か、タイトル全文で指す**（`sys_information_id` は環境で変わり、`url` は 3 種の共用で行を特定できない。ドライバーは画面の行から探す。行は `item`〔`title` を含む〕を外から読める）。

| 引数 | 動き |
| --- | --- |
| `--e2e-open-information[=button\|direct]` | ホームからお知らせ画面を開く（2-4）。以下のお知らせの引数はこれが必要。`--e2e-open-mailbox`・`--e2e-open-login-bonus` とは併用不可 |
| `--e2e-information-reset-read` | **端末の既読を空にする**（`AppContext` の `debug_information_read_repository()` 経由。`debug_auth_token_repository()` の前例）。ドライバーの起動時（login の前）に行い、ホームのバッジの判定の前に効かせる |
| `--e2e-information-mark-all-read` | **ホームのシーンの根がツリーに入った時点**（`node_added` で `scene_file_path == SceneRouter.HOME_SCENE` を 1 回だけ見る。**`HomePresenter._ready` より前**）に、メモリの一覧の全 ID を `MarkInformationReadUseCase` で既読にする（デバッグ用。差し込みは、トークンを壊す既存の `_on_node_added`〔規約画面の入場で 1 回〕と同じ作りで、`get_tree().node_added` に**別のハンドラーを**この引数があるときだけ接続する。**実物の `e2e_driver.gd` を読んで確かめた**: 接続は `_ready` の「3. トークンを不正値にする」の節で行われ、`node_added` はノードが木に入る時点（`_ready` の前）に出る。ホームへ着く時点で login は済んでいるので、メモリの一覧は入っている。ホームの `_ready` が `reload()` でバッジを決めるので、その前に既読にすれば最初のバッジから消えている。**`node_added` が `_ready` より前に来ることは Godot の仕様の理解で、本物のホームでの実行は未確認**〔S5 で確かめる〕。**絶対 URL の行は本文が取れず、操作では全件を既読にできない**ため、バッジが消えた状態と保持を撮るのに使う。ケース E） |
| `--e2e-information-tab=<カテゴリ>` | 画面が出たあと、dwell 後にそのタブをクリック（`important`・`event`・`maintenance`・`bug` の 4 つだけ。`all`・`gacha` は不正で `E2E_RESULT: FAIL bad-information-arg bad-tab all`（`gacha` も同様））。**指定しなければ既定の「重要」のタブで開く** |
| `--e2e-information-open=<指定>[,<指定>...]` | その行をクリックして本文を開き、**dwell 待ってから「戻る」**。カンマ区切りは順に繰り返す。`<指定>` は `#<n>`（**今選んでいるタブに表示されている行の、先頭から数えた番号**。全体の番号ではない。別のタブの行は `--e2e-information-tab` でそのタブを選んで指す。タブの指定は 1 つだけなので、複数のカテゴリを 1 回の実行で開くにはタイトル全文で指す）かタイトル全文。本文が失敗したら、`E2E: information body=... state=error` を出して dwell し、「戻る」 |
| `--e2e-information-retry` | 取り直しの帯、または本文の失敗の「再試行」を 1 回クリックする（出ていなければ何もしない） |
| `--e2e-information-scroll-end` | 本文を開くたびに、本文の `ScrollContainer` を最下部へ動かし、dwell する（長い本文。ケース H） |
| `--e2e-information-wait=<秒>` | 次の操作の前に、その秒数だけ待つ（待つ間にサーバー側でお知らせを足す。ケース G） |
| `--e2e-information-back` | 操作が済んだあと一覧の「戻る」をクリックしてホームへ戻る（ホームのバッジを `E2E_RESULT` で確かめる） |
| `--e2e-information-fail=<種別>@list` | `POST /information/list` の応答だけを偽の失敗にする（種別は 503 / 409 / 429 / network）。**対象は `list` だけ**（`@` が無い・不明は起動直後に `E2E_RESULT: FAIL bad-information-arg <理由>`〔コード 1〕）。回数は既存の `--e2e-fail-count`（**login・ログインボーナス・メールと共有**。単独で使う）、`--e2e-fail-skip` も共有。**login（`/auth/login`）は対象に含めない**（login の応答の一覧は本物を使う）。本文の取得（`ApiClient.download`）は偽の失敗にできない（0 節 l）ので、**絶対 URL の行**（失敗する想定）で作る |
| （出力） | 画面が落ち着いたら `E2E: information rows=<件数> order=<タイトルをカンマ区切りで表示順に> unread=<未読の件数> tab=<選択中> banner=on\|off` を出す。ホームに戻ったときの終了行（`E2E_RESULT: OK ...`）の末尾に `info_badge=on\|off`（`NoticeBadge.visible`）を足す。本文を開いたら `E2E: information body=<タイトル> state=shown\|error` を出す |

### 7-3. ケース（動画 1 本 1 ケース。期待結果は要件の体験の番号に対応）

サーバーの前提は 7-1（`RecordingInformationSeeder` を流した直後）。引数は `--e2e-dwell=2` を共通で付ける。**どのケースも、頭に `--e2e-information-reset-read` を付ける**（指定がある場合を除く）。

| # | 前提・操作（引数） | 期待結果 |
| --- | --- | --- |
| A | 一覧と未読バッジ（体験 1）: `--e2e-information-reset-read --e2e-open-information` | **ホームの時点で「お知らせ」ボタンに赤い丸のバッジ**（数字なし）が出ている（`info_badge=on`）。ボタンを押すと、**既定の「重要」のタブが選ばれて開き**、一覧に **重要の 2 件**（公開前・公開終了は出ない。`E2E:` の `rows=2 tab=important`）。2 行とも「●」。タブは 4 つ（「重要 ●」「イベント ●」「メンテナンス ●」「不具合 ●」。「すべて」は無い）。ヘッダー右の「更新中…」が取り直しの後に消える。各行は `カテゴリ｜YYYY/MM/DD`（UTC の日付）。左端の帯がカテゴリごとの色。**並びは `order=` の行を、S3 のテストの期待の順（重要の 2 件の相対順）と照合する**（サーバーの順のまま。クライアントは並べ替えない） |
| B | タブの切り替えと件数の上限（体験 1。人の決定）: `--e2e-information-reset-read --e2e-open-information --e2e-information-tab=event`（別の動画で `maintenance`・`bug`。`important` は A） | `event` → **10 件**（12 件のうち `display_order` 12〜3。クライアントは返った分をそのまま出し、切らない）。`important` → 2、`maintenance` → 1、`bug` → 1（`E2E:` の `rows=` と `tab=`）。**絞り込みはクライアントで行う**（`POST /information/list` を追加で呼ばない。サーバーのログで確かめる）。タブの中も、サーバーの順を保つ。一覧に出る 14 件は 4 つのタブの件数の合計（2＋10＋1＋1） |
| C | 本文と既読（体験 2・3）: `--e2e-information-reset-read --e2e-open-information --e2e-information-open=#1`（既定の「重要」のタブの 1 行目） | 本文の画面に、タイトル・`カテゴリ｜日付`・本文（**サンプル 3 種のどれか**。S3 の対応表で確かめる）。「戻る」で一覧に戻ると、**重要の 1 行目の「●」が消え**、「重要 ●」のタブは**残る**（`important` は公開中 2 件。db.md 10.1 節。もう 1 件が未読）。ほかのタブは「●」のまま |
| D | 全件を開く・取得に失敗した行は既読にならない（体験 2・3。N5・F8・絶対 URL）。**`#n` は表示中のタブの行の番号なので、カテゴリごとに実行する**（各実行に `--e2e-open-information` を付ける。`--e2e-information-reset-read` は最初の実行だけ付け、続けて流す。既読は端末に残る）: ① `--e2e-information-reset-read --e2e-open-information --e2e-information-open=#1,#2`（重要）② `--e2e-open-information --e2e-information-tab=event --e2e-information-open=#1,#2,#3,#4,#5,#6,#7,#8,#9,#10` ③ `--e2e-open-information --e2e-information-tab=maintenance --e2e-information-open=#1 --e2e-information-back` ④ `--e2e-open-information --e2e-information-tab=bug --e2e-information-open=#1 --e2e-information-back` | **13 件は本文が表示され、既読になる**（サンプル 3 種の見出し・段落・リスト・太字・リンク〔水色〕・区切り線が崩れない。Q7）。**`maintenance` の行（絶対 URL）は ③ で本文の取得に失敗**し、本文の領域に `ErrorMessages` の文＋「再試行」が出る（`state=error`）。戻ると**その行の「●」と「メンテナンス ●」は残り**、ホームへ戻っても**バッジは出たまま**（`info_badge=on`。③ ④ の終了行。`maintenance` が未読のまま残るため）。**URL の解決（絶対 URL はそのまま、相対パスは origin に付ける）は動画では区別できない**（`ApiClient.download` は名前解決の失敗を NETWORK、HTTP 200 以外を SERVER_ERROR に分けるだけで、どの URL に行ったかは文に出ない）。**`DocumentUrl.resolve` の単体テストで確かめる**（8-1）。失敗が即時か、タイムアウトまで待つか（`ApiClient.DEFAULT_TIMEOUT`）は実行して確かめる（動画の長さに影響）。**環境が外部に届くと、絶対 URL の本文が取れてしまい、この動画が成り立たない**（S3 への依頼 S3-1） |
| E | 既読の保持とバッジの消灯（体験 3）: ① `--e2e-information-reset-read --e2e-information-mark-all-read --e2e-open-information --e2e-information-back` ② **クライアントを再起動して**（`--e2e-information-reset-read`・`--e2e-information-mark-all-read` なし）`--e2e-open-information` | ①: ホームの時点で**バッジが出ていない**（`info_badge=off`）。一覧（既定の「重要」の 2 行）の「●」と全タブの「●」が無い。② **再起動後もバッジが無く**、重要の 2 行は「●」なし・タブの「●」も無い（端末の既読が残る。他のタブは `--e2e-information-tab` で確かめる）。**全件を実操作で既読にする経路は、`maintenance` の行が開けないため撮れない**（デバッグ引数で代える。実操作の既読は C・D と単体テストで確かめる） |
| F | 取り直しの失敗（一覧は残る。F8・体験 4）: `--e2e-information-reset-read --e2e-open-information --e2e-information-fail=network@list --e2e-information-retry`（別の動画で `503@list`・`409@list`） | 画面を開くと **login の一覧がそのまま出ており**（重要の 2 行）、取り直しが失敗して帯（`ErrorMessages.text` の文。通信断なら「通信できませんでした。電波の良い場所でお試しください」）＋「再試行」が出る（**行は消えない**）。再試行で成功し、帯が消える（行は同じ）。`503` では帯の文がメンテナンスの文、`409` では「処理中です…」の文（サーバーは `player.lock` の待ち 5 秒で 409 を返す。偽の失敗で代える） |
| G | ログイン後に公開されたお知らせ（体験 3。人の決定）: `--e2e-information-reset-read --e2e-open-information --e2e-information-wait=40`。**待つ間（40 秒以内）に別の端末でお知らせを 1 件足す**（手作業。足し方は S3 への依頼 S3-3） | ホームのバッジは**ログイン直後のまま**（足しても、ホームでは変わらない）。待った後にボタンを押して一覧を開くと、**取り直しの後で足した行が現れ「●」が付く**（足した行のカテゴリが `important` なら、既定の「重要」のタブで `rows=3`。他のカテゴリなら、そのタブの「●」が付き、`--e2e-information-tab=<そのカテゴリ>` でそのタブの件数が 1 増える。足す行のカテゴリは S3-3 で決める。login の一覧には無かった行）。撮り方: 待ち区間は録画から切ってつなぐ（recording.md の流儀。切ったことを PR に書く） |
| H | 長い本文のスクロール: `--e2e-information-reset-read --e2e-open-information --e2e-information-tab=<その行のカテゴリ> --e2e-information-open=<長い本文の行> --e2e-information-scroll-end` | 本文が縦にスクロールし、最下部の段落が見える。**スクロール中も画面の枠・戻るボタンが崩れない**。戻るで一覧へ。長い本文（段落が十数個。db.md 10.1 節の②）の行は S3 の対応表で指す（依頼 S3-2） |
| I | 空（体験 4）: `make seed-recording-reset` の後（お知らせの行が無い）に `--e2e-information-reset-read --e2e-open-information` | ホームにバッジが**出ていない**。既定の「重要」のタブが選ばれ、一覧の領域の中央に「お知らせはありません」（一覧全体が 0 件なので、**どのタブを選んでも**同じ文。「このカテゴリの…」ではない）。タブは出る。「このカテゴリのお知らせはありません」は、一覧全体は 1 件以上あり、選んだカテゴリだけが 0 件のとき（単体テストで確かめる。シーダーの状態には無い） |

- **セッション切れ（401 の refresh 失敗）は動画のケースにしない**: `debug/e2e_driver.gd` の `_on_node_added` はトークンを**規約画面がツリーに入った時点**で壊すため、お知らせ画面に着く前に login が 401 になり、取り直しで起こす手段が無い。**単体テスト（偽のルーター・偽の UseCase）で確かめる**（8-1）。動画では確かめていない（9-4 の未確認に載せる）
- ケース G は手作業を含む（待つ間に別端末でシーダーなどを流す）。自動で足す方法（ドライバーがサーバーを操作する）は採らない
- 上限の動作の正本はサーバーのテスト。ケース B はクライアントが切らないことの確認
- **録画で、画面の値をコマで 1 つずつ目視する**（review-checklists S5。ラベルが幅 0 に潰れない・「●」が出る行と出ない行が既読の状態と合う・カテゴリのラベルと帯の色が合う・日付が行の値と合う・本文の見出し・リスト・リンクが崩れない・ホームのバッジの出る・消える）。`ffmpeg -ss` で、A（一覧とホームのバッジ）・C（本文）・D（本文の失敗と戻った一覧）・E（消灯したホーム）・F（帯）のコマを抜く
- **PR の画面の静止画**は、人が見た目を確定するワイヤーの確認用に、一覧（A）・本文（C）・空（I）・取り直しの失敗の帯（F）・ホームのバッジ（A・E）を撮る

### 7-4. その他の確認（動画以外）

- **単体テストで確かめる**（e2e のドライバーがヘッダー・ファイルの中身を見られないため）: ① `POST /information/list` の呼び出しに**冪等キーが無い**（`InformationListApiRepository` のテスト。偽の `ApiClient` が `options` を記録する）、本文は `{}` ② 既読のファイルの読み書き（5-1。壊れたファイル・`version` 違い・要素の型違い）③ 一覧の整理の条件（5-3）④ 本文の失敗で既読にならない（presenter）
- `make check-quiet`（依存方向 → lint → format → テスト → 複製の起動）。`make check-release-quiet`
- 実機の確認（**未確認のまま PR に書く**）: スクロールとタップの見分け（行・本文のリンク）、Android の戻る操作、実機の安全領域、本文のリンクが外部ブラウザで開くこと、60fps（50 行の一覧。全行を作る方式。仮置き IN-P12）、ホームのバッジの位置（実機の端末）

## 8. テスト・実装の段取り・ドキュメント

### 8-1. 追加・変更するテスト（GdUnit4。観点。`make check-quiet` を通す）

「前提 → 操作 → 期待」をテストごとに書く（coding-standards の規約）。偽の Repository は `tests/unit/contexts/information/domain/fake_information_repositories.gd` に置く。

**core（移動・切り出し）**
- `HtmlToBbcode` のテストを `tests/unit/core/presentation/` へ移す（中身は変えない）。`DocumentUrl.resolve`: 絶対 URL・`/` 始まり・`//` 始まり・空・不正（既存の `agreement_document_http_repository_test` の `resolve_url` のケースをそのまま移す）。`AgreementDocumentHttpRepository.resolve_url` は委譲（既存のテストが通る）
**data**
- `InformationListResponse`（固定の JSON を入力に）: 正常 / `information_list` が空・null・キー無し・配列でない / 要素が辞書でない・ID が無い行は捨てて他は読む / **ID の重複は最初の 1 件** / `title`・`category`・`url`・`start_at` の null・欠落・型違い（`published_at` は読まない）/ 未知の `category` でも落ちない / `end_at`・`display_order` を読まない / **サーバーの順を保つ**（並べ替えない）
- `InformationListApiRepository`（偽の `ApiClient`）: `POST /information/list`・本文 `{}`・**冪等キー無し**・`ApiResult` の失敗が `AppError`（`kind` が保たれる）
- `InformationBodyHttpRepository`: URL の解決（相対は origin に付く）・不正な URL は通信せず LOCAL・200 以外・通信断・本文が空白だけは PARSE（偽の `ApiClient.download`）
- `LocalInformationRepository`: 置く・読む・空にする
- `LocalInformationReadRepository`（`storage_dir` を差し替え）: 無いファイル → 空 / `mark_read` で書かれ、**作り直したインスタンスで読める** / 壊れたファイル（JSON でない・辞書でない・`read_ids` が配列でない・`version` 違い）→ 空・落ちない・**ファイルを消さない** / 要素の型違い・負数は捨てて他は生きる / 書き込みの失敗（書けないディレクトリ）でもメモリには効く / `retain_only` は変更があるときだけ書く / 重複なし・昇順で保存
- `LoginResponse`: `information_list` が有る・無い・null・配列でない・非辞書の要素 / **既存の項目の読み方が変わらない**（既存のテストが通る）
**domain**
- `InformationItem.from_dict`（4-4 の表の全行）
- `ApplyLoginInformationUseCase`: 辞書の配列からメモリに置く / 無い・空はメモリを空に / 1 件以上なら `retain_only` を呼ぶ・**0 件では呼ばない**
- `FetchInformationListUseCase`: 成功でメモリを置き換える（**0 件でも置き換え**、`retain_only` は 1 件以上のときだけ）/ 失敗でメモリを変えない・`error` をそのまま返す
- `GetInformationListUseCase`・`HasUnreadInformationUseCase`: 既読の有無で `is_unread`・バッジの真偽 / 一覧が空 → 偽 / 順序を変えない
- `MarkInformationReadUseCase`・`FetchInformationBodyUseCase`: 呼び出しの受け渡し
- `LoginUseCase`: 成功で `ApplyLoginInformationUseCase` を呼ぶ（辞書を渡す）・**login が失敗したら呼ばない**・既存の動きが変わらない
**presentation**
- `InformationText`: カテゴリのラベル・色（未知は「お知らせ」・灰）、日付の整形（正常・空・形式違い・時刻つき）、タブの文字（「●」の有無）
- `InformationRow`: 未読・既読・タイトル空・カテゴリ未知・日付なし・**ラベルが幅 0 に潰れていない**（`size.x > 0`。review-checklists）
- `InformationBody`（偽の UseCase。シーンを作る）: 読み込み中 → 表示（`displayed` が 1 回だけ出る）/ 取得失敗で `ErrorView`（`displayed` を出さない）/ **変換結果が空は失敗扱い・`displayed` を出さない** / 再試行で取得をやり直す・連打で 2 本目を送らない / **取得中に閉じて、後から来た応答を捨てる**（`displayed` を出さない）/ リンク: http / https だけ `shell_open`（`javascript:` などは呼ばない）
- `InformationListView`（単体）: カテゴリで絞る（順序を保つ・未知のカテゴリは出ない・既定は「重要」）・`#n` とタイトルでの行の指定・`mark_read` で未読が減る・行とタブの押下の伝播
- `InformationPresenter`（偽の UseCase。シーンを作る）: 開いた直後に login の一覧を出す（読み込み画面を挟まない）・取り直しを 1 回呼ぶ / 取り直しの成功で行が差し替わる / **失敗しても行を残して帯を出す・再試行で成功すると帯が消える** / 0 件のとき失敗は空の文ではなく中央の失敗 / 空（カテゴリあり・なし）の文 / タブで絞り込み（サーバーを呼ばない・順序を保つ・未知のカテゴリはどのタブにも出ない・既定は「重要」・タブは 4 つ。廃止した `gacha` の行・未知のカテゴリの行は応答に来てもどのタブにも出ない）/ 行のタップで本文 → `displayed` で既読 → 行・タブの「●」が消える / 本文の失敗では「●」が残る / 取り直し中も本文を開ける / セッション切れでタイトルへ（偽のルーター）/ 画面を離れたあとの応答で落ちない（`is_inside_tree()`）
- シーンの検査: 行・装飾の `mouse_filter`（ラベル・帯は `IGNORE`・本文のパネルは `STOP`）、1080x1920 と 720x1280 で全体が画面に収まる（ホームのレイアウトテストの方式）
- `SceneRouter`: `INFORMATION_SCENE` が実在する
- e2e（`E2eInformationPlan`）: 引数の解釈（不正は理由つきのエラー）・偽の失敗の数え方（`/information/list` だけ・`--e2e-fail-count`・`--e2e-fail-skip`）・出力の書式
- 追加（画面状態の抜けの分）: **一覧の「戻る」を連打しても `goto_home()` が 1 回**（偽のルーター）/ **本文のパネルが開いている間に取り直しが `SESSION_EXPIRED` → パネルが閉じ、文が出て、2 秒後にタイトルへ**（偽のルーター・偽の UseCase。**セッション切れは動画では確かめない**。7-3）
- **ホーム**: 2-3 の変更
- **依存方向**: `make check-deps`（本物のファイルで P1・P2・X1・Da1・N1 に違反しないこと）

### 8-2. 実装の段取り

**2 つの PR に分ける**（仮置き。人の確認待ち）。S5 は画面があるので、動画つき。

| PR | 内容 | サーバー・動画 |
| --- | --- | --- |
| S5-1（`feature/information-data-domain`） | **core への移動**（`HtmlToBbcode`・`DocumentUrl`。`agreement` は委譲・参照先だけ変更）、`contexts/information/` の domain・data（`InformationItem`・Repository 4 つ・UseCase 6 つ・Response・`LocalInformationReadRepository`）、**login の応答の取り込み**（3-4。`LoginResponse`・`LoginDataResult`・`LoginUseCase`）、`AppContext` の組み立て（`_on_session_expired` の追記を含む）、単体テスト。**画面・入口・ドライバーは入れない** | 不要（偽の通信層）。動画なし。サーバー設計（S2）はマージ済みで項目名は確定済み。login の応答にキーが無くても動く（空として扱う） |
| S5-2（`feature/information-screen`） | presentation（一覧・行・本文・`InformationText`）、`SceneRouter.goto_information()`、**ホームのお知らせボタンの接続とバッジ**（2-1）とホームのテスト・home-player-info の設計への追記（2-2・2-3）、e2e ドライバーの引数（7-2）、ドキュメント（8-3）。**動画（7-3 のケース）** | 必要（サーバーの S3＝録画用シーダー・本文のファイルのマージが前提）。**人が静止画で見た目を確定してから撮る** |

却下: 1 つの PR（core の移動・login の変更・画面・ホーム・ドライバーが 1 つで、レビューが大きく、規約への影響の確認と画面の見た目が混ざる）。分けると S5-1 で規約・login への影響（既存のテスト）だけを先に見られる。

### 8-3. 変更するドキュメント（実装 S5 で行う。ここでは一覧だけ）

| 文書 | 更新 |
| --- | --- |
| `docs/design/home-player-info/client_design.md` | 2-2 の追記 |
| `.claude/architecture.md` | 階層の contexts の一覧に `information/`、`core/presentation/` に `html_to_bbcode.gd`、`core/data/http/` に `document_url.gd`、10 節の画面の流れの表に「お知らせ」と、「規約の閲覧」の行の `HtmlToBbcode` の場所を直す。移動の経緯 |
| `.claude/api.md` | `POST /information/list`（冪等キーなし。項目はサーバーの api.md を指し複製しない）、login の応答の `information_list`、本文は API でなく静的ファイル（認証なし。規約と同じ） |
| `.claude/implementation-history.md` | この機能の経緯（規約の部品を core へ移したこと） |
| `CLAUDE.md`・`docs/ASSETS.md` | 変更なし（コマンド・アセットは増えない） |
| `Nexus/docs/workflow/recording.md`（Nexus 側。別の PR） | お知らせの e2e 引数（7-2）と、お知らせのシーダーの手順（7-1）への追記 |
| `Nexus/docs/progress/information/progress.md`（Nexus 側） | S4 の行を更新（司令塔の作業） |

## 9. 未解決点と仮置き

AI の仮置きはすべて人の確認待ち。決定ではない。

### 9-0. サーバー設計（S2）との対応（確定）と、残る依頼

| 項目 | サーバーの確定値（api.md・db.md） | クライアントの扱い（この設計） |
| --- | --- | --- |
| 応答のキー | login のトップレベル `information_list`、`POST /information/list` の応答も `information_list`（同じ項目） | 4-4。login 経由は辞書のまま `ApplyLoginInformationUseCase` へ（3-4） |
| 項目 | `sys_information_id`（int）・`title`・`category`・`url`・`display_order`・`start_at`・`end_at`（null = 無期限）。**`published_at` は無い** | `end_at`・`display_order` は読まない。公開日は `start_at`（UTC の日付を切り出す。IN-U4） |
| カテゴリ | `important`・`event`・`maintenance`・`bug`（確定。`gacha` は人の指示で廃止。I18）。ラベルは返らない | 固定文字の表（1-5）。未知は「お知らせ」 |
| 並び・件数 | 応答全体が `display_order` 降順 → `start_at` 降順 → `id` 降順（Q6 は仮置き）。カテゴリ別に最大 10 件・全体で最大 40 件 | 並べ替えない。タブの絞り込みも順を保つ |
| 冪等 | `list` は**付けない・送ってはならない**。login は既存どおり付ける（再送で古い一覧が最大 24 時間返りうる） | 4-1。`ApiClient` は渡したときだけ付けることを確認済み |
| 排他・エラー | `player.lock` を通り、待ち 5 秒で 409。503（メンテナンス・ロック置き場）。業務エラーは無い | 取り直しの失敗（帯＋再試行）。4-2 |
| お知らせの読み取りの失敗（N12） | **決定**: 失敗しても login は成功し、`information_list` は空で返る。クライアントの変更は不要。障害中は一覧が空に見え、バッジは出ない（4-2・IN-U9） | 同左 |
| 録画用シーダー | `RecordingInformationSeeder`。出るのは 14 件（ガチャの行を外した。行数はサーバー設計に従う）。既定の `make seed-recording` には入れない。本文は `rec-sample-*.html` の 3 種を共用。`maintenance` の 1 行だけ絶対 URL | 7-1・7-3 を組み直した |
| N2・N10（`start_at`・`end_at`）・N12・Q6 | N2・N10・N12 は人の決定済み。Q6 は仮置きのまま | クライアントの設計には影響しない（N12 は 4-2 に記載のみ。サーバーの login の読み取りがトランザクション外になったことも影響しない） |

**S3 への依頼**（サーバー設計に無く、クライアントの確認手順に要る。S3 の担当が受けるか、クライアントが手順を変えるかを決める）:

| # | 依頼 | 理由 |
| --- | --- | --- |
| S3-1 | **絶対 URL の行の `url` は、開発環境からも CI からも確実に解決できないホスト（例: 予約済みの `.invalid` ドメイン）にする**。`example.com` のような実在するホストにしない | 実在するホストは 200 や 404 の HTML を返しうる。200 なら本文が取れて既読になり、ケース D（取得失敗で既読にならない）が成り立たない。失敗が即時（名前解決の失敗）になる点でも都合がよい |
| S3-2 | **シーダーの README に、各行（タイトル）と本文のサンプル（3 種のどれか）の対応表を書く**。**長い本文の行が分かること** | 行が 3 種を共用するので、クライアントのケース C・D・H が、どの行でどの本文が出るかを知る必要がある |
| S3-3 | **ログイン後に公開する 1 行を足す手段**（任意）: 例 `RecordingInformationAddSeeder`（`[REC]` 付きの 1 行を `updateOrInsert`。`seed-recording-reset` で消える）。無ければ、ケース G は手で SQL を流す手順にする | ケース G（ログイン後に公開されたものは一覧を開き直すまで反映されない）。サーバー設計の録画用の行には含まれない |
| S3-4 | 録画用シーダーの 12 件のイベントのうち、**どの通し番号が上位 10 件に入るか**を README に書く（`display_order` の振り方〔01 が 12 か 1 か〕） | ケース B の期待結果の照合 |

### 9-1. 人の確認が望ましい（overview の N4・N5・F7 ほか）

| # | 内容 | 既定案（仮置き） | 影響 |
| --- | --- | --- | --- |
| N4（overview） | 規約の描画・URL の解決の共有 | `HtmlToBbcode` を `core/presentation/` へ、URL の解決を `core/data/http/` の `DocumentUrl` へ移す（3-1。**3-3 で違反を確認済み**）。`agreement` からは委譲・参照先の変更だけ | 規約の既存のコード・テストの置き場が変わる（動作は変えない）。人が却下する場合、`information` に複製する（却下した案 ①）か、`agreement` に公開 UseCase を足す（②）になる |
| N5（overview） | 本文の取得に失敗したとき | 既読にしない。**表示できた時点（BBCode が空でなく画面に入れた）で既読**（5-2） | 要件 F5 の「開いたとき」の読み方 |
| F7（要件） | 一覧に無い既読 ID の整理 | 一覧を置き換えるたび、**新しい一覧が 1 件以上のときだけ**捨てる（5-3）。一度外れて後で戻ったお知らせは未読に戻りうる | 既読のファイルが増えない代わりに、まれに既読が失われる |
| IN-P2・IN-P15（要件に無い表示の追加） | **未読のあるタブの「●」**と、**ヘッダーの「更新中…」**は、要件にない追加の表示（要件の F6 はホームのバッジの数字なしだけを決めている）。IN-P2 の仮置き | 人の確認が要る。要らなければタブの文字を「<ラベル>」だけにし、「更新中…」を出さない（取り直しの帯・動作は変わらない） |
| N7（overview） | ホームのボタンが 4 つになる | この設計では `NavRow` を変えない。**お知らせのボタンの見た目を変えず、バッジの出し入れだけ足す**（1-6）。4 つ目を足す機能が 2 行にするか決める | 4 つ目の機能の設計に委ねる |

### 9-2. この設計で新しく出た仮置き

| # | 内容 | 既定案（仮置き） | 理由 |
| --- | --- | --- | --- |
| IN-P1 | 画面の構成・サイズ・色・文言（1 節の全部） | 1 節のとおり。**人がワイヤー（静止画）で確定する** | recording.md の前提 |
| IN-P2 | カテゴリの見せ方 | メールに揃えて**タブ（4 カテゴリ。「すべて」は人の指示で無し）**。クライアントで絞り込み、順序は崩さない。未読のあるタブに「●」（数字なし）。画面を離れると保持しない | 4 カテゴリで横幅に収まりやすい。見出しで区切る案は、サーバーの順（カテゴリ順とは限らない）を崩すので却下 |
| IN-P3 | 本文の見せ方 | 同じシーンの上に重ねる全面のパネル。戻る → 一覧 | `SceneRouter` が引数を渡せない |
| IN-P4 | 未読バッジの見た目 | 塗りの赤い丸（48x48・数字なし）。未読が無いとき**非表示**（既存の輪郭だけの円をやめる） | 「ある・無い」が一目で分かる。メールの枠は触らない |
| IN-P5 | 既読の保存・壊れたファイル・整理 | 5-1・5-3 のとおり（空として扱い、消さない。一覧が 1 件以上のときだけ整理） | 安全側（誤って既読を失うより、未読が出る方を選ぶ） |
| IN-P6 | 取り直しの失敗の見せ方 | 一覧が 1 件以上なら帯＋一覧を残す。0 件なら中央の失敗（空の文を出さない） | 「取れていない」を「無い」に見せない |
| IN-P7 | カテゴリのラベルをクライアントの固定文字にする | 4 種を `InformationText` に持つ（サーバーの表示ラベルは使わない） | 人の決定（固定文字）。サーバーの値が決まったら合わせる |
| IN-P8 | 本文に「ブラウザで開く」を出さない | 出さない | 要件に無い（規約は同意に必要な逃げ道） |
| IN-P9 | 既読はアカウントを区別しない（端末単位）。セッション切れで消さない | そのまま | お知らせは全員共通・既読は端末の持ち物 |
| IN-P10 | login から information へ辞書のまま渡す | `ApplyLoginInformationUseCase` が辞書の配列を受ける（3-4） | 他コンテキストの型を参照できない。`ApplyLoginDataUseCase` の前例 |
| IN-P11 | パネルの色・角丸をメールと別に持つ | `InformationText` に同じ値を持つ（二重管理） | 他コンテキストの presentation を参照できない（P2）。共通化は見た目の調整が落ち着いてから |
| IN-P12 | 一覧は全行を作る（遅延生成・仮想化をしない） | まず全行（最大 40 件） | 上限がある。重ければ見直す |
| IN-P13 | 本文を開くたびに取得する（キャッシュしない） | そのまま | 要件 F3。本文の書き換えは `url` の差し替えで反映する（Q2） |
| IN-P14 | PR を 2 つに分ける | データ・ドメイン・login・core の移動と、画面（8-2） | レビューの大きさ |

### 9-3. 新しく出た未解決点（人の判断・調査が要る）

| # | 内容 | 状態 |
| --- | --- | --- |
| IN-U1 | **解決済み**: サーバー設計（S2）が確定した（項目名・カテゴリの値・並び・件数・冪等・排他・日付の形式）。9-0 に対応表。**残る確認**: 全体の並び（Q6 はサーバーでも仮置き。`display_order` 降順 → `start_at` 降順 → `id` 降順）が画面として自然か（人がワイヤーで確かめる） | 閉じた（確定値に直した） |
| IN-U2 | **サーバー設計の録画用シーダー（出るのは 14 件）に合わせてケースを組み直した**（7-1・7-3）。サーバー設計に無い状態は **S3 への依頼**（下の S3-1〜S3-3）として出す | 依頼（下） |
| IN-U3 | サンプル本文（`api/public/information/rec-sample-*.html`）が静的に配信されるか。絶対 URL の行（`maintenance`）の本文が**確実に取得に失敗するか**（失敗が即時か、タイムアウトまでか） | **未確認**（サーバー db.md 10.1 節も `curl` での確認を S3 に回している）。ケース D の前提 |
| IN-U4 | 日付の表示: サーバーの日時は **UTC**（`Y-m-d H:i:s`）。クライアントは `start_at` の先頭の日付をそのまま「YYYY/MM/DD」で出し、時差の変換をしない。**日本時間の 0〜9 時台に公開したものは 1 日前の日付に見える** | 人の確認が望ましい。変換するなら、端末のタイムゾーン（`TimeZoneSource`・`ServerDatetime` の前例）を使う別の変更。**仮置きは変換しない** |
| IN-U5 | `HtmlToBbcode` の `RichTextLabel` を `ScrollContainer` に入れたとき（`fit_content`）、**長い本文・リンクのタップが実機で期待どおり動くか**。お知らせの本文が崩れないか（Q7） | **未確認**。S5 で実行して確かめる（動画 C・J と実機） |
| IN-U6 | 取り直しが login と別の通信になる**二重取得**（login で受け取った直後に同じ内容をもう一度取る）。**サーバーも「再取得用に残す」を仮置きにしている**（api.md 4 節）。要らなくなれば、画面を開いたときの取り直し・帯・「更新中…」が不要になる | 人の確認（Q5 の仮置き）。この設計は取り直しがある前提 |
| IN-U7 | 録画用シーダーは sys の行だけを入れる（db.md 10 節）ので、メールのような「録画用の版に mst が無い」問題は無い見込み。`make seed-recording-reset` での削除は S3 | 未確認（S3） |
| IN-U8 | 絵文字・実機のタッチ操作・安全領域・Android の戻る | 実機は**未確認**（7-4） |
| IN-U9 | **解決済み（N12。人の決定 2026-12-05）**: お知らせの読み取りが失敗しても login は成功し、`information_list` は空で返る。クライアントの変更は不要。障害中は一覧が空に見え、バッジは出ない | 閉じた（サーバー設計の修正は別ブランチで、マージ待ち） |

### 9-4. 確かめたこと・確かめられなかったこと

**コードで確かめた**: 0 節の a〜m（ホームの `NoticeButton`・`NoticeBadge` の枠と未接続、`NavRow` の 3 つ等幅、`LoginResponse`・`LoginUseCase`・`LoginDataResult`・`ApplyLoginDataUseCase` の形、`LocalAuthTokenRepository` の保存と読み込み、規約の取得・描画の部品とその置き場、`ApiClient`・`ErrorView`・`ErrorMessages`、mailbox の画面とドライバー）。**依存方向は、複製に雛形を置いて `tools/check_dependencies.py --root` を実行して確かめた**（3-3。移す前の置き方で違反が出ること、移した後と UseCase 経由の置き方で違反が出ないことの両方）。

**サーバー設計との関係（確認）**: N12（お知らせの失敗でも login は成功し空の一覧）・N10・N2 は人の決定済み。クライアントの変更は要らない。サーバーの該当修正（api.md 2.3 節）は本書の執筆時点で別ブランチ（未マージ）。

**確かめていない（未確認）**: ① サーバーの実機の応答（HTTP 経由。サーバー設計は読んだが S3 の実装はまだ無く、応答の実物・サイズ・並びは未確認。IN-U1 の残り）② 画面の実際の描画・レイアウト（この設計はコードを書かないので、ワイヤー用の仮置きの値）③ 本文の描画が崩れないか・リンクのタップ（IN-U5）④ 実機のタッチ操作・安全領域・戻る操作 ⑤ `HtmlToBbcode` を core へ移したあと、規約のテストと `make check` 全体が通ること（雛形での検査まで。S5 で確かめる）⑥ `home_nav_layout_test.gd` が `NoticeBadge` を既定で非表示にしても通ること（2-3）⑦ **セッション切れの表示**（取り直しの `SESSION_EXPIRED`。本文のパネルが開いているときの扱いを含む）は動画で確かめられず、単体テストだけで確かめる ⑦-2 サーバーでの本文の配信と、絶対 URL の行の取得失敗（IN-U3）⑧ ホームのボタンが 4 つになったときの収まり（1-6 は計算だけ）。

## 10. 実装時に決めたこと（S5-2）

設計から外れたものではなく、設計が決めていなかった細部の決め方。人の確認待ちの仮置きを含む。

| # | 決めたこと | 理由 |
| --- | --- | --- |
| I1 | **本文のパネルを開いている間は、一覧の `Margin` ごと隠す**（`visible = false`）。`InformationBody` の根は `MarginContainer`（全面・`mouse_filter = STOP`）で、安全領域を含む余白は presenter が `Margin` と同じ値を渡す（`apply_margins`） | 暗幕を使わず全面のパネルで覆う設計（1-2）だが、パネルの外側（ヘッダーの帯・余白）から背面の一覧が透けるため。隠しても一覧の状態・スクロール位置は保たれる |
| I2 | 本文のヘッダー（`Header`）には「戻る」だけを置く（1-3 のとおり）。タイトルと 2 行目は下のパネルに出す | 設計どおり。1-3 の絵と同じ |
| I3 | タブのコードは `important`・`event`・`maintenance`・`bug`（`InformationText.TAB_CODES`）。既定は `InformationText.DEFAULT_TAB`（`important`）。人の指示で「すべて」のタブとその `all` を外した（I16） | e2e の `--e2e-information-tab=<コード>` と presenter で同じ値を使うため |
| I4 | 取り直しの帯・中央の失敗は `ErrorView.show_error` を**待たずに**呼ぶ（429 の再試行の無効化は裏で解ける）。タブを押して一覧を作り直すたびに帯の `show_error` が呼ばれるので、**429 のときは再試行の無効化がタブ操作で延びうる**（同じ秒数だけ。害は小さいと見て許容）→ **カウントダウンの導入で変更**: 同じ `AppError` で `show_error` が再び呼ばれても、動作中も終了済みも何もしない（数え直さない・無効化も延ばさない・0 のあとに無効へ戻さない）。別の `AppError`、または `hide_retry`・`invalidate` のあとは数え直す。詳細は [title-to-home 1-3](../title-to-home/client_design.md)。 | 呼び出し側（`_render`）を数秒止めないため |
| I5 | `SESSION_EXPIRED` の文は、帯（一覧が 1 件以上）か中央（0 件）に `ErrorMessages.text` の文を出し、再試行は出さない。待つ間は `_is_leaving` で操作を受けない。本文が開いていれば先に閉じる（1-4） | mailbox の `show_error` の SESSION_EXPIRED と同じ形 |
| I6 | 本文が取れても `HtmlToBbcode` の結果が空なら、`AppError(LOCAL, "お知らせの内容を表示できませんでした")` に置き換えて失敗扱い（文＋再試行・既読にしない） | 規約の閲覧画面の `CONTENT_UNREADABLE_MESSAGE` と同じ考え方（4-3） |
| I7 | e2e の `--e2e-information-wait=<秒>` は、**ホームで「お知らせ」ボタンを押す前**に待つ（`ACTION_DELAY + dwell + 秒`）。7-2 の「次の操作の前」を、ケース G の記述（待った後にボタンを押して開く・ホームのバッジはログイン直後のまま）に合わせて読んだ | 設計の文言が曖昧で、ケース G はホームで待たないと成り立たない。画面を開いたあとの待ちは足していない |
| I8 | `--e2e-information-retry` は、取り直しの失敗の「再試行」（帯があれば帯、中央の失敗なら中央）を 1 回押す。**`--e2e-information-open` と併用したときは、本文の取得に失敗した最初の行で、本文の「再試行」を 1 回だけ押す**（そこで消費した場合、後ろの retry の操作は何もしない） | 7-2 の「帯、または本文の失敗の再試行」を 1 つの引数で扱うため |
| I9 | `E2E: information rows=… order=… unread=…` の `rows`・`order`・`unread` は、**今のタブで表示している行**の件数・タイトル・未読の数 | ケース B（タブごとの件数）の照合のため |
| I10 | ホームでお知らせ画面を開く直前に `E2E: information home info_badge=on\|off` を出す（ケース A「ホームの時点でバッジ」）。ホームに戻った終了行の `info_badge` は、お知らせの引数（open・reset-read・mark-all-read）を使ったときだけ足す | 既存の E2E_RESULT の書式を、お知らせを使わない実行では変えないため |
| I11 | `mark-all-read` は `E2eInformationDriver.on_node_added` を、この引数があるときだけ `get_tree().node_added` に接続する（`e2e_driver.gd` に 2 行）。`reset-read` は `AppContext.debug_information_read_repository().retain_only([])`（新しい API は足さず、契約の `retain_only` で空にする） | 設計 7-2 の差し込み時点。`debug_auth_token_repository()` の前例 |
| I12 | `e2e_driver.gd` が 998 行で、お知らせの接続を足すと lint の上限（1000 行）を超えるため、ログインボーナスの状態の整形（静的関数 `format_bonus_state`・`bonus_result_suffix`）を `debug/e2e_bonus_format.gd`（`E2eBonusFormat`）へ分けた。中身は同じで、テスト（`e2e_driver_test.gd`）の呼び先だけ変えた | 他の分け方（規約の閲覧の操作の分離など）は、クリックや撮影の状態に絡み、変更が大きいため |
| I13 | `E2eMailboxPlan` の `--e2e-fail-skip` の検査を、`--e2e-information-fail` でも許すようにした（どちらも無いときの `fail-skip-without-mailbox-fail` は従来どおり）。`--e2e-fail-count`・`--e2e-fail-skip` はメール・お知らせで共有（単独で使う） | 7-2 のとおり引数を共有するため |
| I14 | `home_nav_layout_test.gd` は、`NoticeBadge` を既定で非表示にしたあとも重なりを検査できるよう、測る前にバッジを見せる（1 行） | 非表示のままだと、見せたときの重なりを守れないため |
| I15 | `InformationText` の色・角丸の値がメールと一致することを、テストで確かめる（`MailboxText` を参照するのはテストだけ。製品コードは参照しない） | 二重管理（IN-P11）の食い違いを検出するため |
| I16 | **人の指示「お知らせの表示に『すべて』は不要です」**: 「すべて」のタブを外し、タブは 4 カテゴリ（I18 でガチャを廃止した後の値）。常にどれか 1 つが選ばれ、**既定は先頭の「重要」**。一覧は選んだカテゴリのお知らせだけ（サーバーの順のまま）。**未知のカテゴリのお知らせは、どのタブにも出ない（落とす）**。ホームのバッジ（`HasUnreadInformationUseCase`）は一覧全体を見るので、未知のカテゴリでも未読として数える（コードで確認済み。バッジを数える側は変えていない）。空の文は、一覧全体が 0 件のとき「お知らせはありません」（どのタブでも同じ）、選んだカテゴリだけが 0 件のとき「このカテゴリのお知らせはありません」。`--e2e-information-tab` は 4 つのコードだけ（`all` はエラー）。**`--e2e-information-open=#n` の `n` は、今選んでいるタブの行の番号**（全体の番号ではない。実装が元から絞り込み後の行を数えていたまま）。ケース D は、カテゴリごとに実行する形に直した | 人の指示。「すべて」が無いので、未知のカテゴリは見せる場所が無い（サーバーは 4 つ以外を返さない。保険の扱い） |
| I17 | e2e のタブの操作は、クリックを送ったあと**選択中のタブが指定のとおりに変わるのを待ってから**次へ進む（5 秒で変わらなければ押し直す）。静止画は、クリックの送信中と最後の操作から 0.5 秒（`SHOT_SETTLE`）は撮らない | クリックは数フレームかけて届くため、押した直後に進めると `E2E: information rows=…` が切り替わる前の値で出て、静止画も 1 フレーム前の画面になる不具合が出た（実画面で発見。クリックの位置は正しく、タブは実際には切り替わっていた） |
| I18 | **人の指示「お知らせのカテゴリからガチャを廃止して」**: カテゴリは 4 種（`important`・`event`・`maintenance`・`bug`）。タブは重要・イベント・メンテナンス・不具合の 4 つで、既定は先頭の「重要」のまま。サーバーの上限はカテゴリごと 10 件・全体 40 件（50 から）、サーバーは enum に無いカテゴリを返さない。**クライアントは、`gacha` や未知のカテゴリの行が応答に来ても、どのタブにも出さない（落とす）**（「すべて」を外したときと同じ扱い。ホームのバッジは一覧全体の未読の有無のまま＝数える）。`gacha` のラベル・色の定義は削除し、未知のカテゴリと同じ扱い（ラベル「お知らせ」・灰）にした。`--e2e-information-tab=gacha` は不正値（`bad-tab gacha`）。ケース B は event・maintenance・bug のタブ、D は gacha の回を外した 4 回（13 件を開き、`maintenance` が失敗） | 人の指示。サーバーは 4 つ以外を返さないので、`gacha` の行は通常は来ない（保険の扱い） |

**実行して確かめたこと**: 単体テスト（`tests/unit/contexts/information/presentation/`・`tests/unit/debug/e2e_information_plan_test.gd`・ホームのテスト）。ヘッドレスで `information.tscn` を単体起動して落ちないこと。仮のデータで 1080 幅に描いた静止画（一覧・取り直しの失敗の帯・本文）で、枠・色・帯・「●」・本文の見出し・リスト・リンク・区切り線が崩れないことを目で見た（本物のサーバーのデータでは未確認）。

**確かめていない（未確認）**: ① 本物のホームで `node_added` が `HomePresenter._ready` より前に来て、最初のバッジから消えること（Godot の仕様の理解。7-2）② 実サーバーのシーダーを流した画面（`order=` の並び・14 件・本文 3 種・絶対 URL の失敗が即時か）③ 本文の太字・斜体が見た目で区別できるか（規約の閲覧画面と同じ `RichTextLabel` の設定で、仮データの静止画では見分けにくかった。フォントの太字・斜体の設定は未確認）④ 実機のタップ・スクロールの見分け・本文のリンク・Android の戻る・安全領域（IN-U5・IN-U8）⑤ `make check-quiet` 全体と `make check-release`（人が回す）。
