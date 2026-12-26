# エラーの Slack 通知（error-report-to-slack）クライアント設計

- 要件（正。ここには複製せず記号で指す）: `Nexus/docs/requirements/error-report-to-slack.md`（F1〜F20 = 機能要件、Q1〜Q20 = 未解決点）。**要件の人の決定は 6 点（2026-12-09）。2026-12-11 の追加は要件の決定 7・8（要件側に足される）**で、それ以外は既定案。この設計（S4）での追加の人の決定は 13 節の冒頭に記録する（今は 2026-12-11 の 5 点と 2026-12-14 の上限（計 6 点）: 検出の穴の記述を公開してよい・H-1「webhook なしでもダイアログは出す」・製品のエラーダイアログはこの機能の範囲に入れない・H-15（案 (a)）・H-16（書かない）・`MAX_TEXT_CHARS` = 4,000 文字（2026-12-14）。ほかは仮置きで、12 節に分けて並べた）
- 全体設計（入力。マージ済み）: `Nexus/docs/design/error-report-to-slack/overview.md`（D-1〜D-5 = 設計上の決定、U-S4-1〜8 = この文書で決めるもの）、台帳 `Nexus/docs/progress/error-report-to-slack/progress.md`・`issues.md`（確認事項 C-1〜C-8）
- サーバー設計: **無い**（サーバーの変更なし。D-1。S2・S3 は省略）。API・DB・マスターは変えず、サーバーの `docs/design/` への参照も無い
- 関連するクライアント設計: [release-transport-security](../release-transport-security/client_design.md)（https のみ。ADR 0010）、[client-secret-protection](../client-secret-protection/client_design.md)（鍵の差し込みの前例）、[client-architecture](../client-architecture/client_design.md)

> 状態: 設計（S4）。人の確認待ち。**「人の決定」と書いたのは、要件の決定（6 点〔2026-12-09〕と 2026-12-11 の決定 7・8）と 13 節冒頭の、2026-12-11 の 5 点と 2026-12-14 の上限（計 6 点）だけ**。それ以外の「採用」「既定」は AI の仮置き（12 節）。**この文書はコードを変えない。** 台帳の確認事項 C-1〜C-8 は回答欄が空なので、**既定案を「仮置き」として採用**した（12 節に一覧）。コードで確かめたことは 0 節、確かめていないことは 14 節に分けた。Slack の仕様のうち、webhook の投稿・文字数の上限・レート制限・エスケープの 3 文字は **2026-12-14 に公式ドキュメントで確認済み（V-7。9-2・14 節）**。書式の太字・スレッドは未確認のまま。webhook の値・トークンはどこにも書かない（例示は実在しない形）。

## 0. 現状の確認結果（コードで確かめた事実）

| 見たもの | 分かったこと |
| --- | --- |
| エラーの表示の入口 | `ErrorView.show_error` の呼び出しは **9 か所**（`grep` で数えた）: `information_presenter`・`information_body`・`title_presenter`・`notification_presenter`・`mailbox_text`・`agreement_presenter`・`terms_viewer_presenter`・`login_bonus_presenter`・`login_bonus_receive_flow`。`ErrorView`（`core/presentation/error_view.gd`、132 行）は状態なしの静的関数で、ラベルと再試行ボタンを受け取る。`AppError` から画面・操作は分からない |
| `ErrorView` を通らず文字を直接書く経路 | `ErrorMessages.text` を使う行は **8 行**（`grep`）。うち 6 は SESSION_EXPIRED の枝（対象外）。残る取りこぼしは **2 か所**: ① **`mailbox_text.gd` の `show_error`**: `MailboxError.classify(error)` が OTHER 以外（メール固有の 20001〜20005・99999）のとき、`ErrorView` を呼ばず専用文を `label` に直接書いて終わる。**`CODE_INTERNAL`（99999）は「HTTP が 299 か 500 系か未確認なので Kind を問わない」とコメントされており、SERVER_ERROR でありうる**（`mailbox_error.gd` で確認）。② `login_bonus_receive_flow.gd` の `_refresh_after_business_error` の取り直し失敗（`set_message(ErrorMessages.text(fetched.error …))`。SERVER_ERROR などが来うる）。どちらも通知の対象の `Kind` が来うるのに入口を通らない。3-3・4-1・H-15 で扱う |
| `ApiClient` | `request()` は `_send` → `_send_http`。失敗は `_remember_error` が `last_error`（method・endpoint〔クエリなし〕・http_status・kind・serial）に残すが、**ヘッダー・本文は残さない**（コメントで明記）。`debug_override` という製品が設定しない Callable の前例がある。`DEFAULT_TIMEOUT = 15.0` |
| `AppError`・`ApiResult` | `AppError` の付帯は `error_code`・`message`・`retry_after`・`maintenance`・`error_name`。**リクエストとの対応は無い**（`ApiResult.to_app_error` が写すのはこれらだけ） |
| オートロード | `EventBus`・`AppContext`・`SceneRouter`・`Toast`・`E2EDriver`。`Toast` は `CanvasLayer`（`layer = 100`）。`EventBus` のシグナルは 4 つ（`session_expired`・`master_update_required`・`toast_requested`・`notification_received`） |
| `OverlayHost`（`core/presentation/overlay_host.gd`、299 行） | `DimType`（ACTION・FULLSCREEN・HINT）。`register`・`open`・`close()`（ゲートを見ない）・`request_close()`（ゲートを見る）・`handle_back_request()`・`is_leaving`。tree に入ってから開く。autoload・contexts を参照しない（A1）。画面の `.tscn` の子として置く前提 |
| 開発・QA と製品の判別 | `OS.is_debug_build()` は `TransportPolicy.allow_insecure_default()` に 1 か所。QA を release テンプレートで書き出すと偽になり、これだけでは分けられない（要件で確認済み） |
| アプリの版 | `project.godot` に `config/version` は無い（`grep`）。版の定数は `AuthApiRepository.APP_VERSION = "1.0.0"`（data 層。sign_up / sign_in の `device_info.app_version` 用。20 文字以内の制約つき） |
| 端末情報 | `AuthApiRepository.build_device_info(OS.get_name(), OS.get_version(), OS.get_model_name())` が前例。機種名は `OS.get_model_name()` |
| プレイヤー ID | `PlayerState.user_id()` = `sys_player.my_id`（String。形式は**未確認**。サーバー設計・応答の実値を見ていない） |
| 製品の複製ツール | `tools/prepare_release_project.py`。トップレベルを `INCLUDE` / `EXCLUDE` に分類（未分類は失敗）。autoload は `EXCLUDED_AUTOLOAD_PREFIXES`（`debug/`・`tests/`・`gdUnit4`）で除く。`FORBIDDEN_REFS`・`find_bad_refs`・`verify_transport`（`debug/` が無いことを見る）・`verify_embedded`（鍵）。製品用は `NEXUS_RELEASE_*` の環境変数から鍵・接続先を読む。`prepare()` は関数としても呼べる（`main` を通らない） |
| `tools/export_product.py` | `verify-presets`（release 専用・秘密なし）と `export`。複製の中身（`qa` 的なもの）は見ない |
| `tools/check_dependencies.py` | `CHECK_DIRS = (app, core, master_data, contexts, tests, debug)`。それ以外のトップの `*.gd` は「検査対象外」で数えるだけ。`classify` は未知のトップに None を返す。T1（本番コードが `tests/`・`debug/` を参照しない）、N1（接尾辞と置き場所・class_name）、L1（オートロードに class_name を付けない）、F1（presenter・`app/`・`core/presentation/` と `F1_EXTRA_FILES` は 400 行以下） |
| Godot の `Logger`（C-3。**この環境の Godot 4.7.2 で実測**） | `OS.add_logger(Logger)` で、`_log_error(function, file, line, code, rationale, editor_notify, error_type, script_backtraces)` が呼ばれる。`error_type` は `push_error` = 0（ERROR）・`push_warning` = 1（WARNING）・GDScript の実行時エラー = 2（SCRIPT）。`script_backtraces` から `format()` で「GDScript backtrace (most recent call first): [0] boom1 (res://…:17) [1] _ready …」が取れる。**実行時エラーの後も呼び出し元の関数は続く**（`_ready` の途中で起きても次の行が動いた）。`get_stack()` も取れる。**未確認**: release テンプレートでの `Logger` の動作とバックトレースの有無（手元に書き出しテンプレートが無い。debug のヘッドレスだけ）、別スレッドからの呼び出し（ドキュメント上は呼ばれうる） |
| データ不整合の検出（Q18 の (a)） | `LoginBonusStageMasters` の `UNREADABLE` は**エンティティの状態**で、`contexts/login` に `AppError.new` が無く、画面の `ErrorView` まで届かない。`MasterDatabase` の同梱 DB を開けない失敗は `push_warning`（規約「起動を続けられる初期化の失敗」）で、`push_error` は「SQLite プラグインが利用できません」だけ。したがって、(a)「すでに検出される経路」の実体は、**`push_error` として出るもの全般（`Logger` の ERROR 型）だけ**で、マスタの欠落・アセット欠落の多くは通知されない（要件の「事実として言えること」のとおり） |

**範囲外（人の決定。2026-12-11。13 節冒頭の 3）**: **製品には全面のエラーダイアログは無い**（この機能では足さない）。製品の画面内のエラー表示（`ErrorView` の文と「再試行」）は変えない。本番（製品）向けのエラーダイアログ（メッセージ・コード・閉じるボタン）は、別の機能として後で検討する。この設計のダイアログは、開発・QA の複製と開発の実行だけに出る。

## 1. 決めたことの要約と、台帳の確認事項の扱い

台帳の確認事項 C-1〜C-8 は回答が無いので、**既定案を仮置きとして採用**した。回答が既定案と違ったときだけ、該当節を直す（12 節に影響する節を書いた）。

| 台帳 | 採用した仮置き | この設計での形 |
| --- | --- | --- |
| C-1（Q18） | (a) すでに検出される経路だけ | `AppError`（5 節の種別）と `push_error`・GDScript の実行時エラー（`Logger`）。マスタ・アセットの欠落の新設検出はしない。0 節のとおり (a) で届くのは少ない |
| C-2（Q19） | 欠落の検出の新設は別機能 | この設計に含めない |
| C-3（Q2） | Godot で捕まえられるか確かめ、範囲は人が確認 | **捕まえられる**（0 節の実測）。仮置き: `Logger` の ERROR 型と SCRIPT 型を対象にし、WARNING 型は対象外。release テンプレートでの動作は未確認（実機で確認。9 節 V-9）。範囲は人が確認（13 節 H-2） |
| C-4（Q12） | ビルド時に環境変数から差し込む | QA の複製を作るとき、環境変数から読んで複製の中のスタブだけに書く。製品の複製ツールは読まない（7 節） |
| C-5（Q13） | 製品の複製には通知の部品を入れず、QA 用に別の複製ターゲット。実行時の判別は二次 | `qa/` に部品を置き、製品の複製では除外。QA の複製は別ツール `tools/prepare_qa_project.py`（7 節）。実行時の判別は 8-1 |
| C-6（Q7） | 30 秒 | 8-2 |
| C-7（Q12） | 運用は人が決める | 設計は「漏れたら webhook を差し替えてビルドを作り直す」を妨げない作りにするだけ（7-5） |
| C-8（Q4） | 要件 F7 の初期案から始め、API ごとに一覧 | **5-3 の表**。人が確認する（13 節 H-6） |

## 2. 画面・シーン構成と遷移・各状態の表示（U-S4-1・U-S4-3・U-S4-8）

### 2-1. 新しい画面は無い。ダイアログを 1 つだけ足す

既存の画面・遷移・文言は変えない。想定外のエラーが起きた画面の**上に**エラーダイアログを重ねる（要件「既存の表示との関係」）。閉じたあとは、その画面の `ErrorView` の文と「再試行」がそのまま残る。通知は再試行ではない（「自動再試行は入れない」規約は変えない）。

### 2-2. ダイアログの置き場（U-S4-1）

**結論: オートロード `QaErrorReporter`（`qa/` に置く。3 節）が `CanvasLayer`（`layer = 90`。`Toast` の 100 より下）を持ち、その中に全面の `OverlayHost` を 1 つ作る。ダイアログはその `OverlayHost` の部品（`FULLSCREEN` 型）として載せる。**

| 規則（`coding-standards.md`「画面に重ねる部品」） | この設計での扱い |
| --- | --- |
| 1 作り方（自前の `Control`。ウィンドウ系は使わない。画面と同じ `.tscn` の子） | 自前の `Control`（`PanelContainer` など）。`Popup` 系は使わない。**「画面の `.tscn` の子」だけ例外**: ダイアログはどの画面にも属さない（想定外のエラーは画面を選ばない）ので、`Toast` と同じくオートロードの `CanvasLayer` に置く。画面ごとに `.tscn` へ足すと、製品の画面に通知の部品が混ざる（F1・F19 に反する） |
| 2 排他 | `OverlayHost` が保つ。この `OverlayHost` はダイアログ専用で、画面の `OverlayHost` とは別（画面ごとの「重ねる部品は 1 つだけ」の数には入れない。`Toast` と同じ位置づけ） |
| 3 背面の入力遮断 | `OverlayHost` の全面 `STOP`。ダイアログのパネルが全面を覆う（不透明）。部品の中の装飾ラベルは `IGNORE`。**規則 3 の「presenter 側でも `is_input_blocked` 相当で背面を止める」は適用しない（逸脱。H-14）**。根拠: ① 画面の presenter はこのダイアログの存在を知らない（知らせると製品のコードに通知の部品への参照が入り、F1・F19 に反する）② 全面 `STOP` はマウス・タッチを背面に通さない ③ モバイルにキーボードは無い。**残る隙**: デスクトップの debug 実行で、背面のボタンにフォーカスがあると、キー（Enter・Space）が背面のボタンを押しうる。ダイアログは開くときに自分の「閉じる」ボタンへ `grab_focus` して隙を狭める（実装で確かめる。QA・開発の道具の許容範囲とする） |
| 4 暗幕 | **`FULLSCREEN`**（暗幕なし・閉じるボタンと戻る操作だけ。全面タップでは閉じない）。理由: スタックトレースは長文で、誤タップで消えると、通知前に内容を失う |
| 5 通信中に閉じてよいか | **投稿中は閉じない**（`can_close` が「投稿中でない」を返す。台帳の仮置き「投稿中は閉じない」を採用）。結果（成功・失敗）を見てから閉じる |
| 6 戻る操作（Android） | **仮置き（案 A。規約どおり）: ダイアログ自身が戻る操作を受け、投稿中は無視、それ以外は閉じる**（`OverlayHost.handle_back_request()`。規則 6「重ねた部品を先に閉じる・通信中に閉じない部品は無視」に沿う）。**未確認の懸念**: `NOTIFICATION_WM_GO_BACK_REQUEST` は全ノードに配られうるので、背面の画面の presenter も同じ操作に反応して「戻る」を実行する可能性がある（autoload は画面より先に通知を受けるので、ダイアログが先に閉じ、続けて画面が戻る順になる見込み。実機で確かめる。V-8）。**案 B（規約の例外）**: ダイアログは戻る操作を処理せず、閉じるボタンだけで閉じる。シーンが変わればダイアログは自動で閉じる（下の遷移の項）。案 B は、戻る操作で画面だけが動きダイアログが残る間が生じ、規則 6 の「先に閉じる」に反する例外を規約（`coding-standards.md`）に書く必要がある。**どちらにするかは人が決める（H-14）。案 A を仮置きにした理由**: 規約に沿い、タイトル画面のように「戻る」が無い画面でもダイアログを戻る操作で閉じられる |
| 7 重ね順 | `z_index` を使わず、`CanvasLayer.layer` で決める（`Toast` 100 > ダイアログ 90 > 画面）。**実コードで確かめた**: `CanvasLayer` を作るのは `core/presentation/toast.gd` の 1 か所だけ（`layer = 100`。`grep` で `app core contexts master_data debug` の `.gd`・`.tscn` を調べた）。画面・`OverlayHost` のすべての部品・全画面の部品（規約閲覧・お知らせ本文・メールの部品など）は、既定の canvas（layer 0）の `Control` の子で、`z_index` も使っていない（`grep`）。したがって layer 90 は**画面と画面側のすべての重ねる部品より上**に出る。**ただし `Toast`（100）よりは下**で、トーストはダイアログの上に出る（規則 7「トーストは常に最前面」に従う。トーストは短時間・非モーダルで、ダイアログの操作を妨げない。トーストのパネルが覆う範囲のタップはトーストが受ける〔`Toast` のパネルは `mouse_filter` 既定の `STOP`。規約の「現状との差」〕）。「全てのレイヤーの最上段」を字義どおりに満たすには layer を 101 以上にする必要があり、規則 7 と食い違う。H-17 |
| 8 画面遷移との関係 | 下の「遷移との関係」 |

**遷移との関係（U-S4-3）**:

- **開かない条件**（出せなければ、現状どおりのエラー表示だけにする。Q10）: ① `ErrorView` に渡された表示の起点（ラベル）が tree に居ない、② `get_tree().current_scene` が無い（遷移の途中）、③ 起点が `current_scene` の子孫でない。画面側は、遷移後・解放後には `ErrorView` を呼ばない（各 presenter の `_is_gone()` など）ので、通常はここで弾かれない。弾くのは取りこぼしの保険
- **限界（遷移中の扱い）**: 画面側の `is_leaving`・`_is_gone()` は `qa/` から見えない。守れるのは「起点のラベルが tree に居る・`current_scene` の子孫である」ことと、開いたあとの `current_scene` の変化で閉じることまで。**遷移の印が立ったあと、実際にシーンが切り替わるまでの間に `ErrorView` が呼ばれると、ダイアログが開いてしまいうる**（各 presenter が遷移の印のあとに `ErrorView` を呼ばないことは、S5 で全 9 + 2 か所を `grep` で確かめる）。**案 (i) 限界を受け入れる（仮置き。通常は presenter が守る）／案 (ii) `show_error`・`announce` に `leaving` フラグを足して全呼び出し元から渡す（製品の画面コードの広い変更になるので不採用）**。人が (ii) を望むなら H で決める
- **開いている間の SESSION_EXPIRED**: `EventBus.session_expired` を受けたら、`OverlayHost.close()`（ゲートを見ない）で**先に閉じる**。規則 8 の順序（重ねた部品を先に閉じてから文を出して遷移）を、ダイアログ側が守る。投稿中だった場合、送信は続けるが結果は捨てる（ダイアログが無いため）。頻度制限の起点は進める
- **開いている間のシーン変更**（タイマーでの遷移など）: ダイアログは開いた時点の `current_scene` の識別子を覚え、開いている間だけ `_process` で比べ、変わったら閉じる（実装で確かめる。V-8 に含める）
- 開いている間に起きた別のエラーは重ねない（Q9）。閉じたあとに起きたものは新しく出す（6-3 に連発の抑制）

### 2-3. ダイアログの構成と各状態の表示

縦長 1080×1920。数値は仮置き（実装で実画面を見て詰める）。

```
┌ ダイアログ（全面。安全領域の余白は SafeAreaMargins を再利用）┐
│ 見出し:「想定外のエラー（開発・QA）」                         │
│ 概要:  ErrorMessages.text(error) と同じ文（画面に出ている文）   │
│ 本文:  ScrollContainer 内の読み取り専用 TextEdit               │
│        = 投稿する内容そのもの（マスク・切り詰め済みの全文）     │
│ 状態:  Label（投稿中・成功・失敗の理由・残り秒数）              │
│ ボタン: [Slack に通知]  [全文をコピー]  [閉じる]                │
└────────────────────────────────────────────────────────────┘
```

- **本文は「投稿する内容そのもの」を出す**（マスク後・切り詰め後。F4 の文言・コード・スタックトレースを含む）。理由: ① 利用者が何が投稿されるかを見られる、② 画面にもクリップボードにもマスク前の値を出さない（F9）、③ 表示と投稿が食い違わない。マスクと切り詰めはダイアログを開くときに 1 回だけ行う（5 節）
- 「全文をコピー」は本文をそのままクリップボードへ（`DisplayServer.clipboard_set`。Q16 の既定案。人の決定ではない）。選択・スクロールは `TextEdit` の機能
- ボタンの高さは親指で押せる大きさ（`DEVICE_CHECKS.md` の C9 の基準に揃える。実画面で決める）。文字は固定文字で `QaReportText`（日本語。識別子は英語）に集める。`ErrorMessages` と同じ「静的な固定文字の置き場」の方針（l10n の対象にしない。理由: 開発・QA 専用で、利用者向けの多言語化の対象外。ADR 0011 の確認は S5 の最初に行う）

| 状態 | 表示 | ボタン |
| --- | --- | --- |
| **投稿前**（通知先あり） | 本文。状態ラベルは空 | 「Slack に通知」有効・「コピー」有効・「閉じる」有効 |
| **投稿前・頻度制限中**（8-2） | 「あと N 秒で通知できます」（毎秒更新。**回数で数える**〔`ErrorView` と同じ。端末時計の変更に影響されない〕） | 「Slack に通知」無効。他は有効 |
| **投稿中** | 「通知しています…」 | 「Slack に通知」無効・「コピー」有効・「閉じる」**無効**（規則 5） |
| **成功** | 「通知しました」。ダイアログは自動では閉じない（Q8） | 「Slack に通知」無効（同じエラーの重複投稿を避ける）。「閉じる」有効 |
| **失敗** | 理由の文（下の表）。URL・秘密は出さない。自動では再送しない（F13） | 頻度制限の後に「Slack に通知」が再び有効（押したときだけやり直す）。「閉じる」有効 |
| **無効時（通知先が未設定。F11・Q6。ボタンの扱いは仮置き。H-18）** | 状態ラベル:「通知先が設定されていません」 | 「Slack に通知」を**出さない**。「コピー」「閉じる」は出す |
| **無効時（開発・QA ビルドでない・判別に失敗。F1）** | **ダイアログ自体を出さない**（製品と同じ表示のまま） | — |
| **e2e・録画**（F20。8-3） | 既定ではダイアログを出さない。録画用の指定があるときだけ、偽の送信に差し替えて出す | 「Slack に通知」は偽の送信にだけつながる |

失敗の理由（`PostOutcome`。文言は `QaReportText`）: ①「通信できませんでした」（接続失敗・DNS・TLS）、② 「時間切れでした」（タイムアウト）、③「通知先が拒否しました（HTTP N）」（4xx・5xx）、④「上限に達した可能性があります。しばらくしてからお試しください」（429。**待ち時間は案内しない**。公式は 429 と `Retry-After` を返すと書くが、この設計では読まない。6-3）、⑤「通知先が転送を要求したため中止しました」（3xx・リダイレクト。辿らない）、⑥「通知先の設定が正しくありません」（URL の検査に失敗。**値は出さない**）。HTTP の番号だけは出してよい（秘密ではない）。

## 3. scripts の分担・層・オートロード（U-S4-2・F1・check-deps）

### 3-1. 置き場所の結論

**通知の部品は、新しいトップレベル `qa/`（`qa/error_report/`）に置く。** `core/`・`contexts/`・`app/` には置かない。

| 検討した置き場 | 結論 |
| --- | --- |
| `core/presentation/` や `contexts/` | **不可**。製品の複製は `core`・`contexts` をまるごと含む（`INCLUDE`）。通知の部品が製品に入り、F1・F19 に反する |
| `debug/error_report/` | 製品から除外される点は同じで、`T1`・`FORBIDDEN_REFS`・`debug.exists` の検査が**そのまま**効く利点がある。ただし QA の複製には `debug/` の一部だけを入れることになり、複製ツールが `debug/` の中を選んで入れる必要がある（`debug/` は E2EDriver など開発専用のものの置き場で、QA に配るものと混ざる）。不採用（別案として残す。13 節 H-7） |
| **`qa/`（採用）** | 製品では `EXCLUDE`、QA の複製では丸ごと入れる、と単純に分けられる。意味も「QA に配る部品」で明確。代わりに `check_dependencies.py` と製品側の検査に**新しい分類を足す**（3-4・7-3） |

### 3-2. 追加するファイル（`qa/error_report/`）

1 ファイル 1 クラス、`class_name` はファイル名のパスカルケース（N1）。**接尾辞は N1 の規則に当たらない名前にする**（`*_use_case.gd`・`*_presenter.gd`・`*_response.gd`・`*_repository.gd` を使わない。`qa/` は層（presentation / domain / data）を持たない）。すべて 500 行以下（F1 の上限）にする（F1。3-4 で `qa/` も検査対象にする提案）。

| ファイル | クラス | 責務 | 依存 |
| --- | --- | --- | --- |
| `unexpected_error_policy.gd` | `UnexpectedErrorPolicy` | `AppError.Kind` と発生元（`ReportSource`）から「通知の対象か」を返す純粋関数（F2・F3。5-1） | なし（`RefCounted`） |
| `report_source.gd` | `ReportSource` | 発生元の列挙: `APP_ERROR`・`SCRIPT_ERROR`・`PUSH_ERROR` | なし |
| `report_snapshot.gd` | `ReportSnapshot` | マスク前の材料の値（種別・コード・文言・スタック・画面・操作・環境・プレイヤー ID・リクエスト）。**生の値を持つのはこの型だけ** | なし |
| `masked_report.gd` | `MaskedReport` | マスク済みの値。`ReportMasker` だけが作る（型で「マスクを通ったもの」だけを組み立てに渡す。D-3） | なし |
| `report_masker.gd` | `ReportMasker` | マスクの規則（5-2）。`ReportSnapshot` → `MaskedReport` | なし |
| `request_allowlist.gd` | `RequestAllowlist` | API ごとの許可リスト（5-3）。ヘッダー・本文・クエリを選別する | なし |
| `report_builder.gd` | `ReportBuilder` | `MaskedReport` → 投稿の文字列（見出し・項目名の固定。切り詰め。5-4・5-5） | なし |
| `report_environment.gd` | `ReportEnvironment` | 環境情報の収集（版・ビルド・OS・機種・発生時刻 UTC）。`OS` を呼ぶのはここだけで、値は引数で差し替えられる | `OS`・`Time`・`ProjectSettings` |
| `report_gate.gd` | `ReportGate` | 有効化の判別（F1。8-1）。入力は値（ビルドの種類 `build_kind` と `is_debug_build`・webhook の有無・e2e か・ヘッドレスか・録画の指定。**6 入力**）で、戻りは `dialog_enabled`・`sender_kind`・`button_enabled` | なし |
| `report_limits.gd` | `ReportLimits` | 数値の定数の置き場: `MAX_TEXT_CHARS`（Slack の上限。**4,000（人の決定・公式の推奨）。5-5**）・タイムアウト・頻度制限の秒数・キューの上限・指紋の抑制秒数（6-2・8-2・4-2。この設計の仮置きの数値は P-13・P-14） | なし |
| `report_throttle.gd` | `ReportThrottle` | 頻度制限（F12。8-2）。時刻は注入する `Callable`（`Time.get_ticks_msec` 相当）。回数で数えるカウントダウンの値も返す | なし |
| `webhook_url.gd` | `WebhookUrl` | webhook の URL の検査（https のみ・ホスト限定・ユーザー情報なし。6-2）。値を返さずに可否と理由コードだけ返す | なし |
| `report_webhook_source.gd` | `ReportWebhookSource` | webhook の値の解決（埋め込み値 → 実行時の環境変数〔debug ビルドだけ〕→ 無し）。`ClientSecretSource` に倣う | `OS.get_environment` |
| `embedded_report_webhook.gd` | `EmbeddedReportWebhook` | **git の版は常に空**の定数 `VALUE := ""`。QA の複製の中だけで `prepare_qa_project.py` が書き換える | なし |
| `qa_build_info.gd` | `QaBuildInfo` | `KIND := ""`・`COMMIT := ""`・`BUILT_AT := ""`。git の版は常に空。QA の複製で `KIND = "qa"` とコミットの短縮形・生成時刻（UTC）を書く（二次の判別と版の手がかり。個人情報を含めない） | なし |
| `post_outcome.gd` | `PostOutcome` | 投稿結果の列挙と、HTTP の結果 → 結果の分類（純粋関数。6-3） | なし |
| `webhook_sender.gd` | `WebhookSender` | 送信（6 節）。`Node`（`HTTPRequest` を子に作る）。通信は注入する `Callable`（`transport`）で差し替えられる | `HTTPRequest` |
| `script_error_logger.gd` | `ScriptErrorLogger` | `Logger` の派生。`_log_error` は**キューに積むだけ**（4-2） | `Logger`・`Mutex` |
| `report_dialog.gd` + `report_dialog.tscn` | `ReportDialog` | ダイアログ（2-3）。状態の表示とボタン。送信は `QaErrorReporter` へシグナルで頼む | `Control` |
| `qa_report_text.gd` | `QaReportText` | 固定文字（日本語） | なし |
| `qa_error_reporter.gd` | **（`class_name` なし）** オートロード名 `QaErrorReporter` | 入口（4 節）。`EventBus.app_error_shown` と `ScriptErrorLogger` のキューと `ApiClient` の観測を受け、判定 → スナップショット → ダイアログ → 送信 → 結果の表示を結ぶ | `EventBus`・`AppContext`（オートロード名） |

純粋な部品（`RefCounted`）と `Node`・`Control` の部品を分けたのは D-4（判定・マスク・許可リスト・切り詰め・形式・頻度制限・有効化の判別を、通信と画面に依らず単体テストする）による。`qa_error_reporter.gd` が結び役で、判断はしない。

### 3-3. 製品のコードに足すもの（最小限。通知の部品の名前・Slack・webhook は出さない）

| 変更 | ファイル | 内容 |
| --- | --- | --- |
| EventBus のシグナル | `core/domain/event_bus.gd` | `signal app_error_shown(error: AppError, anchor: Node)` を足す（4 つ → 5 つ）。「エラーを画面に出したこと」を伝えるだけ。受け手が無ければ何も起きない。`@warning_ignore("unused_signal")` を付ける |
| 出し手（`ErrorView` の 1 つの内部関数。呼び出しは 3 経路） | `core/presentation/error_view.gd` | `show_error` の中（`_is_same_error_shown` のあと。**この判定が弾くのは 429 のカウントダウンの動作中・終了済み（`LockState` が NONE でない）の再表示だけ**で、SERVER_ERROR・PARSE・VALIDATION の再表示は弾かれない。実コードで確認）で `EventBus.app_error_shown.emit(error, status_label)`。新しい静的関数 `announce(error, anchor)`（シグナルを出すだけ。**文字は書かない**）を足し、`ErrorView` を通らない **2 か所**（`login_bonus_receive_flow.gd` の取り直し失敗の `set_message` の後と、`mailbox_text.gd` の `show_error` の専用文の枝。H-15 の案 (a)）から呼ぶ。シグナルを出す内部関数は 1 つで、入口は `show_error`・`announce` の 2 つの関数 = 呼び出し 3 経路（`show_error` の 9 か所・`announce` の 2 か所）。画面の文言は変えない。`core/presentation` はオートロード名の参照を許される（A1）。142 行前後で F1（400 行）に収まる |
| 失敗したリクエストの観測 | `core/data/http/api_client.gd` | 製品が設定しない `var failure_observer: Callable`（`debug_override` の前例）。`_send` で失敗を分類した直後（`_remember_error` の隣）に、有効なら `(method, endpoint, headers, body_string, http_status, serial)` を渡す。`_remember_error` が採る連番を `ApiResult.request_serial` に入れる。**`debug_override` の偽の失敗でも、ヘッダー・本文を空にして呼ぶ**（`_send` の早期 return の前。録画の偽の失敗が `method`・`endpoint`・`http_status` を持てるように） |
| リクエストとの対応 | `core/data/http/api_result.gd`・`core/domain/app_error.gd` | `request_serial: int = 0`（0 = 対応なし）を足し、`to_app_error` が写す。`AppError` を作る側（`master_data` の「200 以外の 2xx」など）は 0 のまま = 対応なしと正直に出す |
| autoload の登録 | `project.godot` | `QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"` を `[autoload]` の `E2EDriver` の前に足す。製品の複製の変換が行ごと外す（7-3）。`AppContext` より後なので `_ready` で `AppContext` を使える（「`AppContext._ready` では他のオートロードを呼ばない」の逆向きで、規約に反しない） |
| コメントの更新 | `app/app_context.gd` の `debug_*` の節 | 「debug/ と tests/ だけが呼ぶ」に `qa/` を足す |

**`EventBus` のシグナルを 1 つ足すこと自体は製品に入る**（受け手が無いと何も起きない）。F19 の「通知の部品が無い」は、`qa/` のクラス・autoload・webhook・環境変数名・Slack のホスト名が製品の複製に無いこと、と定義する（7-4 の検査がその文字列を探す。シグナル名 `app_error_shown` は中立な名前にして検査の対象に含めない）。人が望むなら、`EventBus` に足さず `ErrorView` の static な Callable を `QaErrorReporter` が差す案もある（製品に残る痕跡がさらに減るが、`static var` を使えない規則 V1 に当たるため不採用。13 節 H-8 に記録）。

### 3-4. `make check-deps` の規則に当てた確認

| 規則 | 確認 |
| --- | --- |
| T1（本番コードが `tests/`・`debug/` を参照しない） | **`qa/` を足す変更が要る**。現状 `classify` は `qa` を未知として None（検査対象外）にするので、`core/` から `qa/` を `preload` しても落ちない（**穴**）。`CHECK_DIRS` に `qa` を足し（**足すと、ファイル単位の規則も `qa/` に効くかを下の行で決める**）、`classify` で `Loc("qa", …)` を返し、`check_ref` で `tests`・`debug` と同じく「参照元としては検査しない」「参照先なら T1」にする。製品に残るコードが `qa/` を参照すると T1 で落ちる。**`check_ref` は、オートロード名による参照（`ref.autoload`）を見つけると、参照先の種別を見る前に A1 の判定だけで `return` する**（実コードで確認。`if ref.autoload: … return res` が `tgt.kind in ("tests", "debug")` の T1 判定より前にある）。したがって、`core/`・`contexts/` から `QaErrorReporter` を**名前で**参照しても、参照先が `qa/` であることは T1 で検出されない（presentation では A1 も通る）。**改修案: 「autoload の早期 return の前に、参照先のスクリプト（`ref.tgt`。`project.godot` の autoload から解決）の種別が `qa`（と `tests`・`debug`）なら T1」を足す**。`tools/tests/test_check_dependencies.py` には、`qa` の参照元・参照先のケースに加えて、**「presentation（`core/presentation/`）から `QaErrorReporter` を名前で参照すると T1」**のケースを足す（T1 を通らない参照が実際にあることの回帰）。T1 は静的な一次の防御で、名前の参照が残った場合の**最後の砦は `verify_no_qa`（7-4。製品の複製に `QaErrorReporter` の文字列があれば落ちる）**である。両方を置く |
| A1（オートロード名の参照は presentation だけ） | `ErrorView`（`core/presentation`）が `EventBus` を呼ぶのは許可（presentation）。`qa/` は参照元として検査しない（`debug/` と同じ） |
| N1・L1 | `qa/` の `.gd` は N1（`class_name` = ファイル名のパスカルケース）の対象になる。`qa_error_reporter.gd` はオートロードなので `class_name` を付けない（L1）。接尾辞の規則に当たる名前は使わない（3-2） |
| D2（domain のエンジン依存） | `qa/` は層を持たず domain ではない。D2 の対象外。`RefCounted` の純粋な部品でも `Node` の部品でも置ける |
| F1（500 行以下。導入時は 400 行） | `f1_applies` は `kind` が app・core・master・contexts のものだけ。**`qa` も対象に足す**（提案。許可リストは使わず、各ファイルを 500 行以下に収める）。足さなくても設計の目標は変わらない |
| P3・H1（presentation が通信・契約を持たない） | `qa/` は presentation ではない。`WebhookSender` が `HTTPRequest` を使っても H1 に当たらない。**ただし `ErrorView`・`ApiClient` に足す変更は H1・P3 に当たらない**（`ErrorView` は通信しない・契約を持たない） |
| ファイル単位の規則（V1・V2・P3・U1 など） | `CHECK_DIRS` に `qa` を足すと、`line_violations` の対象は `kind` が app・core・master・contexts のものだけなので **V1（`static var`）・V2（型なし `var`）は `qa/` に効かない**（`debug/`・`tests/` と同じ）。効くのは N1・L1・T1・Y1（`preload` の循環）・S1 の対象外・F1（足した場合）。**V1・V2 を `qa/` にも効かせる**かは実装で決める（`line_violations` の対象に `qa` を足す 1 行。仮置き: 足す。型なし `var` と `static var` を `qa/` でも書かない規約のため）。足すと `qa/` にも V1・V2 の違反ゼロが求まる |
| 他の層・コンテキストの内部の参照（`qa/` → `contexts/`・`master_data/`） | **`qa/` は `contexts/`・`master_data/` のファイル・クラスを参照しない**（`preload`・`class_name`・型注釈を使わない）。**意図した例外が 1 つ**: M1 が `AppContext.debug_auth_token_repository()` を**オートロード名で呼び**、戻りの `access_token()`・`refresh_token()`・`device_id()`（文字列）だけを使う。戻りの型名（`contexts/auth/data` の型）は書かない。理由: 秘密の完全一致の置換には現在の値が要り、`AppContext` の `debug_*` は `debug/` の e2e が同じ使い方をする（`debug/e2e_driver.gd`）。3-3 の `app_context.gd` のコメントに `qa/` を足す。型名を参照しないので T1・A1 の形式的な検査には当たらないが、**方針としては例外**なので H-6 の確認で人が見る |
| X1・Da1・M1 | `qa/` は `contexts/` の内部を参照しない。`AppContext`・`EventBus` のオートロード名だけ |
| 製品の複製の `INCLUDE`/`EXCLUDE` | **`qa` を `EXCLUDE` に分類**（足さないと未分類で `make check-release` が落ちる）。理由を書く（7-3） |

## 4. 想定外エラーの捕捉点と、再帰しない設計（U-S4-2）

### 4-1. 入口は 2 系統（A: `AppError`、B: 実行時のログ）

| 系統 | 捕まえる場所 | 対象 | 備考 |
| --- | --- | --- | --- |
| **A: `AppError`** | `ErrorView.show_error`（9 か所の呼び出し元がここを通る）と、`ErrorView.announce`（`ErrorView` を通らない 2 か所の取りこぼし対策。0 節）が出す `EventBus.app_error_shown` を、`QaErrorReporter` が受ける | `UnexpectedErrorPolicy`（5-1）が SERVER_ERROR・PARSE・VALIDATION を対象にする。SESSION_EXPIRED・BUSINESS・NETWORK・MAINTENANCE・SERVER_BUSY・RATE_LIMITED・CONFLICT・SIGNATURE・LOCAL・NONE は対象外 | 入口が 1 か所なので、画面ごとに処理を複製しない（R-4）。`ErrorView` を通らない取りこぼし 2 か所（0 節）は `ErrorView.announce` で同じ入口に入れる |
| **B: 実行時のログ（C-3）** | `ScriptErrorLogger`（`OS.add_logger`）。`error_type` が ERROR（`push_error`）か SCRIPT（実行時エラー）のとき | 仮置き: ERROR と SCRIPT を対象、WARNING は対象外 | 範囲は人が確認する（H-2）。WARNING を外すのは、`push_warning` は「起きうるが続けられること」（規約）で、想定外ではないため |

対象を `push_error` まで広げる理由: 要件 F2(2)「欠落が `AppError` か `push_error` になる箇所」。ただし `push_error` は開発者向けの印で、起きても画面が動くものも多い（0 節。`push_error` の例: 未実装の契約・https でない接続先・遷移失敗）。**QA の画面にダイアログが多く出すぎる懸念は残る**（実機で数える。V-9）。多すぎれば ERROR 型を外し、SCRIPT 型だけにする。

### 4-2. `Logger` の扱い（実測に基づく）

- `ScriptErrorLogger._log_error` は**呼ばれた場所でキューに積むだけ**（`Mutex` で守る。バックトレースは `script_backtraces` の `format()` を文字列にして積む）。ダイアログ・通信・マスク・`push_*`・`print` を呼ばない。理由: `Logger` は呼び出し元のスレッドで同期的に呼ばれうる。`Control` や `HTTPRequest` をそこで触るとスレッドの競合とエンジンのエラー（さらにログが出る）になる
- `QaErrorReporter._process` が主スレッドでキューを空にして処理する。**1 フレームに処理する数を上限（例 5）で打ち切り、キューの長さにも上限（例 20）を置く**（超えた分は捨てる。数は実装で確かめる。エラーが毎フレーム出る場合の保護）
- **再帰の防止（F13・R-8）**: ① 部品は自分の失敗で `push_error`・`print` を呼ばない（ERROR 型は `ScriptErrorLogger` の対象なので、自分で ERROR を出すと自分を呼ぶ。**単体テストの grep で `qa/` の `push_error` が 0 件であることを確かめる**）。呼んでよいのは `push_warning` だけで、使うのは 6-4 の「投稿の成否と失敗の種別を 1 行」だけ（WARNING 型は対象外なので再帰しない。値は出さない）。② `QaErrorReporter` は処理中フラグを持ち、処理中に積まれたものは**捨てる**（同じ呼び出しの中で積まれた自己由来のログ）。③ 投稿の失敗は `PostOutcome` としてダイアログの状態ラベルに出すだけで、`AppError` にもシグナルにも `push_*` にもしない。④ ダイアログが開いている間に来たものは捨てる（Q9）。⑤ **同じ指紋は、キューから取り出した時点から 10 秒（仮置き）は出さない**（指紋は、表示するかどうかに関わらず**取り出した時点**で記録する。ダイアログを開く・閉じるのを待たない。開いている間に来た同じエラーも、閉じた直後の同じエラーも、この時間内は捨てられる）。**指紋の定義**: B 系統（ログ）は「`ReportSource`・ファイル・行・先頭 80 字のマスク済み文言」。**A 系統（`AppError`）は「`kind`・`error_code`・`http_status`（観測から。無ければ -1）・画面（`scene_file_path`）・操作（`method` と `endpoint`。無ければ空）」**（`message` は含めない。サーバーの文言の揺れで別物にしないため）。加えて、**同じ `AppError` の参照が続けて来たら（`ErrorView` が弾かない SERVER_ERROR などの再表示）無視する**（`QaErrorReporter` が直前の `AppError` を弱参照で持つ。ErrorView の判定には頼らない）（同じエラーが毎フレーム出て、ダイアログが即座に開き直るのを防ぐ。数値はこの設計の仮置きで Slack の仕様ではない）
- **自己由来の除外**: `ScriptErrorLogger._log_error` は、`file` が `res://qa/` で始まるもの（`qa/` 自身のエラー）を**積まない**（自分のエラーが自分を呼ぶ再帰の最後の砦）。単体テストで、`file` が `res://qa/…` の呼び出しは積まれず、他は積まれることを確かめる
- 範囲外: `Logger` に積むのは**この `QaErrorReporter` が有効なとき（`ReportGate` が dialog を許すとき）だけ**。無効なら `OS.add_logger` 自体を呼ばない（製品と同じ挙動を保つ）
- release テンプレートでの `Logger` とバックトレース: 未確認（0 節）。バックトレースが空なら、スタックトレース欄に「取得できず（release テンプレートでは取れない場合があります）」と書く。取れた形のまま出す（要件の対象外「整形しない」）

### 4-3. 発生した画面と操作（F6）

- **画面**: `get_tree().current_scene.scene_file_path`（`res://` からの相対でそのまま。個人情報なし）。無ければ `unknown`
- **操作**: 発生元ごとに決める。A（`AppError`）: `request_serial` から引いた観測の `method` と `endpoint`（クエリなし。例 `POST /mailbox/receive`）。対応が無ければ「操作: 取得できず」。B（ログ）: `function`（`_log_error` の第 1 引数）と `file:line`
- A の**スタックトレース**: シグナルは同期で呼ばれるので、受け手の中の `get_stack()` に画面の関数（`ErrorView.show_error` を呼んだ側）が入る。`await` のあとなど、取れる範囲は実装で確かめる。release テンプレートでは取れない場合がある（4-2 と同じ扱い）

- **観測の取りこぼし 3 経路（実コードで確認。通知は止めず、リクエスト節・操作が「取得できず」になる）**:
  1. **`debug_override` の偽の失敗**（e2e・録画専用）: `_send` が本物の送信の前に `return` するので、ヘッダー・本文は作られない。3-3 のとおり観測は空のヘッダー・本文で呼ぶ。リクエスト節は `http_status`・`method`・`endpoint` だけになる（9-1 R1 ⑤）
  2. **`download()`**: `_send` を通らない（`_send_http` を直接呼ぶ）ので、観測も `request_serial` も無い。規約・お知らせの本文・マスター配信の失敗が `AppError` になっても、操作は「取得できず」・リクエスト節は「対応なし」。許可リストの対象にしない（認証なしの静的ファイル。URL は M8 のマスクの対象）
  3. **401 → refresh の失敗**: `request()` は refresh の失敗の `ApiResult`（`_send` を通った別の `request_serial`）をそのまま返す。そのため `AppError.request_serial` は**元のリクエストではなく `POST /auth/refresh_token` のもの**を指し、操作は `POST /auth/refresh_token`（本文は許可リストで出さない）になる。元のリクエスト（401 を受けたもの）は別の `serial` で観測に残るが、`AppError` からは引けない。refresh の失敗が SESSION_EXPIRED になる経路は対象外。SERVER_ERROR などで返る場合だけ通知の対象になる

### 4-4. リクエストの観測（`ApiClient.failure_observer`）

`QaErrorReporter._ready` が、有効なとき（8-1）だけ `AppContext.api_client().failure_observer = _on_request_failed` を設定する。`_on_request_failed` は**その場で許可リスト（5-3）にかけ、許可された項目だけを残す**（秘密を含む生のヘッダー全体を、メモリに溜めない）。直近 8 件（仮置き）を `serial` をキーに保持し、古いものから捨てる。`AppError.request_serial` で引く。

## 5. 投稿内容（組み立て・マスク・許可リスト・切り詰め）

順序の不変条件（D-3）: **各フィールドにマスク → 許可リストで選別済みのリクエスト項目 → 組み立て → 切り詰め**。マスクが先なので、切り詰めで秘密が途中で割れて検出できなくなることが無い。`ReportBuilder` が受けるのは `MaskedReport` 型だけ（`ReportMasker` が作る）で、型で順序を守らせる。

### 5-1. 想定外の判定（F2・F3・Q1）

| `AppError.Kind` | 対象か | 理由 |
| --- | --- | --- |
| SERVER_ERROR・PARSE・VALIDATION | **対象** | Q1 の既定案 |
| SESSION_EXPIRED・BUSINESS | 対象外 | 人の決定（F3） |
| NETWORK・MAINTENANCE・SERVER_BUSY・RATE_LIMITED・CONFLICT | 対象外 | 待てば直る（F3・Q1） |
| SIGNATURE・LOCAL | 対象外 | Q1 の既定案（LOCAL のうちデータ不整合は Q18 の (a)。0 節のとおり届く経路が少ない） |
| NONE | 対象外 | 成功の値 |

発生元 B（`push_error`・実行時エラー）は種別を持たず、`ReportSource` で別に扱う（4-1）。判定は単体テストで、全 `Kind`（13 種）と全 `ReportSource` に入力を与えて表と一致を確かめる。**新しい `Kind` が足されたら、判定表の網羅テストが落ちる**ようにする（`AppError.Kind` の全値を回す）。

### 5-2. マスクの規則（F8・F9・F10・U-S4-5）

**投稿する全フィールド**（概要の文言・`AppError.message`・画面・操作・スタックトレース・リクエストのヘッダー・ボディ・データ不整合の手がかり・環境情報の文字列）に、同じ `ReportMasker` を通す。マスク前の値を、ログ・ファイル・投稿に残さない（`qa/` はファイルを書かない。ログに値を出さない。`push_*` を使わない）。適用の順序は次のとおり（先の規則が後の規則の対象を消してよい）。

| # | 規則 | 例（実在しない形） |
| --- | --- | --- |
| M1 | **既知の秘密値の完全一致の置換**。現在のアクセストークン・リフレッシュトークン・`device_id`（`AppContext.debug_auth_token_repository()` の `access_token()`・`refresh_token()`・`device_id()`。実行時に毎回読む）、webhook の URL そのもの、をどこにあっても `***` にする（空文字は無視） | `…token=<現在のトークン>…` → `…token=***…` |
| M2 | プレイヤー ID は**照合できる形**に置換（F10・Q5）。長さ 10 未満（仮置き。復元できない長さ）は全て `***`。10 以上は先頭 2 文字と末尾 2 文字だけ残し、間を `***`。文中に現れる同じ ID も同じ形にする | `1234567890123` → `12***23` |
| M3 | `Authorization: Bearer …`・`Bearer <値>` | → `Bearer ***` |
| M4 | JWT の形（`eyJ` で始まる 3 区切り） | → `[jwt]` |
| M5 | `キー=値`・`"キー": "値"` の形で、キー名が `token`・`access_token`・`refresh_token`・`password`・`secret`・`device_id`・`authorization`・`signature`・`nonce`・`api_key`・`app_key`・`X-Client-*` を含むもの（大文字小文字を区別しない） | `device_id=abc` → `device_id=***` |
| M6 | メールに見える文字列 `[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}` | → `[email]` |
| M7 | UUID（8-4-4-4-12 の 16 進。端末識別子・冪等キー・iOS のアプリのパスの一部） | → `[uuid]` |
| M8 | URL: ユーザー情報（`user:pass@`）を消す。クエリ（`?` 以降。`#` まで）は値を `***`。パスの区間が数字だけ、または 20 文字以上の英数字・`_`・`-` のものは `:id`。**Slack の webhook の URL の形（`hooks.slack.com` 以降）は全体を `[webhook]`**（M1 の保険） | `https://api.example.test/mailbox/12/x?token=ab` → `https://api.example.test/mailbox/:id/x?***` |
| M9 | 端末の絶対パス（`res://`・`user://` は残す）: macOS・Linux のホーム配下（`Users`・`home` の直下の区間）は、その区間を `***`。`C:\Users\<名>\…` も同様。その他の `/private/…`・`/var/…`・`/data/…`・`/storage/…`・`/sdcard/…` で始まるパスは `[path]`（アプリの保存先の ID・ユーザー名を含みうるため） | macOS のホーム配下のパス（ユーザー名つき）→ ユーザー名の区間だけ `***` |
| M10 | **長い秘密らしい連なり（バックストップ。仮置き）**: `[A-Za-z0-9+_-]{32,}` の連なりのうち、**数字と英字の両方を含み**、かつ**前後が `/`・`.`・`:`・`\` でない**ものを `[secret]` にする（パス・ファイル名・スタックの行・endpoint の区間は、前後が `/`・`.` なので対象外）。`res://contexts/…/very_long_name_with_digits_0123456789.gd` や `[1] func (res://…:12)` の行、`POST /mailbox/receive` は変わらない。**例外**: 許可リストで「秘密でないハッシュ」と印を付けた項目（`X-Master-Hash`・`deploy_key`・テーブルのハッシュ）は M10 だけ免除（M1〜M9 は通す）。ハッシュは F6 の「マスタの版」の手がかりのため | 64 桁の 16 進（前後が空白・`=`・行頭行末）→ `[secret]`（免除項目を除く） |
| M11 | **Slack の書式の無害化**: `&`→`&amp;`、`<`→`&lt;`、`>`→`&gt;`（メンション `<!channel>`・`<@…>` を無効にする。**エスケープが要るのはこの 3 文字だけで、文字列全体はエンコードしない。公式で確認済み〔2026-12-14。`/messaging/formatting-message-text`〕**）。コードブロックの区切り ``` は `'''` に直す（ブロックを壊されないため）。**適用順は M1〜M10 のあと**。M1〜M10 の置換文字列（`[jwt]`・`[secret]` など）は山括弧を使わないので、M11 で変わらない（表の例・10 節の期待値はこの形） | `<!channel>` → `&lt;!channel&gt;` |

- 規則の追加は、秘密の新しい形式が見つかったときの**その場の追加**で足りるよう、規則を表のデータ（`ReportMasker` の定数）として持つ。各規則に、何にマッチさせるかをコメントで書く（`coding-standards.md` のコメント規約）。**表は人が確認する（H-6 と同じ段で）**
- 単体テスト: 規則ごとに「含む入力 → 含まない出力」。**全フィールドに通ること**を、`ReportSnapshot` の全フィールドに秘密のダミー値（例 `SECRET-xyz`・`user@example.test`）を入れて、`ReportBuilder` の出力にどのダミーも残らないこと（網羅）で確かめる。`ReportSnapshot` にフィールドを足したのにマスクを通し忘れると落ちるよう、フィールドの一覧を反射的に回す（`get_property_list`） <!-- private-info:allow -->
- 偽陰性の例（残るリスク。R-3）: 規則に当たらない新しい秘密の形式。許可リスト（5-3）が一次の防御（項目の選別）で、マスクは二次

### 5-3. 許可リスト（F7・C-8・Q4）。**人が確認する**

**閉じた世界**: リストにない API・ヘッダー・本文の項目は、名前も値も投稿しない（伏せ字にもしない）。API が未登録なら、リクエストの節に「未登録の API です」とだけ書き、ヘッダー・本文は出さない。許可した値も、5-2 のマスクを通す。

**ヘッダー（全 API 共通）**: 許可は `X-Platform`・`Accept-Language`・`X-Master-Hash`（秘密でないハッシュの印つき）の 3 つ。次は**入れない**: `Authorization`・`X-Client-Timestamp`・`X-Client-Nonce`・`X-Client-Signature`・`X-Unique-Request-Identifier`・`Content-Type`・`Accept`（情報が無いため）・その他全て。

**API ごとの許可（クライアントが実際に呼ぶ API。`grep` で `_api_client.request` の呼び出しを数えて一覧にした）**:

| API | 本文・クエリで出す項目（値も出す） | 出さない項目 | 備考 |
| --- | --- | --- | --- |
| `GET /auth/version` | クエリ `deploy_version`（整数） | 他のクエリ | マスターの版の手がかり |
| `POST /auth/sign_up` | `device_info.os`・`device_info.os_version`・`device_info.model`・`device_info.app_version` | **`device_id`** | `device_info` は環境情報と同じで秘密でない。署名ヘッダーは出さない |
| `POST /auth/sign_in` | 同上 | `device_id` | |
| `POST /auth/refresh_token` | （なし） | `refresh_token` | |
| `POST /auth/login` | （本文なし） | — | 冪等キーのヘッダーは出さない |
| `POST /agreement/pending` | （本文なし） | — | |
| `POST /agreement/consent` | `sys_agreement_id`（整数） | — | |
| `POST /login_bonus/list` | （本文なし） | — | |
| `POST /login_bonus/receive` | `mst_vip_login_bonus_id`（マスターの ID 文字列） | — | |
| `POST /gacha/draw` | `mst_gacha_id`・`draw_count`（1 か 10）・`selected_candidate_id`（マスターの ID 文字列。あるときだけ） | — | マスターの ID と回数。個人を特定しない |
| `POST /mailbox/list` | `category`・`priority`・`only_unread`・`only_locked` | — | 絞り込みの値（列挙・真偽） |
| `POST /mailbox/open` | `trx_mailbox_id`（整数） | — | 行の ID。個人を特定しない |
| `POST /mailbox/receive` | `trx_mailbox_id` | — | |
| `POST /mailbox/receive_all` | `category` | — | |
| `POST /mailbox/lock` | `trx_mailbox_id`・`is_locked` | — | |
| `POST /information/list` | （本文なし） | — | |
| `POST /notification/list` | `only_unread` | — | |
| `POST /notification/read` | `trx_notification_id` | — | |
| `POST /notification/read_all` | （本文なし） | — | |

- 追加の網羅の守り: 単体テストが **`core/data/http/`・`contexts/**/data/`・`master_data/data/` の `.gd`** を走査し、**`request(` の呼び出しのエンドポイント**を集めて、すべて `RequestAllowlist` に登録されていること（「本文なし」の登録を含む）を確かめる。**走査の形（実コードで確かめた取りこぼしの対策）**: ① `request(` の後ろの空白・改行を許す（`_api_client.request(` のあとに改行して引数が続く形が多い）② `. request(`（gdformat が `_api_client` の改行のあとで `. request(` に整形した例が `agreement_api_repository.gd` にある）のように、`.` の前後の空白・改行を許す ③ 引数が文字列リテラルでなく**定数**のもの（`ApiClient` の `REFRESH_PATH`・`VERSION_PATH_PREFIX`）は、`core/data/http/api_client.gd` の `const …_PATH` 系の定数の値を集めて照合する。新しい API を足した PR が、許可リストを選ばずに通ることを防ぐ（閉じた世界を保つ）。動的なエンドポイント（`"/auth/version?deploy_version=%d" % …`）は、クエリを除いたパスで照合する
- 投稿にはサーバーの**応答の本文は含めない**（要件 F6 の項目に無い。`AppError.message`・`error_code`・HTTP のステータス番号だけ）。リクエスト節に出すのは、メソッド・パス・HTTP ステータス・許可したヘッダー・許可した本文の項目

### 5-4. 投稿の形式（F16・Q3）

見出しは日本語、項目名は英語、固定の順序。本文は Slack の `text`（Block Kit は使わない）。見出しは `*見出し*`（太字。**この書式は公式で未確認**。S5 で確かめる）。項目は `項目名: 値`。スタックトレース・ボディはコードブロック。スレッドへの返信にはしない（親の投稿を 1 つ作るだけ）。

```
*概要*
source: app_error
kind: SERVER_ERROR
error_code: -1
message: サーバーでエラーが発生しました
*発生した画面と操作*
screen: res://contexts/mailbox/presentation/mailbox/mailbox.tscn
operation: POST /mailbox/receive
*環境情報*
app_version: 取得できず
build: qa 1a2b3c4 2026-12-11T09:00:00Z
godot: 4.7.2.stable
os: iOS 18.2
model: iPhone99,9
occurred_at_utc: 2026-12-11T09:12:34Z
*プレイヤー ID*
player_id: 12***23
*データ不整合の手がかり*        （あるときだけ。5-6）
*リクエスト*
http_status: 500
method: POST
endpoint: /mailbox/receive
header.X-Platform: Apple
body: ```{"trx_mailbox_id": 12}```
*スタックトレース*
```
（取れた形のまま）
```
```

- 値は全部、組み立ての前にマスク済み（5-2）。固定のキー名の一覧を `ReportBuilder` の定数にし、単体テストが**出力から各項目の値を取り出せる**ことを確かめる（F16）。見出しの順序と項目名は変えない（Bot が取り出す）
- `app_version`: `ProjectSettings` の `application/config/version` が空なら「取得できず」と書き、投稿は止めない（F15）。`build` は `QaBuildInfo` から（QA の複製ではコミット短縮形と生成時刻。開発の実行では「dev」と書く）。**仮置き（現状の実装は (a)。`config/version` は足していない。`report_environment.gd`・`project.godot`）。足すかは人が決める**（版の定数が `AuthApiRepository.APP_VERSION` に別にあり、2 つに持つと食い違う。H-5）。コミットの短縮形が版の代わりの手がかりになる。**この仮置きは F6 の「アプリの版」を常には満たさない**（版は「取得できず」になり、QA の複製ではコミット短縮形が代わりになるだけ。開発の実行では「dev」）。H-5 の選択肢: (a) 足さない（仮置き）、(b) `project.godot` に `config/version` を足す（版が 2 か所になる）、(c) **`AuthApiRepository.APP_VERSION` を読む**（`sign_up`・`sign_in` の `device_info.app_version` と同じ値になり食い違わない。ただし `qa/` が data 層の定数をクラス名で直接参照することになり、「`qa/` は `contexts/` のファイル・クラスを参照しない」方針（3-4）に反する。M1 の例外（オートロード名で呼び、戻りの文字列だけを使う。型名を書かない）とは違い、クラスの参照になる。公開の口を足す変更が要る）
- `model` は `OS.get_model_name()`（機種の型番。端末識別子ではない。F6）。空なら「取得できず」
- 発生時刻は `Time.get_datetime_string_from_system(true)`（UTC）に `Z` を付ける。端末の時計の値（ずれうる）。サーバー時刻のずれは扱わない

### 5-5. 切り詰め（F14・Q11）

- **上限は 4,000 文字**（人の決定〔2026-12-14〕は値の 4,000 だけ。根拠: 公式の推奨。超えると複数の投稿に分かれ、1 つの投稿にまとめる設計〔5-4〕が崩れる）。`ReportBuilder` は上限を `ReportLimits.MAX_TEXT_CHARS`（定数 1 つ。値は 4,000）で受け取る。公式（`/reference/methods/chat.postMessage`。webhook のページには数値が無いので、同じメッセージの `text` の上限として参照）は「`text` は 4,000 文字以内を推奨」「長い `text` は約 4,000 文字ずつの複数のメッセージに分かれることがある」「40,000 文字を超えると切り捨て（`message_truncated`）」と書く。テストは定数を参照して書く（値に依存しない）
- 切り詰める優先順（Q11）: ① リクエストのボディ（コードブロックの中身を縮め、末尾に `…（ボディを N 文字省略）`）→ ② スタックトレースの**深い側**（古い呼び出しの行から削り、末尾に `…（スタック M 行を省略）`）。**概要（kind・error_code・message）・画面と操作・環境情報・プレイヤー ID は切り詰めない**（F14）
- 切り詰める前にマスク済みなので、秘密が途中で割れない（D-3）。上限を数えるのは、Slack 用の無害化（M11）の**後**の文字列
- 切り詰めても上限を超える（固定の節だけで超える。`message` が極端に長い場合など）ときは、**さらに切り詰めず**、そのまま投稿を試みて、失敗したらダイアログに理由を出す（F14 が概要を切り詰めないと定めているため。仮置き。H-9）
- 数える単位は**文字数**（Godot の `String.length()`）。公式は「文字（characters）」と書き、バイトかどうかは明記していない。実機での扱いは確かめていない（14 節）

### 5-6. データ不整合の手がかり（F6・Q18 の (a)）

(a) の範囲なので、手がかりは**取れたものだけ**を書く: `Logger` 由来の `file:line`・メッセージ（M9 で絶対パスはマスク済み）。マスタの版（`deploy_key`・ハッシュ）・欠けたテーブルとキー・読めなかったアセットのパスは、**取れる口がクライアントに無い**（要件の「未確認」の項。S4 で確かめたが、画面側から取る公開の口は無い）ので、この機能では書かない。取れる口を足す変更は、欠落の検出の新設（Q19。別機能）と一緒に決める。節は「あるときだけ」出す（`Logger` 由来で ERROR 型のとき、ファイルが `master_data/` を含むなど、機械的に付けられるときだけ）。

## 6. 外部呼び出し: Slack webhook への送信（U-S4-6・F18）

### 6-1. `ApiClient` を通さない理由（D-5・Q20）

`ApiClient` は、`Authorization`・`X-Master-Hash`・署名・冪等キー・`Accept-Language` を付け、401 で refresh して `session_expired` を出し、`TransportPolicy` の debug の http 許可に従い、失敗を `last_error` に残す。Slack への投稿は**どれも要らず、付けると webhook の宛先に認証情報を送る事故になる**（ヘッダーの付け忘れ防止ではなく、混ざる経路そのものを無くす）。また refresh・`session_expired` の副作用が通知の失敗から起きうる。よって `WebhookSender` が自分の `HTTPRequest` で送る（`ReverbClient` が `/broadcasting/auth` を自前の `HTTPRequest` で送る前例と同じ位置づけ。`.claude/architecture.md` 11 節の「例外」に 1 行足す）。

### 6-2. 送る前の検査（F18）

| 項目 | 規則 |
| --- | --- |
| スキーム | **https のみ**。`TransportPolicy.check(url, false)`（debug の http 許可を**使わない**: 第 2 引数を常に `false`）に通し、通らなければ送らない。debug ビルドでも http・ws は通さない（開発・QA の例外を通さない） |
| ホスト | 完全一致の許可リスト `WebhookUrl.ALLOWED_HOSTS`。**仮置き: `hooks.slack.com` だけ**（Slack の incoming webhook の投稿用ホスト。公式の例の URL は `https://hooks.slack.com/services/…` で確認済み〔2026-12-14。`/messaging/sending-messages-using-incoming-webhooks`〕。GovSlack の `slack-gov.com` は対象外）。サブドメインのワイルドカードは使わない |
| 形 | ユーザー情報（`user@`）・ポート指定・フラグメントを持たない。パスは `/services/` で始まる（公式の例どおり。OAuth の応答の例にある `/services` の無い形は対象外）。環境変数由来の値も同じ検査を通す |
| 失敗時 | `PostOutcome.INVALID_CONFIG`（値を出さない）。検査に落ちる webhook は、ゲート（8-1）でも「未設定」と同じく**ボタンを出さない** |
| リダイレクト | **辿らない**: `HTTPRequest.max_redirects = 0`。3xx・リダイレクト上限の結果は `PostOutcome.REDIRECTED`。`max_redirects = 0` の挙動（結果コードか 3xx のステータスか）は**実機・実測で確かめる**（V-6）。どちらでも `REDIRECTED` に分類する |
| 自動再試行 | **なし**。1 回押して 1 回送る。失敗後は利用者が押したときだけ |
| タイムアウト | `HTTPRequest.timeout` = **10 秒**（仮置き。`ApiClient.DEFAULT_TIMEOUT` の 15 秒より短くしたのは、通知のために待たせないため。数値は Slack の仕様ではなくこの設計の仮置き）。超えたら `PostOutcome.TIMEOUT` |
| TLS | Godot の既定の検証のまま（`TLSOptions` は設定しない。release-transport-security の 2-3 と同じ。既定で検証が有効かの公式確認は同設計の未確認事項） |
| 送るもの | **公式どおりで確認済み（2026-12-14。V-7。`/messaging/sending-messages-using-incoming-webhooks`: HTTP POST・`Content-type: application/json`・JSON の本文。`text` だけでよく、無いと `no_text`）**: `Content-Type: application/json` と、本文 `{"text": "<組み立てた文字列>"}`（`JSON.stringify`）。**認証・署名などの追加のヘッダーを付けない**（webhook の URL が秘密のため）。本文の形・必須のヘッダーが公式と違うと分かれば 6-2・5-4 を直す |
| 同時 | 同時に 1 つ（`WebhookSender` は送信中なら新しい送信を拒否）。ダイアログも 1 つ |
| 非同期 | `await` で待つ（ダイアログを固めない）。`HTTPRequest` は 1 回ごとに作って破棄（`ApiClient._transmit` と同じ） |

### 6-3. 結果の分類（`PostOutcome`。純粋関数で単体テスト）

入力は `HTTPRequest` の `(result, status)`。公式（2026-12-14。`/messaging/sending-messages-using-incoming-webhooks`・`/apis/web-api/rate-limits`）は、成功を HTTP 200・本文 `ok`、失敗を 400・403・404 などと識別子（`invalid_payload`・`no_service`・`channel_not_found` など）、レート制限を 429 と `Retry-After` と書く。この設計は本文を読まず、**HTTP ステータスだけ**で分類する。

| 入力 | 結果 |
| --- | --- |
| `result == RESULT_SUCCESS` かつ 2xx | `OK` |
| `result == RESULT_TIMEOUT` | `TIMEOUT` |
| `RESULT_CANT_CONNECT`・`CANT_RESOLVE`・`CONNECTION_ERROR`・`TLS_HANDSHAKE_ERROR` など | `UNREACHABLE` |
| `RESULT_REDIRECT_LIMIT_REACHED`、または 3xx | `REDIRECTED` |
| 429 | `RATE_LIMITED`（公式どおり。incoming webhook は 1 秒に 1 件で、短いバーストは許容）。`Retry-After`（再試行までの秒数）は公式にあるが**読まない**: 自動再試行が無く、頻度制限（8-2。30 秒）で足りるため |
| その他の 4xx・5xx | `REJECTED`（番号を添える） |
| その他 | `UNREACHABLE` |

公式の成功は 200・本文 `ok` だが、成功の判定は 2xx だけにする（本文を見ない仮置き。本文が `ok` かを足すかは H-10。人の決定ではなく未回答）。

### 6-4. 失敗時の扱い

2-3 の表のとおり、ダイアログの状態ラベルに理由だけを出す。`push_error`・`AppError`・`EventBus` のどれも使わない（再帰しない。4-2）。ログは**成否と失敗の種別だけ**を `push_warning` で 1 行（WARNING 型は `ScriptErrorLogger` の対象外）。URL・応答の本文・マスク前の値は出さない（規約のログの節）。

## 7. webhook の差し込み・QA の複製・製品の複製・機械検査（U-S4-7・F19）

### 7-1. webhook の値の解決

`ReportWebhookSource.resolve(embedded, env_value, allow_env)`（純粋関数）: ① `EmbeddedReportWebhook.VALUE`（QA の複製で埋め込まれた値）が空でなければそれ ② `allow_env`（= `OS.is_debug_build()`。開発の実行だけ）が真なら環境変数 `NEXUS_QA_REPORT_WEBHOOK_URL` ③ なければ空。`ClientSecretSource`（埋め込み値 → 環境変数 → なし）に倣う。**release テンプレートの QA ビルドは環境変数を読まない**（モバイルでは使えないことがあり、読む意味が無い）。結果は 6-2 の検査に通ったものだけを「設定済み」とする。

### 7-2. QA の複製を作るツール（C-4・C-5）: `tools/prepare_qa_project.py`（新規）+ `make release-qa`・`make check-qa`

**製品の複製ツール `prepare_release_project.py` は webhook を一切読まない・知らない**（F19 の (3)）。QA の複製は別ツールで作る。

流れ（`prepare_qa_project.py`）:

1. 出力先は `build/release-qa`（`build/` 配下以外は拒否。`check_out_dir` を再利用）
2. **製品と同じ複製を、製品用の関数 `prepare()` をそのまま呼んで作る**（`prepare(root, out, embed_secret_env=<QA 用の鍵の環境変数名>, transport_env=<QA 用の接続先の環境変数名の辞書>)`。製品の変換・ガード・接続先の検査をそのまま使う。製品のツールの中身は変えない）。QA 用の環境変数名は製品の `NEXUS_RELEASE_*` と**別の名前**: 鍵 `NEXUS_QA_CLIENT_SECRET`、接続先 `NEXUS_QA_API_BASE_URL`・`NEXUS_QA_MASTER_BASE_URL`・`NEXUS_QA_REVERB_HOST`・`NEXUS_QA_REVERB_PORT`・`NEXUS_QA_REVERB_SCHEME`・`NEXUS_QA_REVERB_APP_KEY`（名前は仮置き）。理由: QA は https の検証用サーバーに繋ぐので、製品と同じ強制を適用する（開発の http で QA を作る事故を防ぐ）。**接続先を別にしたいときは H-3 で人が決める**
3. 複製に `qa/` を丸ごとコピーする
4. 複製の `project.godot` の `[autoload]` に `QaErrorReporter` の行を足す（製品用の変換が外した行を、**この段で**足す。**位置は相対で決める: `Toast` の行の直後**。QA の複製の `E2EDriver` は製品用の変換が `debug/` の autoload として外すので、`E2EDriver` を基準にしない。`Toast` の行が無ければ `[autoload]` の末尾。リポジトリの `project.godot` では `E2EDriver` の前に置く）
5. `embedded_report_webhook.gd` の `const VALUE := ""` の 1 行を、環境変数 `NEXUS_QA_EMBED_REPORT_WEBHOOK_URL` の値に置き換える（値の検査は `WebhookUrl` と同じ規則: https・許可ホスト。使えなければ**終了コード 11**で止まり、出力先を消す）。`qa_build_info.gd` の `KIND`・`COMMIT`・`BUILT_AT` を書く（コミットは `git rev-parse --short HEAD`。取れなければ `unknown`）。置換は行の固定の文字列で行い、`re.sub` を使わない（`prepare_release_project.py` の `embed_secret_text` と同じ理由）
6. QA 用のマーカーファイル `.qa-copy`（空）を複製のルートに置く（製品の書き出しツールが QA の複製を見分けるため。7-4）
7. 検査: 複製にスタブが 1 つの値を持つこと、`qa/` と autoload の行があること、`NEXUS_QA_` の文字列が値以外に無いこと。落ちたら複製を消す
8. 値（webhook・鍵・接続先）を標準出力・標準エラー・例外メッセージに出さない（名前だけ）

- **鍵なし・webhook なしの検査用の複製**（`make check-qa`。CI の `make check` に含める）: `prepare_qa_project.py --check-only --out build/qa-project` は、`prepare()` を鍵・接続先なしで呼び（`prepare_release_project.py` の検査用の複製と同じ）、手順 3・4 を行うが webhook は空のままにする。複製をヘッドレスで起動し、出力に `ERROR` が無いこと（`qa/` の autoload が読み込めること）を確かめる。**起動はヘッドレスなので `ReportGate` の `headless` 入力により `QaErrorReporter` は何もしない**（`Logger`・観測・購読を設定しない。8-1）。よって `make check-qa` が確かめるのは「複製に `qa/` が入り、autoload が `ERROR` なしで読み込める」ことだけで、ダイアログの動作は確かめない（動作は単体テストと動画 9-1・実機 9-2 で確かめる）。CI に webhook・鍵を渡さない
- QA の書き出し（release・debug のどちらのテンプレートか、署名、配布先）は、**この設計では決めない**（H-3・H-11）。`make export-android`・`make export-ios` は製品専用のまま（QA の複製を受け付けない。7-4）。QA 用の書き出しは、`export_presets.cfg`（複製に入る release 専用の 2 つ）を使い、`godot --headless --path build/release-qa --export-release "<preset>"` を人が実行する想定の仮置き
- 環境変数の名前の一覧（QA 用・仮置き）: ビルド時 `NEXUS_QA_EMBED_REPORT_WEBHOOK_URL`、`NEXUS_QA_CLIENT_SECRET`、`NEXUS_QA_API_BASE_URL` ほか 5 つ。実行時（開発の debug 実行だけ）`NEXUS_QA_REPORT_WEBHOOK_URL`。**ビルド時と実行時の名前を分けた**（要件 Q12）

### 7-3. 製品の複製ツールに足す分類（`tools/prepare_release_project.py`。内容は webhook と無関係）

| 変更 | 内容 |
| --- | --- |
| `EXCLUDE` に `qa` | 理由: 「QA 専用の通知の部品（Slack への投稿）。製品には入れない」。足さないと `qa` が未分類になり `make check-release` が落ちる |
| `EXCLUDED_AUTOLOAD_PREFIXES` に `res://qa/` | `QaErrorReporter` の autoload の行を、製品の複製の `project.godot` から外す（`E2EDriver` と同じ仕組み） |
| `FORBIDDEN_REFS` に `res://qa/` | 製品のコードが `qa/` を参照していたら `find_bad_refs` が検出する（二重の防御。静的な参照は T1 でも落ちる） |

製品のツールは**どの webhook の環境変数も読まない**。QA 用の環境変数の名前は製品のツールのソースに含めない（検査の走査用の文字列 `NEXUS_QA_` は 7-4 の検査関数に置き、複製には入らない `tools/` にある）。

### 7-4. 製品の複製の機械検査（F19。新規）

`prepare_release_project.py` に関数 **`verify_no_qa(project_dir)`**（`--verify-no-qa <複製>`。他の動作の引数と併用しない。終了コード **10**（仮置き。既存の 0〜9 の次）。理由コードだけを出し、値は出さない）を足す。見るもの（落ちたら 10）:

| 理由コード | 検査 |
| --- | --- |
| `qa.dir` | 複製のルートに `qa/` がある |
| `qa.marker` | 複製のルートに `.qa-copy` がある |
| `qa.autoload` | `project.godot` の `[autoload]` に `QaErrorReporter` または `res://qa/` を指す行がある |
| `qa.ref` | `.gd`・`.tscn`・`.tres`・`project.godot`・`export_presets.cfg` に `res://qa/` がある |
| `qa.symbol` | 複製の**テキストファイルすべて**（`.godot/` を除く）に、次の文字列がある: `hooks.slack.com`・`QaErrorReporter`・`EmbeddedReportWebhook`・`ReportWebhookSource`・`NEXUS_QA_`（Slack のホスト名・QA の部品のクラス名・環境変数名の接頭辞）。これで webhook の値・環境変数名・通知の部品（クラス）・Slack の投稿用ホスト名（F19 の (1)）を走査する |

- **`make verify-product` に足す**（鍵・接続先の検査の隣。落ちたら書き出さない・製品を残さない）。**`make check-release` にも足す**（鍵なしの検査用の複製に対して。CI で常時走る）
- `prepare_release_project.prepare()` の製品用の経路でも、複製の完成の直後に `verify_no_qa` を呼び、落ちたら複製を消す（`--verify-transport` を `prepare()` が呼ぶのと同じ位置。製品の複製が `make verify-product` を通らずに残らないため）
- (3)「ビルド時に webhook の環境変数があっても読まない・埋め込まない」の確認: 単体テスト（`tools/tests/test_prepare_release_project.py`）が、環境に `NEXUS_QA_EMBED_REPORT_WEBHOOK_URL` と `NEXUS_QA_REPORT_WEBHOOK_URL`（実在しないダミー値）を入れて製品の複製を作り、複製の全ファイルにダミー値が無いこと、`verify_no_qa` が通ること、を確かめる。**検査が落ちるケース**も確かめる（複製に `qa/` を足す・autoload の行を足す・`hooks.slack.com` を含む行を足す・`.qa-copy` を置く、のそれぞれで 10 になる。R-1 の検証）
- **`tools/export_product.py` の `export` が QA の複製・汚れた複製を受け付けない**（最後の砦。Q13）: `export` の冒頭で `verify_no_qa`（と `.qa-copy` の不在）を実行し、不合格なら Godot を呼ばず**終了コード 10**で止まる。`verify-presets` も同様に足す。`make export-android`・`export-ios` は `verify-product` を先に通すので、QA の複製（`build/release-qa`）は `RELEASE_PRODUCT_DIR` ではなく、取り違えても通らない。`tools/tests/test_export_product.py` に追加

### 7-5. 流出への備え（C-7。設計が妨げないこと）

QA の複製の webhook は pck に平文で入る（鍵と同じ性質。[client-secret-protection](../client-secret-protection/client_design.md) 4 節）。設計でできるのは、① webhook を**1 か所**（`embedded_report_webhook.gd`）にしか置かない、② 値をログ・ダイアログ・投稿・エラー文に出さない（M1・8-4 の単体テストで確かめる）、③ 差し替えは「環境変数を変えて QA の複製を作り直す」だけで済む、まで。専用チャンネル・投稿だけの権限・社内配布・監視の運用は人が決める（H-4）。

## 8. 有効化の判別・頻度制限・e2e と録画

### 8-1. 有効化の判別（F1・Q13。1 か所）

`ReportGate.evaluate(inputs) -> ReportGate.Result`（純粋関数。`QaErrorReporter` がこれ**だけ**を見る）。

| 入力 | 取り方 |
| --- | --- |
| `build_kind` | `QaBuildInfo.KIND`（QA の複製では `"qa"`、git の版・開発の実行では空） |
| `is_debug_build` | `OS.is_debug_build()` |
| `webhook_valid` | `ReportWebhookSource.resolve(...)` の結果が `WebhookUrl` の検査を通ったか |
| `e2e_args` | `OS.get_cmdline_args()` と `get_cmdline_user_args()` に `--e2e` で始まる引数があるか（`E2EDriver` と同じ見方） |
| `headless` | `DisplayServer.get_name() == "headless"`（GdUnit の `make test`・`make check-qa`・`make check-release` の起動。人が見る画面が無い） |
| `record_state` | `--qa-report-record=<状態>`（8-3）の値。無ければ空 |

式（`visible_ok`・`suppressed` は中間の値）:

| 出力 | 式 |
| --- | --- |
| `visible_ok` | `build_kind == "qa"` **または** `is_debug_build` |
| `suppressed` | （`e2e_args` **または** `headless`）**かつ** `record_state` が空 |
| `dialog_enabled`（ダイアログを出す） | `visible_ok` **かつ** `not suppressed` |
| `sender_kind`（送信部品の種類） | `dialog_enabled` が偽なら `NONE`。`record_state` が空でないなら **`FAKE`**（`webhook_valid` を**要求しない**。偽の送信にだけつなぐ。実際の通信はしない）。それ以外は、`webhook_valid` **かつ** `not e2e_args` **かつ** `not headless` のとき **`REAL`**、そうでなければ `NONE` |
| `button_enabled`（「Slack に通知」を出す） | `sender_kind != NONE` |

- 「(1) 開発・QA の複製であること」は `build_kind == "qa"` を**QA の複製の一次**、`is_debug_build` を**開発の実行**として OR にする（開発の実行では `QaBuildInfo.KIND` が空）。製品の複製にはこのコードが無い（一次の防御）ので、実行時の判別が働くのは「QA の複製・開発の実行」のときだけ
- 判別の途中で何か失敗した（値が取れない・例外相当の null）ときは、**無効側（`dialog_enabled = false`・`sender_kind = NONE`・`button_enabled = false`）に倒す**。
- **ダイアログと webhook**: **人の決定（2026-12-11。H-1）は「webhook なしでもダイアログは出す」まで**。**webhook なしのときのボタンの扱いは設計の仮置き**（H-18）で、この設計は「ボタンを出さない」を仮置きにし、`button_enabled` は偽（元の F11 のもう一方の選択肢「無効にして理由を示す」でもよい）。**要件 F1 の文言（ダイアログとボタンの両方が通知先設定済みのときだけ有効）とは異なる決定**で、要件の F1・F11 の修正が要る（15 節の F1 行に修正案）。出力を `dialog_enabled` と `button_enabled`（`sender_kind`）に分けたのはこのため
  - **副作用**: webhook を持たない**通常の debug 実行（開発者の手元）**でも、想定外のエラーでダイアログが出うる。GdUnit・`make check-qa` などのヘッドレス実行は、**設計のまま `headless` の入力で無効側に倒す**（上の式。これで「テストでは `QaErrorReporter` が何もしない」を式で固定する）。GdUnit が `QaErrorReporter` を直接作る場合の抑止は、テストが `ReportGate` の入力を渡して確かめる
  - 不採用の案: F1 を厳密に読み、`dialog_enabled` に `webhook_valid` を足す（ゲート式の 1 行の差）。
- 単体テスト: 全入力の組合せの表（`build_kind` 2 値 × `is_debug_build` 2 値 × `webhook_valid` 2 値 × `e2e_args` 2 値 × `headless` 2 値 × `record_state` 2 値 = **64 通り**）で、上の式から導いた `dialog_enabled`・`sender_kind`・`button_enabled` と一致すること。確かめる点: ① **無効側に倒れること**（null・不正な入力）、② `build_kind` が `qa` でも debug でもなければ（製品相当）常に `NONE`・ダイアログなし、③ **`dialog_enabled` は `webhook_valid` と無関係**に決まる（人の決定 H-1。2026-12-11）、④ `webhook_valid` が偽なら `REAL` にならない、⑤ `e2e_args`・`headless` では `record_state` が空なら何も出ない、⑥ `record_state` があるとき `webhook_valid` が偽でも `FAKE` になり `REAL` にならない。F1 の「片方だけ満たしても無効」は、`REAL` の条件（`visible_ok` と `webhook_valid` の両方）で確かめる
- `QaErrorReporter._ready` は、`dialog_enabled` が偽なら**何もしない**（`Logger` を登録せず、`ApiClient` の観測も設定せず、`EventBus` を購読しない）。製品と同じ挙動を保つ

### 8-2. 頻度制限（F12・C-6・Q7）

- **30 秒**（仮置き）。`ReportThrottle` が、**投稿の試行が終わった時点**（成功・失敗とも）から 30 秒、「Slack に通知」を無効にする。ダイアログをまたいで効く（グローバル）。1 起動あたりの上限は設けない
- 時刻は `Time.get_ticks_msec()`（単調。端末の時計の変更に影響されない）を注入する `Callable` で取る。カウントダウン表示は**回数で数える**（`ErrorView` と同じ作り。ダイアログが閉じたら止める。タイマーの後始末は規則 5 のとおり、ダイアログが閉じるときに接続を切る）
- 制限中の表示は 2-3 の表のとおり（「あと N 秒で通知できます」）。単体テスト: 注入した時刻で、直後は無効・29 秒で無効・30 秒で有効

### 8-3. e2e・録画（F20・Q14）

- **e2e の既定**: `--e2e` 系の引数があるとき、ダイアログも「Slack に通知」も**出さない**（`ReportGate`）。理由: モーダルが画面を覆うと e2e の操作が止まる（`StallDetector`）。実際の Slack へは**送らない**（`WebhookSender` を作らない）
- **録画でダイアログを見せたいとき**（Q14）: `--qa-report-record=<状態>` を足す。この引数があるときだけ、e2e・ヘッドレスの中でもダイアログを出し、**`sender_kind = FAKE`（8-1。`webhook_valid` を要求しない）で、ボタンは偽の送信（`transport` を差し替えた `WebhookSender`。`HTTPRequest` を作らない）にだけつなぐ**。状態: `ok`（成功）・`rejected`（拒否）・`timeout`・`rate_limited`・`unreachable`。実際の通信は起きない。引数の解釈は `debug/` ではなく `qa/` の `QaErrorReporter` が行う（`E2EDriver` に足さない）
- **想定外のエラーを起こす方法**（録画・手元の確認用）: 既存の偽の失敗の仕組み（`--e2e-fail-login` など。`debug/e2e_fake_failure.gd`）の種別に `500`（SERVER_ERROR）と `parse`（PARSE）を**足す**（debug/ の変更。製品の複製に入らない）。これで実際の `ErrorView` を通る A 系統を録画できる。B 系統（実行時エラー・`push_error`）は、`--qa-report-trigger=script|push`（コンマ区切りで複数を順に起こせる。`--qa-report-trigger-count=<回>` で同じものを 1 秒おきに繰り返す。`QaErrorReporter` が、起動後に既知の失敗を 1 回起こす。debug ビルドと QA の複製だけで有効。意図して `push_error` を出すので、出力に `ERROR` が出る）で再現する
- 「偽の送信で成功・失敗の表示を撮る」ことは、**F20 の「録画では押せない（または出さない）」の例外**にあたるので人が確認する（H-12）。**実際の Slack へ送らない**ことは、(a) 録画の引数があるときは `WebhookSender` を作らない、(b) 単体テストで「e2e のとき `HTTPRequest` が作られない」を確かめる、で守る

### 8-4. 通信なしで確かめること

投稿の通信は `transport`（`Callable(url, headers, body, timeout) -> Dictionary{result, status}`）を注入して差し替える（`ApiClient._transmit` の前例）。テストは偽の `transport` で、成功・各失敗・タイムアウト・リダイレクトを返し、**送られた URL・ヘッダー・本文を記録**して、(a) ヘッダーが `Content-Type` だけ、(b) 本文に webhook の URL が無い、(c) 自動で 2 回目を送らない、ことを確かめる。

## 9. 確認手順（S5 で動画に撮る操作と期待結果。実機・QA の確認）

サーバーの前提状態は無い（サーバーの変更なし）。**e2e・録画では実際の Slack へ投稿しない（F20）。本物の webhook を使う確認は、人が実機・QA で行う**（`docs/DEVICE_CHECKS.md` に項目を足す。結果にチャンネル名・URL を書かない）。

### 9-1. 動画に撮る（e2e。実 Slack へは送らない。録画のデータ準備は `docs/DEVICE_CHECKS.md` と Nexus の `docs/workflow/recording.md` に従う）

動画 1 本 1 ケース。画面の値・文言を 1 つずつ目視する（`review-checklists.md` の S5 の観点）。

| # | ケース | 操作 | 期待結果 |
| --- | --- | --- | --- |
| R1 | 想定外のエラーでダイアログが出る | `--e2e-fail-login=500 --qa-report-record=ok` でタイトルを起動（webhook は無くてよい。`FAKE`） | ① タイトル画面のエラー文と「再試行」が出る ② その上に全面のダイアログ（見出し・概要・本文〔概要・画面と操作・環境情報・リクエスト・スタックトレース〕・3 ボタン）が重なる ③ 背面の「再試行」が押せない ④ 本文に webhook・トークンらしい値が無い ⑤ **リクエスト節は、偽の失敗なので `http_status`・`method`・`endpoint`（`/auth/login`）だけで、`header.*`・`body` は出ない**（4-3 の取りこぼし経路 1。偽の失敗はヘッダー・本文を作らない）。ヘッダー・本文が許可リストどおりに出ることは、本物の失敗（V-1）と単体テストで確かめる |
| R2 | 通知（成功。偽の送信） | R1 の続きで「Slack に通知」を押す（`FAKE`。実際の通信は起きない） | 「通知しています…」→「通知しました」。「閉じる」は投稿中だけ無効。成功後は「Slack に通知」が無効。ダイアログは閉じない |
| R3 | 閉じる | 「閉じる」を押す | ダイアログが消え、タイトルの `ErrorView` の文と「再試行」が残る。「再試行」を押すと既存どおりやり直す（自動再試行なし） |
| R4 | 失敗の表示（偽の送信） | `--qa-report-record=rejected`・`timeout`・`rate_limited`・`unreachable` のそれぞれ（1 本に 4 回押す形でも可） | それぞれ 2-3 の理由の文。もう一度押せる（頻度制限が過ぎたあと） |
| R5 | 頻度制限 | R2 のあと（30 秒以内）、**指紋の違う別のエラー**でダイアログを開き直す（`--qa-report-trigger=script,push` のように、種別の違う 2 つを順に起こす。同じ指紋は取り出しから 10 秒抑制されるので、同じエラーを繰り返さない） | 「Slack に通知」が無効で「あと N 秒で通知できます」が毎秒減る。0 で有効 |
| R6 | 想定外でないエラーでは出ない | `--e2e-fail-login=503`（メンテナンス）・`409`・`429` | ダイアログは出ず、現状の `ErrorView` の表示のまま |
| R7 | e2e の既定では出ない | `--qa-report-record` なしで `--e2e-fail-login=500` | ダイアログは出ない（既存の e2e の挙動を変えない） |
| R8 | 通知先未設定 | 偽の送信を使わず（`--qa-report-record` なし・webhook なし・e2e でない・ヘッドレスでない）、debug ビルドで想定外のエラーを起こす | ダイアログは出るが「Slack に通知」は出ない。「通知先が設定されていません」。「コピー」「閉じる」は出る |
| R9 | 実行時エラー（B 系統） | `--qa-report-trigger=script --qa-report-record=ok` で起動 | ダイアログに `source: script_error` とバックトレースが出る |
| R10 | 開いている間は重ねない | `--qa-report-trigger=script --qa-report-trigger-count=3`（同じエラーを 1 秒おきに 3 回。録画の指定つき）でダイアログを開き、開いたまま待つ。続けて閉じたあと、指紋の違うエラー（`--qa-report-trigger=script,push`）を起こす | 表示中の 2 件目・3 件目は出ない。閉じた直後（10 秒以内）の同じ指紋も出ない。**指紋の違う新しいエラーは閉じたあとに出る** |

### 9-2. 人が実機・QA で行う確認（`DEVICE_CHECKS.md` に追加する項目。結果は人が書く）

| ID（仮） | 確認すること | 手順 | 期待結果 |
| --- | --- | --- | --- |
| V-1 | 本物の webhook で投稿できる（QA の複製） | 専用のテスト用チャンネルの webhook を `NEXUS_QA_EMBED_REPORT_WEBHOOK_URL` に入れて `make release-qa` で QA の複製を作り、書き出して実機に入れる。想定外のエラー（検証用の起こし方は人が決める）を起こし「Slack に通知」を押す | チャンネルに 1 投稿が残る。見出し・項目名が 5-4 のとおり。マスク済み（プレイヤー ID が伏せ字・トークン・メール・端末のパスが無い）。リクエストのヘッダー・ボディは許可した項目だけ |
| V-2 | 製品の複製で出ない | `make release-product` の複製（`NEXUS_QA_*` を環境に入れたまま）を書き出して実機で想定外のエラーを起こす | ダイアログもボタンも出ない。現状の `ErrorView` の表示だけ |
| V-3 | 通知先の URL が画面・投稿に出ない | V-1 の投稿とダイアログを見る | webhook の値・ホスト以外の URL の一部が無い |
| V-4 | 失敗の表示 | 機内モードで「Slack に通知」→ 戻して押し直す | 「通信できませんでした」→ 30 秒後に押し直せる。自動では再送されない |
| V-5 | 実機のダイアログの見た目 | 縦長・ノッチ付き端末 | 安全領域に重ならない・ボタンが押せる・スクロールとコピーが動く（C3・C9） |
| V-6 | リダイレクトを辿らない | 偽の（人が用意する）3xx を返すホストは許可リストにより使えないので、**単体テストで確かめる**。実機では確認しない（`max_redirects = 0` の結果の形は、Godot の実測を S5 の単体テストか手元のヘッドレスで確かめる） | — |
| V-7 | Slack の仕様の確認 | 公式ドキュメントで、メッセージの上限・数え方・レート制限（429 の応答）・書式のエスケープ・成功の応答に加えて、**webhook に送る本文の形（`text` だけでよいか）と、必須・不要のヘッダー（`Content-Type`）**を確かめる。**2026-12-14 に確認済み**（5-2 M11・5-5・6-2・6-3・14 節。出典は docs.slack.dev の `/messaging/sending-messages-using-incoming-webhooks`・`/reference/methods/chat.postMessage`・`/apis/web-api/rate-limits`・`/messaging/formatting-message-text`）。実機での送信の確認は V-6 など別の項目 | 5-5・6-3 の定数と分類が合う。合わなければ設計を直す |
| V-8 | Android の戻る操作 | ダイアログを開いて端末の戻る | 仮置き（案 A）: 投稿中以外はダイアログが戻る操作で閉じる。**背面の画面も同じ操作で「戻る」を実行するか**を記録する（実行するなら案 B か別の対策を H-14 で再検討。C2 と同じ手順に追加） |
| V-9 | release テンプレートの QA ビルドで想定外を捕まえられる | release テンプレートで書き出した QA の複製で、`push_error`・実行時エラー・`AppError` を起こす | ダイアログが出る。スタックトレースが空でも「取得できず」で投稿できる。**`push_error` の量が多すぎないか数える**（多ければ ERROR 型を外す） |
| V-10 | **ダイアログが最上段に出る** | 想定外のエラーを起こしたとき、画面にメール詳細・お知らせ本文・規約閲覧・スタミナのポップアップなどの重ねる部品が開いている状態（メールの詳細を開いたまま、お知らせ本文を開いたままなど。起こし方は開発の実行の `--qa-report-trigger`〔8-3〕か本物の失敗）で、ダイアログを出す。続けて、ダイアログの表示中にトーストを受信させる（C8 の手順） | ダイアログが、画面・`OverlayHost` の部品（暗幕を含む）・全画面の部品のすべてより**上**に出て、背面のどこもタップに反応しない。トーストは設計どおりダイアログの**上**に出る（H-17 の回答で変わる） |

## 10. テスト方針（GdUnit4・Python。`make check-quiet` を通す。通信なし）

| 対象 | テスト（`tests/unit/qa/error_report/`。Python は `tools/tests/`） |
| --- | --- |
| `UnexpectedErrorPolicy` | 全 `AppError.Kind`（13 種）と全 `ReportSource` の表（5-1）。新しい `Kind` が足されたら落ちる網羅 |
| `ReportGate` | **6 入力・64 通り**の全組合せ（8-1）。無効側に倒れること・片方だけで無効なこと・e2e |
| `ReportWebhookSource`・`WebhookUrl` | 埋め込み値優先・環境変数は debug だけ・https 以外・許可外ホスト・ユーザー情報・ポート・空 |
| `ReportMasker` | 規則 M1〜M11 ごとの入出力。全フィールドにダミーの秘密を入れて出力に残らない網羅（反射でフィールド一覧を回す）。短いプレイヤー ID は全て伏せる。**M10 の誤検出の回帰**: `res://` のパス（長い区間・数字入り）・スタックの行・endpoint（`POST /mailbox/receive`）・ファイル名が M10 を通っても変わらないこと。数字と英字が混ざる 32 文字以上の連なり（前後が空白）は `[secret]` になること。M11 のあとでも `[jwt]` などの置換文字列が `&lt;` に変わらないこと |
| `RequestAllowlist` | API ごとの出力（5-3 の表を丸ごと期待値にする）。未登録 API は「未登録」だけ。**エンドポイント網羅**（コードの呼び出しを走査して全て登録済み）。許可していないヘッダー・本文の項目の**名前も値も**出力に無い |
| `ReportBuilder` | 見出し・項目名・順序（F16）。値を取り出せる。切り詰め（ボディ → スタックの深い側の順。概要・環境は切り詰めない。マーカーあり）。マスクが切り詰めの前（秘密が割れない。秘密を上限の境目に置く入力） |
| `ReportThrottle` | 注入した時刻での無効・有効・残り秒数 |
| `PostOutcome` | `(result, status)` の全分岐（6-3） |
| `WebhookSender`（偽の `transport`） | ヘッダーが `Content-Type` だけ・本文に URL なし・自動再試行なし・同時 1 つ・タイムアウトの値・`max_redirects = 0`（設定されること）。e2e では `HTTPRequest` が作られない |
| `ScriptErrorLogger` | `_log_error` を直接呼び（偽の引数）、キューに積まれること・上限・ERROR / SCRIPT だけが採られること。**`file` が `res://qa/` で始まるものは積まれないこと**。呼んだ中で `push_*` を使わない |
| `QaErrorReporter`（結び） | `EventBus.app_error_shown` を発火し、対象外の `Kind`・遷移中・ダイアログ表示中・同じ指紋（A 系統の定義は 4-2 ⑤）・同じ `AppError` の参照が続けて来たときに何も起きないこと。投稿の失敗が `EventBus` を発火しない（**再帰しない**）こと |
| `ReportDialog` | 2-3 の各状態のボタンの有効・無効と文言（シーンを開いて確かめる）。ラベルの幅が 0 に潰れていない（`size.x > 0`。review-checklists の S5 の観点） |
| 規約の grep | `qa/` に `push_error` が無い・`Popup`・`AcceptDialog`・`z_index` が無い・webhook の値が無い |
| `ErrorView`・`ApiClient`（既存テストへの追加） | `show_error` が `app_error_shown` を出す（**429 の動作中・終了済みの再表示では出さず、SERVER_ERROR などの再表示では出す**。実際の `_is_same_error_shown` の挙動に合わせる）。`failure_observer` は未設定で何も起きず、設定すれば失敗のときだけ呼ばれる。`request_serial` が `AppError` に写る。**既存の挙動が変わらない**（既存テストが通る） |
| Python（`tools/tests/`） | `test_check_dependencies.py`: `qa` の参照元・参照先（T1）。`test_prepare_release_project.py`: `qa` の分類・autoload の除外・`verify_no_qa` の合格と各理由コードの不合格（7-4）・製品の複製が QA 用の環境変数を読まない。`test_prepare_qa_project.py`（新規）: 流れ（7-2）・値の検査・終了コード 11・出力に値を出さない・`.qa-copy`。`test_export_product.py`: QA の複製・汚れた複製を受け付けない |
| 複製の起動検査 | `make check-release`（`verify_no_qa` を含む）と `make check-qa`（QA の検査用の複製が `ERROR` なしで起動） |

## 11. 実装の段取り（S5 の PR の分け方。仮置き）

前の PR がマージされてから次へ。各 PR で `make check-quiet`（md だけの PR を除く）。

1. **PR 1: 純粋な部品と単体テスト**（`qa/error_report/` の `RefCounted` の部品: 判定・マスク・許可リスト・組み立て・切り詰め・ゲート・頻度制限・URL の検査・結果の分類。`check_dependencies.py` に `qa` を足す。製品の複製ツールの `EXCLUDE`・`EXCLUDED_AUTOLOAD_PREFIXES`・`FORBIDDEN_REFS`・`verify_no_qa`・`export_product.py` の拒否・`make check-release` と `verify-product` への追加）。**製品に残るのは分類と検査だけ**で、動作は変わらない
2. **PR 2: 製品コードの 3 つのフック**（`EventBus.app_error_shown`・`ErrorView` の出し手・`ApiClient.failure_observer`・`request_serial`）と既存テストの追加。**この PR だけが製品の挙動に触れる**（挙動は変わらない）。レビューで「受け手が無いと何も起きない」を確かめる
3. **PR 3: ダイアログ・送信・結び・autoload・e2e の引数・QA の複製ツール**（`ReportDialog`・`WebhookSender`・`ScriptErrorLogger`・`QaErrorReporter`・`prepare_qa_project.py`・`make release-qa`・`check-qa`・動画）
4. **docs**（各 PR に含める）: `CLAUDE.md` のコマンド表と製品ビルドの節・`.claude/architecture.md`（`EventBus` のシグナルの数・オートロード・`qa/` の置き場・11 節の例外）・`.claude/coding-standards.md`（`push_error` の例に QA の通知を足さない）・`docs/DEVICE_CHECKS.md`（V-1〜V-9）・`tools/prepare_release_project.py` の冒頭の説明・`app/app_context.gd` のコメント

**S5 着手の前提**: ① H-1（F1 と Q6）は**回答済み**（2026-12-11。Q6 を採る。ゲートの式はこの設計のまま）。**要件の F1・F11 の修正は Nexus 側の PR で行う**（15 節の F1 行）② Slack の公式確認（V-7）で、5-5 の上限と 6-3 の分類を確定する。**満たした（2026-12-14。上限は人の決定で 4,000 文字）**。

## 12. 仮置き一覧（人が回答しなければ既定案のまま S5 に進む）

| # | 仮置き | 出どころ |
| --- | --- | --- |
| P-1 | C-1: 検出済みの経路だけ（`AppError` と `push_error`・実行時エラー）。欠落の新設検出は含めない | 台帳 C-1 |
| P-2 | C-2: 欠落の検出の新設は別機能 | 台帳 C-2 |
| P-3 | C-3: `Logger` の ERROR・SCRIPT 型を対象、WARNING は対象外 | 台帳 C-3・0 節の実測 |
| P-4 | C-4: webhook はビルド時に環境変数から QA の複製のスタブへ。製品の複製ツールは読まない | 台帳 C-4 |
| P-5 | C-5: QA 用に別ツール・別ターゲット。実行時の判別は二次 | 台帳 C-5 |
| P-6 | C-6: 頻度制限 30 秒（試行が終わった時点から） | 台帳 C-6 |
| P-7 | C-7: 流出への運用は人が決める | 台帳 C-7 |
| P-8 | C-8: 許可リストは 5-3 の表（人が確認） | 台帳 C-8 |
| P-9 | ダイアログは `qa/` のオートロードの `CanvasLayer`（90）の `OverlayHost`・`FULLSCREEN`・戻る操作で閉じる（投稿中は無視。案 A。H-14）・投稿中は閉じない | 2-2。台帳の S1 の仮置き「投稿中は閉じない」を引き継ぐ |
| P-10 | 置き場所は新しいトップレベル `qa/`（`debug/` 配下ではない） | 3-1 |
| P-11 | 製品に足すのは `EventBus.app_error_shown`・`ApiClient.failure_observer`・`request_serial` のみ | 3-3 |
| P-13 | キューから取り出してから 10 秒は同じ指紋を出さない・キューの上限 20・1 フレーム 5 件・観測 8 件 | 4-2・4-4。この設計の数値（Slack の仕様ではない） |
| P-14 | タイムアウト 10 秒・プレイヤー ID は 10 文字未満を全て伏せる・先頭と末尾 2 文字 | 6-2・5-2 |
| P-15 | 許可ホストは `hooks.slack.com` のみ・パスは `/services/` 始まり | 6-2。公式の例どおりで確認済み（2026-12-14。OAuth 形は対象外） |
| P-16 | `config/version` は足さない（版は「取得できず」とコミット短縮形） | 5-4 |
| P-17 | 本文の表示 = 投稿する内容そのもの（マスク後）。コピーもマスク後 | 2-3 |
| P-18 | 録画の引数 `--qa-report-record=<状態>`・`--qa-report-trigger`・偽の失敗種別（`500`・`parse`）の追加 | 8-3 |
| P-19 | 環境変数の名前（`NEXUS_QA_*`）・終了コード 10・11 | 7-2・7-4 |
| P-20 | 成功の判定は 2xx のみ（応答の本文は読まない） | 6-3 |
| P-21 | QA の接続先・鍵は製品と同じ強制（https / wss）で、名前だけ別にした | 7-2 |
| P-22 | 遷移中の限界は受け入れる（案 (i)）。`leaving` フラグは足さない | 2-2 |

## 13. 人に確認してほしい点

S4 での追加の人の決定（1〜5 は 2026-12-11、6 は 2026-12-14。仮置きではなく人の回答）:
1. データ不整合の検出の穴の具体的な記述（0 節の「データ不整合の検出」の行・5-6）は、公開リポジトリに残してよい。
2. H-1: **ダイアログは webhook なしでも出す**（人の決定はここまで）。要件 F1・F11 の修正は Nexus 側の PR で行う。webhook なしのときのボタンの扱い（出さない／無効にして理由を示す）は設計の仮置き（H-18）。
3. **本番（製品）のエラーダイアログ（メッセージ・コード・閉じるボタン）は、この機能の範囲に入れない。** 要件どおり、製品は現状の画面内のエラー表示のまま。本番のダイアログは別の機能として後で検討する。
4. **H-15 は案 (a)**: `mailbox_text.show_error` の専用文の枝からも `ErrorView.announce` を呼ぶ。
5. **H-16 は「書かない」**: データ不整合の手がかりは、取れた `file:line`・メッセージだけを投稿する。マスタの版・欠けたテーブルとキー・アセットのパスは書かない。
6. **`ReportLimits.MAX_TEXT_CHARS` = 4,000 文字**（2026-12-14。文字数。Godot の `String.length()` で数える）。人が決めたのは値だけ。根拠は公式の推奨で、超えると複数の投稿に分かれ、5-4 の 1 投稿にまとめる設計が崩れる（5-5）。

以下の表は、上の決定のほかの未決の点と、決定済みの記録（H-1・H-15・H-16）。H-14・H-17・H-18 は未回答（仮置き）。

| # | 内容 | 既定（仮置き） |
| --- | --- | --- |
| H-1 | **人の決定（2026-12-11）: ダイアログは webhook なしでも出す**（Q6 の既定案）。要件 F1 の文言とは異なる決定なので、要件側の修正が要る（15 節）。webhook なしのときのボタンの扱いは人の決定ではなく設計の仮置き（H-18）。副作用と、ヘッドレス・GdUnit を無効側に倒す設計は 8-1 | 決定済み（ボタンの扱いを除く） |
| H-2 | `Logger` で捕まえる範囲（ERROR 型の `push_error` まで含めるか。SCRIPT 型だけにするか） | ERROR と SCRIPT。多すぎたら SCRIPT だけ（実機で数えて決める。V-9） |
| H-3 | QA の複製の作り方（接続先・鍵の環境変数を製品と別名にしたこと。QA の書き出し・配布・署名の手順は本設計の範囲外でよいか） | 別名・書き出しは人が手で。QA の書き出しのツールは別機能 |
| H-4 | 流出への運用（専用チャンネル・投稿だけの権限・差し替え・監視） | 人が決める（C-7） |
| H-5 | アプリの版の取り方（F6・F15）: (a) `config/version` を足さない、(b) `project.godot` に足す、(c) `AuthApiRepository.APP_VERSION` を読む（公開の口が要る。5-4）。仮置きは (a) で、**F6 の版を常には満たさない**ことを承知のうえで決める | (a) 足さない |
| H-6 | **許可リスト（5-3）とマスクの規則（5-2）の中身**（AP1 の確認の対象） | 表のとおり |
| H-7 | 置き場所を `qa/` にするか `debug/error_report/` にするか | `qa/` |
| H-8 | 製品に `EventBus` のシグナルを 1 つ足すことの可否（製品に残る痕跡） | 足す（名前は中立） |
| H-9 | 概要だけで上限を超えたときの扱い（切り詰めず失敗を出す） | 切り詰めない |
| H-10 | 投稿の成功を 2xx だけで判定してよいか（公式の成功は 200・本文 `ok`。本文を見るかは未決。未回答） | 2xx のみ |
| H-11 | QA の書き出しに `make export-*` を使えない（製品専用）ことの確認 | 使えない |
| H-12 | 録画で偽の送信の成功・失敗の表示を撮ること（F20 の例外） | 撮る（実送信はしない） |
| H-13 | 台帳の確認事項 C-1〜C-7（上の P-1〜P-7）の回答 | 既定案のまま |
| H-14 | 画面に重ねる部品の規則（`coding-standards.md`）からの逸脱: ① 規則 1「画面と同じ `.tscn` の子」→ オートロードの `CanvasLayer` に置く（2-2。製品の画面に部品を混ぜないため。**逸脱**）② 規則 3「presenter 側でも背面の入力を止める」→ 全面 `STOP` だけ（presenter はダイアログを知らない。2-2）③ 規則 6「戻る操作」→ **案 A（仮置き）: ダイアログが戻る操作を受け、投稿中は無視・それ以外は閉じる**。**案 B: 戻る操作を処理せず閉じるボタンだけで閉じる（規約の例外に書く）**。背面の画面が同じ戻る操作に反応するかは実機で未確認（V-8）。①②③のどれを規約の例外として認めるか、または設計を直すかを人が決める | ①②は例外として認める。③は案 A |
| H-15 | **人の決定（2026-12-11）: 案 (a)**。`mailbox_text.show_error` の専用文の枝（`ErrorView` を呼ばず、`MailboxError.classify` が OTHER 以外のとき専用文を直接書く。99999 は SERVER_ERROR でありうる。0 節）からも `ErrorView.announce(error, label)` を呼ぶ。`Kind` の判定は `UnexpectedErrorPolicy` が行うので、BUSINESS のメール固有コードは通知されず、SERVER_ERROR の 99999 だけ通る。画面の文言は変えない。`mailbox_text.gd` に 1 行 | 決定済み（案 (b) 通知しない穴として残す、は不採用） |
| H-16 | **人の決定（2026-12-11）: 書かない**。F6 の「データ不整合の手がかり」のうち、マスタの版・欠けたテーブルとキー・アセットのパスは投稿に書かない（取れる口が無く、足すのは欠落の検出の新設〔Q19。別機能〕と一緒に決めるため。5-6）。取れた `file:line`・メッセージだけを投稿する。H-5（アプリの版）とは別の項目 | 決定済み |
| H-17 | **ダイアログの重ね順**: 人の想定は「全てのレイヤーの最上段」。設計は規則 7（トーストは常に最前面）に従い、ダイアログ（layer 90）をトースト（100）の下に置いた。ダイアログを `Toast` より上（layer 101 以上）にして字義どおりの最上段にするか（トーストがダイアログに隠れる。規則 7 の例外になる） | 90（トーストの下）。画面・全ての重ねる部品より上なので、通常の確認は満たす |
| H-18 | **webhook なしのときのボタンの扱い**（人の決定は「ダイアログは出す」まで。ボタンは設計の仮置き）: (a) ボタンを出さない（2-3・8-1 の現状）／(b) 無効にして理由（「通知先が設定されていません」）を示す。要件 F11 の元の選択肢は両方 | (a) ボタンを出さない（`button_enabled` は偽） |

## 14. 確かめたこと・確かめられなかったこと

**コードで確かめた（0 節）**: `ErrorView.show_error` の 9 か所の呼び出し・直接書く経路 2 か所の取りこぼし（`mailbox_text` の専用文の枝・`login_bonus_receive_flow`）・`ApiClient` の観測の欠落（ヘッダー・本文を残さない）・`AppError` にリクエストの対応が無いこと・オートロードと `EventBus` のシグナル 4 つ・`OverlayHost` の API・`check_dependencies.py` の `CHECK_DIRS`・`classify`・T1・N1・L1・F1・製品の複製ツールの分類と検査の構造・`prepare()` が関数として呼べること・`export_product.py` が複製の中身を見ないこと・`UNREADABLE` が画面に届かないこと・`push_error` の使われ方・`AuthApiRepository` の `device_info`・`APP_VERSION`・`PlayerState.user_id()`。**製品の `app/ core/ contexts/ master_data/ assets/ data/ project.godot` に `slack` の文字列が無い**（`grep`）。

**Godot 4.7.2 で実測した**: `Logger` が ERROR（0）・WARNING（1）・SCRIPT（2）を区別して受け取ること、`script_backtraces` から `format()` でバックトレースが取れること、実行時エラーの後も呼び出し元が続くこと、`get_stack()`。使った環境は debug のヘッドレスだけ。

**確かめられなかった（断定しない）**:
- release テンプレートでの `Logger` の動作とバックトレースの有無・`get_stack()` の有無（書き出しテンプレートが手元に無い）
- `Logger` が主スレッド以外から呼ばれる条件（ドキュメント上は呼ばれうる。キューで守る設計にした）
- `HTTPRequest.max_redirects = 0` のときの 3xx の結果の形（結果コードかステータスか）。どちらも `REDIRECTED` に分類する設計にした
- Slack の仕様のうち、**2026-12-14 に公式ドキュメントで確認した**: incoming webhook の投稿（POST・`Content-type: application/json`・`text` だけでよい・成功は 200 と `ok`）・例の URL の形（`hooks.slack.com/services/…`）・`text` の長さ（4,000 文字推奨・約 4,000 文字ずつ分かれうる・40,000 文字超で切り捨て。chat.postMessage の記述）・レート制限（1 秒に 1 件・429 と `Retry-After`）・エスケープ（`&` `<` `>` の 3 文字だけ）。**確かめていない**: 見出しの太字 `*…*` が公式の書式どおりか・スレッド指定の可否・上限の数え方がバイトか文字か（公式は「文字」とだけ書く）・実機での送信（V-6 など）
- プレイヤー ID（`my_id`）の形式と長さ（M2 の「10 文字未満」は仮置き）
- Android の戻る操作がダイアログと背面の画面の両方に届くか（実機）
- ダイアログの実画面の見た目（縦長・ノッチ）と 60fps への影響（ダイアログは常駐しない）
- `push_error` が実機の QA ビルドでどれだけ出るか（ダイアログが多すぎないか）
- ADR 0011（l10n）が QA 専用の固定文字に求めること（S5 の最初に確認）
- `tools/prepare_release_project.py` の `prepare()` を QA 用の環境変数名で呼んでも、製品用の分岐に副作用（`--embed-secret-env` の引数エラーなど `main` だけの検査）が無いこと。`main` を通らないので引数の検査は働かない前提で、`prepare_qa_project.py` 側で環境変数名と値の検査を行う設計にした（実装で確かめる）

## 15. 要件との対応表（F 番号 → この設計）

| F | 満たす場所 |
| --- | --- |
| F1 | 8-1（`ReportGate`・無効側に倒す・判別 1 か所）、7-2〜7-4（一次: 製品に部品を入れない）、10（単体テスト）。**要件 F1 の文言（ダイアログとボタンの両方が通知先設定済みのときだけ有効）とは異なる決定**（人の決定 2026-12-11。H-1: **ダイアログは webhook なしでも出す**。webhook なしのときのボタンの扱いは人の決定ではなく設計の仮置きで、ボタンを出さない〔H-18〕）。**要件の F1・F11 の修正が必要（Nexus 側の PR で行う）**。修正案（要件ファイルはこの設計では触らない）: F1 を「ダイアログは、開発・QA の複製なら出す。ボタンは、開発・QA の複製であり、かつ通知先が設定済みのときだけ有効にする。いずれかが偽、または判別に失敗したときは無効側に倒す（製品では何も出さない）」に。F11 は「通知先が未設定のビルドでは、ダイアログは出し、『Slack に通知』を出さない（または無効にして理由を示す）」に（**元の「（または無効にして理由を示す）」を残す**。どちらにするかは設計の仮置き。Q6 の既定案を本文に昇格） |
| F2 | 5-1（判定表）、4-1（入口 2 系統。A 系統の入口は `show_error` の 9 か所と `announce` の 2 か所。0 節）、10。**`mailbox_text` の専用文の枝の通知は人の決定（H-15。案 (a)）** |
| F3 | 5-1 |
| F4 | 2-3（ダイアログ・本文・2 つのボタン）、5-4 |
| F5 | 6 節（サーバーを経由しない直接投稿）。サーバーの変更は無い（冒頭） |
| F6 | **満たさない部分あり（人の決定。H-16）**: 5-4（項目）、4-3（画面と操作）、5-2 M2（プレイヤー ID）は満たす。**データ不整合の手がかりのうち、マスタの版（`deploy_key`・ハッシュ）・欠けたテーブルとキー・読めなかったアセットのパスは書かない**（取れる口がクライアントに無い。人が「書かない」と決定。5-6）。アプリの版も常には取れない（5-4・H-5） |
| F7 | 5-3（API ごとの許可リスト・閉じた世界・網羅テスト） |
| F8 | 5-2（許可した値もマスクを通す）、3-2（`MaskedReport` の型） |
| F9 | 5-2（M1〜M11・全フィールド・マスク前を残さない）、5 節冒頭の順序 |
| F10 | 5-2 M2 |
| F11 | 2-3（無効時の表示）、8-1 |
| F12 | 8-2 |
| F13 | 2-3（失敗の理由）、4-2（再帰の防止）、6-4 |
| F14 | 5-5 |
| F15 | 5-4（「取得できず」） |
| F16 | 5-4（固定の見出し・項目名・取り出せる単体テスト） |
| F17 | 2-3・6-2（押したときだけ・自動再試行なし）。自動送信の経路が無い（`QaErrorReporter` が送るのはダイアログの操作だけ） |
| F18 | 6-1（`ApiClient` を通さない）・6-2（https・ホスト限定・リダイレクトなし・再試行なし・タイムアウト） |
| F19 | 7-3・7-4（`EXCLUDE`・autoload・`FORBIDDEN_REFS`・`verify_no_qa`・`verify-product`・`check-release`・`export_product.py`・環境変数を読まないテスト） |
| F20 | **例外あり（H-12）**: 8-3（e2e の既定では出さない・実送信しない）、9-1、10。録画の指定があるときだけ、ダイアログと偽の送信のボタンを出す（F20 の「録画では押せない（または出さない）」の例外。実際の Slack へは送らない） |

要件の非機能（安全 (a)〜(i)・負荷・テスト）は、(a) webhook を git に入れない = 7-1・7-2（git の版は空のスタブ）、(a-2) = 7-4、(b) = 7-5、(c) = 5-2・5-3、(d) = 8-2、(e) = 4-2・6-4、(f) = 5-5、(g) = 2-3・8-1、(h) = 6-2、(i) = 8-1、負荷 = 4-2（キュー・上限）・6-2（非同期）、テスト = 10。

## 変更履歴

| 日付 | 変更 | 理由・影響 |
| --- | --- | --- |
| 2026-12-14 | V-7（Slack の公式仕様の確認）の結果を反映し、人の決定を記録: `ReportLimits.MAX_TEXT_CHARS` = 4,000（文字数。`String.length()`）。冒頭（3・8 行目）・5-2 M11・5-5・6-2・6-3・9-2・11 節の前提 ②・12 節 P-15・13 節冒頭（人の決定の 6 点目）と H-10・14 節を更新 | 人が決めたのは値（4,000）だけ。根拠は公式の推奨で、超えると複数の投稿に分かれ 5-4 が崩れる。H-10 は未回答のまま。太字の書式・スレッド・実機の送信は未確認 |
| 2026-12-11 | 人の決定: 検出の穴の記述（0 節・5-6）は公開リポジトリに残してよい（13 節の冒頭に記録） | レビュー指摘 13 への人の回答。記述はそのまま残す |
| 2026-12-11 | 人の決定: H-15 は案 (a)、H-16 は「書かない」。H-1 の言い直し（人の決定は「webhook なしでもダイアログは出す」まで。ボタンの扱いは設計の仮置き H-18）。要件の決定を「6 点＋2026-12-11 の決定 7・8」に直した。13 節冒頭を 5 点に更新。15 節の F1・F2・F6 の行を更新（F11 の修正案は「または無効にして理由を示す」を残す）。H-14・H-17・H-18 は未回答（仮置き） | H-15・H-16 は 12 節の仮置き一覧には載っていない（H の表の仮置きだった）ので、決定済みに書き換えた |
| 2026-12-11 | 人の決定: 本番（製品）のエラーダイアログはこの機能の範囲に入れない（製品は現状の画面内のエラー表示のまま。別の機能として後で検討）。冒頭・状態・0 節の範囲外の 1 段落・13 節冒頭（3 点）を更新。ダイアログの重ね順の確認項目 V-10 と H-17 を足し、規則 7 の行に `CanvasLayer` の実測を書いた | 人の想定「全てのレイヤーの最上段」と、設計の「トースト（100）の下の 90」の差を H-17 に挙げた。H-14〜H-16 は未回答のまま |
| 2026-12-11 | 人の決定: H-1 は「ダイアログは webhook なしでも出す。ボタンは webhook ありのときだけ有効」（Q6 の既定案）。8-1・15 節の F1 行・12 節（P-12 を外す）・13 節・S5 着手の前提を更新 | 要件 F1・F11 の文言と異なるため、要件の修正は Nexus 側の PR（修正案は 15 節の F1 行） |
| 2026-12-11 | レビュー指摘 1〜12 を反映（F1 と Q6 の正直な記述・ゲートの式を `sender_kind` つきに・autoload 参照の T1 の穴・重ねる部品の規則の逸脱 H-14・重複排除の実挙動・観測の取りこぼし・許可リスト網羅テストの走査・`report_limits.gd`・Slack の本文の形を要確認に） | 設計の修正。F1 は H-1 の回答待ち |
| 2026-12-11 | 新規（S4 のクライアント設計） | 全体設計（Nexus の S1）がマージ済み。台帳の確認事項 C-1〜C-8 は既定案を仮置きで採用 |
