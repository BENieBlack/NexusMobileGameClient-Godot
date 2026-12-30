# ガチャ（gacha）クライアント設計

- 要件（正。ここには複製せず記号で指す）: `Nexus/docs/requirements/gacha.md`（G-F1〜G-F9 = 機能要件、決定 1〜7、Q = 確認事項）
- 全体設計（入力。マージ済み）: `Nexus/docs/design/gacha/overview.md`（U1〜U12 = 未解決点。U4・U5・U6・U8・U9 がクライアントの決め）
- サーバー設計（入力。マージ済み。**API の項目名・型・null・エラーコードの正**）: `NexusMobileGameServer-Laravel/docs/design/gacha/{api,db,sequence}.md`。ここには、クライアントが何を読み、どう扱うかだけを書く
- 前提にするクライアント設計: [title-to-home](../title-to-home/client_design.md)（login・冪等キー 3-4・エラー 1-3）、[mailbox](../mailbox/client_design.md)（一覧画面・重ねる部品・`updated_resources` の取り込み）、[login-bonus-calendar](../login-bonus-calendar/client_design.md)（login 応答の追加項目・マスターの引き方）、[home-player-info](../home-player-info/client_design.md)（ホームの導線）
- 規約: `.claude/architecture.md`（3 層・依存ルール・命名・9 節の規則 ID）、`.claude/coding-standards.md`、`.claude/api.md`

> 状態: 設計（S4）。人の確認待ち。**この文書はコードも他の設計 md も変えない**（ホームの設計・テストへの追記は 1-2 に「何をするか」だけを書き、実際の追記は実装 PR と同時に行う）。実コード（contexts・core・master_data・app）を読んで書いたが、**コードは実行していない**（Godot・テスト・サーバー API とも）。実行して確かめていないことは「未確認」と書く。画面の見た目は、人が静止画（ワイヤー）で確定する前提で、**数値（サイズ・色・余白）と配置は仮置き**（AI の案で、人の決定ではない）。「仮置き」は 9 節に集約する。

## 0. 現状の確認結果（設計の前提。コードを読んで確かめた）

| # | 確認したこと | 場所 |
| --- | --- | --- |
| a | ガチャの画面・`contexts/gacha/` は無い。`debug/api_test` に `POST /gacha/draw` を呼ぶボタンがあるだけ（本文のキーが `gacha_id` で、サーバーの `mst_gacha_id` と食い違う古い呼び出し。本設計では使わない） | `debug/api_test/api_test.gd` |
| b | マスターは `mst_gacha` だけ読み取りモデル `MstGacha`（`id`・`sort_desc`・`is_active`・`start_at`・`end_at`・`daily_limit`・`has_step_up`）と `MstGachaRepository`（`get_all`〔sort_desc 降順・id 昇順〕・`get_by_id`）がある。**`mst_gacha__l10n`（title・description）・`mst_gacha_cost`・`mst_gacha_rarity_rate`・`mst_gacha_step`・`mst_gacha_step_bonus`・`mst_gacha_step_bonus_content` を読む部品は無い** | `master_data/domain/`・`master_data/data/repositories/local_mst_gacha_repository.gd` |
| c | 同梱 DB は `REQUIRED_TABLES`（`mst_gacha`・`mst_unit`・`mst_equipment`）だけを引ける。**それ以外のテーブルは、配信（更新 DB）にあるときだけ引ける**（`select_rows` はテーブルを持たないと空配列）。`mst_item` と同じ扱い | `master_data/data/local/master_database.gd` |
| d | `LoginUseCase.handle(idempotency_key)` は取得 → `ApplyLoginDataUseCase`（player）→ ログインボーナス → `ApplyLoginInformationUseCase`（information の公開 UseCase）の順に反映する。`LoginResponse` は `trx_gacha_list`・`daily_reset_at` を読まない（未知のキーは無視） | `contexts/login/domain/use_cases/login_use_case.gd`・`data/api/login_response.gd` |
| e | information は、login と information の両方が使う行の型 `SysInformation`（`parse_list` つき）を **`core/domain/models/`** に置いて、login の data が他コンテキストの型を参照せずに済ませている（Da1・X1）。同じ形が使える | `core/domain/models/sys_information.gd` |
| f | `ApplyUpdatedResourcesUseCase`（player の公開 UseCase）は `UpdatedResources`（`trx_item_list`・`trx_wallet_list`・`trx_stamina_list`・`trx_diamond` の 4 種）を所持へ反映する。キーがあれば上書き・無ければ現状維持。`trx_gacha` は含まない（サーバーも `updated_resources` に出さない。api.md 2.5） | `contexts/player/domain/use_cases/`・`core/domain/models/updated_resources.gd` |
| g | 所持の合計を出す純粋関数 `DiamondTotal`（有償 = `trx_diamond.paid_amount`、無償 = `trx_item` の `free_diamond` 行の `free_amount`）と、保持先 `PlayerState`（`items`・`diamond` など）がある。**player の公開 UseCase で「種類を指定して所持量を返す」ものは無い**（`GetHomeSummaryUseCase` はダイヤ合計・コインだけ） | `contexts/player/domain/` |
| h | `IdempotencyKey.generate()` / `can_reuse(kind)`（BUSINESS だけ作り直し）。冪等キーを持つのは presenter。`AppError` は `kind`・`error_code`・`message`・`retry_after` を持つ。BUSINESS の `message` は本番でマスクされる（`ErrorMessages`）ので、文言は `error_code` で分ける | `core/domain/` |
| i | `SceneRouter` は引数を渡せない（`change_scene_to_file`）。画面は入口ごとに 1 シーン（mailbox の前例）。`OverlayHost` は重ねる部品の共通の入れ物（ACTION・FULLSCREEN・HINT） | `app/scene_router.gd`・`core/presentation/overlay_host.gd` |
| j | `ItemIcon` は `item`・`wallet` だけ ID の絵を引き、`unit`・`equipment` は `unknown`。`MstItemRepository.get_by_id` は `name` を持つが、**`MstUnit`・`MstEquipment` に名前の列は無い**（`type`・`element`・`rarity` など） | `core/presentation/item_icon/`・`master_data/domain/entities/` |
| k | ホームの導線は右の縦列 `Margin/Root/Middle/RightNav`（`LoginBonusButton`・`MailButton`・`SettingsButton`）と左の `LeftNav`（`NoticeButton`・`NotificationButton`）。ガチャの導線は下端のフッター（`HomeFooter`。2026-12-27 に追加）| `contexts/player/presentation/home/home.tscn` |
| l | エラー 1901（`INSUFFICIENT_ITEM`）・1902（`INSUFFICIENT_DIAMOND`）の数値を、サーバーの実装（`ResourceErrorCode`）で確かめた。**api.md 2.4 にも数値を書いた**（サーバー #290。9 節 G-U12 は解消） | サーバーのコード（api.md の確認用） |

## 1. 画面・シーン構成と遷移

### 1-1. 画面と遷移

```
ホーム ─(ガチャ ボタン)→ [ガチャ画面] ─(戻る)→ ホーム
                          ├ 一覧（開催中のガチャ）→ 詳細（選んだガチャ。同じ画面内で切り替え）
                          ├ 排出率（重ねる）
                          ├ 確定枠の候補の選択（重ねる）→（引く）→ 結果（重ねる）
                          └ 結果（重ねる。1 回・10 連）
```

| 項目 | 決めたこと | 理由 |
| --- | --- | --- |
| 画面の数 | **ガチャ画面 1 シーン**（`gacha.tscn`）。一覧と詳細は同じシーンの中で表示を切り替え（`SceneRouter` は引数を渡せず、「どのガチャか」を遷移で渡せないため。0 節 i）。排出率・候補の選択・結果は同じシーンの上に重ねる部品（`OverlayHost`） | mailbox の前例。却下: ガチャごとに別シーン（引数が渡せない） |
| 入口 | ホームのボタン（1-2）。`SceneRouter.goto_gacha()` を足す | 要件の体験 1。Q3 |
| 戻り先 | 「戻る」で `SceneRouter.goto_home()`。ホームは `_ready` で所持から作り直すので、引いた結果（`updated_resources`）の反映は戻ったときに見える | login-bonus・mailbox と同じ |
| 画面を開くたび | **通信しない**。一覧は、保持している `trx_gacha_list`（login 応答。メモリ）とローカルのマスターから作る。API `gacha/list` は無い（要件・決定） | G-F1・overview 3 節 |
| 詳細の切り替え | 一覧の行をタップ → 詳細（同じシーン内の別パネル）。詳細の「一覧へ」で戻る。画面の「戻る」は、詳細にいるときは一覧へ、一覧にいるときはホームへ | 仮置き（G-U7） |
| 重ねる部品 | 一度に 1 つだけ（排他は `OverlayHost`）。暗幕のタップ・戻る操作で閉じる。**通信中は結果・候補の選択を閉じない。戻る操作も無効**（結果の取りこぼしと二重実行を防ぐ。通信が終わるまで）。結果を閉じても一覧・詳細は作り直さず、表示値だけ更新する | coding-standards.md「画面に重ねる部品」 |
| セッション切れ | `SESSION_EXPIRED` は、重ねた部品が開いていれば先に閉じ、文を出して 2 秒後にタイトルへ（mailbox・information と同じ。coding-standards の規則 8） | 前例どおり |

### 1-2. ホームの導線（U8。要件 Q3）

- **改訂（2026-12-27。人の指示「ホーム画面にフッターを作る」）**: ガチャの導線は、ホームの下端のフッター `HomeFooter`（5 ボタン: 育成・編成・ホーム・ガチャ・ショップ）の `FooterGachaButton` に置く。右の縦列 `RightNav` の `GachaButton` は**無い**（入口は 1 つ）。アイコン（`ui/diamond` の仮置き）と並びは仮置き。バッジ（数字や「●」）は付けない（要件に無い）。
- `HomeFooter` が `gacha_pressed` を出し、`HomePresenter._on_gacha_pressed` が受けて `SceneRouter.goto_gacha()` を呼ぶ（`_is_leaving` で連打を 1 回にする。他の導線と共有）。
- **実装 PR と同時に直すもの（ここでは直さない）**: ホームの設計 md（home-player-info）の導線の記述、ホームの既存テスト（導線ボタンの `pressed` の接続数・ボタンの数を数えるテスト）。mailbox の設計 2-2・2-3 と同じ扱い。
- e2e ドライバーの録画用の入口（`--e2e-open-gacha` 案）は 7-2。

### 1-3. シーン構成（`contexts/gacha/presentation/gacha/`。仮置き）

```
Gacha (Control, gacha_presenter.gd)
├─ BgVideo / BackgroundMoon                    … 既存の背景（ホーム・mailbox と同じ）
├─ Margin (MarginContainer)                    … 安全領域（SafeAreaMargins）
│  └─ Root (VBoxContainer)
│     ├─ Header … BackButton「戻る」／TitleLabel「ガチャ」／DiamondLabel（所持ダイヤ。引いた後に更新）
│     ├─ ListArea (Control)
│     │  ├─ ListScroll → RowList（gacha_row.tscn の並び。タイトル・ステップ式の印・日次「本日 N / M 回」）
│     │  ├─ StatusBox（読み込み中・取得失敗の文）
│     │  └─ EmptyBox（開催中のガチャが無い）
│     └─ DetailArea (Control。一覧と排他で表示)
│        ├─ DetailTitle / DetailDescription（mst_gacha__l10n の title・description）
│        ├─ StepLabel（ステップ式のとき「ステップ N」）／DailyLabel（上限があるとき「本日 N / M 回」）
│        ├─ DrawButtons … Draw1Button「1 回」/ Draw10Button「10 回」（各ボタンに消費「ダイヤ ×150」など）
│        ├─ ShortageLabel（足りない・上限のとき理由）
│        ├─ RatesButton「排出率」
│        └─ BackToListButton「一覧へ」
└─ Overlay (OverlayHost)
   ├─ RatesPanel（gacha_rates.tscn。FULLSCREEN）
   ├─ CandidatePanel（gacha_candidate.tscn。ACTION）
   └─ ResultPanel（gacha_result.tscn。ACTION）
```

presenter は 500 行以下（規則 F1）。超えそうなら重ねる部品の切り替え（`GachaOverlayFlow`）・一覧の組み立て・文言（`GachaText`）を mailbox と同じく別ファイルに切り出す。

### 1-4. 各状態の表示

| 状態 | 画面全体 | 一覧・詳細 | 操作 |
| --- | --- | --- | --- |
| **開いた直後** | 通信しないので、読み込み中は出さない（マスターの読み出しだけ） | 行を並べる | 通常 |
| **マスターを読めない**（同梱 DB だけで配信が無い・テーブルが無い） | 通常 | 一覧の領域に「ガチャの情報を読み込めませんでした」（`StatusBox`。再試行ボタンは出さない。通信で直らない。G-U11） | 「戻る」だけ |
| **空**（`trx_gacha_list` が空、または全件がマスターに無い） | 通常 | 中央に「開催中のガチャはありません」 | 「戻る」だけ |
| **一覧あり** | 通常 | 行の並び（並びは `MstGacha` の `sort_desc` 降順。サーバーの `trx_gacha_list` の並び〔id 昇順〕には依存しない） | 行をタップで詳細へ |
| **詳細** | 通常 | 引くボタン（1 回・10 回。ステップ式は 3-5 の規則）。消費は `mst_gacha_cost` の行から | 下の表 |
| **通信中**（draw・再ログイン） | 通常 | 引くボタン・一覧の行・排出率・「戻る」を**すべて無効**にし、ボタンの文言を「通信中…」にする（G-U5 の決定）。結果・候補の選択は閉じない。通信が終わる（成功・失敗）まで画面を離れられない | 二重実行の防止（G-F8）。同時に 1 リクエストだけ（`_busy`）。サーバーも同じプレイヤーを直列化する（api.md 2.1） |
| **引けない**（引くボタンを無効にして理由を出す） | 通常 | 優先順位の順に判定する（1-5）。(1) 消費のマスター（`mst_gacha_cost`）の行が無い回数のボタンは出さない（`NO_COST_MASTER`）。(2) 日次の上限（`daily_limit` > 0）で、`daily_draw_count + draw_count > daily_limit` →「本日の上限に達しています」（残り 1 回で 10 連は引けない。サーバーの判定式と同じ式。api.md 19004）。(3) 所持が消費に足りない →「ダイヤが足りません」「アイテムが足りません」（要件の体験 3）| 表示だけ。**最終の判定はサーバー**（クライアントの事前判定は誤りうる。下の注） |
| **失敗**（draw・再ログイン） | 通常 | 詳細の下部に文（4-4 の表）と、再試行できる失敗なら「再試行」。**画面は操作できる状態に戻す**（G-F9） | 4-3・4-4 |
| **セッション切れ** | 部品を先に閉じてから文、2 秒後にタイトルへ | 文だけ（再試行なし） | 遷移中は操作を受けない |

注: 事前判定（足りない・上限）は表示のためだけで、サーバーの判定を置き換えない。端末の保持値とサーバーの値がずれていても、引いた結果のエラー（上限 19004・足りない 1901/1902）で正しく止まる。**消費の対象の数え方**（`item` の消費が無償・有償のどちらの数量から引かれるか）は api.md に無いので、事前判定は `trx_item` の `free_amount + paid_amount`、`diamond` は `DiamondTotal`（無償 + 有償）、`paid_diamond` は有償だけで見る（仮置き。G-U10）。

### 1-5. 引くボタンと消費の表示

- **引けない理由の優先順位**（実装で決めた。上から順に判定する）: 消費の行なし（`NO_COST_MASTER`）> 日次の上限 > 足りない（`SHORT_OF_COST`）。上限に達していれば、足しても引けないため。サーバーの判定（1700・19003・19004・1901・1902）が正で、この順序は表示だけに使う

- 消費は `mst_gacha_cost`（`mst_gacha_id`・`draw_count`・`cost_type`・`cost_mst_id`・`cost_amount`・`is_active` が真の行）から読む。`cost_type` は `diamond`（無償を含む）・`paid_diamond`（有償のみ）・`item`（`cost_mst_id` のアイテム名を `MstItemRepository` で引く）。固定の文字（「ダイヤ」「有償ダイヤ」）は `GachaText`。
- **同じ `draw_count` に複数の消費の行がありうる**（db.md 2.4。`diamond` で同じ回数の行が 2 本入りうるか未確認）。画面は「全部を表示し、すべて満たすときだけ引ける」とせず、**先頭の 1 行（`id` 昇順）を使う**（仮置き。G-U10）。
- ステップ式（`has_step_up`）は、現在のステップ（`trx_gacha.current_step` → `mst_gacha_step` の `step_number` が同じ行）の `draw_count` の引くボタンだけを出す（G-F5。仮置き。サーバーがステップの回数を強制するか api.md に無い。G-U6）。ステップ式でなければ、`mst_gacha_cost` に行がある `draw_count`（1 と 10）のボタンを出す（G-F2）。

### 1-6. 排出率の表示（要件の決定 1・2）

- `mst_gacha_rarity_rate`（`rarity`・`rate`。**1/10000 単位**）を **そのまま読み**、表示のときに `rate / 100`（%）へ換算して丸める（例 300 → 3%、50 → 0.5%）。**景品の重み（`mst_gacha_prize.weight`）から確率を計算しない**（許可する変換は換算と丸めだけ。要件の決定 1）。したがって `mst_gacha_prize` は**読まない**（読み取りモデルも作らない）。
- 丸めの桁数・「合計 100%」でなくてもそのまま出す（丸めで合計が 100 からずれても補正しない）は仮置き（G-U8）。レアリティの並びは `rarity` の降順（5 が最高。db.md）。
- `mst_gacha_rarity_rate` の行が無い・読めないときは、排出率の部品を開かず、ボタンを無効にして「排出率を表示できません」を出す（推測で埋めない）。
- 景品の一覧（どの景品が出るか）の表示は、**要件に無いので作らない**（ピックアップの表示も含む。G-U9）。

### 1-7. 確定枠の候補の選択（G-F6・U5）

- **選択が必要か**は、引く前にクライアントがマスターで判断する（仮置き）: 現在のステップの `mst_gacha_step.id` を `mst_gacha_step_id` に持つ `mst_gacha_step_bonus` のうち、`is_active` が真で `selection_type = choice` の行がある（ステップ式でないガチャは対象外）。**どの回数（1 回・10 連）のときに候補が要るか、`position`・`bonus_count` との関係は api.md に無い**ので、この判定は 1 回・10 連の両方に同じに掛ける（G-U1。サーバーの `GACHA_CANDIDATE_REQUIRED`〔19008〕・`GACHA_CANDIDATE_NOT_FOUND`〔19007〕は、api.md のとおり**現行では出ない**ので前提にしない）。
- 候補は `mst_gacha_step_bonus_content`（`mst_gacha_step_bonus_id` が上の行の `id`、`is_active` が真）を `sort_order` 昇順で並べる。**サーバーに送る `selected_candidate_id` は、この表の `id`**（api.md 2.2・db.md 2.9）。
- 見た目（仮置き）: 引くボタンを押すと `CandidatePanel` を開く。候補を 1 件ずつの行（絵・名前・数量。`content_type`・`content_mst_id`・`content_quantity × amount`）で縦に並べ、1 つだけ選べる（ラジオ）。選ぶまで「決定」は無効。「決定」で閉じて draw を送る。「キャンセル」で閉じて何も送らない。
- 候補の行が 0 件（マスターが読めない・全件無効）のときは、選択の部品を開かず「候補を表示できません」を出して引かない（選択なしで送ると 19008 になりうるため）。
- 選んだ候補は、**その draw の操作の中だけ**持つ（4-3 の冪等キーと同じ寿命）。次の引くときは選び直す（仮置き）。

### 1-8. 結果の表示

- 1 回・10 連の結果は `ResultPanel` に、**`prize_list` の順**に並べる（G-F7）。10 件は 1 画面に収める（スクロールなし。要件の非機能）。1 行 = 絵・名前・数量・レアリティ。`is_guaranteed` が真の行には「確定」の印。
- 名前・絵の引き方: `content_type = item` は `MstItemRepository.get_by_id`（名前）と `ItemIcon`（絵）。**`unit`・`equipment` は名前の列がマスターに無い**（0 節 j）ので、名前は「ユニット (ID:…)」「装備 (ID:…)」の形で出し、絵は `unknown`（mailbox の添付と同じ割り切り。G-U3）。`content_option`（null 可）は表示に使わない（null も非 null も同じ）。
- 数量は `amount`（応答の値。1 以上）。レアリティは数値（`rarity`。0 以上）を「★」の個数などで出す（見た目は仮置き）。
- ステップ式（`has_next_step` が真で `next_step_info` が非 null のときだけ）: 「次はステップ N（M 回）」を結果の下に出す。`has_next_step` が偽なら、`next_step_info` が入っていても出さない（api.md 2.3 の注。ループ無しの最終ステップ）。
- 「閉じる」で閉じる。閉じたあと、詳細の「本日 N / M 回」・ステップ・引くボタンの状態・所持ダイヤを更新済みの値で出す。
- 演出（アニメーション）は作らない（要件の対象外）。

### 1-9. 文言（`GachaText`。固定文字・日本語。`TranslationServer.translate` のキー `gacha.*`）

mailbox の `MailboxText` と同じ作り（presenter・部品が文字を直接書かない）。キーの一覧は実装で作る。エラーの文言は 4-4。

## 2. ホームの導線と他の設計への追記

ホームの導線（U8）は 1-2、実装 PR と同時に直すドキュメント・テストは 1-2 と 8-3 に書いた。この節は mailbox の設計と節の番号をそろえるための見出しで、追加の決めごとは無い。

## 3. scripts の分担と層

### 3-1. コンテキスト

**新しいコンテキスト `contexts/gacha/` を作る**（サーバーの `Domain/Gacha` と同じ名前。architecture.md 1 節の「今後: gacha」）。他コンテキスト・master_data との接点:

| 接点 | 相手 | 使うもの | 規則 |
| --- | --- | --- | --- |
| 所持の反映 | player | `ApplyUpdatedResourcesUseCase`（公開 UseCase） | X1 |
| 所持量の読み取り | player | **新規（案）**: 種類を指定して所持量を返す公開 UseCase（3-3。0 節 g のとおり今は無い） | X1 |
| login 応答の取り込み | login → gacha | login が gacha の公開 UseCase `ApplyLoginGachaUseCase` を呼ぶ（information の `ApplyLoginInformationUseCase` と同じ向き） | X1 |
| 日跨ぎの再ログイン | gacha → login | **presenter が `AppContext.login_use_case()` を呼ぶ**（`LoginUseCase` は login の公開 UseCase）。gacha の UseCase が login の UseCase を持たない | P2・X1（4-5 の理由） |
| マスター | master_data/domain | `MstGachaRepository`（拡張）・新設の `MstGachaDetailRepository`・`MstItemRepository`・`MstUnitRepository`・`MstEquipmentRepository`（読み取りのみ） | M1 |

### 3-2. 追加・変更するファイル

```
core/domain/models/
├─ trx_gacha.gd                    TrxGacha（行の型。login の trx_gacha_list の 1 件と draw 応答の trx_gacha で共有。
│                                    mst_gacha_id・current_step・daily_draw_count・total_draw_count・is_delete、
│                                    draw 応答だけ daily_reset_at。parse_list を持つ。SysInformation と同じ置き方）
master_data/domain/
├─ entities/
│  ├─ mst_gacha.gd                 （変更）title・description を足す（mst_gacha__l10n。`LocalMstItemRepository` と同じ読み方）
│  ├─ mst_gacha_cost.gd            MstGachaCost
│  ├─ mst_gacha_rarity_rate.gd     MstGachaRarityRate
│  ├─ mst_gacha_step.gd            MstGachaStep
│  ├─ mst_gacha_step_bonus.gd      MstGachaStepBonus
│  ├─ mst_gacha_step_bonus_content.gd  MstGachaStepBonusContent
│  └─ （新規）gacha_master_rows_result.gd   GachaMasterRowsResult（`LookupStatus` と同じ作り。`readable`: bool（false = 読めない。テーブル欠落など）と、`rows`: 型付き配列。読めた 0 件は readable=true・rows=[]。失敗と 0 件を区別する。`LoginBonusLookup` と同じく生の Dictionary を出さない）
└─ repositories/
   ├─ mst_gacha_detail_repository.gd   MstGachaDetailRepository（契約。上の 5 表を ID で読む。
                                         costs(gacha_id)・rarity_rates(gacha_id)・steps(gacha_id)・step_bonuses(step_id)・bonus_contents(bonus_id)。
                                         戻り値は domain の `GachaMasterRowsResult` だけ（data の型を domain に出さない））
   （戻り値の型は上の entities/gacha_master_rows_result.gd。名前を `mst_` で始めない: 規則 N2。実装で変えた）
master_data/data/repositories/
├─ local_mst_gacha_repository.gd   （変更）l10n を引く
└─ local_mst_gacha_detail_repository.gd  LocalMstGachaDetailRepository（R1: 契約 mst_gacha_detail_repository.gd の実装）。`MasterDatabase.try_select_rows()`（data の型 `MasterRowsResult`）の結果を、domain の `GachaMasterRowsResult` に変換して返す（data の型はここで閉じる。`select_rows()` は使わない。失敗も空配列になるため）
tools/check_dependencies.py        （変更）MST_TABLES に mst_gacha_cost・mst_gacha_rarity_rate・mst_gacha_step・
                                     mst_gacha_step_bonus・mst_gacha_step_bonus_content を足す（規則 N2。上のモデルのファイル名が mst_ で始まるため）。
                                     MST_TABLES の件数を固定するテスト（tools/tests/）も直す

contexts/gacha/
├─ domain/
│  ├─ entities/
│  │  ├─ gacha_summary.gd          GachaSummary（一覧の 1 行の表示値: MstGacha + TrxGacha + 日次の残り）
│  │  ├─ gacha_detail.gd           GachaDetail（詳細: 消費・引けない理由・ステップ・排出率）
│  │  ├─ gacha_prize.gd            GachaPrize（draw の prize_list の 1 件）
│  │  ├─ gacha_next_step.gd        GachaNextStep（next_step_info。step_number・draw_count）
│  │  ├─ gacha_block_reason.gd     GachaBlockReason（引けない理由の enum: NONE・SHORT_OF_COST・DAILY_LIMIT・NO_COST_MASTER）
│  │  └─ gacha_error.gd            GachaError（error_code の分類。19001〜19010・1700・1901・1902。文言は持たない）
│  ├─ services/
│  │  ├─ gacha_draw_availability.gd   引けるかの表示専用の計算（所持・日次の式。通信しない。サーバーの判定を置き換えない）
│  │  └─ gacha_rate_view.gd           rate（1/10000）→ 表示の %（換算と丸めだけ）
│  ├─ entities/
│  │  └─ draw_gacha_result.gd      DrawGachaResult（Result を継承。prizes・next_step・失敗時の AppError。login の LoginDataResult と同じ domain/entities/ に置く）
│  ├─ repositories/
│  │  ├─ gacha_repository.gd       GachaRepository（契約: draw）
│  │  └─ gacha_state_repository.gd GachaStateRepository（契約: メモリ上の trx_gacha と daily_reset_at。`remove(mst_gacha_id)` を足す（G-U2。19001〜19003 で保持の一覧から外す。段 2 で追加））
│  └─ use_cases/
│     ├─ apply_login_gacha_use_case.gd   login 応答の trx_gacha_list・daily_reset_at を保持へ置き換える（login が呼ぶ）
│     ├─ get_gacha_list_use_case.gd      一覧の表示値（GachaSummary の配列）を作る
│     ├─ get_gacha_detail_use_case.gd    詳細の表示値（GachaDetail）を作る
│     ├─ draw_gacha_use_case.gd          draw 1 回分（4-2）。結果型 DrawGachaResult（entities/）を返す
├─ data/
│  ├─ api/
│  │  └─ draw_gacha_response.gd    DrawGachaResponse（応答の型。null と欠落の規則 D3 を閉じ込める。5 節）
│  └─ repositories/
│     ├─ gacha_api_repository.gd   GachaApiRepository（GachaRepository の実装。POST /gacha/draw）
│     └─ local_gacha_state_repository.gd  LocalGachaStateRepository（GachaStateRepository の実装。メモリだけ。
│                                    LocalLoginBonusStateRepository と同じ作り）
└─ presentation/gacha/
   ├─ gacha.tscn・gacha_presenter.gd   ガチャ画面
   ├─ gacha_row.tscn（＋スクリプト）   一覧の 1 行
   ├─ gacha_rates.tscn / gacha_candidate.tscn / gacha_result.tscn（＋スクリプト）  重ねる 3 部品
   ├─ gacha_overlay_flow.gd           重ねる部品の切り替え（OverlayHost の opened・closed を受ける）
   └─ gacha_text.gd                   固定文字（TranslationServer のキー gacha.*）

contexts/player/domain/use_cases/
└─ get_owned_amount_use_case.gd      GetOwnedAmountUseCase（新規・案。cost_type と mst_item_id から所持量を返す。
                                       ダイヤは DiamondTotal・paid_amount、item は trx_item の free + paid）
contexts/login/
├─ domain/use_cases/login_use_case.gd  （変更）ApplyLoginGachaUseCase を受け、応答反映の最後に呼ぶ（information と同じ）
├─ domain/entities/login_data_result.gd（変更）trx_gacha_list: Array[TrxGacha]・daily_reset_at: String を足す
└─ data/api/login_response.gd          （変更）trx_gacha_list・daily_reset_at を読む（5-2。キー無し・null は空）
app/modules/gacha_module.gd            GachaModule（Repository・UseCase の組み立て。build の順は information の後・login の前）
app/modules/login_module.gd            （変更）gacha_module から ApplyLoginGachaUseCase を受けて LoginUseCase に渡す
app/app_context.gd                     （変更）取得メソッド（取得委譲）を足す。AppContext._ready は他のオートロードを呼ばない
app/event_bus_bridge.gd                （変更）`_on_session_expired` から `GachaModule.clear_session()` を呼ぶ（3-5）
app/scene_router.gd                    （変更）GACHA_SCENE・goto_gacha()・BACK_HANDLED_SCENES への追加（戻る操作を画面が処理する）
qa/error_report/request_allowlist.gd   （変更。段 1 で入れた）`POST /gacha/draw` の本文の項目（`mst_gacha_id`・`draw_count`・`selected_candidate_id`）を許可する。`error-report-to-slack/client_design.md` 5-3 の表と、同期テストも合わせる
```

- `domain/use_cases` の引数・戻り値に `Dictionary` と型なし `Array` を書かない（規則 U1）。`*_result.gd` と契約にも `Dictionary` を書かない（規則 U2）。`Array[GachaPrize]` のように型を付ける。
- `GachaDetail` などの entities は `RefCounted`（`Resource` は使わない。architecture.md 3 節）。
- **オートロードへの影響: 新規のオートロードは作らない**（`AppContext`・`SceneRouter`・`EventBus`・`Toast` の 4 つのまま。状態は `LocalGachaStateRepository`〔`GachaModule` が 1 つ持つ〕）。`AppContext` に取得メソッド、`SceneRouter` に `goto_gacha()` を足すだけ。`EventBus` のシグナルは足さない。
- `tools/prepare_release_project.py` の分類: 新しいトップレベルのディレクトリ・ファイルは作らないので、分類の追加は不要。

### 3-3. 他コンテキストへの追加（player）

所持の事前判定（1-4）に必要な「種類を指定した所持量」は player に公開 UseCase が無い（0 節 g）。**`player` に `GetOwnedAmountUseCase` を足す**（案。名前は仮置き）。`diamond` → `DiamondTotal.calculate`、`paid_diamond` → `PlayerState.diamond.paid_amount`、`item` → `trx_item` の該当行の `free_amount + paid_amount`（行が無い・削除行は 0）。gacha の presenter が持つのは、この UseCase ではなく `GetGachaDetailUseCase`（その中で呼ぶ。presenter は UseCase だけ。規則 P3）。却下: gacha が `PlayerState` を直接読む（player の内部を参照。X1・Da1）。

### 3-4. 依存方向の確認（`make check-deps` の規則に当てた）

本物のファイルでの検査は実装 PR（`make check-deps`）で行う。この設計では、置き場とファイル名を規則に当てて**読んで**確かめた（雛形ファイルでの実行はしていない。**未確認**）。結果の表は 3-6。

### 3-5. AppContext・SceneRouter

- `AppContext`: `GachaModule`（`build(shared)`）を、`information` の後・`login` の前に作る（login が `ApplyLoginGachaUseCase` を受けるため。information と同じ順の理由）。取得メソッド（`get_gacha_list_use_case()` など 4 つ）を 1 行の委譲で足す。**セッション切れのとき消す状態**: `LocalGachaStateRepository` の保持を空にする。`GachaModule` に `clear_session()` を足し、`app/event_bus_bridge.gd` の `_on_session_expired` から呼ぶ（各モジュールの `clear_session()` を呼んでいる場所。`AppContext` には `_on_session_expired` は無い。別のプレイヤーの状態が残らないように）。
- `SceneRouter`: `GACHA_SCENE`・`goto_gacha()`。**`BACK_HANDLED_SCENES` に `GACHA_SCENE` を足す**（足さないと `quits_on_back()` が true になり、戻る操作で presenter の処理より先にアプリが閉じる。戻り先は `goto_home()`。mailbox・information と同じ）。

### 3-6. 規則に当てた結果

| 置くもの | 規則 | 結果（読んで確認） |
| --- | --- | --- |
| `*_use_case.gd` はすべて `contexts/gacha/domain/use_cases/`（`get_owned_amount_use_case.gd` は `contexts/player/domain/use_cases/`） | N1 | 適合 |
| `*_presenter.gd` は `presentation/gacha/` | N1 | 適合 |
| `*_response.gd`（`draw_gacha_response.gd`）は `data/api/` | N1 | 適合 |
| `*_api_repository.gd`（`gacha_api_repository.gd`）は `data/repositories/`。**data だけ** | N1 | 適合（presentation・domain に置かない） |
| `local_gacha_state_repository.gd` は `data/repositories/`。契約は domain の `gacha_state_repository.gd` | N1・R1 | 適合（契約 `foo_repository` ↔ `local_foo_repository`。`gacha_repository.gd` ↔ `gacha_api_repository.gd`） |
| `local_mst_gacha_detail_repository.gd` は `master_data/data/repositories/`。契約は `master_data/domain/repositories/mst_gacha_detail_repository.gd` | N1・R1 | 適合 |
| `class_name` はファイル名のパスカルケース（`GachaApiRepository`・`DrawGachaResponse` など） | N1 | 適合 |
| master_data の `mst_gacha_cost.gd` などのファイル名 | N2 | **`MST_TABLES` に足さないと違反**。3-2 のとおり `tools/check_dependencies.py` を直す |
| presenter → 同コンテキストの domain、`core/presentation`（`ItemIcon`・`ErrorView`・`OverlayHost`・`SafeAreaMargins`）、オートロード名（`AppContext`・`SceneRouter`） | P1・P2・A1 | 適合 |
| presenter → login の `LoginUseCase`（`AppContext.login_use_case()` の戻り値） | P2（他コンテキストは `domain/use_cases/` だけ） | 適合（`LoginUseCase` は login の `domain/use_cases/`） |
| gacha の domain → player の `ApplyUpdatedResourcesUseCase`・`GetOwnedAmountUseCase` | X1 | 適合 |
| login の domain → gacha の `ApplyLoginGachaUseCase` | X1 | 適合。Y1（preload の循環）は、型注釈だけで `preload` しないので起きない（architecture.md 7 節） |
| login の data（`login_response.gd`）→ `core/domain/models/TrxGacha` | Da1・C1 | 適合（gacha の型を直接参照しない。0 節 e の information と同じ置き方） |
| gacha の domain → `master_data/domain`（`MstGachaRepository`・`MstGachaDetailRepository`・`MstItemRepository` など） | M1・D1 | 適合 |
| gacha の data → 同コンテキストの domain、`core/data/http/ApiClient` | Da1・C1 | 適合 |
| domain に `Node`・`FileAccess` 等を使わない | D2 | 適合（設計上 `RefCounted` のみ） |
| 層の外にファイルを置かない（`contexts/gacha/` 直下は層ディレクトリのみ） | S1 | 適合 |
| 契約の中身は `Dictionary` を持たない・UseCase の引数に `Dictionary` を使わない | U1・U2 | 適合（型付きの値で受け渡す） |
| presenter は `HTTPRequest` 等を使わず、Repository の契約も持たない | H1・P3 | 適合 |
| `*_presenter.gd` は 500 行以下 | F1 | 1-3 のとおり切り出す設計 |
| `static var`・型なし `var` を書かない | V1・V2 | 実装の規約 |

## 4. API 呼び出し

### 4-1. 2 つの API（項目・エラーの正は api.md。ここは扱い方）

| UseCase / 呼び出し | API | 本文 | 冪等キー | 応答から使うもの |
| --- | --- | --- | --- | --- |
| `DrawGachaUseCase`（`GachaApiRepository.draw`） | `POST /gacha/draw` | `mst_gacha_id`・`draw_count`（1 か 10）・`selected_candidate_id`（選択があるときだけ。無いときはキーごと送らない） | **付ける**（毎回新しく振る。G-F8） | 5 節 |
| `LoginUseCase`（既存） | `POST /auth/login` | なし | 付ける（既存どおり） | 既存の項目と、追加の `trx_gacha_list`・`daily_reset_at`（5-2） |

認証は `ApiClient` が付け、401 は refresh して 1 回だけ再送する（既存）。`X-Master-Update-Required` の裏の更新も共通の仕組みで、ガチャ専用の処理は無い。

### 4-2. draw の流れ（`DrawGachaUseCase.handle(mst_gacha_id, draw_count, selected_candidate_id, idempotency_key)`）

1. **送信**: `GachaRepository.draw` で送る。失敗ならその `AppError` を返す（何も反映しない。所持・状態は触らない）。
2. **反映（成功したときだけ）**: (a) `updated_resources` を `ApplyUpdatedResourcesUseCase`（player）へ渡す（キーがあれば上書き・無ければ現状維持）。(b) 応答の外側の `trx_gacha` を `GachaStateRepository` の該当ガチャの行と置き換える（**更新の正は `trx_gacha`**。U4 の既定案。`updated_resources` に `trx_gacha` は出ない）。
3. **結果を返す**: `DrawGachaResult`（`prizes`・`next_step`〔`has_next_step` が偽なら null〕）。

冪等キーを持つのは presenter（`_draw_key`）。操作（ガチャ・回数・選んだ候補の組）の開始で `IdempotencyKey.generate()`、成功したら捨てる。

### 4-3. 通信中の操作・失敗時の再試行（G-F8・Q4・U6）

- 通信中は 1-4 のとおり操作を止める（`_busy`）。
- **自動で再送しない**（Q4・U6 の既定案）。失敗したら文と「再試行」を出し、**利用者が押したときに再送する**。再送の冪等キーは `IdempotencyKey.can_reuse(error.kind)` で決める: 通信断・409・503・429・500 などは**同じキー**（応答が届かなかっただけなら、サーバーは保存した結果を返す＝二重消費しない）、BUSINESS（HTTP 299）は**新しいキー**（299 も保存されるため、同じキーでは同じ失敗が返る。api.md 2.1）。
- 同じキーで再送して成功した応答は、通常の成功と同じに扱う（反映・結果の表示）。
- 通信断などで**結果が分からない**状態でも、通信が終わる（タイムアウトや失敗の応答を受ける）まで画面は離れられない（G-U5 の決定。戻る操作も無効）。終わったあとは 4-3 の再試行（同じキーか新しいキーかは `can_reuse` に従う）。
- 失敗のあと、**所持を通信で取り直す手段は無い**（所持だけを返す API が無く、取れるのは login だけ。overview 4.3 の「所持を取り直す」）。クライアントは保持している所持をそのまま表示に戻す（サーバーは失敗をロールバックするので、保持値は消費前のまま正しい。ただし結果不明の通信断のときは未確定）。（G-U4 の決定: 保持値のまま表示し直す。取り直す手段は作らない。）

### 4-4. エラーの扱い（G-F9。`error_code` で分ける。BUSINESS の `message` は本番でマスクされるので使わない）

| error_code | 意味（api.md 2.4） | 文言（`GachaText`。仮置き） | 再試行 | 画面の後処理 |
| --- | --- | --- | --- | --- |
| 19001・19002 | ガチャが無い・無効 | 「このガチャは利用できません」 | 出さない | 保持の一覧からそのガチャを外して再表示（G-U2） |
| 19003 | 開催期間の外 | 「このガチャは開催期間外です」 | 出さない | 同上（G-U2） |
| 19004 | 日次の上限 | 「本日の上限に達しています」 | 出さない | 詳細を更新し、引くボタンの状態を出し直す（上限の表示は 1-4。保持の `daily_draw_count` が古いとき、ここで気づく） |
| 19005 | 消費のマスターが無い | 「このガチャは現在引けません」 | 出さない | 詳細に留まる |
| 19006・19009・19010 | ステップ・回数・景品の不整合 | 同上（「現在引けません」） | 出さない | 現行では出ない（api.md）が、来たら汎用で扱う |
| 19007・19008 | 候補が無い・必要（**現行では出ない。S3 で出る予定**） | 19007「選んだ候補は選べません」・19008「候補を選んでください」 | 出さない | **19008 が来たら、候補の選択の部品を開く**（候補は 1-7 のマスターから。0 件なら 1-7 の文）。この対応は、サーバーが出すようになってから確かめる（G-U1） |
| 1901 | アイテム不足（`ITEM_NOT_ENOUGH`。サーバーの実装の `ResourceErrorCode::INSUFFICIENT_ITEM` と同じ値） | 「アイテムが足りません」 | 出さない | 所持の表示を保持値に戻す |
| 1902 | ダイヤ不足（`DIAMOND_NOT_ENOUGH`。`ResourceErrorCode::INSUFFICIENT_DIAMOND` と同じ値） | 「ダイヤが足りません」 | 出さない | 同上 |
| **1700** | **日跨ぎ（`DAY_CHANGED`）** | 「日付が変わりました。情報を更新しています」 | 自動で呼び直す（4-5） | 4-5 |
| 409（40900） | 二重処理中・ロックの競合 | 既存の「処理中です…」 | 出す（**同じキー**） | — |
| 503 | メンテナンス・50300 | 既存の文言 | 出す（同じキー） | — |
| 通信断・500 | 既存の文言 | 既存の文言 | 出す（同じキー） | — |
| 401 の refresh 失敗 | `SESSION_EXPIRED` | 既存 | 出さない | 1-1 のとおりタイトルへ |
| 上記以外の BUSINESS | 汎用 | 既存（`ErrorMessages.text`。コード付き） | 出す（**新しいキー**） | — |

1901・1902 は、サーバーの実装で確かめ、api.md 2.4 にも書いた（0 節 l。サーバー #290。G-U12 は解消）。

### 4-5. 1700（`DAY_CHANGED`）の扱い（要件の決定 5・U2）

**クライアントは区切りの時刻を持たず、`daily_reset_at` と端末の時計も比べない**。判定はサーバー（1700）だけ。

1. draw が 1700 で返ったら（書き込みは起きていない。api.md 4 節）、**presenter が `AppContext.login_use_case()` を呼び直す**（ログインのシーケンス。新しい冪等キー〔`IdempotencyKey.generate()`〕。失敗のときの再送は `can_reuse` に従う。通信中の表示は 1-4 の「通信中」）。タイトルへは戻さない（その画面のまま。要件の決定 5）。
2. login の成功で、保持が置き換わる: `ApplyLoginDataUseCase`（所持）・`ApplyLoginGachaUseCase`（`trx_gacha_list`・`daily_reset_at`）・ログインボーナス・お知らせ（既存の `LoginUseCase` の反映）。**画面は保持から作り直す**（一覧・詳細の「本日 N / M 回」・ステップ・所持）。開催が終わったガチャは、`trx_gacha_list` に無くなるので一覧から消える。詳細を開いていたガチャが無くなったら一覧へ戻す。
3. **引き直しは自動でしない**。再ログインのあとは、利用者が引くボタンを押し直す（日次の数・上限・ステップが変わっているので、同じ操作を勝手に送らない。仮置き。G-U4）。押し直す draw は**新しい冪等キー**（同じキーは保存された 1700 が返る。api.md 4 節）。
4. 再ログインが失敗したとき: 文と「再試行」（login の再送。キーの扱いは `can_reuse`）。再ログインが 1700 で止まり続ける（login の成功が `last_login_at` を更新するはず）ことは無い想定。**もし再ログイン直後の draw が再度 1700 になった場合の扱い**（無限に再ログインを促さない）は、1 操作につき再ログインは 1 回までとし、2 回目は「しばらくしてからもう一度お試しください」を出す（仮置き。G-U4）。
5. **ログインボーナスの表示**: 再ログインで新しいログインボーナスが付与されうる（login の目的の 1 つ）。この画面でそれを見せるか（ログインボーナス画面へ遷移するか）は、要件に無い。既定: **見せない**（保持は更新される。次にホームのボタンから開けば見える）。人に決めてもらう（G-U13）。

### 4-6. 開催期間と一覧の更新（U9）

- 一覧に出すガチャは、**保持している `trx_gacha_list` に含まれ、かつ `MstGachaRepository` に行があり `is_active` が真のもの**（api.md 6 節）。**端末の時刻で `start_at`・`end_at` を比べて除外しない**（`Clock` も使わない）。`MstGacha.start_at`・`end_at` は表示に使わない（イベントの期間が優先されるが、クライアントがイベントの期間をマスターから読めるか未確認なので）。
- `trx_gacha_list` に無いガチャ（マスターに行があっても）は出さない。`trx_gacha_list` にあるのにマスターに行が無いガチャは出さない（タイトルを出せない。マスターの更新待ち。G-U11）。
- 引いたときに期間外（19003）になったら、4-4 のとおりローカルで一覧から外す。**login で取り直さない**（G-U2 の決定。取り直す手段は login しかなく、ログインボーナスなどの副作用があるため）。次の login で正しい一覧に置き換わる。

## 5. Response からモデルへの対応と null の扱い

項目名・型・null 可否の正は api.md。ここは**クライアントの読み方**だけ。`data/api` の `*_response.gd` に null・欠落・型違いの規則（D3）を閉じ込め、domain に生の辞書を渡さない（規則 U1）。Godot は JSON の数値を float で持つので、整数は `int()` に直す。`JsonReader` を使う。

### 5-1. draw の応答（`DrawGachaResponse`）

| 応答（api.md 2.3） | モデル | 扱い |
| --- | --- | --- |
| `prize_list`（配列。要素は下表） | `Array[GachaPrize]` | 順を保つ（G-F7）。キー無し・null・配列でない → 空配列（空のときは結果を出さず、汎用の失敗にする。`draw_count` と同数が契約なので、通常は起きない） |
| `prize_list[].content_type` | `GachaPrize.content_type: String` | 文字列。`item`・`unit`・`equipment`（未知の値はそのまま持ち、表示は ID ラベル） |
| `prize_list[].content_mst_id` | `content_mst_id: String` | 数値で来ても文字列に直す |
| `prize_list[].content_option` | **使わない**（読まない） | null 可。null も非 null も同じ |
| `prize_list[].amount` | `amount: int` | 数量。欠落・型違いは 0（0 の行は「×0」と出さず「?」を出し、警告を 1 つ。契約は 1 以上） |
| `prize_list[].rarity` | `rarity: int` | 欠落は 0 |
| `prize_list[].is_guaranteed` | `is_guaranteed: bool` | 欠落は false |
| `current_step`・`daily_draw_count`・`total_draw_count` | **状態の更新には使わない**（`trx_gacha` を正とする）。`DrawGachaResponse` は読むが、`trx_gacha` と食い違うときは警告を 1 つ出し、`trx_gacha` を採る | 食い違ったときの正は api.md に無い（G-U4）。サーバーの二重加算の修正（C7）の確認は 7 節 |
| `has_next_step` | `bool` | 欠落は false |
| `next_step_info`（null 可） | `GachaNextStep`（`step_number`・`draw_count`）または null | null・欠落・型違い → null。`draw_count` は整数として読む（JSON の型は api.md で未確認。float で来ても `int()`） |
| `trx_gacha`（`updated_resources` の外側。単数） | `TrxGacha`（`daily_reset_at` つき） | **更新の正**。キー無し・null・辞書でない → 状態を更新せず、警告を 1 つ（結果は表示する）。`is_delete` は 0/1 でも真偽値に直す（`TrxRowValue`） |
| `trx_gacha.daily_reset_at` | `TrxGacha.daily_reset_at: String`（ISO 8601 のまま） | **表示用。判定に使わない**。読めない値でも保持するだけ |
| `updated_resources` | `UpdatedResources`（core。`UpdatedResourcesResponse` が変換） | キー無し・null・`[]` は空として扱い何も壊さない（既存の規則）。`trx_gacha` は来ない（来ても読まない） |

### 5-2. login の追加項目（`LoginResponse`）

| 応答（api.md 3.1・3.2） | モデル | 扱い |
| --- | --- | --- |
| `trx_gacha_list`（配列。常にキーが出る） | `Array[TrxGacha]`（`TrxGacha.parse_list`。core の型） | キー無し・null・配列でない → 空配列（**旧サーバー・ガチャ無しの環境では一覧が空になる**。1-4 の「空」）。辞書でない要素・`mst_gacha_id` が空の要素は捨てる（`SysInformation.parse_list` と同じ）。重複する `mst_gacha_id` は最初の 1 件を残す |
| `trx_gacha_list[].mst_gacha_id` | `String` | 主キー |
| `trx_gacha_list[].current_step` | `int` | 欠落・型違いは 1（ステップ式でない・行が無いときの値と同じ） |
| `trx_gacha_list[].daily_draw_count`・`total_draw_count` | `int` | 欠落・型違いは 0 |
| `trx_gacha_list[].is_delete` | `bool` | 欠落は false。**true の行は一覧から出さない**（論理削除。api.md は「行が無いとき false」と書くが、true の意味は書いていない。G-U14） |
| 返さない項目（`sys_player_id`・`daily_reset_at`・`total_reset_at`（行ごと）など） | 読まない | api.md 3.2 のとおり、行ごとの日時は来ない |
| `daily_reset_at`（トップレベル。文字列） | `LoginDataResult.daily_reset_at: String`（`GachaStateRepository` に保持） | 欠落・null → 空文字。**表示用の参考の値。クライアントは日跨ぎの判定・次の区切りの計算・端末の時刻との比較に使わない**（要件の決定 5・api.md 4 節）。画面に出すか（1-4 では出さない）は G-U15 |

反映: `LoginUseCase` が `ApplyLoginGachaUseCase.handle(rows, daily_reset_at)` を呼ぶ。保持（`GachaStateRepository`）は**login のたびに全量を置き換える**（部分更新しない。キーの有無で現状維持にするのは `updated_resources` だけ）。draw の成功は、該当する 1 行だけを `trx_gacha` で置き換える（その行が保持に無ければ追加する）。保持はメモリのみ（永続化しない）。

## 6. マスターデータ・アセット

| テーブル | 読み取りモデル | 使い方 |
| --- | --- | --- |
| `mst_gacha` | `MstGacha`（既存。title・description を足す） | 一覧の並び（`sort_desc` 降順）・`is_active`・`daily_limit`（0 = 無制限）・`has_step_up`。`start_at`・`end_at` は**判定に使わない**（4-6） |
| `mst_gacha__l10n` | `MstGacha.title`・`description`（`mst_item__l10n` と同じ読み方。`ApiConfig.language()`。親と同じ SQLite ファイル） | タイトル・説明。行が無いと `title` は空 →「ガチャ (ID:…)」を出す |
| `mst_gacha_cost` | `MstGachaCost` | 消費の表示（1-5）。`is_active` が真の行だけ。`cost_type`・`cost_mst_id`・`cost_amount`・`draw_count` |
| `mst_gacha_rarity_rate` | `MstGachaRarityRate` | 排出率の表示（1-6）。`rarity`・`rate`（1/10000）。換算と丸めだけ |
| `mst_gacha_step` | `MstGachaStep` | ステップ式の現在のステップの `draw_count`（1-5）。`step_number`・`draw_count`・`is_loop_start`（`is_loop_start` は読まない。ループの計算はサーバー）・`is_active` |
| `mst_gacha_step_bonus` | `MstGachaStepBonus` | 候補の選択が必要かの判断（1-7）。`mst_gacha_step_id`・`selection_type`・`is_active` だけ読む |
| `mst_gacha_step_bonus_content` | `MstGachaStepBonusContent` | **確定枠の候補**（1-7）。`id`（送る候補 ID）・`content_type`・`content_mst_id`・`content_quantity`・`amount`・`sort_order`・`is_active` |
| `mst_gacha_prize` | **作らない** | 排出率は `mst_gacha_rarity_rate` をそのまま読む（要件の決定 1）。景品の一覧の表示は要件に無い（1-6・G-U9） |
| `mst_item`（既存） | `MstItem` | 消費のアイテム名・景品（`item`）の名前。**同梱 DB に無く、配信があるときだけ引ける**（mailbox・login-bonus と同じ。引けないときは「アイテム (ID:…)」） |

- **配信されるか（U11）**: サーバーの設計は「`mst_` で始まる全テーブルが配信の対象で、ガチャの 8 表も入ると**読んだ**（実行では確かめていない）」。クライアントは、**配信に `mst_gacha_step_bonus_content` が入っているか未確認のまま設計した**。入っていなければ、確定枠の候補の選択（1-7）は「候補を表示できません」で引けなくなる。実装 PR の最初に、配信の SQLite に 6 表が入っていることを確かめる（7-1 の前提）。
- **同梱 DB**: 同梱 DB が引けるのは `REQUIRED_TABLES`（`mst_gacha`・`mst_unit`・`mst_equipment`）だけなので、更新 DB が無いと一覧は `mst_gacha` の行があっても消費・排出率が読めず、1-4 の「マスターを読めない」になる。同梱 DB に未来のガチャの行を入れない（要件の決定 2。G-U11）。
- **アセット**: 景品・消費のアイテムの絵は `ItemIcon`（`item` のみ ID の絵 → カテゴリの絵 → `unknown`）。`unit`・`equipment` は `unknown`。ガチャのバナー画像は**作らない**（マスターに画像のキーが無い）。ガチャの結果のレアリティの印は文字（★）で出し、画像を足さない（足すときは `docs/ASSETS.md` の手順）。

## 7. 確認手順（S5 で動画に撮る）

### 7-1. 前提（サーバー）

撮影の基本は `Nexus/docs/workflow/recording.md`（Movie Maker・1080x1920・540 幅に変換）。**鍵（`NEXUS_CLIENT_SECRET`）が動画・コンソールに映らないようにし、PR の確認欄に 1 行入れる**。

1. サーバーを起動し、`make seed`・`make seed-recording` を済ませる。ガチャの録画用シーダーがあるか、サーバーの README の「ガチャ」の記載を実装時に確かめる（**未確認**。無ければ、ガチャのマスター 6 表と所持のダイヤを入れる録画用シーダーが要る。サーバー側の作業として人に依頼する）。
2. 前提のマスター（版に入れる）: (a) 通常のガチャ 1 つ（`daily_limit` = 0。`mst_gacha_cost` に `draw_count` 1 と 10）、(b) **日次の上限があるガチャ**（`daily_limit` = 例 10。1 回 + 10 連で引ける量に調整）、(c) ステップ式のガチャ（ステップ 1・2・…。ステップごとの `draw_count` が違うもの）、(d) **確定枠が `choice` のステップ**（候補 2 件以上の `mst_gacha_step_bonus_content`）、(e) 排出率（`mst_gacha_rarity_rate`）。**配信の SQLite にこの 6 表が入っていること**（0 節 c・6 節）。
3. プレイヤーのダイヤを十分に（10 連が数回）入れる。足りないケース用に、少ないプレイヤーも 1 人用意する。
4. クライアントは `--e2e-reset` で 1 回起動し、ホームの `ID: <8 文字>`（`my_id`）を控える。

### 7-2. e2e ドライバーに足す引数（案。`debug/e2e_driver.gd` の流儀に合わせる）

| 引数 | 動き |
| --- | --- |
| `--e2e-open-gacha[=button\|direct]` | ホームからガチャ画面を開く（`button` はホームの導線を押す。`direct` は `SceneRouter.goto_gacha()`） |
| `--e2e-gacha-select=<mst_gacha_id>` | 一覧からそのガチャを選んで詳細を開く |
| `--e2e-gacha-draw=<1\|10>` | 詳細で「1 回」「10 回」を押す（候補の選択があれば `--e2e-gacha-candidate` で選ぶ）。結果が出たら dwell して閉じる |
| `--e2e-gacha-candidate=<候補 id>` | 候補の選択で、その id の行を選んで「決定」 |
| `--e2e-gacha-rates` | 「排出率」を開き、dwell して閉じる |
| `--e2e-gacha-fail=<種別>@draw` | draw の応答だけを偽の失敗にする（503 / 409 / network。`--e2e-mailbox-fail` と同じ流儀） |
| `--e2e-gacha-day-changed` | 次の draw を偽の 1700 にする（実際の日跨ぎは待てないため。後述の注） |
| （出力） | 画面が落ち着いたら `E2E: gacha rows=<件数> ids=<表示順>`、操作後に `E2E_RESULT: OK ...` の末尾へ `gacha_action=draw result=ok|error:<error_code> prizes=<type:id:amount,...> daily=<N> step=<N>` を足す（目視との照合用） |

注: **偽の 1700 は、再ログインの流れ（画面の維持・保持の置き換え）を確かめるためで、サーバーが実際に 1700 を返すことは確かめない**。実際の 1700 の確認は、サーバーの `DAY_START_TIME` を過去・未来にずらした環境か、`sys_player.last_login_at` を区切りより前に書き換えて行う（手順は未確認。人に相談。G-U16）。

### 7-3. ケース（動画 1 本 1 ケース。期待結果は要件の体験の番号）

| # | 前提・操作 | 期待結果 |
| --- | --- | --- |
| A | 一覧（体験 1・2）: `--e2e-open-gacha` | ホームから遷移。開催中のガチャだけが `sort_desc` の順に並ぶ（`trx_gacha_list` に無いものは出ない）。上限のあるガチャの行に「本日 0 / M 回」 |
| B | 詳細（体験 3）: `--e2e-gacha-select=<通常>` | タイトル・説明・「1 回」「10 回」と各消費。所持が足りるので押せる |
| C | 1 回引く（体験 4・5・7）: `--e2e-gacha-draw=1` | 通信中は全操作が無効（「戻る」を含む。「通信中…」）。結果に 1 件。閉じると画面のダイヤ表示が消費分減る。**ホームへ戻るとダイヤが減っている**（`E2E_RESULT` のダイヤで照合）。景品が `item` なら所持が増える |
| D | 10 連（体験 5）: `--e2e-gacha-draw=10` | 結果に **10 件が 1 画面に収まる**（スクロールなし）。順は応答の `prize_list` の順。`E2E_RESULT` の `prizes` と一致。確定の行に「確定」の印 |
| E | 足りない（体験 3）: ダイヤの少ないプレイヤーで B | 10 連のボタンが無効で「ダイヤが足りません」。1 回が足りるなら押せる |
| F | 日次の上限の表示（G-F4）: 上限 10 のガチャで 10 連 → 詳細 | 「本日 10 / 10 回」。「1 回」「10 回」とも無効で「本日の上限に達しています」。残り 1 回の状態（9 回引いたあと）で 10 連が無効、1 回は有効（サーバーの式と同じ） |
| G | 排出率（決定 1）: `--e2e-gacha-rates` | レアリティごとの % が `mst_gacha_rarity_rate` の値の換算（例 300 → 3%）と**一致**する（マスターの値と目視で照合） |
| H | ステップ式（G-F5）: ステップのガチャを引く | 現在のステップの回数のボタンが出る。引くと結果の下に「次はステップ N（M 回）」。詳細の「ステップ N」が進む。最終・ループの挙動は期待値を実装時に確かめる（api.md の未確認 A6） |
| I | 確定枠の候補（G-F6）: 候補のあるステップで引く | 引くボタンで候補の選択が開く。選ぶまで「決定」が無効。決定で draw を送り、結果に確定の行（選んだ候補）。キャンセルで何も送らない（draw の呼び出しが無い）。**サーバーが候補を前提にする条件は未確認**（G-U1） |
| J | 通信断・再試行（G-F8・Q4）: `--e2e-gacha-fail=network@draw --e2e-gacha-draw=1` | 失敗の文と「再試行」。自動では再送しない。再試行で成功し、**二重に消費しない**（ダイヤが 1 回分だけ減る）。**同じ冪等キーでの再送は、動画では確かめられない**（ヘッダーを見られない）ので、単体テスト（7-4） |
| K | 区切りをまたいだあと（1700。決定 5）: `--e2e-gacha-day-changed --e2e-gacha-draw=1` | 1 回目の draw が 1700 → 「日付が変わりました…」 → 再ログインの通信中の表示 → **同じ画面のまま**一覧・「本日 N / M 回」が更新される（日次が 0 に戻る）。引き直しは自動で行われない。続けて押し直すと成功する（新しいキー） |
| L | 期間外・上限（19003・19004）: サーバー側で終了日時を過去にして押す | 文を出し、期間外はそのガチャが一覧から消える |
| M | メンテナンス・排他: `--e2e-gacha-fail=503@draw`（別の動画で `409@draw`） | 既存の文言と「再試行」。再試行で成功 |
| N | 空（体験 2）: `trx_gacha_list` が空の環境 | 「開催中のガチャはありません」 |

### 7-4. その他の確認（動画以外）

- **単体テスト**（冪等キー）: `GachaApiRepository` のテストで、`draw` の呼び出しに冪等キーが**ある**こと、`selected_candidate_id` が無いときキーごと送らないこと。presenter のテストで、通信断・409・503 の再試行は**同じキー**、BUSINESS（19004 など）の後は**別のキー**、1700 の再ログインと再ログイン後の draw が**新しいキー**であること（値ではなく「前回と同じか別か」を比べる）。
- `DrawGachaResponse`・`LoginResponse` のテスト: api.md の例の JSON を固定の入力にする。`next_step_info` が null・`trx_gacha` 欠落・`prize_list` が空・`trx_gacha_list` が無い／空、`is_delete` が 0/1、`daily_reset_at` が欠落。
- `make check-quiet`（個人情報 → 依存方向 → lint → format → テスト → 複製の起動）。`make check-release-quiet`（`contexts/gacha/` は INCLUDE の `contexts/` に入るので分類は不要）。
- 実機の確認（**未確認のまま PR に書く**）: スクロール・タップの見分け、Android の戻る操作、10 件の結果が小さい画面に収まるか、レアリティの文字（★）の表示。

## 8. テスト・実装の段取り・ドキュメント

### 8-1. 追加・変更するテスト（GdUnit4。観点。「前提 → 操作 → 期待」を各テストに書く）

- domain: `GachaDrawAvailability`（足りる・足りない〔diamond・paid_diamond・item〕・日次の式〔残り 1 回で 10 連は不可、残り 10 回で 10 連は可・`daily_limit` = 0 は無制限〕）、`GachaRateView`（300 → 3%・50 → 0.5%・丸め）、`GetGachaListUseCase`（`trx_gacha_list` にあってマスターに無いものを出さない・`is_delete` を出さない・`sort_desc` 順・端末時刻で除外しない）、`DrawGachaUseCase`（成功で `ApplyUpdatedResourcesUseCase` と状態の置き換えを呼ぶ・失敗で何も呼ばない・`trx_gacha` 欠落で状態を触らない）、`ApplyLoginGachaUseCase`（全量の置き換え）。偽の Repository は `tests/unit/contexts/gacha/domain/fake_gacha_repositories.gd`。
- data: 上の Response と `GachaApiRepository`（7-4）、`LocalMstGachaDetailRepository`（SQLite のテスト用ヘルパー。l10n・`is_active`・NULL）、`LoginResponse`（`trx_gacha_list` 追加で既存の項目が変わらない）。
- presentation: `GachaPresenter`（通信中の無効化・引けない理由・結果の順・候補の選択を挟む条件・1700 の再ログインと 1 操作 1 回まで・セッション切れで部品を先に閉じる・戻る操作）。ホームの導線（1-2）のテストの更新。
- tools: `tools/tests/` の `MST_TABLES` に関するテストの更新（3-2）。

### 8-2. 実装の段取り（案）

1. master_data: `MstGacha` の l10n・5 表のモデルと `MstGachaDetailRepository`、`MST_TABLES`（N2）。配信に 6 表が入ることの確認。
2. core/login: `TrxGacha`、`LoginResponse` の追加項目、`ApplyLoginGachaUseCase`・`LocalGachaStateRepository`・`LoginUseCase` の配線（login が先に動く。画面なし）。
3. gacha の domain・data（draw）と単体テスト。player の `GetOwnedAmountUseCase`。
4. 画面（一覧・詳細・結果・排出率）→ 候補の選択 → ホームの導線 → e2e ドライバー → 動画。

### 8-3. 変更するドキュメント（実装 PR で。ここでは一覧だけ）

`.claude/architecture.md`（1 節の階層に gacha・modules に gacha、10 節の画面の流れ、依存規則の表の `MST_TABLES` の件数）、`.claude/api.md`（`POST /gacha/draw`・login の追加項目・冪等キーを付ける API の一覧）、`docs/MASTER_DATA.md`（ガチャの表）、home-player-info の設計（導線）、`CLAUDE.md` に必要なら導線。

## 9. 未解決点と仮置き

「仮置き」は AI の案で、人の決定ではない。**G-U の番号はこの設計の中の番号**（overview の U1〜U12 とは別）。

### 9-1. overview の未解決点（クライアントが決めるもの）への答え

| overview | この設計の答え（仮置き） | 状態 |
| --- | --- | --- |
| U4（日次の「本日 N / M 回」の更新元） | **引いた応答の外側の `trx_gacha` で置き換え、login のたびに全量を置き換える**（5 節）。応答のトップレベルの `daily_draw_count` 等は状態に使わず、`trx_gacha` と食い違えば警告（G-U4） | 既定案どおり。食い違い時の正は人 |
| U5（候補の選択の見た目） | 1-7（候補の行・ラジオ・決定・キャンセル。見た目はワイヤーで人が決める） | 仮置き |
| U6（通信失敗時の再試行） | 自動で再送せず、利用者の再試行で同じ冪等キーを再送（BUSINESS は新しいキー）（4-3） | 要件 Q4 の既定案どおり |
| U8（ホームの導線） | 右の縦列の先頭にアイコンだけのボタン（1-2。位置・アイコンは人が決める） | 仮置き |
| U9（開催期間の時計） | 端末の時計を使わず、`trx_gacha_list` ∩ マスターで判断（4-6）。期間外は draw の 19003 で気づく | api.md 6 節のとおり |
| U2（日跨ぎ） | 決定済み（4-5）。クライアントは区切りを持たず、1700 で再ログイン | 決定どおり |

### 9-2. 人に決めてもらう点・確かめられなかった点

| # | 内容 | この設計の既定（仮置き） | 影響 |
| --- | --- | --- | --- |
| G-U1 | **確定枠の候補が要る条件**（どのステップ・何回のとき選ぶか。`position`・`bonus_count`・`selection_type`〔`random` は選ばない〕との関係）。api.md に無い | **決定（a）**: マスターの `mst_gacha_step_bonus` の `selection_type = choice` を見てクライアントが判定する（1-7）。**前提: 配信の仕組みは確認済み。本番の確定枠のデータはリリース前に運営が用意する（開発用の版で実装できる）。入らないなら、サーバーの応答に項目を足す案に変える（api.md の変更）** | 条件が違うと、選ばせすぎ（不要な候補を送る）か、選ばせなさすぎ（19008）になる。サーバーの S3（C6）の後に確かめる |
| G-U2 | 期間外（19001〜19003）のときの一覧の取り直し。api.md 6 節は「取り直す」とあるが、手段は login だけ（副作用がある） | **決定（a）**: 19001〜19003 のとき、その行を保持の一覧から外し、次の login まで取り直さない（4-4）。login はしない | 人が「login で取り直す」と決めるなら 4-4 を変える（決定済みのため、変えるには design-change） |
| G-U3 | `unit`・`equipment` の景品の名前（マスターに名前の列が無い）と絵 | 「ユニット (ID:…)」「装備 (ID:…)」・絵は `unknown` | 名前・絵のマスター（`mst_unit` の l10n など）が決まったら足す。ユニット・装備の機能の範囲 |
| G-U4 | **決定（a）**: 保持値のまま表示し直す（取り直す手段は作らない）。元の問い: 失敗後の所持の取り直し手段が無い（overview 4.3 の「所持を取り直す」）。結果不明の通信断のあと画面を離れると冪等キーを失う。再ログイン後の自動の引き直しをしない・1 操作 1 回までの再ログインの上限。`trx_gacha` と応答のトップレベルの値が食い違うときの正 | 保持値のまま表示し直す。再試行は利用者に任せる。引き直しは自動でしない。食い違いは `trx_gacha` を採る | 所持だけを返す API が要るなら、サーバーの設計の変更（design-change） |
| G-U5 | 通信中に「戻る」を許す点（結果不明のまま離れる） | **決定（c）: 禁止する**。通信が終わるまで「戻る」を無効にする（1-4・4-3） | 戻ったあとの二重の引き（同じ操作が新しいキーで届く）を防ぐ |
| G-U6 | ステップ式で、サーバーが `draw_count` をステップの値に強制するか（19009 は現行では出ない）。ステップ式のとき 1 回・10 連の両方を出すか | 現在のステップの `draw_count` のボタン 1 つだけ（1-5） | 強制しないなら 1 回・10 連の両方を出す案もある |
| G-U7 | 一覧と詳細の同一シーン内の切り替え・「戻る」の挙動 | 1-1 のとおり | ワイヤーで確定 |
| G-U8 | 排出率の丸めの桁数、表示の形（表・文字）、合計が 100% にならないときの扱い | 小数 1 桁・補正しない | ワイヤーで確定 |
| G-U9 | 景品の一覧（ラインナップ・ピックアップ）を出すか。要件に無い | 出さない（`mst_gacha_prize` を読まない） | 出すなら要件の追加と、確率を再計算しない前提の整理が要る |
| G-U10 | 消費の対象の数え方（`item` の消費が無償・有償のどちらから引かれるか、`cost_type` の行が複数あるとき）。api.md・db.md に無い | `item` は `free_amount + paid_amount`、複数行は先頭 1 行（1-4・1-5）。最終はサーバー | 事前判定が緩い・厳しい。サーバーの `GachaCostService` の仕様の確認が要る |
| G-U11 | 配信される表（U11）。`mst_gacha_step_bonus_content` ほか 5 表が配信の SQLite に入るか | **確認済み（仕組み）**: 配信の書き出し（サーバーの `MasterDataExporter::exportSqliteGroups`）は、版の DB の `mst_%` の全表を、名前のグループ単位で書き出す。確定枠の 5 表も、版の DB にあれば入る。**未確認（実データ）**: 本番の確定枠のデータ。まだリリース前で運営は始まっていないため、リリースまでに運営が 5 表のタブを作り、行を入れる（リリースの確認項目に入れる）。実装は開発用の版（シーダーの行）で進める。同梱 DB は `REQUIRED_TABLES`（`mst_gacha`・`mst_unit`・`mst_equipment`）だけで、この確認とは別 | 実データが無いと、消費・排出率・候補が出ない（1-4 の「読めない」）。リリース前の運営の作業として、リリースの確認項目に入れる。実装は開発用の版で進める |
| G-U12 | 1901・1902 の数値が api.md に無い（実装で確かめた） | 4-4 のとおり | **解消済み**（サーバー #290 で api.md 2.4 に 1901・1902 を書いた） |
| G-U13 | 日跨ぎの再ログインで付与されたログインボーナスの表示（ガチャ画面でどう見せるか） | 見せない（保持だけ更新） | 人が決める |
| G-U14 | `trx_gacha_list[].is_delete` が true の意味 | true の行は一覧に出さない | api.md に true の場合の記述が無い |
| G-U15 | `daily_reset_at` を画面に出すか（「次の区切り」など） | **決定（b）: 出さない**（保持だけ） | 出すなら端末のロケールでの表示だけ（判定に使わない） |
| G-U16 | 実際の 1700 を起こす撮影の手順（`DAY_START_TIME` をずらす・`last_login_at` の書き換え） | 偽の 1700（7-2）で再ログインの流れだけ確かめる | サーバー側の手順の確認 |
| G-U17 | ガチャ用の録画シーダーの有無 | 未確認（7-1） | 無ければサーバー側の作業 |
| G-U18 | 実機・フォント（★・絵文字）の表示、10 件の結果が小さい画面に収まるか | 未確認 | 実機で確かめる |

### 9-3. 正本との食い違い・読んで判断した点

- **食い違いは見つからなかった**（api.md・overview・要件とこの設計は、読んだ範囲で整合する）。ただし、1901・1902 の名前は api.md 2.4 の `ITEM_NOT_ENOUGH`・`DIAMOND_NOT_ENOUGH`（`GameErrorCode`）と、サーバーの `ResourceErrorCode` の `INSUFFICIENT_*` の 2 通りで書かれている。値は一致する（1901・1902）。この設計はクライアントで `error_code` の数値で分ける。
- overview 2 節・api.md 6 節は「日次の一覧は `trx_gacha_list` に寄せる」とあり、1 節の「一覧と排出率は配信されたマスターから読む」と合わせて、4-6 のとおり読んだ（一覧 = `trx_gacha_list` ∩ マスター）。
- 要件の Q7 が表に 2 つある（`cost_*` 列の扱い。「決定: 外す」）。クライアントはステップの消費の列を読まない（`mst_gacha_step` の `cost_*` は読まない。6 節）。
- api.md 3.1 の `daily_reset_at` は「`trx_gacha` の行の最大値」と読める説明だが、**クライアントは値の意味によらず判定に使わない**ので、この設計には影響しない。
- 0 節 a: 既存の `debug/api_test` の draw の本文（`gacha_id`）は、api.md の `mst_gacha_id` と違う。本設計の対象外（デバッグ用。実装時に直すかは任意）。
