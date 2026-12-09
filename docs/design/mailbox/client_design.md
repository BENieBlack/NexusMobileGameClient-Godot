# メールボックス（mailbox）クライアント設計

> 注（client-architecture S5a）: `updated_resources` は、辞書でなく `UpdatedResources`（`core/domain/models/`）で結果型（`ReceiveMailResult`・`ReceiveAllMailResult`）と `ApplyUpdatedResourcesUseCase.handle` を通る（種別ごとに「あるか」を持ち、キーがあれば上書き・無ければ現状維持の約束は同じ）。変換は `core/data/api/UpdatedResourcesResponse`。型・名前は [client-architecture](../client-architecture/client_design.md) 2-2 で変わった。以下の記述は設計当時の名前・型のまま残す（履歴）。

- 要件（正。ここには複製せず記号で指す）: `Nexus/docs/requirements/mailbox.md`（F = 機能要件、Q = 確認事項）
- 全体設計（入力。マージ済み）: `Nexus/docs/design/mailbox/overview.md`（C1〜C6 = サーバーの変更、D1〜D4 = 実装の食い違い、N1〜N10 = 設計で出た仮置き。11 節が「S4 が決めること」）
- サーバー設計（入力。マージ済み・実装済み）: `NexusMobileGameServer-Laravel/docs/design/mailbox/{api,db,sequence}.md`。**API の項目名・型・null・エラーコードの正はサーバーの api.md**。ここには、クライアントが何を読み、どう扱うかだけを書く
- 録画用シーダー: `NexusMobileGameServer-Laravel/api/database/seeders/Recording/README.md` の「メールボックス」
- 前提にするクライアント設計: [title-to-home](../title-to-home/client_design.md)（エラー 1-3・冪等キー 3-4）、[home-player-info](../home-player-info/client_design.md)（ホームの導線 P3）、[login-bonus-calendar](../login-bonus-calendar/client_design.md)（`updated_resources` の取り込み 3-3・ポップアップ・FROM_HOME の流儀）、[free-diamond-item](../free-diamond-item/client_design.md)
- 規約: `.claude/architecture.md`（3 層・依存ルール）、`.claude/coding-standards.md`、`.claude/api.md`

> 状態: 設計（S4）。人の確認待ち。**この文書はコードもホームの設計 md も変えない**（ホームの設計・テストへの追記は 2 節に「何をどう書くか」だけを書き、実際の追記は実装 PR〔S5〕と同時に行う）。実コード（contexts・core・master_data・app・debug・tests）を読んで書いた。**画面の見た目は、人が静止画（ワイヤー）で確定する前提**（`Nexus/docs/workflow/recording.md`）なので、1 節に配置・要素・文言・状態ごとの見た目を具体的に書いた。数値（サイズ・色・余白）は**すべて仮置き（人の確認待ち）**で、ワイヤーで直す。「仮置き」は AI の案で人の決定ではない。実行して確かめていないことは「未確認」と書く。
>
> **参考作品の扱い**: このメールは Rise of Kingdoms（RoK）を参考にしている（人の発言。どこまで寄せるかは聞いていない）。同作の細部の挙動は確かめていないので、**この設計は要件とサーバーの実装だけを根拠にし、同作の挙動を事実として書かない**。要件にない挙動は足さず、9 節にまとめて挙げる。

## 0. 現状の確認結果（設計の前提。コードを読んで確かめた）

| # | 確認したこと | 場所 |
| --- | --- | --- |
| a | メール画面は無い。`contexts/mailbox/` は無い。デバッグ画面に一覧 API の呼び出しボタンがあるだけ（要件の記述）。`SceneRouter` に mailbox への遷移は無い | `contexts/`、`app/scene_router.gd` |
| b | **`updated_resources` を読む処理は既にある**: `ApplyUpdatedResourcesUseCase`（player の公開 UseCase。`login_bonus_calendar` の機能で作られ、VIP ログインボーナスの再受け取りが使っている）。取り込むのは `trx_item_list`・`trx_wallet_list`（`mst_item_id` で差し替え・無ければ追加）、`trx_stamina_list`（`type` で差し替え）、`trx_diamond`（非空なら置き換え）の 4 種。他のキー（`trx_unit_list`・`trx_equipment_list`・`sys_player`）は無視する。キー無し・null・型違いは何も壊さない。**overview の 2 節・N6 の「現行クライアントに `updated_resources` を読む処理が無い」は古い**（login-bonus-calendar の設計 0 節 g の時点の記述）。N6 は 5-5 で「既存を再利用する」と決める | `contexts/player/domain/use_cases/apply_updated_resources_use_case.gd`、`app/app_context.gd`（`apply_updated_resources_use_case()`） |
| c | `ApiClient.request(method, endpoint, body, options)`。`options.idempotency_key` で `X-Unique-Request-Identifier` を付ける。失敗は `ApiResult` → `to_app_error()` → `AppError.Kind`（`NETWORK`・`MAINTENANCE`〔503 で error_code なし〕・`SERVER_BUSY`〔503 の 50300〕・`CONFLICT`〔409〕・`BUSINESS`〔HTTP 299〕・`VALIDATION`〔422〕・`SERVER_ERROR` など）。401 は自動 refresh | `core/data/http/api_client.gd` |
| d | `IdempotencyKey.generate()` / `can_reuse(kind)`。**BUSINESS だけ作り直し**、他の失敗は同じキーで再送。キーを持つのは presenter（操作の呼び出し元）。list 系は付けない | `core/domain/idempotency_key.gd`、`login_bonus_calendar_api_repository.gd` |
| e | `ErrorMessages.text(error)` は BUSINESS を「エラーが発生しました (コード: N)」＋サーバーの message にする（メール専用の文言は無い）。`ErrorView.show_error(label, retry_button, error)` が文言と再試行ボタン（429 は待ち）を出す。`SESSION_EXPIRED` は agreement・login_bonus が「文を見せて 2 秒後にタイトルへ」 | `core/presentation/error_messages.gd`・`error_view.gd`、`login_bonus_presenter.gd` の `_go_title_after_notice` |
| f | `MstItemRepository.get_by_id(id)`（`master_data/domain`。contexts は読み取りのみ可）。行なし・テーブルなし・DB が開けないは null、l10n の行が無いと `name` が空。言語は Repository が持つ（`ApiConfig.language()` = `ja` 固定）。`mst_item` は**同梱 DB に無く、配信があるときだけ引ける** | `master_data/domain/repositories/mst_item_repository.gd`、`master_data/domain/entities/mst_item.gd` |
| g | `ItemIcon.setup(type, id, mst_item_type, icon_size)`（`core/presentation/item_icon/`）。`item`・`wallet` だけ ID の絵 → カテゴリの絵 → `unknown`。それ以外の type（`stamina`・`unit`・`equipment` など）は ID があっても `unknown`。ログインボーナスは `gold`・`food` などの通貨 type を `item` に読み替えて ID で引いている（`GetLoginBonusDisplaysUseCase.WALLET_TYPES`） | `core/presentation/item_icon/item_icon.gd`、`core/domain/item_icon_resolver.gd`、`get_login_bonus_displays_use_case.gd` |
| h | ホームの `MailButton`・`MailBadge`（数字なしの輪郭だけの円）は枠だけで、`pressed` は未接続（P3）。`HomePresenter` はルーター（`_router`）を持ち、ログインボーナスのボタンは `_is_leaving` で連打を 1 回にして `goto_login_bonus_from_home()` を呼ぶ。**ホームの既存テストが「メールは押しても何も起きない」を検査している**（`home_presenter_test.gd` の `test_nav_buttons_and_badges` は `pressed.get_connections().size() == 0`、`test_login_bonus_button_goes_to_from_home_once` は `MailButton.pressed.emit()` 後にルーターが呼ばれないこと） | `contexts/player/presentation/home/`、`tests/unit/contexts/player/presentation/home_presenter_test.gd` |
| i | `SceneRouter` は引数を渡せない（`change_scene_to_file`）。メール画面は入口が 1 つなので 1 シーンで足りる。画面は背景動画（`BgVideo`）と `BackgroundMoon` を持つ（ホーム・ログインボーナスとも）。`SafeAreaMargins` は `core/presentation/` にある | `app/scene_router.gd`、`core/presentation/safe_area_margins.gd` |
| j | フォントは M PLUS Rounded 1c（Regular / Bold）。**サーバーが一覧で返す `category_icon`・`priority_icon`・`content_type_icon` は絵文字**（サーバーの `Category`・`Priority`・`ContentType` の定義で確認）。**このフォントに絵文字が入っているか、端末のフォントで出るか（`allow_system_fallback`）は未確認**（ヘッドレスでは描画できない）。1 節の見た目は絵文字に頼らない（6 節） | `assets/fonts/`、`assets/ui/casual_theme.tres` |
| k | e2e ドライバー（`debug/e2e_driver.gd`）は画面を `scene_file_path` で見分け、ボタンを座標でクリックする。ホームの導線ボタンのパスは `Margin/Root/NavRow/<名前>`。`--e2e-open-login-bonus` が「ホームのボタンを押して別画面を開く」前例 | `debug/e2e_driver.gd` |
| l | `tools/check_dependencies.py`（`make check-deps`）の規則（D1・D2・P1・P2・Da1・X1・M1・C1・A1・N1 ほか）。**この文書の層の置き方は、スクリプトの雛形で実際に検査して通ることを確かめた**（3-3） | `tools/check_dependencies.py` |
| m | `JsonReader.get_array`・`get_dict`: キー無し・null・型違いは空配列・空の辞書（型違いは警告）。**空の PHP 配列が JSON の `[]` で来る `unread_counts`・`updated_resources`（D6・D7）は、`get_dict` が空の辞書に直す**（`[]` は配列なので型違いの警告が 1 行出る。警告を避けるため、この 2 つは Response 側で「配列なら空」を先に判定する。4-3） | `core/domain/json_reader.gd` |

## 1. 画面・シーン構成と遷移

### 1-1. 画面と遷移

```
ホーム ─(メール ボタン)→ [メール画面] ─(戻る)→ ホーム
                          ├ メール詳細（重ねる）─ 受け取り結果（重ねる）
                          └ 一括受け取りの確認（重ねる）─ 受け取り結果（重ねる）
```

| 項目 | 決めたこと | 理由・却下した案 |
| --- | --- | --- |
| 画面の数 | **メール画面 1 シーン**（`mailbox.tscn`）。詳細・受け取り結果・一括の確認は、**同じシーンの上に重ねる部品**（別シーンへの遷移にしない） | `SceneRouter` は引数を渡せない（0 節 i）ので、「どのメールを開くか」を遷移で渡せない。重ねる方式なら一覧の状態（絞り込み・スクロール位置）が戻っても保たれる。ログインボーナス画面は入口の違いを**継承シーン**で渡している前例がある（`LOGIN_BONUS_FROM_HOME_SCENE`。`app/scene_router.gd`）が、メール画面は入口が 1 つで、変わるのは「どのメールか」という実行時の値なので、重ねる方式が適する。却下: 詳細を別シーンにする（引数が渡せない・一覧が作り直される） |
| 入口 | ホームの「メール」ボタン（2 節）。`SceneRouter.goto_mailbox()` を足す | N4 の既定案（仮置き。人の確認待ち） |
| 戻り先 | 「戻る」ボタンで `SceneRouter.goto_home()`。ホームは `_ready` で所持データから作り直す（home-player-info 1-1）ので、受け取りの反映（`updated_resources`）は戻ったときに見える | login-bonus-calendar と同じ |
| 画面を開くたび | `POST /mailbox/list` を呼ぶ（5 節の約束。キャッシュしない） | overview 5 節 |
| 重ねる部品の閉じ方 | 部品のボタン、または背景の暗幕のタップ。**通信中は暗幕のタップで閉じない**（結果を取りこぼさないため）。Android の戻る操作は、重ねる部品があればそれを閉じ、無ければ「戻る」と同じ（仮置き。実機は未確認） | 暗幕・排他の切替・戻る操作・通信中のゲートは共通部品 `OverlayHost` に任せる（1-8。API は [architecture.md](../../../.claude/architecture.md) の OverlayHost）。状態はフローに残す |
| セッション切れ | `SESSION_EXPIRED`（401 の refresh 失敗）は、**重ねた部品が開いていれば先に閉じてから**、一覧の領域に文を出し、2 秒後にタイトルへ（人の決定・2026-12-09。coding-standards の規則 8。information が前例）。詳細は 1-4・1-8。**実装済み**（`mailbox_overlay_flow.gd` の `_expire_session`。1-4 の注） | 却下: 部品の中に文を出してから遷移する（これまでの実装。information と順序が食い違うため） |

### 1-2. シーン構成（`contexts/mailbox/presentation/mailbox/`）

```
Mailbox (Control, mailbox_presenter.gd)
├─ BgVideo (VideoStreamPlayer)                  … 既存の背景動画（ホームと同じ）
├─ BackgroundMoon                                … 既存の月（UI の下）
├─ Margin (MarginContainer)                      … 安全領域＋基本余白（1-7）
│  └─ Root (VBoxContainer, 間隔 12)
│     ├─ Header (PanelContainer 暗い紺, 最小高さ 96)
│     │  └─ HeaderRow (HBoxContainer)
│     │     ├─ BackButton  「戻る」（最小 200x80）
│     │     ├─ TitleLabel  「メール」
│     │     └─ UnreadLabel 「未読 4」／「更新中…」
│     ├─ CategoryScroll (ScrollContainer, 横のみ, 最小高さ 96)
│     │  └─ CategoryTabs (HBoxContainer)  … 「すべて」＋ 7 カテゴリのタブ（トグルボタン。コードで作る）
│     ├─ FilterRow (HBoxContainer, 最小高さ 88)
│     │  ├─ PriorityButton (OptionButton, 最小幅 330)  「優先度：すべて」
│     │  ├─ UnreadOnlyButton (Button, toggle)  「未読のみ」
│     │  └─ LockedOnlyButton (Button, toggle)  「ロック中のみ」
│     ├─ ListArea (Control, 縦に伸びる)
│     │  ├─ ListScroll (ScrollContainer) └ RowList (VBoxContainer, 間隔 12) … mail_row.tscn（最小高さ 176。見た目の調整後）の並び
│     │  ├─ StatusBox (VBoxContainer, 中央寄せ) └ StatusLabel / RetryButton  … 読み込み中・一覧の取得失敗（1-4）
│     │  └─ EmptyBox (VBoxContainer, 中央寄せ) └ EmptyLabel / ClearFilterButton … 空（1-4）
│     └─ BottomBar (Control, 最小高さ 88) └ ReceiveAllButton 「一括受け取り」
├─ Overlay (Control, 全画面, 通常は非表示)       … 重ねる部品の置き場。`OverlayHost` のスクリプトを付ける（1-8）。暗幕（黒 0.6。タップで閉じる。通信中は閉じない）はホストが自分で作るので、`Dim` ノードは置かない
│  └─ Center (CenterContainer, 全画面, mouse_filter = IGNORE)
│     ├─ MailDetail (mail_detail.tscn)
│     ├─ ReceiveResult (receive_result.tscn)     … 単体・一括で共用
│     └─ ConfirmDialog (confirm_dialog.tscn)
```

| 部品 | 責務 |
| --- | --- |
| `mail_row.tscn`（`MailRow`） | 一覧の 1 通。`MailItem` を渡すと描く。タップで `pressed(mail_id)` を出す |
| `mail_detail.tscn`（`MailDetail`） | 詳細。本文・添付・「受け取る」「ロック」「閉じる」と、操作のエラー（文＋再試行） |
| `receive_result.tscn`（`ReceiveResult`） | 受け取り結果（単体・一括共用）。見出し・添付の行（`ItemIcon`＋名前＋数量）・「閉じる」 |
| `confirm_dialog.tscn`（`ConfirmDialog`） | 一括受け取りの確認（文と「受け取る」「やめる」） |
| `mailbox_text.gd`（`MailboxText`、RefCounted） | 文言・日時の整形・優先度の色・エラー文・再試行の可否の純粋関数（単体テストする） |

既存の部品を使う: `ItemIcon`・`ErrorView`・`NumberText`・`SafeAreaMargins`（すべて `core/presentation/`）。`ErrorMessages`（core）は変えない（メールのエラー文は `MailboxText` が持ち、4 つ以外は `ErrorMessages.text` に任せる）。

### 1-3. 見た目（ワイヤー用。縦長 1080x1920。数値は仮置き）

見た目の流儀（既存の画面に合わせる）: 背景は既存の背景動画＋月。**ホームなどの暗い紺のパネル**（背景 `Color(0.07, 0.11, 0.2, 0.92)`・角丸・縁 `Color(0.45, 0.6, 0.85, 0.7)`。見た目の調整で、緑から全画面を暗い紺に揃えた）を一覧の行・ヘッダー・タブに使う。**ログインボーナスの暗い紺に黄色い縁のパネル**（背景 `Color(0.09, 0.13, 0.23, 0.97)`・縁 `Color(1.0, 0.85, 0.3, 1)`）を、受け取りに関わる重ねる部品（詳細・結果・確認）に使う（「報酬を扱う面」の色）。ボタンはテーマ（`assets/ui/casual_theme.tres`）のまま。フォントは M PLUS Rounded 1c。文言はすべて日本語の固定文字。**絵文字は使わない**（0 節 j）。

#### メール画面（一覧）

```
 0 ┌──────────────────────────────────────────┐
   │ (安全領域の上 + 余白 48)                  │
   │ [ 戻る ]        メール          未読 4    │ 高 112
   │ [すべて(4)][システム(1)][戦闘レポート]    │ 高 96  横スクロール
   │ [アライアンス][フレンド(1)][取引][報酬(2)]→│
   │ [優先度：すべて ▼] [未読のみ] [ロック中のみ]│ 高 88
   │ ┌─┬──────────────────────────────────┐ │
   │ │ │ ● 【録画用】ロック済みの重要なお… ロック│ │ 行 200
   │ │赤│ システム｜緊急｜システム運営｜12/04 18:30│ │
   │ │ │ [絵]ゴールド ×5,000      期限 01/03 18:30│ │
   │ └─┴──────────────────────────────────┘ │
   │ ┌─┬──────────────────────────────────┐ │
   │ │橙│   【録画用】既読のお知らせ               │ │
   │ │ │ システム｜重要｜システム運営｜…          │ │
   │ │ │ [絵]無償ダイヤ ×100     期限 01/03 18:30│ │
   │ └─┴──────────────────────────────────┘ │
   │  …（縦にスクロール。残りの高さ全部が一覧）  │
   │     [      一括受け取り      ]        │ 高 88・幅 70% で中央
   │ (安全領域の下 + 余白 48)                  │
1920└──────────────────────────────────────────┘
```

（見た目の調整後は、ヘッダー 96・タブ 84・絞り込み 72・下部 88・行 176 で、7 通が画面に収まる。下の見積りは当初のもの）
縦の見積り（仮置き。S5 で実画面で直す）: 余白 48×2 ＋ 安全領域（iPhone X の目安で上 約 127・下 約 98。login-bonus-calendar の見積りと同じ。実機の値は `get_display_safe_area` で S5 に確かめる）＋ ヘッダー 112 ＋ タブ 96 ＋ 絞り込み 88 ＋ 下部 136 ＋ 間隔 12×4 ＝ 約 750 を引いた**残り約 1170 が一覧**（行 200＋間隔 12 で 5 通強）。デスクトップは安全領域 0 でもっと余る。

| 要素 | 見た目・動作（仮置き） |
| --- | --- |
| 戻る | 幅 200・高さ 112 のボタン。押すとホームへ。通信中も押せる（応答が来たとき画面が無ければ何もしない） |
| タイトル | 「メール」。フォント 56 Bold。中央 |
| 未読の合計 | 右寄せ「未読 N」（フォント 40）。N は応答の `total_unread` をそのまま。0 のときは「未読 0」ではなく**非表示**（仮置き） |
| カテゴリタブ | 「すべて」＋ 7 カテゴリ（system・battle・alliance・friend・trade・reward・personal）のトグルボタン（単一選択）。1 つ 約 190〜300 の幅で、はみ出す分は**横スクロール**。選択中は強調（背景を明るい青・太字）。文字は「<ラベル>（<未読数>）」で、未読数 0 のカテゴリは数を付けない。「すべて」の数は `total_unread`、各カテゴリの数は `unread_counts[category]`（キーが無ければ 0）。**未読数は絞り込みの影響を受けない**（サーバー仕様。優先度・未読のみ・ロック中のみを選んでも数は変わらない） |
| 優先度 | `OptionButton`（幅 約 330）。選択肢は「優先度：すべて」「緊急」「重要」「通常」。変えるたびに一覧を取り直す |
| 未読のみ・ロック中のみ | トグルボタン（幅 約 320 ずつ）。オンで背景を強調。変えるたびに一覧を取り直す。2 つは独立して組み合わせられる |
| 一覧 | サーバーが返した順のまま並べる（優先度 → 作成日時の新しい順。クライアントは並べ替えない）。行の間隔 12。ページングなし・全件 |
| 一括受け取り | 下部に、幅 70% で中央のボタン（高さ 88・文字 34。見た目の調整で、幅いっぱい・高さ 136 から小さくした）。**通信中は無効**。押すと確認（1-3 の「一括受け取りの確認」）。**空の一覧でも押せる**（0 件ならサーバーが MAILBOX_NOT_FOUND を返し「受け取るものがありません」を出す。F12・overview 5 節） |

#### 一覧の 1 行（`MailRow`）

幅 984（画面幅 1080 − 左右の余白 48×2）・高さ約 200・内側余白 20・角丸・暗い紺のパネル。

| 位置 | 内容 |
| --- | --- |
| 左端の帯 | 幅 12 の縦の帯。色は応答の `priority_color`（例 `#F44336`）。読めない・null は灰 `#6C757D` |
| 1 行目 | 未読のとき先頭に「●」（水色。フォント 26。優先度の帯の赤・橙と紛らわしくないため）。続けてタイトル（フォント 40・1 行・はみ出しは省略記号）。右端に、ロック中（`is_protected`）なら「ロック」の小さなラベル（フォント 30・縁取り） |
| 2 行目 | フォント 30・半透明の白。`category_label｜priority_label｜送信者｜作成日時` を「｜」でつなぐ。送信者は `sender_name`、無ければ `sender_type_label`、どちらも無ければ省く。null・空の項目は区切りごと省く。作成日時は「MM/DD HH:mm」（サーバーの文字列をそのまま切り出す。時差の変換はしない。未確認） |
| 3 行目（左） | 添付。最大 2 件を「`ItemIcon`（56）＋名前＋「×数量」」で横に並べる。3 件以上は「ほか N 件」。添付なし（0 数量を除いた添付が空）は「添付なし」 |
| 3 行目の並び | 左の添付と右の状態の間隔 24。右（期限・受け取り済み）は最小幅 300 を確保し、左の添付の領域ははみ出した分を切る（「ほか N 件」と期限が接しないため） |
| 3 行目（右） | 受け取り済み（`is_received`）なら「受け取り済み」。そうでなければ期限（`expires_at`）が「期限 MM/DD HH:mm」、null なら「期限なし」。**残り時間のカウントダウンはしない・期限が近い印は付けない**（要件に無い。9 節） |

状態ごとの見た目:

| 状態 | 判定（一覧の値） | 見た目 |
| --- | --- | --- |
| 未読 | `is_unread` が真（Q9。`is_opened` は使わない） | 「●」あり・タイトル Bold・パネルの不透明度 0.95 |
| 既読 | `is_unread` が偽 | 「●」なし・タイトル Regular・不透明度 0.8 |
| 受け取り済み | `is_received` が真 | 3 行目の添付の部分の不透明度 0.5 ＋「受け取り済み」。未読かどうかとは独立（受け取りは既読を付けない。一括受け取りの後は「未読かつ受け取り済み」が起こる） |
| ロック中 | `is_protected` が真 | 1 行目に「ロック」ラベル |
| 添付なし | 0 数量を除いた添付（`contents`）が空。応答の `has_content` は使わない | 3 行目に「添付なし」 |
| 通信中 | 画面が通信中（1-4） | 行は押せない（タップを無視）。見た目は変えない |

#### メール詳細（重ねる部品）

行をタップすると開く。暗幕（黒 0.6。`OverlayHost` が敷く）の上に、幅 936・中央・高さは内容に合わせる（最大 約 1400）の黄色いパネル。

```
   ┌──────────────────────────────────────┐
   │ 【録画用】未読のお知らせ                │ タイトル 44 Bold（折り返す）
   │ システム｜通常｜システム運営｜12/04 18:30│ 30
   │ 期限 01/03 18:30                        │ 30
   │ ────────────────────────────────────  │
   │ 本文 … （長いときは本文だけ縦にスクロール）│ 34・最大高 約 560
   │ ────────────────────────────────────  │
   │ 添付                                     │ 36 Bold
   │ [絵72] ゴールド              ×1,000      │
   │                                          │
   │ （エラー文＋「再試行」/ 状態の文）         │
   │ [            受け取る            ]       │ 高 120
   │ [ ロックする ]        [ 閉じる ]         │ 高 104
   └──────────────────────────────────────┘
```

| 要素 | 内容 |
| --- | --- |
| 本文 | `body` を `Label`（折り返し）で出す。**BBCode は解釈しない**（`RichTextLabel` を使わない。サーバーの文字列をそのまま出すため。タグの注入を避ける） |
| 添付の行 | `ItemIcon`（72）＋名前＋右寄せ「×数量」。レアリティ（`rarity`）が null でなければ名前の後ろに小さく「SR」など（仮置き）。`is_highlight` が真の行は縁を金にする（仮置き） |
| 受け取るボタン | 出す条件（`MailItem.is_receivable()`）: 添付がある（0 数量を除いた `contents` が空でない）かつ 未受け取り（`is_received` が偽）かつ `is_expired` が偽（一覧は期限内だけなので通常は常に偽。保険）かつ **`custom` の添付を含まない**。受け取り中は「受け取り中…」で無効 |
| 受け取れないときの文 | 受け取り済み → 「受け取り済みです」（ボタンの代わりに出す）。添付なし → 添付欄に「添付はありません」（ボタンなし。F8 の「付与なしで受け取り済み」はサーバーの許容で、クライアントは出さない。overview 5 節）。`custom` を含む → ボタンを無効にして「このメールの添付はアプリでは受け取れません」（5-7） |
| ロックのボタン | 未ロック → 「ロックする」、ロック中 → 「ロックを解除」。通信中は「処理中…」で無効。ロックは受け取り・既読・表示に影響しない（F13）ので、状態表示は一覧の「ロック」ラベルだけ |
| 閉じる | 詳細を閉じて一覧へ（`host.request_close()` につなぐ。通信中のゲートあり）。**詳細を開いている間に書き込みが成功していたら、閉じるときに一覧を取り直す**（5-1） |
| 操作のエラー | パネルの下部に文を出す（1-4 の「操作の失敗」）。他の部分は隠さない |

#### 受け取り結果（重ねる部品。単体・一括で共用）

```
   ┌──────────────────────────────────────┐
   │        受け取りました                   │ 見出し 48 Bold
   │   （一括のとき）3 件のメールを受け取りました │ 36
   │ [絵72] ゴールド              ×1,000     │ 添付の行（多いときは行だけ縦スクロール。最大 約 6 行）
   │ [絵72] スタミナ              ×10        │
   │ [            閉じる            ]        │ 高 104
   └──────────────────────────────────────┘
```

- **単体**: 見出し「受け取りました」。行は応答の `received_content_list`（`type`・`id`・`amount`）。数量は応答の `amount`（付与量）をそのまま「×数量」で出す
- **一括**: 見出し「N 件のメールを受け取りました」（N は `total_count`）。行は `delivery_content_list` を**種別・ID ごとに数量を合算**して出す（表示だけ。同じ ID が 30 通分並ぶのを避ける。仮置き）。`delivery_content_list` が無い（添付が 1 件も無い）ときは、見出しの下に「添付はありません」
- 数量は `NumberText.format_number`（桁区切り）
- 受け取りは「結果を出す → 閉じたら一覧を取り直す」（結果の「閉じる」も `host.request_close()`）。付与した所持データ（`updated_resources`）はこの時点で反映済み（5-5）
- 「飛ばした件数」（`skipped_count`）は出さない（ID 指定なしでは、受け取れないメールを一括の対象から外した数が入りうる。クライアントは使わない。N5・MB-U1。要件の体験 5 の「飛ばした件数が分かる」は ID 指定のときの話で、本設計は ID 指定を使わないので満たす対象が無い。9 節）

#### 一括受け取りの確認（重ねる部品）

黄色いパネル。本文: 「<対象>の未受け取りのメールを、」の後ろで改行して「まとめて受け取ります。」（幅 936 で「まとめ／て」と中途半端に折り返さないため、2 行に分けた文字列）。対象は、カテゴリのタブが「すべて」なら「すべてのカテゴリ」、選択中なら「カテゴリ「報酬」」。優先度・未読のみ・ロック中のみのどれかが有効なら、2 行目に「優先度・未読・ロックの絞り込みは一括受け取りには反映されません。」。ボタンは「受け取る」「やめる」。

- 却下した案: ID 指定で、いま見えている一覧だけを受け取る。サーバーの ID 指定は重複 ID・削除済み・飛ばす件数の挙動をクライアントが引き受ける（N5・C4）ので使わない
- 確認を挟む理由: 絞り込み（優先度など）と一括受け取りの対象（カテゴリだけ）が食い違うので、押す前に対象を見せる。確認ダイアログ自体は要件に無い（仮置き。人の確認待ち）。却下: 絞り込みが有効なときは一括受け取りのボタンを無効にする（要件の「カテゴリで絞って一括」はそのまま満たせるが、操作の理由が利用者に伝わらない）

### 1-4. 各状態の表示（網羅）

| 状態 | 画面全体 | 一覧の領域 | 操作 |
| --- | --- | --- | --- |
| **初回の読み込み中**（開いた直後） | ヘッダー・タブ・絞り込み・下部は出す | 中央に「読み込み中…」（`StatusLabel`）。行・空・再試行は隠す | タブ・絞り込み・一括受け取り・行は無効。「戻る」だけ有効 |
| **一覧あり** | 通常 | 行の並び | すべて有効 |
| **取り直し中**（絞り込みの変更・書き込みのあと） | 通常 | **今の行を残したまま不透明度 0.5**（ちらつきを避ける）。ヘッダーの右に「更新中…」 | 行・タブ・絞り込み・一括受け取りは無効（二重送信を防ぐ）。「戻る」は有効 |
| **空（絞り込みなし）** | 通常 | 中央に「メールがありません」 | 一括受け取りは有効（押すと「受け取るものがありません」） |
| **空（絞り込みあり）** | 通常 | 中央に「条件に合うメールがありません」と「絞り込みを解除」ボタン | 解除で「すべて・優先度すべて・未読のみオフ・ロック中のみオフ」に戻して取り直す |
| **一覧の取得に失敗** | 通常 | 行を隠し、`ErrorView.show_error`（文＋「再試行」。429 は待ち）。再試行は同じ条件で `list` をやり直す | 「戻る」・タブ・絞り込みは有効（条件を変えるとそのまま取り直す） |
| **操作の失敗**（`open`・`receive`・`receive_all`・`lock`） | 通常 | 一覧はそのまま | 失敗を出す場所は、詳細の中の操作なら詳細パネルの下部、一括なら確認ダイアログの下部（確認ダイアログは失敗でも閉じず、文と「再試行」を出す。ただし `SESSION_EXPIRED` は次の行）。4 つのメール固有のエラー（20001・20002・20004・20005）は再試行を出さず「閉じる」だけにする（再試行しても同じ結果。閉じたとき一覧を取り直す）。他（通信断・409・503・429・500 など）は「再試行」を出す。再試行の冪等キーは 4-2 |
| **メンテナンス（503）・排他（409）・通信断** | 同上 | 同上 | `ErrorMessages.text` の既存の文言（「通信できませんでした。電波の良い場所でお試しください」「ただいまメンテナンス中です」など）。再試行で同じ操作をやり直す |
| **セッション切れ**（`SESSION_EXPIRED`） | **詳細・確認が開いていれば先に閉じる**（ホストの `closing` → `closed`。通信中でもゲートを見ずに閉じる。閉じたあとの取り直しはしない）。そのあと文を出し、2 秒後にタイトルへ | 一覧の領域に、一覧の取得失敗と同じ `ErrorView` の文（`ErrorMessages.text`）。**再試行ボタンは出さない**（再試行しても同じ結果）。部品が開いていなければ（一覧の取得での失敗）閉じる手順は無く、文だけ | **遷移中（`is_leaving`）は操作を受けない**（戻るも含む。部品の開閉・行・タブ・一括も止める）。順序は「部品を閉じる → `is_leaving` を立てる → 文 → 2 秒 → タイトル」（`is_leaving` を先に立てるとホストが閉じない）。**実装済み**（下の注） |

**セッション切れの順序（実装済み）**: 以前のコードは、既読の失敗（`_expire_session`）・受け取りとロックの失敗（`_show_detail_error`）は詳細の中に、一括受け取りの失敗は確認の中（`_confirm.show_error`）に文を出してから `_go_title` を呼ぶ。設計は上の表のとおり、部品を閉じて一覧の領域に出す形に直し、コードも揃えた（`_expire_session` に集約。既読・受け取り・ロック・一括の失敗が通る）。実装の注意: (1) `closed` の受け手（1-8）の順序は「`overlay_kind = NONE` にする → セッション切れの印が立っていれば**取り直しだけ省く**（`_detail_mail = null` などの片づけは行う）」（実装で確定: セッション切れの印は `_expiring`。切り替えの印が立っているときは何もしない、という既存の規則とは別の印で、切り替えの印を先に見る）。取り直しを省くのは、遷移するので無駄な通信になり、401 で再び `SESSION_EXPIRED` になりうるため。 (4) 文を出して遷移する入口（`_expire_to_title`）は、遷移中（`is_leaving`）なら何もしない（二重の `SESSION_EXPIRED` でタイマーが二重になり、`goto_title` が 2 回呼ばれるのを防ぐ）。(2) 通信中（`busy`）でも閉じる（`close()` はゲートを見ない）ので、`busy` は従来どおり応答のあと・エラー表示の前に解く。部品を閉じたあとは、`_show_detail_error` 冒頭の `_update_detail_buttons()`（閉じた詳細のボタンの更新）が不要になる。(3) 既読の失敗（5-2）は SESSION_EXPIRED のときだけ「既読を記録できませんでした」ではなくこの扱いにする（他の失敗は従来どおり詳細のまま）

「通信中」は画面全体で**同時に 1 リクエストだけ**（`_busy`）にする。理由: サーバーは同じプレイヤーの書き込みを `player.lock`（待ち 5 秒）で直列化し、`list` もこのロックを通る。クライアントが並行に送ると待たされて 409 になりうる。操作は 1 つずつ。

### 1-5. 文言一覧（`MailboxText`。固定文字・日本語）

| 場所 | 文言 |
| --- | --- |
| ヘッダー | 「戻る」「メール」「未読 N」「更新中…」 |
| カテゴリ | 「すべて」「システム」「戦闘レポート」「アライアンス」「フレンド」「取引」「報酬」「個人」（**サーバーの `Category::label` と同じ文字を、クライアントに固定で持つ**。タブはメールが 0 通のカテゴリも出すため、応答のラベルだけでは作れない。二重管理。仮置き。9 節） |
| 優先度 | 「優先度：すべて」「優先度：緊急」「優先度：重要」「優先度：通常」（選択肢の表示。値は `urgent`・`important`・`normal`。ラベルはサーバーの `Priority::label` と同じ文字。二重管理） |
| 絞り込み | 「未読のみ」「ロック中のみ」「絞り込みを解除」 |
| 一覧 | 「読み込み中…」「メールがありません」「条件に合うメールがありません」「ロック」「添付なし」「受け取り済み」「期限 MM/DD HH:mm」「期限なし」「ほか N 件」 |
| 詳細 | 「添付」「受け取る」「受け取り中…」「受け取り済みです」「添付はありません」「このメールの添付はアプリでは受け取れません」「ロックする」「ロックを解除」「処理中…」「閉じる」 |
| 結果 | 「受け取りました」「N 件のメールを受け取りました」「添付はありません」 |
| 一括 | 「一括受け取り」「（対象）の未受け取りのメールを、（改行）まとめて受け取ります。」「すべてのカテゴリ」「カテゴリ「○○」」「優先度・未読・ロックの絞り込みは一括受け取りには反映されません。」「受け取る」「やめる」 |
| 既読の失敗（詳細を開いた直後の `open` が失敗したとき。5-2） | 「既読を記録できませんでした」 |
| エラー（メール固有。**20001〜20005 は HTTP 299 の BUSINESS**） | 20001 MAILBOX_NOT_FOUND → 「メールが見つかりません」（`receive_all` の 20001 だけ「受け取るものがありません」）。20002 MAILBOX_ALREADY_RECEIVED → 「すでに受け取り済みです」。20004 MAILBOX_ALREADY_DELETED（`lock` だけが返す）→ 「このメールは削除されています」。20005 MAILBOX_EXPIRED → 「期限が切れています」（Q8 の既定案）。99999 INTERNAL_ERROR → 「受け取れませんでした。しばらくしてからお試しください」（5-7。**HTTP が 299〔BUSINESS〕か 500 系〔SERVER_ERROR〕かは未確認**なので、`Kind` を問わず `error_code` で分類する）。20003 は返らない（使わない） |
| エラー（共通） | 上の 5 つ以外は `ErrorMessages.text(error)`（通信断・503・409・429・422・500・セッション切れ・それ以外の BUSINESS の汎用文） |

文言はサーバーの `message` に頼らない（本番では固定文にマスクされる。サーバー api.md 2 節）。分類は `error_code`（`AppError.error_code`）で行う（N2。分類は `MailboxError`、文言は `MailboxText`）。

### 1-6. 絞り込みをどこまで UI に出すか（仮置き）

| 条件 | UI | 判断 |
| --- | --- | --- |
| カテゴリ（7 種） | 画面上部のタブ（すべて＋ 7）。未読数つき | 利用者の使う頻度が高く、サーバーが未読数をカテゴリ別に返す（F5）ので、タブにして数を見せる |
| 優先度（3 種） | `OptionButton` | 3 値の単一選択。常時 3 つ並べると幅を取る（タブの下にもう 1 行要る）ので、選択肢にまとめた |
| 未読のみ | トグル | 2 値 |
| ロック中のみ | トグル | 2 値 |

4 つとも要件 F2 の範囲で、**4 つとも UI に出す**（要件の体験 2）。サーバーに送るのは、有効な条件だけ（無効なものはキーごと送らない。4-1）。絞り込みの組み合わせはすべて 1 回の `list` で済む。クライアントは取得済みの一覧を再フィルタしない（未読数との食い違いを避ける。overview 2 節）。画面を離れると絞り込みは**保持しない**（開くたびに「すべて」から。永続化しない。仮置き）。

### 1-7. レイアウト・安全領域・モバイル特有の事情

- `Margin` の基本の余白: 左右 48、上下 48（ホームの上下 96 は一覧の高さが足りなくなるので 48 にする。login-bonus-calendar 1-4 と同じ判断）に、`SafeAreaMargins` の安全領域を足す（モバイルのみ。デスクトップは 0）
- 全部の `Control` の `mouse_filter`: 一覧の `ScrollContainer` はドラッグでスクロールするので `STOP`（既定）のまま。行はタップを受けるのでボタン相当（`STOP`）。装飾だけのラベル・アイコン・帯は `IGNORE`（行の中のラベルが行のタップを奪わないため）。暗幕は `OverlayHost` が作り、`Overlay`（ホスト）自体が `STOP`（背面の一覧にタップを通さない）
- **スクロールとタップの見分け**: 行は `Button` 相当の部品（`pressed` はドラッグ後には出ない）で作る。**ドラッグでスクロールしたあとに指を離しただけで詳細が開く誤動作を、実機で確かめる**（未確認。S5）。Godot の `ScrollContainer` の既定の挙動（タッチのドラッグでスクロール、一定距離を超えるとボタンの押下を取り消す `scroll_deadzone`）を使う
- 縦に長い本文・添付が多いメールでは、詳細は本文の領域だけをスクロールにする。受け取り結果の行は約 6 行まで表示して、超えたら行だけスクロール
- 文字数: 長いタイトルは 1 行で省略（一覧）、折り返し（詳細）。フォントを縮めない（home-player-info 1-2 と同じ）
- バックグラウンドから戻ったときの自動再取得はしない（開くたびに取り直す。時間が経って期限が切れた行が残りうるが、操作時にサーバーが拒否する。5-6）

### 1-8. 重ねる部品の載せ方（共通部品 OverlayHost。人の決定 2026-12-08 の案B）

暗幕・排他の切替・戻る操作・通信中のゲートだけを `OverlayHost`（`core/presentation/overlay_host.gd`。API は [architecture.md](../../../.claude/architecture.md) の OverlayHost）に任せる。**状態はフロー（`MailboxOverlayFlow`）に残す**（`overlay_kind` の enum・`_detail_mail`・`_detail_retry`・`_dirty`・`busy`・`is_leaving`）。閉じ方・通信中の扱い・暗幕・取り直しの契機は、これまでの設計のまま変えない。

- **置き方**: 既存の `Overlay` ノードに `OverlayHost` のスクリプトを付ける（ノード名・パス `Overlay/Center/...` は変えない）。暗幕（黒 0.6 の `ColorRect`）はホストが作るので、`Overlay/Dim` ノードは無くなる
- **登録**: 詳細・結果・確認の 3 部品とも `DimType.ACTION`（暗幕あり・暗幕のタップ〔マウス左・タッチ〕で閉じる・通信中は閉じない）。`can_close` は、詳細が `not is_leaving and (not busy or busy_op == OPEN)`（既読の記録の間だけ閉じられる）、結果・確認が `not is_leaving and not busy`。前提: `busy` は応答のあと・エラー表示の前に解く（現状の順序を保つ。失敗が final で「閉じる」だけを出す時点では `busy` は偽なので閉じられる）。`not is_leaving` とホストの `is_leaving` は二重になるが害は無い
- **閉じる操作**: 部品の「閉じる」「やめる」は `host.request_close()`（ゲートを見る）につなぐ。`close()` はゲートを見ないので、ユーザーの操作には使わない。一括受け取りの確認の「やめる」は、現状どおり通信中は閉じない（`can_close` が偽）
- **戻る操作**: Android の戻るは `if not _host.handle_back_request(): _on_back_pressed()`（重ねる部品があれば閉じ、無ければ「戻る」と同じ）
- **詳細・確認から結果への切り替え**: `host.open(RESULT)` が、開いている部品を `closing` → `closed` してから結果を開く。切り替えのときはゲートを見ない
- **取り直しと片づけの契機**: ホストは `_close_current()` で `current` を空にしてから `closed` を出し、`open(RESULT)` も同じ経路を通る。つまり切り替えの `closed` でも `current` は空になるので、**`current` が空かどうかでは見分けない**。フローが「切り替え中の印」を持つ。結果を出すとき（詳細・確認→結果）に `host.open(RESULT)` を呼ぶ前に立て、呼んだ直後に**必ず**倒す（`open` の戻り値に関係なく。`if host.open(...)` の中で倒さない）。`closed` では、印が立っている間は何もしない（取り直しも `_detail_mail` の片づけもしない）。印が立っていない `closed`（結果の閉じる・詳細〔受け取りなし〕の閉じる・確認の閉じる）で、`_dirty` なら `_reload_if_dirty()`、そして `_detail_mail = null`（5-1・5-3）。切り替えでは `closed`（詳細・確認）が同期で出て、直後に `opened`（結果）が出る。`closed` の受け手は 1 つにし、順序は「先に `overlay_kind = NONE` にし、次に印を見て片づけ・取り直す」とする（受け手が複数に分かれて接続順に依存しないように）。
- **`open(RESULT)` が false のとき**（`overlay_host.gd:115` の遷移中・閉じ処理中・未登録、`:127-128` の部品が解放済み）: 印は上のとおり必ず倒すので残らない。遷移中で弾かれたときは何も閉じていないので放置してよい（遷移する）。部品が解放済みで弾かれたときは、先に `_close_current()` で詳細・確認が閉じていて、その `closed` は印が立っていて無視されるため、取り直しと片づけが漏れる。`overlay_kind` が `NONE` になっていたら、その場で `_reload_if_dirty()` と `_detail_mail = null` を行う（まれ）
- **セッション切れ（`SESSION_EXPIRED`）**: 詳細・確認が開いていれば、`is_leaving` を立てる**前**に `host.close()`（ゲートを見ない）で閉じる（立てたあとはホストが閉じない）。`closed` の受け手の順序は「`overlay_kind = NONE` → 切り替えの印が立っていれば何もしない → セッション切れの印なら取り直しだけ省く（片づけは行う）→ それ以外は片づけと取り直し」（実装で確定）。そのあと `is_leaving` を立て、一覧の領域に文を出して 2 秒後にタイトルへ（1-4。実装済み）
- **遷移中**: フローの `is_leaving` が正で、フローの `is_leaving` の setter でホストの `is_leaving` へ流す。ホストからフローへは流さない（部品を開かない・閉じられない。coding-standards の規則 8）
- **`overlay_kind` の更新元**: ホスト経由で閉じるようになるので、`overlay_kind` は `opened`・`closed` から更新する（切り替えでは `closed` で `NONE`、`opened` で `RESULT`。切り替え中の印と整合させる。`closed` の受け手は 1 つで、先に `overlay_kind = NONE`、次に印を見て片づけ・取り直す）。**`_open_in_background` の完了判定（`overlay_kind == NONE` なら取り直す）が切り替えで誤発火しない根拠**: 切り替えは `closed`→`opened` が同期で完結し、間に `await` が無い。既読の記録（`busy` の `OPEN`）の間は、受け取り・一括・行のタップが `is_input_blocked` で止まるので、切り替えも別メールの詳細の再オープンも起きない。したがって完了時の `overlay_kind == NONE` は「その間に詳細が閉じられた」ときだけ真で、`_open_in_background` を変える必要は無い
- **戻る操作の置き換え**: 現状の `_notification` の `overlay_kind` による分岐は、`handle_back_request` に置き換わる
- **確認の「やめる」（設計の迷い）**: 通信中は閉じない（決定）。確認の通信中に `set_busy(true)` でボタンが無効になる可能性があるので、実装時に `confirm_dialog.gd` で確かめる
- **変わる見た目・挙動は 1 つ**: タッチ由来のエミュレートされたマウス（`DEVICE_ID_EMULATION`）の押下は、暗幕のタップとして無視する（`OverlayHost` の仕様。タッチは `InputEventScreenTouch` で受けるので、閉じられなくなるわけではない。実機は未確認）。それ以外は変えない

## 2. メール画面への入口（N4）と home-player-info への追記

> 追記（通知 S4）: 以下のホームの導線（文字のボタン・画面の下の `NavRow`）は、**アイコンだけのボタンを画面の左右の縦の列に置く形**に変わる（右: 上からログインボーナス→メール、左: 上からお知らせ→通知。[home-player-info 10 節](../home-player-info/client_design.md)）。**`NavRow` は無くなり、ボタンのパスは `Margin/Root/Middle/LeftNav/…`・`…/RightNav/…` に変わる**（ノード名は同じ）。実装後に本節を現状に合わせる。

N4 の既定案を採る: **ホームの既存「メール」ボタンの押下から画面へ遷移する 1 本だけ**を足す。未読バッジの数字・ホームの他の変更は触らない（バッジの枠は枠のまま）。**仮置き（人の確認待ち）**。

### 2-1. 実装での変更（S5。この文書では変えない）

| 場所 | 変更 |
| --- | --- |
| `app/scene_router.gd` | `MAILBOX_SCENE` と `goto_mailbox()` を足す。冒頭コメントの「流れ」にメールを足す |
| `contexts/player/presentation/home/home_presenter.gd` | `_mail_button`（`$Margin/Root/NavRow/MailButton`）を `@onready` で取り、`_ready` で `pressed` を `_on_mail_pressed` に接続する。`_on_mail_pressed` は `_on_login_bonus_pressed` と同じ形: `_is_leaving` か `_router == null` なら何もせず、そうでなければ `_is_leaving = true` にして `_router.goto_mailbox()`。**`_is_leaving` はログインボーナスのボタンと共有**（どちらかを押したら、もう一方も押せない）。冒頭コメントの「メール・お知らせは枠だけ」を「お知らせだけ枠」に直す。ホームの `MailBadge` は変えない |
| ホームのシーン（`home.tscn`） | 変更なし（ボタンもバッジも既存） |

### 2-2. home-player-info のクライアント設計への追記（実装 PR と同時に行う）

追記先: `docs/design/home-player-info/client_design.md`。

| 箇所 | 追記・修正の内容 |
| --- | --- |
| 1-1（28 行目付近）「導線ボタン（メール・お知らせ）は枠だけで、押しても何も起きない（P3）」 | 「**メールのボタンは mailbox 機能でメール画面へ遷移する**（`SceneRouter.goto_mailbox()`。`docs/design/mailbox/client_design.md` 2 節）。お知らせは枠のまま（P3）。未読バッジの数字は別機能のまま（メールの未読数を取る軽い API が無い。mailbox 要件の対象外・R4）」に直す |
| 1-2（63 行目付近）「ボタンの押下は何もしない（P3。`pressed` を接続しない）」 | 「**メールのボタンだけ押すと `goto_mailbox()`**（ログインボーナスのボタンと `_is_leaving` を共有して連打を 1 回にする）。お知らせは押しても何も起きない（P3。`pressed` を接続しない）」に直す |
| 11 節 確認手順のケース 1（326 行目付近）「ボタンを押しても何も起きない」 | 「お知らせのボタンを押しても何も起きない。メールのボタンはメール画面へ遷移する（mailbox の確認手順で確かめる）」に直す |
| 9 節 テストの K2（360 行目付近）「押下は何も起きない（P3）」 | 「お知らせの押下は何も起きない（P3）。メールの押下は mailbox」に直す |
| 末尾に変更履歴を 1 行 | 「mailbox（S5）で、メールのボタンの押下を接続した（P3 の変更）」 |

### 2-3. ホームの画面のテストの変更（実装 PR と同時に行う）

`tests/unit/contexts/player/presentation/home_presenter_test.gd`:

| テスト | 変更 |
| --- | --- |
| `test_nav_buttons_and_badges` | メールの `pressed.get_connections().size()` の期待を 0 → 1 に（お知らせは 0 のまま）。バッジの子が 0 件（数字なし）はそのまま |
| `test_login_bonus_button_goes_to_from_home_once` | 「メールを `pressed.emit()` してもルーターが呼ばれない」を削る。お知らせだけ呼ばれないことを残す |
| 新規 `test_mail_button_goes_to_mailbox_once` | 前提: ルーターの偽物を渡して表示。操作: メールのボタンを 2 回 `pressed.emit()`。期待: ルーターの呼び出しが `["mailbox"]` の 1 回だけ |
| 新規 `test_mail_and_login_bonus_share_leaving_flag` | メールを押したあとログインボーナスを押しても、ルーターの呼び出しは 1 回だけ（逆も） |
| 新規 `test_mail_button_without_router_is_safe` | ルーターなしでメールを押しても落ちない |
| 偽のルーター（`ScreenTestDoubles.FakeRouter`） | `goto_mailbox()` を足す（呼び出しを `calls` に `"mailbox"` で記録） |
| `MAILBOX_SCENE` の実在 | メール側のテスト（8-1 の `SceneRouter` の項）で検査する。ホーム側のテストには足さない |

`home_nav_layout_test.gd`（バッジが文字に重ならない検査）は影響を受けない。

### 2-4. 録画ドライバーが画面を開く入口（案）

| 引数 | 動き |
| --- | --- |
| `--e2e-open-mailbox`（値なし、または `=button`） | ホームで `ACTION_DELAY`＋dwell 待ち、**「メール」ボタン（`Margin/Root/NavRow/MailButton`）をクリック**してメール画面を開く（`--e2e-open-login-bonus` と同じ方式。`HOME_MAILBOX_BUTTON_PATH` を足す）。N4 の入口そのものを撮る |
| `--e2e-open-mailbox=direct` | ホームでボタンを押さず、ドライバーが `SceneRouter.goto_mailbox()` を直接呼ぶ。**N4 が人に却下され、ホームにボタンの接続を足さない場合の代替**（画面は開けるが、利用者の入口は無い）。ホームのボタンの動作の確認はしない |

既定は `button`。N4 の確認が取れるまでは両方の経路を実装しておけるが、`direct` は N4 の回答次第で不要になる（却下しても動画の撮影は継続できる、という保険）。

## 3. スクリプトの分担と層

### 3-1. コンテキスト

**新しいコンテキスト `contexts/mailbox/` を作る**（サーバーの `Domain/Mailbox` と同じ名前。architecture.md の「コンテキスト名はサーバーに揃える」）。理由: メールは独立した機能で、一覧・状態・5 つの API・専用の画面を持ち、`player`（所持データ・ホーム）にも `login` にも属さない。却下した案: ① `player` に置く（ホームの責務が膨らみ、player の domain に API Repository が入る）② `login` に置く（ログインボーナスの受け取りと無関係）。

他コンテキストとの接点は 2 つだけ: `player` の公開 UseCase `ApplyUpdatedResourcesUseCase`（所持データへの反映。X1 で許可）と、`master_data/domain` の `MstItemRepository`（名前の引き。M1 で許可）。逆向き（`player` が `mailbox` を参照）は無い（ホームは `SceneRouter` と `AppContext` 経由でだけ接する）。

### 3-2. 追加するファイル

```
contexts/mailbox/
├─ domain/
│  ├─ entities/
│  │  ├─ mail_item.gd                  MailItem（一覧の 1 通。4-3 の対応）
│  │  ├─ mail_content.gd               MailContent（一覧の添付 1 件）
│  │  ├─ mail_list.gd                  MailList（mails・unread_counts・total_unread）
│  │  ├─ mail_filter.gd                MailFilter（category・priority・only_unread・only_locked。送る本文の組み立てと「有効か」）
│  │  ├─ mailbox_error.gd              MailboxError（error_code の分類〔20001・20002・20004・20005・99999〕と、再試行を出さない 4 つの判定 is_final。文言は持たない）。S5-1 で追加
│  │  ├─ mail_content_view.gd          MailContentView（表示用 1 件: 名前・絵の type/id/item_type・数量）
│  │  ├─ fetch_mail_list_result.gd     一覧の結果（MailList、失敗は error）
│  │  ├─ receive_mail_result.gd        単体の結果（views・失敗した段階〔OPEN / RECEIVE〕・error）
│  │  └─ receive_all_mail_result.gd    一括の結果（total_count・views〔合算前〕・error）
│  ├─ repositories/
│  │  └─ mailbox_repository.gd         MailboxRepository（契約。5 API）
│  ├─ services/
│  │  └─ mail_content_view_builder.gd  MailContentViewBuilder（type・id・数量 → 名前・絵の引き方。mst_item を読む）
│  └─ use_cases/
│     ├─ fetch_mail_list_use_case.gd
│     ├─ open_mail_use_case.gd
│     ├─ receive_mail_use_case.gd      （必要なら open → receive → 所持データへ反映 → 表示用の値）
│     ├─ receive_all_mail_use_case.gd
│     └─ lock_mail_use_case.gd
├─ data/
│  ├─ api/
│  │  ├─ mailbox_list_response.gd      一覧の応答（腐敗防止層）
│  │  ├─ mailbox_value_reader.gd       MailboxValueReader（3 つの Response が共有する、null・欠落・型違い・真偽値・空配列 `[]` の読み方。S5-1 で追加）
│  │  ├─ receive_mail_response.gd
│  │  └─ receive_all_mail_response.gd
│  └─ repositories/
│     └─ mailbox_api_repository.gd     MailboxApiRepository（5 API を ApiClient で呼ぶ）
└─ presentation/mailbox/
   ├─ mailbox.tscn / mailbox_presenter.gd     配線・一覧の取得・遷移・公開の口（シーンから使う API はここだけ）
   ├─ mailbox_list_view.gd                    一覧の領域（行・読み込み中・失敗・空・ヘッダーの未読数）の描画
   ├─ mailbox_filter_bar.gd                   絞り込み（タブ・優先度・トグル）の部品と条件（MailFilter）
   ├─ mailbox_overlay_flow.gd                 詳細・結果・確認の開閉と、書き込みの流れ（`busy`・`dirty` もここ）
   ├─ mailbox_actions.gd                      書き込みの UseCase 呼び出し・冪等キー・録画用の last_action
   ├─ mailbox_recording.gd                    録画ドライバー用の一覧の名前引き・要約（静的関数）
   ├─ mail_row.tscn / mail_row.gd
   ├─ mail_detail.tscn / mail_detail.gd
   ├─ receive_result.tscn / receive_result.gd
   ├─ confirm_dialog.tscn / confirm_dialog.gd
   ├─ content_row.tscn / content_row.gd     添付 1 件の行（詳細・受け取り結果で共用）。S5-2 で追加
   └─ mailbox_text.gd
```

S5-2 で足したもの（設計の表にあった「`MailboxText` は純粋関数」の範囲を、エラー表示の共通処理まで広げた）: `MailboxText.show_error(label, retry_button, error, op)`（メール固有の 5 つは専用の文・4 つは再試行なし、それ以外は `ErrorView` に任せる）と、暗い紺の見た目の `panel_style`・`style_toggle`。`AppContext.mail_content_view_builder()`（行・詳細の添付の名前の引き）。録画ドライバーは `debug/e2e_mailbox_plan.gd`（引数の解釈）・`debug/e2e_mailbox_driver.gd`（操作の流れ）。

`open`・`lock` の応答は中身を使わない（成功か失敗か）ので、専用の Response 型は作らず、UseCase は `Result` をそのまま返す。

| 層 | 責務（既存の流儀に合わせる） |
| --- | --- |
| presentation | 画面状態（初回読み込み・取り直し・空・失敗・通信中）、重ねる部品の開閉、通信中の状態（`_busy`。実体は `MailboxOverlayFlow` の `busy`）、冪等キーの保持（`MailboxActions` が持つ。IdempotencyKey の規約。4-2）。これらは `mailbox_presenter.gd` が配線する（部品の分け方は上の構成図）、文言（`MailboxText`）。UseCase だけを呼ぶ。`setup(...)` で UseCase を渡せる（無ければ `_ready` で `AppContext` から取る。既存の presenter と同じ） |
| domain | 一覧・絞り込み・受け取りの手順（open → receive → 反映）。`MailItem.is_receivable()` のような**表示の可否の規則**（判断の最終はサーバー）。名前・絵の引き方（`MailContentViewBuilder`）。Node に依存しない（D2） |
| data | 5 API の呼び出し、応答 → ドメインモデル（null・欠落・型違いの吸収）。`ApiClient` の `ApiResult` を `AppError` に直して返す |

### 3-3. 依存方向の確認（`make check-deps` の規則に当てた。実際に検査した）

置き方を確かめるため、スクリプトの雛形（`class_name` と、設計どおりの参照だけを書いた空のファイル）を、リポジトリの複製（`app/ core/ master_data/ contexts/`）の中の `contexts/mailbox/` に置き、`tools/check_dependencies.py` を実行した（元のリポジトリには何も置いていない。`project.godot` は読まず、複製にも置かない）。

| 参照（設計どおり） | 該当する規則 | 結果 |
| --- | --- | --- |
| presentation → 同コンテキストの domain、`core/presentation`（`ItemIcon`・`ErrorView`・`NumberText`・`SafeAreaMargins`）、オートロード名（`AppContext`・`SceneRouter`） | P1・P2・A1 | 違反なし |
| domain（use_cases）→ `player/domain/use_cases/ApplyUpdatedResourcesUseCase` | X1（他コンテキストは `domain/use_cases/` だけ） | 違反なし |
| domain（services）→ `master_data/domain/repositories/MstItemRepository`、`core/domain/`（`AppError`・`Result`・`IdempotencyKey`・`JsonReader`・`ItemIconResolver`） | M1・D1 | 違反なし |
| data → 同コンテキストの domain、`core/data/http/ApiClient` | Da1・C1 | 違反なし |
| 命名（`*_use_case.gd` は `domain/use_cases/`、`*_response.gd` は `data/api/`、`*_api_repository.gd` は `data/repositories/`、`*_presenter.gd` は `presentation/`。`class_name` はファイル名のパスカルケース） | N1 | 違反なし |

結果: 違反は、`event_bus.gd` の D2 の 1 件だけ（**複製に `project.godot` を置かなかったため、オートロードの EventBus が Node 継承の例外として扱われなかった副作用で、mailbox とは無関係**）。比較として、わざと違反を書いたファイル（presentation から `MailboxApiRepository` を参照、`PlayerState` を参照）を置くと P1・P2・X1 が出ることも確かめた（検出できる）。**ただし本物のファイルでの検査は S5 の `make check-deps` で行う**（雛形での確認は置き方の妥当性まで）。

### 3-4. AppContext・SceneRouter

- `AppContext`（`app/`）に、`MailboxApiRepository`・`MailContentViewBuilder`・5 つの UseCase を組み立てて持たせ、取得メソッド（`fetch_mail_list_use_case()` など 5 つ）を足す。組み立てに使うのは `_api_client`・`_mst_item_repository`・`_apply_updated_resources_use_case`（いずれも既存）。公開メソッドが増えるが、`app_context.gd` は先頭の gdlint 指定で上限を外している
- **セッション切れのとき消す状態は無い**（メール画面の状態は画面（presenter）が持ち、画面を閉じれば消える）。`_on_session_expired` への追記は不要（却下: メールの一覧をメモリの Repository に持たせて `EventBus.session_expired` で空にする案。一覧は開くたびに取り直すので、永続させる意味が無い）
- `SceneRouter` に `MAILBOX_SCENE`・`goto_mailbox()`（2-1）

## 4. API 呼び出し

### 4-1. 5 つの API

すべて **POST・認証必須**（`ApiClient` が Authorization を付け、401 は refresh して 1 回だけ再送）。URL とメソッドはサーバーの api.md のとおり。

| UseCase | API | 本文 | 冪等キー | 応答から使うもの |
| --- | --- | --- | --- | --- |
| `FetchMailListUseCase` | `POST /mailbox/list` | 有効な絞り込みだけ（`category`・`priority`・`only_unread: true`・`only_locked: true`）。無効な条件はキーごと送らない。条件なしは `{}` | **付けない**（list 系の規約。同じキーの応答が 24 時間再生され、古い一覧が返るのを避ける） | `mailbox_list`・`unread_counts`・`total_unread` |
| `OpenMailUseCase` | `POST /mailbox/open` | `trx_mailbox_id` | 付ける | 成否だけ（`is_opened` は使わない） |
| `ReceiveMailUseCase`（内部で open → receive） | `POST /mailbox/receive` | `trx_mailbox_id` | 付ける | `received_content_list`（`type`・`id`・`amount`）・`updated_resources` |
| `ReceiveAllMailUseCase` | `POST /mailbox/receive_all` | **`trx_mailbox_ids` は送らない**（N5）。タブがカテゴリのときだけ `category` | 付ける | `total_count`・`delivery_content_list`（無いことがある）・`updated_resources`。`received_trx_mailbox_id_list`・`skipped_count`・`delivery_summary` は使わない（D9 の `before_amount`・`after_amount` は当てにならない） |
| `LockMailUseCase` | `POST /mailbox/lock` | `trx_mailbox_id`・`is_locked` | 付ける | 成否だけ（`is_locked` は渡した値をそのまま返す） |

### 4-2. 冪等キー・直列化・排他・メンテナンス

| 項目 | 決めたこと |
| --- | --- |
| キーの持ち主と寿命 | **presenter が操作ごとに持つ**（title-to-home 3-4 の規約）。操作の開始で `IdempotencyKey.generate()`、成功したら捨てる。種類ごとに別のキー: `open`（メールごと）・`receive`（メールごと）・`receive_all`（1 回の操作ごと）・`lock`（1 回の操作ごと） |
| 再試行 | 失敗して再送するとき `IdempotencyKey.can_reuse(error.kind)`: **通信断・409・503・429・500 などは同じキー**（処理済みなら保存済みの結果が返る＝二重付与しない）、**BUSINESS（HTTP 299）は新しいキー**（同じキーでは保存済みのエラーが返り続ける）。メール固有の 4 つの BUSINESS は再試行を出さない（1-4）ので、実際に新しいキーで再送するのは、それ以外の BUSINESS（汎用文の場合）だけ |
| 受け取りの 2 つのキー | 単体の受け取りは `open` と `receive` の 2 呼び出し（5-2）。キーは別々に持つ。どちらが失敗したか（`ReceiveMailResult.failed_step`）で、失敗した方のキーだけを `can_reuse` で扱う。成功した `open` のキーは、再試行でも同じキーで再送してよい（保存済みの成功が返るだけ） |
| 直列化（`player.lock`） | クライアントは**同時に 1 リクエスト**（`_busy`。1-4）。サーバーも同じプレイヤーを直列化する（ロック 30 秒・待ち 5 秒）ので、並行に送ると待たされる。ロックが取れないと 409（`CONFLICT`）→「処理中です。しばらくしてからお試しください」＋再試行（同じキー） |
| メンテナンス 503 | 既存の扱い（`MAINTENANCE`: サーバーの title / message / end_at を出す。`SERVER_BUSY`〔50300〕:「しばらくしてからお試しください」）。メール専用の処理は無い。再試行は同じキー |
| マスターの更新要求 | 200 の応答の `X-Master-Update-Required` は `ApiClient` が検出して裏で更新する共通の仕組み。メール専用の処理は無い |
| 失敗の返し方 | UseCase は例外にせず、結果の `ok`・`error`（`AppError`）で返す。`SESSION_EXPIRED` は presenter が、重ねた部品を先に閉じてから文を見せてタイトルへ（1-4。実装済み） |

### 4-3. Response からモデルへの対応と null の扱い

サーバー api.md 4.3 の表を正とする。ここは**クライアントの読み方**だけ。`data/api` の `*_response.gd` に、null・欠落・型違いの規則を閉じ込める（architecture.md 2 節。domain に生の Dictionary を渡さない）。Godot は JSON の数値を float で持つので、ID・数量は `int()` に直す。

**一覧**（`MailboxListResponse`）

| 応答 | モデル | null・欠落・型違いの扱い |
| --- | --- | --- |
| `mailbox_list`（配列） | `MailList.mails: Array[MailItem]` | キー無し・null・配列でない → 空配列（0 件は `[]` で来る）。要素が辞書でない・`trx_mailbox_id` が数値でない行は**その行だけ捨てる**（他は出す。落とした件数は警告を出す） |
| `unread_counts` | `MailList.unread_counts: Dictionary`（カテゴリ名 → int） | **D6: 0 件のとき `[]`（空配列）、1 件以上でオブジェクト**。配列（空）→ 空の辞書、辞書 → 値を `int()` で読む（数値でない値は 0）、null・欠落 → 空の辞書。**配列のときに `JsonReader` の型違いの警告が出ないよう、Response 側で `is Array` を先に判定する**。未読が 0 のカテゴリのキーは無いので、使うときは 0 を既定にする |
| `total_unread` | `MailList.total_unread: int` | null・欠落・数値でない → 0 |
| `trx_mailbox_id` | `MailItem.trx_mailbox_id: int` | 必須。無ければ行を捨てる |
| `mst_mailbox_id` | `MailItem.mst_mailbox_id: String` | null → 空文字（録画ドライバーが照合に使う） |
| `title`・`body` | `String` | null → 空文字（サーバーは文言が無いと空文字を返す） |
| `category`・`category_label` | `String` | **null 可**（マスターが引けないとき）→ 空文字。空のラベルは行の 2 行目で項目ごと省く |
| `priority`・`priority_label`・`priority_color` | `String` | null 可 → 空文字。色が空・`#RRGGBB` として読めないときは灰 |
| `sender_type_label`・`sender_name` | `String` | null 可 → 空文字（`sender_name` は現状 null になりうる） |
| `category_icon`・`priority_icon`・`content_type_icon`・`sender_id`・`sender_type`・`icon_url`・`is_opened`・`sort_desc` | **読まない** | 絵文字・使わない項目（6 節）。`is_opened` は `is_unread` と同義（Q9。`is_unread` を使う） |
| `is_unread`・`is_received`・`is_protected`・`is_expired` | `bool` | 不可 null だが、真偽値が 0/1 の整数・null・文字列で来ても落とさない: `true` か 0 以外の数 → 真、それ以外 → 偽（login-bonus の真偽値の規則と同じ）。`is_unread` が欠けたときは**既読ではなく未読として扱わない**（偽にする。仮置き） |
| `expires_at`・`read_at`・`received_at` | `String` | null 可 → 空文字（`expires_at` が空は「期限なし」） |
| `created_at` | `String` | 不可。無ければ空文字 |
| `content_list` | `Array[MailContent]` | キー無し・null・配列でない → 空配列。要素が辞書でない行は捨てる |
| `content_list[].content_type`・`content_mst_id`・`content_type_label` | `String` | null → 空文字。**未知の種別でも落とさない**（D3: 一覧には出るが受け取れない、が起こりうる） |
| `content_list[].amount` | `int` | **N1（サーバー #88）: 一覧の `amount` は付与量（`content_quantity × amount`）**。そのまま数量として表示する。数値でない → 0。**数量 0 の添付は一覧に出さない**（サーバーは受け取りでも 0 を付与の対象から除く。サーバー api.md 6.4）。要確認（S5）: 一覧の数量 30 と、受け取り結果の数量 30 が同じこと（録画用シーダーの `multi_quantity` で確かめる。7 節） |
| `has_content` | 使わない | **添付の有無は `contents`（`content_list` から数量 0 の添付を除いたもの）が空かで決める**（0 数量だけの添付のメールは、サーバーでは `has_content` が真でも付与の対象が無く、付与なしで受け取り済みになる。クライアントは「添付なし」として「受け取る」を出さない。仮置き。人の確認待ち） |
| （数量 0 の添付を除く処理の置き場） | `MailboxListResponse`（data/api）が `content_list` を読む時点で除く（仮置き。`MailItem` には除いた後の `contents` だけが入る。`MailItem` が自分で除く案は、Response を経ない生成〔テスト〕で規則が抜けるので却下） |
| `content_list[].rarity` | `String` | null 可 → 空文字（C / UC / R / SR / SSR / UR）。空は出さない |
| `content_list[].is_highlight` | `bool` | 上の真偽値の規則 |

**受け取り（単体）**（`ReceiveMailResponse`）

| 応答 | モデル | 扱い |
| --- | --- | --- |
| `received_content_list` | `Array[MailContentView]` の元（`type`・`id`・`amount`） | キー無し・null → 空配列（添付なしのメールは `[]`）。`id` は文字列に直す（`str()`）。`amount` は `int()` |
| `updated_resources` | `Dictionary`（`ApplyUpdatedResourcesUseCase` の入力） | **D7: 変化が無いと `[]`（空配列）、あるとオブジェクト**。配列 → 空の辞書、辞書 → そのまま、null・欠落 → 空の辞書。（配列のとき警告を出さない） |
| `trx_mailbox_id`・`is_received` | 使わない | 照合のみ（`is_received` は常に真） |

**受け取り（一括）**（`ReceiveAllMailResponse`）

| 応答 | モデル | 扱い |
| --- | --- | --- |
| `total_count` | `int` | 数値でない → 0 |
| `delivery_content_list` | 元（`type`・`id`・`amount`） | **キーごと無いことがある**（添付が 1 件も無いと含まれない）→ 空配列。メールごと・添付ごとに 1 件で、同じ種別・ID が複数並ぶ（表示で合算する。1-3） |
| `updated_resources` | `Dictionary` | 上と同じ（D7） |
| `received_trx_mailbox_id_list`・`skipped_count`・`delivery_summary` | 使わない | ID 指定なしでは、受け取れないメールを外した数が入りうる（MB-U1）。クライアントは使わない（N5） |

**エラー**: HTTP 299 の `error_code`（20001〜20005・99999 など）は `AppError.error_code` に入る。分類は domain の `MailboxError`（`error_code` で分類し、再試行を出さない 4 つを `is_final` で判定する。Kind は問わない）、文言は presentation の `MailboxText`。

## 5. 受け取りの動き

### 5-1. 一覧を取り直すタイミング（書き込み後の整合）

書き込み（`open`・`receive`・`receive_all`・`lock`）の応答は、**応答が確かに返す項目（`is_unread` を偽にする・`is_protected` を渡した値にする・`is_received` を真にする）だけ、画面が持つ一覧の項目に反映する**。未読数・並び・期限切れによる消失は、応答から分からないので**サーバーの値で取り直す**: 書き込みが 1 回でも成功していたら（`_dirty`）、**詳細・結果・確認を閉じたときに `list` を現在の絞り込みで取り直す**（1-4 の「取り直し中」）。「閉じたとき」は、切り替え中の印が立っていない `closed`（詳細・確認から結果への切り替えの途中では取り直さない。1-8）。既読の記録（裏の `open`）の最中に詳細が閉じられたときの取り直しは、`_open_in_background` の完了時に行う（`closed` の時点では `_dirty` がまだ立っていないため、`closed` での取り直しでは拾えない）。

| 案 | 判断 |
| --- | --- |
| 書き込みごとに必ず `list` を取り直す | 却下: 未読の行を開くたびに通信が 2 回続き、詳細の操作ボタンがそのたび無効になる |
| 応答だけで一覧・未読数を更新する（取り直さない） | 却下: 未読数の再計算をクライアントがすることになる（overview 2 節）。受け取りでメールが消えるケース・期限切れの行の扱いも合わない |
| **応答の確かな項目だけ即時に反映し、閉じるとき取り直す（採用）** | 詳細の中の表示（ロックのボタンの文字など）は即時に変わり、数・並び・消失はサーバーの値に揃う |

取り直しの `list` が失敗したときは、一覧の取得の失敗（1-4）として出す。**書き込みの成功は取り消さない**（受け取りは済んでいる）。

### 5-2. 受け取り前に `open`（Q5）・`is_unread` の使用（Q9）

- 詳細を開いた（行をタップした）とき、`is_unread` が真なら `OpenMailUseCase` を**裏で**呼ぶ（詳細の表示はすぐ出す。本文・添付は一覧で返っているので通信を待たない。overview 5 節）。成功したら項目の `is_unread` を偽にする（`_dirty`）。**失敗しても詳細は開いたまま**、パネルの下部に「既読を記録できませんでした」を出す（再試行は出さない。読んだ記録は軽い操作で、次に開いたときまた試す。仮置き）
- 「受け取る」: `ReceiveMailUseCase` は、**`is_unread` が真ならまず `open` を呼ぶ**（Q5 の既定案。受け取りは既読を付けないため。サーバーの `open` は既読済みなら何もせず成功なので、重複しても害は無い）。`open` が**失敗したら受け取りに進まずに、その失敗を返す**（`failed_step = OPEN`）。理由: 通信断なら次の `receive` も失敗する可能性が高く、BUSINESS（メールが見つからない等）なら `receive` も同じ結果になる。「既読だけ失敗して受け取りだけ成功」という半端な状態を作らない。却下した案: `open` の失敗を無視して `receive` へ進む（既読の記録が欠けたまま受け取りが成功しうる）
- 画面の既読・未読の判定は常に `is_unread`（Q9）。`is_opened` は読まない。サーバー S2 の確認で、`open` を呼べば 2 つは常に一致し、食い違う経路は見つからなかった（サーバー api.md 3 節）ので、どちらを使っても結果は同じ
- **一括受け取りは `open` を呼ばない**（メールの数だけ呼ぶことになるうえ、既読の一括化は要件に無い。9 節）。一括受け取りのあと、受け取り済みの未読のメールは「未読かつ受け取り済み」のまま一覧に残る（1-3 の表）。仮置き（人の確認待ち。9 節）

### 5-3. 受け取りの手順（`ReceiveMailUseCase.handle(mail, open_key, receive_key)`）

1. `mail.is_unread` なら `OpenMailUseCase`（`open_key`）。失敗なら返す（`failed_step = OPEN`）
2. `MailboxRepository.receive(mail.trx_mailbox_id, receive_key)`。失敗なら**何も反映せず**返す（`failed_step = RECEIVE`）
3. 成功なら `updated_resources` を **`ApplyUpdatedResourcesUseCase.handle(...)` で所持データへ反映**する（5-5）
4. 応答の `received_content_list` を `MailContentViewBuilder` で表示用の値（名前・絵・数量）にして返す（5-4）

presenter は成功したら（a）所持データは反映済み、（b）項目の `is_received` を真にして `_dirty`、（c）重ねる部品を詳細から結果に切り替える（詳細は見えなくなる）。開いているメールの片づけ（`_detail_mail` を空にする）と、`_dirty` なら一覧の取り直しは、結果を閉じるとき（切り替え中の印が立っていない `closed`。切り替えの `closed` では行わない。1-8）に行う（5-1）。再試行の種類は、次に詳細を開くときに戻る。一括受け取りも同じ形で、重ねる部品を確認から結果に切り替え、結果を閉じるときに取り直す。

### 5-4. 受け取り結果の表示・名前の引き（Q7）

- **種別のラベル・アイコンは、サーバーが一覧で返したもの**を使う方針（Q7 の既定案）だが、アイコン（絵文字）はクライアントで描けるか未確認（0 節 j）なので、**絵は `ItemIcon`（自作の SVG）で出し、サーバーのアイコン絵文字は使わない**（6 節）。ラベル（`content_type_label`）は使う
- **名前**は所持データのマスター `mst_item` から ID で引く。`MailContentViewBuilder`（domain の service。`MstItemRepository` を持つ）の規則:

| `type`（受け取り結果）／`content_type`（一覧） | 名前 | `ItemIcon.setup` の type・id |
| --- | --- | --- |
| `item` | `mst_item`（`content_mst_id`）の名前。引けない・空 → 「<ラベル> (ID:<id>)」 | `item`・id（`mst_item.type` が引ければ渡す。カテゴリの絵のため） |
| `gold`・`food`・`wood`・`stone`（通貨系。`coin`・`iron` も同じ扱い） | `mst_item`（id）の名前。引けない・空 → ラベル（「ゴールド」など） | **`item` に読み替え**・id（ログインボーナスと同じ。`gold` の絵は `items/gold`。`stamina` 以外の通貨は絵が無ければカテゴリ・`unknown` に落ちる） |
| `stamina`・`paid_diamond`・`unit`・`equipment`・`experience`・`alliance_points`・`custom`・未知 | ラベルだけ（引けるマスターが無いので ID は出さない） | その type・id のまま（`ItemIconResolver` が `unknown` にする） |

- ラベルの出どころ: 一覧の `content_type_label`。**受け取り結果の応答にはラベルが無い**ので、`MailContentViewBuilder` が受け取り直前の一覧（`MailList`）から `(type, id)` → ラベルの表を作って引く（単体はそのメールの `contents`、一括は全メール）。表に無い・空のときはラベル代わりに `type` の文字そのものを出す（落とさない。D3 と同じ考え方）
- **数量**: 受け取り結果の `amount`（**付与量**。`content_quantity × amount`。overview 2 節）を使う。一覧の添付の数量（N1 で付与量に揃う）と同じはずだが、食い違ったときは受け取り結果を正とする（サーバーの正本が付与量なので）
- 名前の引きは、画面を開いたとき 1 回ではなく**表示のたび**に `MstItemRepository.get_by_id` を呼ぶ（件数は数件。キャッシュは持たない。`GetLoginBonusDisplaysUseCase` と同じ）。マスターが古い・配信が無い環境（動画用の環境など）では、名前が引けず fallback になる（7 節の前提に書く）

### 5-5. `updated_resources` の反映先とマージ方式（N6）

**既存の `ApplyUpdatedResourcesUseCase` を、そのまま再利用する**（新しい処理は作らない）。

- 反映先: ホームが読む所持データ（`PlayerRepository` の `PlayerState`）。`trx_item_list`・`trx_wallet_list` は `mst_item_id` を主キーに差し替え（無ければ追加・他の行は残す）、`trx_stamina_list` は `type`、`trx_diamond` は非空なら置き換え。**変更のあった行だけが載りうるので、全量置き換えにしない**（既存の方式）
- 反映のタイミング: `receive`・`receive_all` が成功した直後（結果を表示する前）。失敗したときは何も反映しない。ホームへ戻ると `_ready` で作り直すので最新になる
- **反映されないもの（既存の範囲。この機能では広げない）**: `trx_unit_list`・`trx_equipment_list`（ホームが読まない）、`sys_player`（経験値の付与。ホームのレベルは次の login まで古いまま）。ホームの「コイン」は `trx_wallet_list` の `coin` 行から読むので、**メールの `gold`（ゴールド）の受け取りはホームの表示を変えない**（`gold` は別の行。ホームに「ゴールド」の表示は無い）。ダイヤ（無償 = `free_diamond` の `trx_item_list`、有償 = `trx_diamond`）とスタミナ（`trx_stamina_list`）はホームに反映される。確認手順の期待結果はこれに合わせる（7 節）
- 経験値（`experience`）の付与でレベルが上がるなどの反映は、ホームの設計側の問い（`sys_player` を取り込むか）。**未解決点として挙げる**（9 節）
- 却下: login のしなおし（全量の再取得）で代用する案（要件の方針と overview N6 のとおり。通信が増え、画面が止まる）

### 5-6. 期限切れ・受け取り済み・削除済みのエラー（Q8）

サーバーの判定が正本。クライアントは `is_received`・添付の有無（0 数量を除いた `contents`）・`is_expired` で「受け取る」を出すかを決める（1-3）が、**拒否されたらエラー表示**にする。

| 状況 | サーバーの応答（`receive`） | 表示 | 次 |
| --- | --- | --- | --- |
| 期限が切れた（一覧を開いたあとに期限を過ぎた。バッチ前でも拒否。C1） | MAILBOX_EXPIRED 20005 | 「期限が切れています」 | 再試行なし。閉じる → 一覧を取り直す（そのメールは一覧から消える） |
| 受け取り済み（別端末・直前の操作・二重タップの後など） | MAILBOX_ALREADY_RECEIVED 20002 | 「すでに受け取り済みです」 | 同上（一覧で「受け取り済み」になる） |
| 見つからない・論理削除済み（バッチで消えた後の古い一覧。C2） | MAILBOX_NOT_FOUND 20001 | 「メールが見つかりません」 | 同上（一覧から消える） |
| `lock` で削除済み | MAILBOX_ALREADY_DELETED 20004 | 「このメールは削除されています」 | 同上 |
| `open` で削除済み | MAILBOX_NOT_FOUND 20001（C2） | 受け取りの前の `open` の失敗として上と同じ文 | 同上 |

- **期限が近いメールが切れる瞬間**は、一覧を取った後にサーバーの期限を過ぎ、その状態で「受け取る」を押す。`open` は期限切れでも成功する（サーバーの表: 期限切れでも既読にできる）ので、`open` → `receive` の順に進み、`receive` が 20005 になる。**クライアントは自分の時計で期限を判定しない**（端末時計とサーバー時刻のずれ。判断はサーバーだけ）。期限の表示（「期限 MM/DD HH:mm」）はサーバーの文字列のまま
- バックグラウンド復帰・長時間放置で一覧が古くなっても、操作した時点でサーバーが拒否して文を出す。**自動で一覧を取り直さない**（再取得の通信を勝手に増やさない。1-7）

### 5-7. `custom` 添付は受け取れない（D10・サーバー api.md 6.4）

サーバーは `custom` の添付を付与できず、単独では INTERNAL_ERROR（99999）、他の添付と混ざっても（変更 C3 後は）全体を INTERNAL_ERROR にしてロールバックする。**`custom` を受け取れるようにするかは人の確認待ち**（サーバー設計 6.4）。**未知の `content_type` も、受け取りでは MASTER_DATA_NOT_FOUND になり（D3。mst の ENUM 上は実質到達しないとサーバー設計にある）、ID 指定なしの一括が全体失敗になりうる点は `custom` と同じ**（クライアントでは防げない）。クライアントの扱い（仮置き。人の確認待ち）:

| 場面 | 扱い |
| --- | --- |
| 単体の詳細 | **`custom` を含むメールは「受け取る」を無効にし**、「このメールの添付はアプリでは受け取れません」を出す（押しても失敗するのが確定しているため、押させない）。一覧・添付の行の表示は通常どおり（ラベルは「カスタム」、絵は `unknown`） |
| 一括受け取り | **解決済み（MB-U1。人の決定 2026-12-04。サーバー #91）**: `custom` など受け取れない種別の添付（未知の種別を含む）を含むメールは、サーバーが一括（ID 指定なし）の対象から外す（外した数は `skipped_count`。クライアントは使わない）。残りの受け取れるメールは受け取れる。受け取れるメールが 1 通も無いときは MAILBOX_NOT_FOUND（「受け取るものがありません」）。**受け取れないメールは一覧では未受け取りのまま残る**ので、それだけが残った状態で一括を押すと「受け取るものがありません」になる（一覧に未受け取りが見えていても出る。仮置き: 一覧のタブの未読数などは変えない）。単体の「受け取る」は、`custom` を含むメールでは無効にする（MB-P*。サーバーは INTERNAL_ERROR を返す） |
| 99999 の分類 | 単体で `custom` を含まないメールの 99999 は、付与の失敗（C3）。同じ文と再試行を出す |

## 6. マスターデータ・アセット

- **メールのマスター（`mst_message`・`mst_mailbox` など）はクライアントが引かない**。サーバーが一覧のときに解決して返す（タイトル・本文はテンプレート展開済み・言語は `Accept-Language: ja`。カテゴリ・優先度・送信者種別のラベル・色・添付の種別ラベルも返す）。サーバー設計 db.md・api.md（4.3）で確認。overview 2 節のとおり、クライアントのマスターには載せない（配信対象かは未確認だが、引く必要が無い）
- クライアントが引くマスターは **`mst_item` だけ**（添付の名前。5-4）。`master_data` に新しいテーブルの読み取りは足さない
- **ラベル**: 一覧に出すラベル（`category_label`・`priority_label`・`sender_type_label`・`content_type_label`）はサーバーの値をそのまま使う。**タブ・絞り込みの選択肢の文字だけは、クライアントの固定値**（0 件のカテゴリも出すため。1-5。サーバーの文字との二重管理）
- **色**: 優先度の色は応答の `priority_color`（`#RRGGBB`）を `Color.html()` で読む。読めなければ灰
- **アイコン**: サーバーが返すアイコンは絵文字（`category_icon`・`priority_icon`・`content_type_icon`）。**フォントに絵文字があるかが未確認**（0 節 j）なので、**サーバーのアイコンを描かない**（仮置き。人の確認待ち）。代わりに、優先度は左端の色の帯、カテゴリはラベルの文字、添付は `ItemIcon`（既存の自作 SVG）で出す。却下: 絵文字を `Label` で描く（端末によっては四角い欠字になりうる。実機で確かめるまで採らない）。**実機で絵文字が出ると確かめられれば**、優先度・カテゴリの行頭に足す案を人に出す（S5 の確認事項。9 節）
- **新しいアセット**: 画面のためのアセットは**足さない**（`ItemIcon` の既存の絵・背景動画・月・テーマ・フォントを使う）。`stamina`・`paid_diamond`・`unit` などの添付は `unknown` の絵になる（ログインボーナスと同じ規則。ホームのスタミナの絵 `items/stamina_50` は mst_item の ID の絵なので、`type = stamina` の添付には使えない）。絵が欲しくなったら `tools/icons/generate_icons.py` の `ITEMS` に足す（docs/ASSETS.md の手順）。**足さない判断の理由**: 添付に出る ID は現状 `gold`・`free_diamond`・スタミナ薬などで、既存の絵に入っている。`tools/prepare_release_project.py` の分類の変更も要らない（`contexts/` は丸ごと INCLUDE）
- `mst_item` の名前は、動画用の環境で配信ファイルが無いと引けず、fallback の名前（ラベル）になる（recording.md の既知の事象と同じ。7 節の前提）

## 7. 確認手順（S5 で動画に撮る）

### 7-1. 前提

撮影の基本は `Nexus/docs/workflow/recording.md`（Movie Maker・1080x1920・540 幅に変換・PR は人がドラッグ&ドロップ）。**鍵（`NEXUS_CLIENT_SECRET`）が動画・コンソールに映らないようにし、PR の確認欄に 1 行入れる**（recording.md 1・3・4 節）。

1. サーバーを `make up`。`make seed`、`make seed-recording`（規約・ログインボーナスなど。メールとは別）を済ませる
2. クライアントを `--e2e-reset` で 1 回起動してプレイヤーを作り、ホームの `ID: <8 文字>`（= `my_id`）を控える
3. **メールを入れる**（**ケース H は、流してから 1 分以内に画面を開く**。`expiring` の期限は流した時刻から 5 分後で、一覧を取る前に切れると、一覧に出ず手順が成り立たない）: サーバーのリポジトリで `make seed-recording-one SEEDER=RecordingMailboxSeeder RECORDING_PLAYER_MY_ID=<my_id>`（メール 9 通。何度流しても同じ。状態と期限を取り直す。ケースごとに撮り直す前に流し直す）。撮り終えたら `make seed-recording-reset`（受け取りで付与されたものは戻らない）
4. **メールのマスターが API から見えること（確認事項）**: シーダーは mst を**基底 DB**に書く。API が使う版が基底 DB のとき（`make seed-recording` が録画用の版〔`7777777777`〕を作っていない開発 DB）だけ見える。録画用の版が最新のときは、その版の mst DB にメールのマスターが無く、一覧の `title`・カテゴリ・添付が空になる（サーバーの README の注意）。**録画用の版へ入れる手順は未確認**（サーバー README に「このシーダーはやらない」とある）。S5 で、どちらの状態の環境かを最初に確かめる（`list` の応答のタイトルが空でないこと）
5. **アイテム名の確認**: `mst_item` はクライアントが配信ファイルから引く。動画用の環境に配信ファイルが無いと、名前が引けずラベル（「ゴールド」「アイテム (ID:free_diamond)」など）になる。それ自体は仕様どおり（5-4）だが、動画の期待結果の「名前」はこの違いで変わる。両方を確かめる

シーダーで入るメール（サーバー README の表）と、一覧での出方:

| `mst_mailbox_id`（`rec_mail_` の後） | カテゴリ・優先度 | 状態 | 添付（一覧の数量） | 一覧 |
| --- | --- | --- | --- | --- |
| `locked` | system・urgent | 既読・ロック済み | gold 5,000 | 出る（最上位） |
| `opened` | system・important | 既読 | free_diamond 100 | 出る |
| `expiring` | reward・important | **未読**・期限が 5 分後 | gold 300 | 出る（5 分後から出ない） |
| `multi_quantity` | reward・important | 未読 | gold **30**（10×3）・stamina **10**（5×2） | 出る |
| `unread` | system・normal | 未読 | gold 1,000 | 出る |
| `received` | reward・normal | 既読・受け取り済み | stamina_50 の item ×1 | 出る |
| `no_expiry` | friend・normal | **未読**・期限なし | なし | 出る |
| `expired` | system・normal | 期限切れ（`is_delete` = 0） | gold 200 | **出ない**（受け取りは 20005） |
| `deleted` | system・normal | 論理削除済み | gold 200 | **出ない**（受け取りは 20001） |

読み取りの注意（シーダーのコードで確認）: `expiring`・`no_expiry` は `is_opened` が偽なので、**一覧では未読**（README の表の「未読」の語は `unread`・`multi_quantity` だけに付いているが、実データは 4 通が未読）。想定する `unread_counts`: system 1（`unread`）・reward 2（`expiring`・`multi_quantity`）・friend 1（`no_expiry`）、`total_unread` 4。**同じ優先度の中の並び（作成日時の新しい順）は、シーダーが作成日時を指定しないため、実行して確かめる**（未確認。同時刻なら並びが不定）。期限は「今から 30 日後」（`expiring` は 5 分後）で、時刻の表示はサーバーの文字列のまま。

### 7-2. e2e ドライバーに足す引数（案）

`debug/e2e_driver.gd`（既存の引数・流儀に合わせる）。**メールの画面の操作は、メールを識別する `mst_mailbox_id`（`rec_mail_` の後ろの名前。例 `locked`）で指す**（`trx_mailbox_id` は環境ごとに変わるため）。ドライバーは画面の一覧から `mst_mailbox_id` が一致する行を探し、その行をクリックする。

| 引数 | 動き |
| --- | --- |
| `--e2e-open-mailbox[=button\|direct]` | ホームからメール画面を開く（2-4） |
| `--e2e-mailbox-filter=<条件>` | 画面が出たあと、dwell の後に絞り込みを操作する。条件はカンマ区切り: `category:<カテゴリ>`・`priority:<優先度>`・`unread`・`locked`。それぞれタブ・選択肢・トグルをクリックする。例 `category:reward,priority:important` |
| `--e2e-mailbox-open=<名前>` | その行をクリックして詳細を開き、dwell 待つ（既読の確認） |
| `--e2e-mailbox-receive=<名前>` | その行を開き、「受け取る」をクリック。結果が出たら dwell して「閉じる」 |
| `--e2e-mailbox-lock=<名前>` | その行を開き、ロックのボタンをクリック。dwell して「閉じる」 |
| `--e2e-mailbox-receive-all[=<カテゴリ>]` | カテゴリを指定したらそのタブを選び、「一括受け取り」→確認で「受け取る」。結果が出たら dwell して「閉じる」 |
| `--e2e-mailbox-wait=<秒>` | 次の操作の前に、その秒数だけ待つ（一覧を取ったあと、期限が過ぎるのを待つ。ケース H） |
| `--e2e-mailbox-fail=<種別>@<対象>` | `/mailbox/<対象>` の応答だけを偽の失敗にする。種別は `--e2e-fail-login` と同じ（503 / 409 / 429 / network）。**対象は必須**で、`list`・`open`・`receive`・`receive_all`・`lock` のどれか（`@` が無い・対象が不明なら起動直後に `E2E_RESULT: FAIL bad-mailbox-arg <理由>`〔コード 1〕で止める）。失敗させる回数は既存の `--e2e-fail-count`（既定 1）。**他のエンドポイントの通信は数えず、本物のサーバーへ送る**（画面を開いた最初の `list` が失敗の回数を消費して、狙った操作が失敗しない、という事故を避けるため）。`--e2e-fail-skip` は次の行。**`--e2e-fail-count` は login（`--e2e-fail-login`）・ログインボーナス（`--e2e-fail-bonus`）・mailbox で共有される**ので、併用すると回数が混ざる（メールの失敗は単独で使う）。既存の `debug_override`（`_override_request(method, endpoint)`）の方式を、`/mailbox/<対象>` ごとに数えるよう広げる（ケース I・J） |
| `--e2e-mailbox-stale` | 画面を開いたあと、ドライバーが `ReceiveMailUseCase` を直接呼んで、先にサーバー側で受け取り済みにする（対象は `--e2e-mailbox-receive` と同じメール。古い一覧のまま押して 20002 を出す。ケース G） |
| `--e2e-mailbox-back` | メール画面で、操作が済んだあと「戻る」をクリックしてホームへ戻る（受け取りの反映を、ホームの `E2E_RESULT` の値で確かめる） |
| `--e2e-fail-skip=<n>` | `--e2e-mailbox-fail` の対象の最初の n 回は通す（既定 0。`network@list` に `--e2e-fail-skip=1` を付けると、開いたあとの取り直しだけを失敗させる） |
| （出力） | `E2E: 画面 <path>` の行は既存。メール画面が落ち着いたら `E2E: mailbox rows=<件数> total_unread=<数> order=<mst_mailbox_id をカンマ区切りで表示順に> unread_counts=<カテゴリ:数,...>` を出し、終了時の `E2E_RESULT: OK ...` の末尾に最後の操作の結果（`mailbox_action=<種別> result=ok|error:<error_code>`、受け取りなら `received=<type:id:amount,...>`）を足す（目視と照合するため。ホーム・ログインボーナスの前例） |

`E2E_RESULT` のホームの値（コイン・ダイヤ・スタミナ）は既存のまま出るので、メールを受け取ったあとホームへ戻る操作（`--e2e-mailbox-back`。「戻る」をクリック）で、**反映（5-5）を値で確かめる**。

### 7-3. ケース（動画 1 本 1 ケース。期待結果は要件の体験の番号に対応）

サーバーの前提は 7-1（メールを流した直後）。引数は `--e2e-dwell=2` を共通で付ける。

| # | 前提・操作（引数） | 期待結果 |
| --- | --- | --- |
| A | 一覧（体験 1・2）: `--e2e-open-mailbox` | ホームから遷移。一覧に **7 通**（`expired`・`deleted` は無い）。**順**: `locked` → `opened`・`expiring`・`multi_quantity`（important。この 3 通の並びは作成日時の新しい順で未確認）→ `unread`・`received`・`no_expiry`（normal。同上）。`locked` に「ロック」、`received` に「受け取り済み」、`no_expiry` に「添付なし」「期限なし」、`multi_quantity` の添付は「ゴールド ×30」「スタミナ ×10」（一覧の数量が付与量。N1）。タブの数: すべて（4）・システム（1）・報酬（2）・フレンド（1）。ヘッダーに「未読 4」 |
| B | 絞り込み（体験 2）: `--e2e-open-mailbox --e2e-mailbox-filter=category:reward` → 続けて `priority:important`（別の動画で `unread`、`locked`） | `category:reward` → `expiring`・`multi_quantity`・`received` の 3 通（reward）。さらに `priority:important` → `expiring`・`multi_quantity`。`unread` → 未読 4 通。`locked` → `locked` 1 通。**どの組み合わせでもタブとヘッダーの未読数は変わらない**（サーバー仕様）。0 件の組み合わせ（例 `category:friend,locked`）で「条件に合うメールがありません」と「絞り込みを解除」。解除で全部に戻る |
| C | 開く・既読（体験 3）: `--e2e-open-mailbox --e2e-mailbox-open=unread` → 詳細を閉じる | 詳細に本文・添付（ゴールド ×1,000）・「受け取る」「ロックする」。閉じると一覧が取り直され、`unread` の「●」が消え、「未読 3」・system のタブの数が消える（system の未読は 0） |
| D | 受け取る（体験 4）: `--e2e-open-mailbox --e2e-mailbox-receive=opened` → ホームへ戻る | 詳細で「受け取る」→ 受け取り結果「受け取りました」に「無償ダイヤ（またはアイテム (ID:free_diamond)）×100」。閉じると `opened` が「受け取り済み」。**ホームに戻るとダイヤが 100 増えている**（`trx_item_list` の `free_diamond`。`E2E_RESULT` のダイヤで照合） |
| D2 | 受け取る・未読のメール（体験 4。Q5 の確認）: `--e2e-open-mailbox --e2e-mailbox-receive=multi_quantity` → ホームへ | 「受け取る」で（`open` → `receive`）、結果に「ゴールド ×30」「スタミナ ×10」。閉じると**既読（●なし）かつ受け取り済み**（受け取り前に `open` を呼んだ効果）。タブの数が reward 2 → 1。ホームのスタミナが 10 増える（上限を超える扱いはホームの既存の表示規則のまま）。**ホームのコインは変わらない**（`gold` は別の行。5-5） |
| E | 一括受け取り（体験 5）: `--e2e-open-mailbox --e2e-mailbox-receive-all` | 確認ダイアログ「すべてのカテゴリの未受け取りのメールを、（改行）まとめて受け取ります。」→「受け取る」→ 結果「N 件のメールを受け取りました」（流し直した直後なら、未受け取り・期限内の 6 通: `locked`・`opened`・`expiring`・`multi_quantity`・`unread`・`no_expiry`。`received` は含まない）に、ゴールドなどが**合算**されて並ぶ。閉じると一覧は全部「受け取り済み」（未読は残る＝「●」と「受け取り済み」が同居。5-2）。再度「一括受け取り」→ 確認 → 「受け取るものがありません」（20001）。カテゴリ指定（`--e2e-mailbox-receive-all=reward`）では、確認が「カテゴリ「報酬」…」になる |
| F | ロック（体験 6）: `--e2e-open-mailbox --e2e-mailbox-lock=unread`（再実行で解除） | 詳細のボタンが「ロックする」→「ロックを解除」に変わり、閉じると一覧の `unread` に「ロック」。絞り込み `locked` で 2 通（`locked`・`unread`）。もう一度押すと外れる |
| G | 受け取り済みのエラー（体験 7）: `--e2e-open-mailbox --e2e-mailbox-stale --e2e-mailbox-receive=unread` | 古い一覧で「受け取る」→ 20002 →「すでに受け取り済みです」、再試行なし。閉じると一覧で `unread` が受け取り済み。二重付与なし（ホームの値で確認） |
| H | 期限が切れる瞬間（体験 7）: **`expiring`（流した時刻から 5 分後に切れる）を流して 1 分以内に画面を開く** `--e2e-open-mailbox --e2e-mailbox-wait=330 --e2e-timeout=900 --e2e-mailbox-receive=expiring` | 一覧に `expiring` が出ている状態で 330 秒待ち（一覧は自動で取り直さない）、「受け取る」→ `open` は成功 → `receive` が 20005 →「期限が切れています」、再試行なし。閉じると一覧から `expiring` が消え、未読数が 1 減る。**撮り方（仮置き）**: 待ちを含めて録画し、待ちの区間を `ffmpeg` で切って前後をつなぐ（待ち区間は映さない。切ったことを PR に書く）。**ドライバーで確かめる項目**: ① 待ちの間 `ApiClient` が通信しない（自動再取得をしない約束。1-7）② `--e2e-timeout`（既定 120 秒）を待ちより長くする③ 停滞検出（`--e2e-stall-sec`、既定 30 秒）は、**秒数とクリック回数（`--e2e-stall-clicks`）の両方を満たしたときだけ働く**。待ちの間はクリックが無いので誤検出しない見込み（未確認）。S5 で確かめ、FAIL になるなら `--e2e-stall-sec=0` にする（または待ちの間は検出を止める）。**「待つ間 `ApiClient` が通信しない」ことの確かめ方は S5 で決める**（仮置き）。サーバーの時計に頼るので、端末の時計ずれは関係しない |
| I | 通信断・再試行（体験 7）: `--e2e-open-mailbox --e2e-mailbox-fail=network@receive --e2e-mailbox-receive=locked` | `locked` は既読なので `open` は呼ばれず、操作は `receive` だけ。その 1 回目が失敗し、詳細に「通信できませんでした。電波の良い場所でお試しください」＋「再試行」。再試行で成功し、結果が出る。**再送が同じ冪等キーであること**は動画では確かめられない（ドライバーはリクエストのヘッダーを見られない）ので、**単体テスト（8-1 の `MailboxApiRepository`・presenter のテスト）で確かめる**（7-4）。未読のメール（`unread` など）で撮るなら、`open` が先に 1 回成功してから `receive` が失敗する流れになる（`failed_step = RECEIVE`。再試行では `open` を同じキーで送り直す） |
| I2 | 一覧の通信失敗（体験 7）: `--e2e-open-mailbox --e2e-mailbox-fail=network@list` | 画面を開いた最初の `list` が失敗し、一覧の領域に文＋「再試行」。再試行で一覧が出る。ほかの通信（`open`・`receive` など）は影響を受けない |
| J | メンテナンス・排他（体験 7）: `--e2e-open-mailbox --e2e-mailbox-fail=503@receive --e2e-mailbox-receive=locked`（別の動画で `409@receive`。一覧の取得を失敗させるなら `@list`） | 503: メンテナンスの文＋再試行。409: 「処理中です。しばらくしてからお試しください」＋再試行。再試行で成功する |
| K | 空（体験 1）: 受信箱を空にする（`make seed-recording-reset` の後に画面を開く） | 「メールがありません」。「一括受け取り」を押すと確認 → 「受け取るものがありません」 |
| L | セッション切れ: `--e2e-corrupt-token`・`--e2e-corrupt-refresh` 相当 | 詳細・確認が開いていれば先に閉じ、一覧の領域に文（再試行なし）を出して 2 秒後にタイトルへ（1-4。実装が追いついてから確かめる。必要なら） |

- ケース H は、シーダーの `expiring`（5 分後）に頼る。別の方法として、一覧を出したあと人がサーバーの DB で `expires_at` を過去にする方法もある（手順は未確認）
- **録画で、画面の値をコマで 1 つずつ目視する**（review-checklists S5。ラベルが幅 0 に潰れない・添付の絵と名前が合う・数量が合う）。`ffmpeg -ss` で、一覧（A）・詳細（C）・結果（D・E）・エラー（G・H・I）のコマを抜く

### 7-4. その他の確認（動画以外）

- 冪等キーの確認（**単体テストで確かめる**。e2e のドライバーはリクエストのヘッダーを見られず、キーの値をログに出さないため、動画・`E2E:` の出力では確かめない）: ① `MailboxApiRepository` のテスト（偽の `ApiClient` が受け取った `options` を記録する）: `list` の呼び出しに冪等キーが**無い**、`open`・`receive`・`receive_all`・`lock` には**ある** ② presenter のテスト（偽の UseCase が受け取ったキーを記録し、**値ではなく「前回と同じか・別か」だけを比べる**）: 通信断・503・409 の後の再試行は**同じキー**、20002・20005 などの BUSINESS の後に閉じて始める新しい操作は**別のキー**、成功のあとの次の操作も別のキー。キーの値はテストの出力にも出さない（同じ・別の判定だけ）。ケース G・H・I は、動作（エラー文・再試行・一覧の更新）を動画で確かめる
- `make check-quiet`（依存方向 → lint → format → テスト → 複製の起動）。`make check-release-quiet`（製品用の複製。`contexts/mailbox/` は INCLUDE の `contexts/` に入るので分類の変更は不要）
- 実機の確認（**未確認のまま PR に書く**）: スクロールとタップの見分け（1-7）、Android の戻る操作、実機の安全領域、絵文字の表示（6 節）、60fps（メール画面は行数が多いと重くなりうる。一覧は全件を返し、行を全部作る方式〔仮置き〕なので、数十通を超えると重くなる可能性がある。9-3 の MB-U5）

## 8. テスト・実装の段取り・ドキュメント

### 8-1. 追加・変更するテスト（GdUnit4。観点。`make check-quiet` を通す）

「前提 → 操作 → 期待」をテストごとに書く（coding-standards の規約）。偽の Repository は `tests/unit/contexts/mailbox/domain/fake_mailbox_repositories.gd` に置く。

**data**
- `MailboxListResponse`（サーバー api.md 4.3 の例の JSON を固定の入力にする）: 正常 / `mailbox_list` が空・null・キー無し・配列でない / **`unread_counts` が `[]`（D6）と辞書の両方**（警告を出さずに空の辞書）/ `category`・`priority_*`・`sender_*`・`expires_at` などの null / `content_list` が無い・null / 真偽値が 0・1・null・文字列 / `trx_mailbox_id` が無い行は捨てて他は読む / 未知の `content_type` でも落ちない / `amount` が付与量（`content_quantity` ≠ 1 の例）/ **`amount` が 0 の添付が除かれる**（0 数量だけのメールは `contents` が空）/ `rarity` null
- `MailboxValueReader`（3 つの Response が共有する読み取り）: 専用のテストは置かず、上の Response のテストが、null・欠落・型違い・真偽値・`[]`（D6・D7。警告なしで空の辞書）の読み方を通して確かめる
- `ReceiveMailResponse`・`ReceiveAllMailResponse`: **`updated_resources` が `[]`（D7）と辞書の両方**、`received_content_list`・`delivery_content_list` が無い（キーごと欠ける）・`id` が数値で来ても文字列に直る
- `MailboxApiRepository`（`login_bonus_calendar_api_repository_test` の方式。偽の `ApiClient`）: **`list` は冪等キー無し**・本文は有効な条件だけ（無効な条件はキーごと無い）・条件なしは `{}` / `open`・`receive`・`receive_all`・`lock` は冪等キーつきで本文が仕様どおり / **`receive_all` は `trx_mailbox_ids` を送らない**・`category` は指定時だけ / `ApiResult` の失敗が `AppError` になる（299 で `error_code` が入る）
**domain**
- `MailFilter`: 有効な条件の判定・本文の組み立て
- `MailboxError`: `error_code` の分類（20001・20002・20004・20005・99999・それ以外・コード無し・null）と `is_final`（4 つだけ真。99999 は偽）。Kind を問わない
- `MailItem.is_receivable()`: 添付あり・未受け取り → 真 / 添付なし・受け取り済み・`is_expired` → 偽 / **`custom` を含む → 偽**
- `MailContentViewBuilder`（表の全行）: `item` で名前が引ける・引けない（null）・空 / 通貨系（`gold` など）の読み替えと fallback のラベル / ラベルを一覧から引く・引けない（`type` の文字）/ 未知の種別で落ちない
- `FetchMailListUseCase`: 条件の受け渡し・失敗でそのまま error
- `ReceiveMailUseCase`: **未読なら `open` → `receive` の順**（呼び出しの記録）/ 既読なら `open` を呼ばない / **`open` が失敗したら `receive` を呼ばず `failed_step = OPEN`** / `receive` が失敗したら `ApplyUpdatedResourcesUseCase` を呼ばない（`failed_step = RECEIVE`）/ 成功で `ApplyUpdatedResourcesUseCase` が呼ばれ（本物の PlayerRepository に所持が反映される: `free_diamond`・`stamina`・通貨）、表示用の値が数量どおり / `updated_resources` が空でも落ちない
- `ReceiveAllMailUseCase`: ID を送らない・`category` の受け渡し・成功で反映・20001 を呼び出し側に返す（文は presenter）
- `OpenMailUseCase`・`LockMailUseCase`: 成否
- `IdempotencyKey.can_reuse` の使い方: BUSINESS は偽（presenter のテストで見る）
**presentation**
- `MailboxText`: 日時の整形（正常・空・形式違い）、色（`#RRGGBB`・空・不正）、**エラー文（`MailboxError` の分類ごとの文。20001〜20005・99999・`receive_all` の 20001 の別文・それ以外は `ErrorMessages`）**、再試行の可否（20001・20002・20004・20005 は不可、他は可）、`show_error` の再試行ボタンの出し分け
- `MailRow`: 未読・既読・受け取り済み・ロック・添付なし・期限なし・添付 3 件以上（「ほか N 件」）・null のラベルを省く・**ラベルが幅 0 に潰れていない**（`size.x > 0`。review-checklists のログインボーナスの振り返りの検査）・`ItemIcon` が入る
- `MailboxPresenter`（偽の UseCase。シーンを作る）: 初回「読み込み中…」→ 一覧 / 0 件で空（絞り込みなし・あり）/ 取得失敗で `ErrorView`（再試行で同じ条件）/ タブ・優先度・トグルで条件つきの `list` / 通信中（`flow.busy`）の間は二重に送らない / 行のタップで詳細 → 未読なら `open` が裏で呼ばれる・失敗しても詳細は開いたまま / 「受け取る」の可否（`is_receivable`）/ **受け取りの成功 → 結果 → 閉じると一覧を取り直す** / **メール固有の 4 つのエラーでは再試行ボタンを出さない・他では出す** / **再試行のキー: 通信断は同じ・BUSINESS の後は新しい**（スロットごとの冪等キー。`MailboxActions`。スロット名 `open:`・`receive:`・`lock:`・`receive_all:`）/ 一括: 確認の対象の文（すべて・カテゴリ・絞り込みの注意）→ 受け取る → 結果 / 一括の 20001 が「受け取るものがありません」/ セッション切れでタイトルへ（ルーターの偽物）/ 画面を離れたあとの応答で落ちない（`MailboxOverlayFlow._is_gone()` の確認。解放・ツリーから外す両方）
- 重ねる部品（`Overlay` に付けた `OverlayHost`。単体の挙動は `overlay_host_test.gd` が持つので、ここは配線を確かめる）: 暗幕のタップ〔マウス左・タッチ〕は通信中は閉じない（詳細は既読の記録中だけ閉じられる）・閉じると背面が操作できる / 部品の「閉じる」は `request_close()` を通る / 戻る操作で閉じる（無ければ「戻る」）/ 詳細→結果・確認→結果の切り替え（`closed` が先、`opened` が後）では取り直さず・`_detail_mail` も残り、結果を閉じたときに 1 回だけ取り直す・`_detail_mail` が空になる / `open` が false のとき（遷移中・部品が解放済みなど）に印が残らない・解放済みで `NONE` になったときはその場で取り直し・片づけをする / エミュレートされたマウスは暗幕のタップにならない。暗幕へのタップは `Overlay` のホストに対して送る（`Overlay/Dim` は無い）
- シーンの検査: 行・装飾の `mouse_filter`（ラベル・アイコン・帯は `IGNORE`）、1080x1920 と 720x1280 で全体が画面に収まる（ホームのレイアウトテストの方式）
- `SceneRouter`: `MAILBOX_SCENE` の定数が実在する
- e2e ドライバーの引数（`E2eMailboxPlan`。S5-2）: 引数の解釈（不正は理由つきのエラー）・偽の失敗の数え方（対象だけ数える・`--e2e-fail-skip`・`--e2e-fail-count`）・`E2E_RESULT` の書式
- `MailboxOverlayFlow`（セッション切れ。1-4。`mailbox_presenter_session_expired_test.gd`・`mailbox_overlay_host_wiring_test.gd`）: 既読・受け取り・ロック・一括の各失敗で `SESSION_EXPIRED` のとき、部品が**閉じて**から文が出る（部品の中に文が出ない）/ 一覧の領域に文が出て再試行は出ない / 取り直しの通信が走らない / 遷移中は行・タブ・暗幕・戻るを受けない / 2 秒後に遷移が呼ばれる
- **ホーム**: 2-3 の変更（メールの接続・`goto_mailbox` が 1 回・ログインボーナスと `_is_leaving` を共有・ルーターなしで落ちない）
- **依存方向**: `make check-deps`（本物のファイルで P1・P2・X1・M1・Da1・N1 に違反しないこと）

### 8-2. 実装の段取り

**2 つの PR に分ける**（仮置き。人の確認待ち）。S5 は画面があるので、動画つき。

| PR | 内容 | サーバー・動画 |
| --- | --- | --- |
| S5-1（`feature/mailbox-data-domain`） | `contexts/mailbox/` の domain・data（Response・Repository・UseCase・`MailContentViewBuilder`・`MailFilter` 他）、`AppContext` の組み立て、単体テスト。**画面・入口・ドライバーは入れない** | 不要（偽の通信層）。動画なし |
| S5-2（`feature/mailbox-screen`） | presentation（メール画面・詳細・結果・確認・`MailboxText`）、`SceneRouter.goto_mailbox()`、**ホームのメールボタンの接続**（2-1）とホームのテスト・home-player-info の設計への追記（2-2・2-3）、e2e ドライバーの引数（7-2）、ドキュメント（8-3）。**動画（7-3 のケース）** | 必要（録画用シーダー。7-1）。人が静止画で見た目を確定してから撮る |

却下: 1 つの PR（domain・data・画面・ホームの変更・ドライバー・ドキュメントが 1 つで、レビューが大きくなる。cost-control の「レビューは 2 周まで」に収まりにくい）。分けると S5-1 を先にレビューでき、S5-2 の画面は domain の契約に対して書ける。**S5-2 の動画の前に、人が 1 節のワイヤー（静止画）で見た目を確定する**。

### 8-3. 変更するドキュメント（実装 S5 で行う。ここでは一覧だけ）

| 文書 | 更新 |
| --- | --- |
| `docs/design/home-player-info/client_design.md` | 2-2 の追記（P3 の変更） |
| `.claude/architecture.md` | 階層の contexts の一覧に `mailbox/`、10 節の画面の流れの表にメール画面を追加、「ホーム → メール → ホーム」の遷移 |
| `.claude/api.md` | メールの 5 API（項目はサーバーの api.md を指し複製しない）。冪等キーの対象に `open`・`receive`・`receive_all`・`lock`（`list` は付けない）。「`updated_resources` を読むのは…」の節に、メールの受け取り（`receive`・`receive_all`）を追加（読む機能が増えた）。メール固有のエラーコード 20001〜20005 の文言の置き場（`MailboxText`） |
| `.claude/implementation-history.md` | この機能の経緯 |
| `CLAUDE.md` | 変更なし（コマンド・規約は増えない。画面ごとの設計の例に mailbox を足すかは任意） |
| `docs/ASSETS.md` | 変更なし（アセットを足さない。6 節） |
| `Nexus/docs/workflow/recording.md`（Nexus 側。別の PR） | メール画面の e2e 引数（7-2）と、`RecordingMailboxSeeder` の手順（7-1）への 1 行の追記。「ドライバーの主な引数」の列挙に `--e2e-open-mailbox` などを足す |
| `Nexus/docs/progress/mailbox/progress.md`・`issues.md`（Nexus 側） | S4 の行を更新（司令塔の作業） |

## 9. 未解決点と仮置き

AI の仮置きはすべて人の確認待ち。決定ではない。

### 9-1. 人の確認待ち（overview の N1・N4 ほか）

| # | 内容 | 既定案（仮置き） | 影響 |
| --- | --- | --- | --- |
| N1（overview） | 一覧の添付の `amount` を付与量（`content_quantity × amount`）に揃える（**コードで確認済み**: サーバーの `ListResponse` は添付の `amount` に `getTotalQuantity()`〔付与量〕を返す）。**この設計は一覧の数量を付与量として表示する前提**（4-3） | そのまま数量として表示。受け取り結果の数量を正とする（5-4） | 揃っていない場合、一覧の数量と受け取った数量が食い違う。シーダーの `multi_quantity`（一覧 30・10、受け取り 30・10）で S5 に確かめる（7-3 の A・D2）。外れたとき一覧の数量は「受け取り結果で確定」に切り替える（overview N1 の別案） |
| N4（overview） | メール画面への入口 | ホームの既存の「メール」ボタンの押下から遷移（2 節）。録画は `--e2e-open-mailbox`（`button`。`direct` は保険） | ホームの設計・テストの追記を伴う（2-2・2-3）。人が却下する場合、ホームの P3 のまま・メール画面への入口は別機能になる |
| N6 | `updated_resources` の反映先 | **既存の `ApplyUpdatedResourcesUseCase` を再利用**（5-5。overview の「読む処理が無い」は古かった） | 新しい処理は作らない。経験値などの反映は未解決（下） |
| Q5 | 受け取り前の `open` と、失敗時 | 未読なら `open` → `receive`。`open` が失敗したら受け取りに進まない（5-2） | 却下: 無視して進む |
| Q7 | 受け取り結果の表示 | 数量は応答、名前は `mst_item`、絵は `ItemIcon`（6 節）。サーバーのアイコン（絵文字）は描かない | 絵文字が実機で出るなら足す案を出す（実機の確認待ち） |
| Q8 | エラー文言 | 1-5 の表のとおり（期限切れは「期限が切れています」） | 文言の最終は人 |
| Q9 | `is_unread` を使う | 使う（5-2） | サーバーの確認で 2 つは一致する |

### 9-2. この設計で新しく出た仮置き

| # | 内容 | 既定案（仮置き） | 理由 |
| --- | --- | --- | --- |
| MB-P1 | 画面の構成・サイズ・色・文言（1 節の全部） | 1 節のとおり。**人がワイヤーで確定する** | recording.md の前提 |
| MB-P2 | 絞り込みの UI の出し方 | カテゴリはタブ、優先度は `OptionButton`、未読のみ・ロック中のみはトグル（1-6）。絞り込みは画面を離れると保持しない | 要件 F2 の範囲 |
| MB-P3 | 一括受け取りの確認ダイアログ | 出す（対象のカテゴリを見せ、優先度などの絞り込みが反映されないことを伝える） | 絞り込みと一括の対象が食い違う。要件にはない UI（却下: 絞り込み中は無効にする） |
| MB-P4 | 一括受け取りの結果の表示 | 同じ種別・ID を合算して出す（表示だけ） | 長くなるのを避ける。`skipped_count` は出さない |
| MB-P5 | 一覧を取り直すタイミング | 応答の確かな項目を即時に反映し、詳細・結果・確認を閉じたとき取り直す（5-1） | 未読数の再計算を避け、通信を減らす |
| MB-P6 | タブ・優先度の選択肢の文字を固定で持つ | サーバーの `Category::label`・`Priority::label` と同じ文字を固定 | 0 件のカテゴリも出すため。サーバーの文字が変わると食い違う（二重管理） |
| MB-P7 | `custom` 添付のメールは単体で「受け取る」を無効 | 無効にして理由を出す（5-7） | 押しても失敗が確定 |
| MB-P8 | 絵文字を使わない | サーバーのアイコンを描かない（6 節） | フォントの絵文字が未確認 |
| MB-P9 | ホームのメールボタンと `_is_leaving` をログインボーナスのボタンと共有 | 共有する | 二重遷移の防止 |
| MB-P10 | PR を 2 つに分ける | データ・ドメインと画面（8-2） | レビューの大きさ |
| MB-P11 | 日時の表示はサーバーの文字列を切り出す（時差の変換をしない） | そのまま | サーバーの時刻のタイムゾーンは未確認 |
| MB-P12 | 一覧は全行を作る（遅延生成・仮想化をしない） | まず全行 | 件数の上限が無い（Q6）。数十通を超えたら見直す（MB-U5） |

### 9-3. 新しく出た未解決点（人の判断・調査が要る）

| # | 内容 | 状態 |
| --- | --- | --- |
| MB-U1 | **解決済み**（人の決定 2026-12-04。サーバー #91）: 受け取れない種別の添付（`custom`・未知の種別）を含むメールは、ID 指定なしの一括受け取りの対象から外される。以前は 1 通でもあると全体失敗になり誰の分も受け取れなかった（サーバー api.md 6.4・D10・7.5） | 残る論点: `custom` を単体で受け取れるようにするか（別の未決。サーバー側）。受け取れないメールだけが残るとき、一覧には未受け取りで見えるのに一括は「受け取るものがありません」になる（5-7）。見せ方は S5 の画面で確認 |
| MB-U2 | `experience`（経験値）などの付与で変わる `sys_player`（レベルなど）を、ホームに反映するか。現行の `ApplyUpdatedResourcesUseCase` は取り込まない | ホームの設計側の問い。メールの経験値の添付はホームに反映されない（再ログインまで）。必要なら home-player-info の変更として扱う |
| MB-U3 | ホームの「コイン」は `coin` 行だけを見る。メールの `gold` の受け取りは、ホームの数字を変えない | 仕様どおり（`gold` と `coin` は別）。人が「ホームのコインに足すべき」と考えるなら、ホーム・サーバーの定義の確認が要る（人が了承 2026-12-04） |
| MB-U4 | メールのマスターが、録画用の版が最新の環境の API から見えるか（7-1 の 4）。録画用の版へ入れる手順 | **未確認**（サーバー README に「やらない」とある。S5 で環境を確かめる） |
| MB-U5 | 一覧の件数が多いときの性能（全件・全行を作る）と、スクロールとタップの見分け（実機） | 実機は未確認。動画は PC のデスクトップ。S5 の実測の結果で、仮想化や上限の別機能（Q6）を検討 |
| MB-U6 | 絵文字がフォントで出るか（0 節 j・6 節） | **未確認**。実機・デスクトップで確かめ、出るなら人に足す案を出す |
| MB-U7 | 受け取り結果の名前: `unit`・`equipment` は `mst_unit`・`mst_equipment` から名前を引ける（マスターのリポジトリは既に在る）が、Q7 の既定案（`mst_item`）に従い、ラベルだけにした | 必要になったら足す（添付にそれらが使われるようになってから） |
| MB-U8 | 同じ優先度の並び（作成日時の新しい順）をシーダーのデータで見たとき、並びが不定になりうる（作成日時を指定していない） | S5 で実行して確かめる。動画の期待結果（A）に影響 |
| MB-U9 | 日時のタイムゾーン（サーバーの文字列をそのまま表示） | 未確認。時差の変換が要るなら別途 |
| MB-U10 | 一括受け取り後、受け取り済みの未読のメールが「未読のまま」残る（5-2） | 既読の一括化は要件に無いので足さない（下の RoK の表）。人が違和感なら要件の改訂 |
| MB-U11 | **解決済み**（人の確認 2026-12-04。サーバー #90）: `updated_resources` のスタミナのキーは `trx_stamina_list`（複数形。何を受け取っても対応できるようにするため）。サーバーの `mailbox/api.md` と `.claude/coding-standards.md` の `trx_stamina` は typo で、直した | クライアントの設計・実装は `trx_stamina_list` のまま（既存の `ApplyUpdatedResourcesUseCase`） |

### 9-4. RoK にあって要件にない挙動（足さない）

**RoK の挙動の細部は確かめていない**（人の発言「参考にしている」だけ）。以下は overview の N10 の例と、一般的なメール機能の候補を挙げたもので、**同作にあると主張するものではない**。いずれも**要件にないので、この設計は足さない**。要るなら人が別機能として要件に起こす（要件の改訂から）。

| 挙動 | この設計の扱い |
| --- | --- |
| 手動削除（1 通ずつ・一括） | 足さない（要件の対象外。API も無い） |
| 返信・プレイヤー間メッセージ | 足さない（要件の対象外） |
| 保存件数の上限・古いメールの自動整理 | 足さない（Q6。件数上限・ページングなし。期限切れの自動削除は F14 でサーバーが行うだけ） |
| 既読の一括化（全部を既読にする操作） | 足さない（要件に無い。一括受け取りも既読を付けない。5-2） |
| 新着の通知・トースト・ホームの未読バッジの数字 | 足さない（要件の対象外。バッジは枠のまま。N4） |
| 期限が近いメールの強調・残り時間のカウントダウン | 足さない（要件に無い。期限は絶対時刻の文字で出すだけ） |
| 並べ替えの切り替え・検索 | 足さない（並びはサーバーの順。F3） |
| 添付の個別受け取り（1 メールの添付の一部だけ） | 足さない（メール単位でしか受け取れない。F7） |
| 添付の「お気に入り・ピン留め」 | 足さない（ロックは期限切れの自動削除を防ぐ印で、並びや表示を変えない。F13） |

### 9-5. 確かめたこと・確かめられなかったこと

**コードで確かめた**: 0 節の a〜m（`ApplyUpdatedResourcesUseCase` の存在と取り込む範囲、`ApiClient`・`IdempotencyKey`・`ErrorView`・`ErrorMessages`・`MstItemRepository`・`ItemIcon`・ホームの導線とテスト・`SceneRouter`・e2e ドライバー、サーバーの `ContentType`・`Category`・`Priority` の絵文字・ラベル、録画用シーダーのコード）。依存方向は、雛形のスクリプトで `tools/check_dependencies.py` を実行して確かめた（3-3）。

**確かめていない（未確認）**: ① 画面の実際の描画・レイアウト（この設計はコードを書かないので、ワイヤー用の仮置きの値。S5 で実画面で直す）② フォントの絵文字（0 節 j）③ 実機のタッチ操作・安全領域・戻る操作 ④ サーバーの実機の応答（HTTP 経由・冪等キー・`player.lock` を通したメールの API。サーバー設計の U6 と同じ）⑤ 録画用シーダーでメールのマスターが API から見える環境の作り方（MB-U4）⑥ 一覧の数量が付与量になっていること（コードでは確認。実行で確認するのは 7-3 の A・D2）⑦ 同じ優先度の並び（MB-U8）⑧ ケース H の待ち時間を含む撮り方 ⑨ 時刻のタイムゾーン（MB-U9）。
