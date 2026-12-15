# クライアントの構成見直し（client-architecture）クライアント設計

- 判断の記録（正）: `Nexus/docs/adr/0009-client-architecture-refactor.md`（決定・見送り・却下した案。ここには複製せず指す）
- 前提にする判断: `Nexus/docs/adr/0002-client-clean-architecture-ddd-lite.md`（3 層・軽量な DDD・層の呼び名をサーバーに揃えない。**有効のまま**）
- サーバー側の参照（読むだけ。変更なし）: `NexusMobileGameServer-Laravel/api/tests/Architecture/`（`RepositoryOneToOneModelTest` の `PENDING` 方式）
- 規約: `.claude/architecture.md`（3 層・依存ルール・命名・検査）、`.claude/coding-standards.md`
- 関連するクライアント設計: [notification](../notification/client_design.md)（Toast・Reverb・未読）、[login-bonus-calendar](../login-bonus-calendar/client_design.md)、[home-player-info](../home-player-info/client_design.md)（`PlayerState`・`domain/services/`）、[mailbox](../mailbox/client_design.md)（`updated_resources`）

> 状態: **実施済み（S1〜S8。10 節に実施結果）**。以降の 0〜9 節は、設計の時点の記述を残す（履歴。0 節の件数・行数・5 節の「見込み」は設計時の見積もりで、実測は `.claude/implementation-history.md` の各段の節）。設計の時点の記述: この文書はコードも規約（`.claude/architecture.md` など）も変えない（規約への追記は 8 節に「何をどう書くか」だけを書き、実際の追記は各段の実装 PR で行った）。実コード（`app/` `core/` `master_data/` `contexts/` `tools/` `tests/` `debug/`）と、サーバーの `api/tests/Architecture/` を読んで書いた。実行して確かめていないことは「未確認」と書く。数字（行数・件数）は `origin/main`（コミット `ea710d8`）時点で数えたもので、**移行中に変わる**（実装の PR では数え直す）。見込みの行数は未計測の見積もり。「仮置き」は AI の案で人の決定ではない。
>
> **方針（人の決定。2026-12-06）**: 最初に「全面の再編」を選び、続けて「範囲を絞る案」に変えた。プレイヤーデータのテーブル単位への分割・UseCase ごとの Response の分割・サーバーの呼び名への改名・ローカル保存の原子性は**やらない**（1 節の「見送り」）。やるのは、規約があるのに検査がなく守られていないもの（1 節の (1)〜(7)）。

## 0. 現状の確認結果（設計の前提。コードを読んで確かめた）

調査の依頼文にあった数字のうち、**実コードと違ったものは「違い」の列に書いた**。

| # | 確認したこと | 場所 | 違い（依頼文との差） |
| --- | --- | --- | --- |
| a | 層は presentation / domain / data の 3 層。規約は `.claude/architecture.md` の 2 節（依存）・4 節（軽量な DDD。「層の呼び名は揃えない」「重い DDD を持ち込まない」） | `.claude/architecture.md` | なし |
| b | `master_data/domain/repositories/` に契約が 10 件。うち **`mst_*_repository.gd` は 8 件**（config・equipment・gacha・item・login_bonus・player_level・unit・vip_login_bonus）、残り 2 件は `master_data_remote_repository.gd`・`master_storage_repository.gd`。実装は `data/repositories/` に **`local_mst_*` が 8 件**と、`local_master_data_repository.gd`・`master_data_api_repository.gd`。契約と実装は Mst では 1 対 1 で揃っている | `master_data/domain/repositories/`、`master_data/data/repositories/` | **契約 11・実装 9 → 実際は 8・8**（契約 10 件の中の Mst は 8） |
| c | `local_mst_login_bonus_repository.gd` は 4 テーブル（`mst_login_bonus`・`mst_login_bonus_content`・`mst_item`・`mst_item_l10n`）、`local_mst_vip_login_bonus_repository.gd` は 2 テーブル、`local_mst_item_repository.gd` は `mst_item` + `mst_item_l10n` を 1 つで読む（読み取り専用）。**今回は分けない**（見送り） | `master_data/data/repositories/local_mst_*.gd` | — |
| d | プレイヤーデータは `PlayerState` 1 つ（`sys_player`・`trx_lists`・`trx_diamond` は **Dictionary**、サーバー時刻のオフセット）。`LocalPlayerRepository` はメモリだけで、`_state` を 1 つ持つ（6 行目）。**`trx_unit_list`・`trx_equipment_list` は login 応答から保持するが、読む処理はどこにもない**（`TRX_LIST_KEYS` で名前を扱うだけ） | `contexts/player/domain/entities/player_state.gd`、`contexts/player/data/repositories/local_player_repository.gd` | 後半は新しく分かったこと |
| e | `*_result.gd` は `app core master_data contexts` に 22 ファイル（`api_result.gd`〔core/data〕・`master_rows_result.gd`〔data〕・`receive_result.gd`〔presentation〕を含む）。domain にあるのは 19。**UseCase の戻り値は Repository 契約の戻り値の素通しが大半**（例: `FetchMailListUseCase.handle` は `_repository.fetch_list` の `FetchMailListResult` をそのまま返す）。`*_result.gd` の置き場は、6 節の規約（use_cases）と違い、contexts の 16 件のうち **14 件が `domain/entities/`**。UseCase の名前と結果型の名前が合わないのは 3 件（`PendingAgreementsResult`・`AuthSessionResult`・`LoginDataResult`） | 各 `domain/entities/`・`domain/use_cases/` | 21 → 22（含む範囲の差）。置き場の食い違いは新しい発見 |
| f | `domain/services/` は 5 ファイル（`StaminaRecovery`・`DiamondTotal`・`CoinAmount`・`MailContentViewBuilder`・`LoginBonusStageMasterReader`）。**後ろ 2 件は Repository 契約を受け取って読む（`app_context.gd` で `MailContentViewBuilder.new(_mst_item_repository)` など）**ので、architecture.md 3 節の「状態を持たない静的関数だけ」の条件に合わない。presenter が `AppContext.mail_content_view_builder()` で直接受け取る（UseCase ではない） | `contexts/{player,mailbox,login}/domain/services/`、`app/app_context.gd` | 後ろ 2 件は新しい発見 |
| g | **逸脱 (1)**: `login_bonus_presenter.gd` が `LoginBonusRepository` を持つ（フィールド 63 行、コンストラクタ引数 103・111、既定の注入 124 で `AppContext.login_bonus_repository()`、使用 156・385 で `_repository.calendars()` を `PrepareLoginBonusMasterUseCase.handle` へ渡す）。Repository を持つ presenter は**ほかに無い**（`contexts/*/presentation` と `core/presentation` を探した） | `contexts/login/presentation/login_bonus/login_bonus_presenter.gd`、`app/app_context.gd:189` | 行番号は 63・124・156・385 のとおり。103・111 も同じ依存 |
| h | **逸脱 (2)**: 生の辞書が UseCase に入る。`ApplyUpdatedResourcesUseCase.handle(updated_resources: Dictionary)`（34 行）、`ApplyLoginDataUseCase.handle(sys_player: Dictionary, trx_lists: Dictionary, trx_diamond: Dictionary, …)`（21〜23 行）、`GetHomeSummaryUseCase` が `PlayerState` の行を辞書として読む（57 行）。**もう 1 件**: `ApplyLoginInformationUseCase.handle(raw_items: Array)`（23 行。生の応答の配列を受け、domain の中で `InformationItem.parse_list` する）。辞書の出どころは、`LoginUseCase`（login）が player の `ApplyLoginDataUseCase`・information の `ApplyLoginInformationUseCase` に渡すとき、と、メール・ログインボーナスの結果（`ReceiveMailResult` など 4 つの結果型の `updated_resources: Dictionary`）。**他コンテキストの型を別のコンテキストが作れない（X1・Da1）ため、辞書が中立の受け渡しになっていた** | `contexts/player/domain/use_cases/`、`contexts/information/domain/use_cases/apply_login_information_use_case.gd`、`contexts/login/domain/use_cases/login_use_case.gd`、`contexts/login/domain/entities/login_data_result.gd` | 4 件目と、辞書が通る理由は新しい発見 |
| i | **逸脱 (3)**: `core/presentation/toast.gd`（544 行）が `WebSocketPeer`（58 行）・`HTTPRequest`（78・181・301 行。チャンネル認証用）を持ち、Reverb への接続（`connect_to_reverb` 138 行）・プロトコルの処理（`_handle_message` 247 行）・認証（`_authenticate_channel` 291 行）・購読を行う。トーストの表示（キュー・UI。445 行以降）と同居。`EventBus.notification_received` も Toast が発行する（394 行）。`connect_to_reverb` を呼ぶのは `title_presenter.gd`（224 行）だけ。切断は Toast 自身が `_ready` で `EventBus.session_expired` に `disconnect_from_reverb` をつないで行い（93 行）、外から呼ぶ箇所は無い。**`subscribe_guild` / `unsubscribe_guild` は Toast の外から呼ぶ箇所が無い**（未使用）。presentation で通信クラスを使っているのは `toast.gd` だけ | `core/presentation/toast.gd`、`contexts/auth/presentation/title/title_presenter.gd` | ギルド購読が未使用なのは新しい発見 |
| j | **逸脱 (4)**: `static var` は 5 件。可変なのは `core/presentation/error_view.gd` の `tick_seconds`（25 行。単体テストだけが書き換える）と `_next_token`（28 行。ボタンの予約番号の採番）の 2 件。残り 3 件は `RegEx` の遅延初期化のキャッシュ（`http_date.gd:14`・`server_datetime.gd:13`・`master_base_url.gd:34`。初期化後は変わらない） | 左記 | 3 件が無害なキャッシュなのは確認結果 |
| k | **逸脱 (5)**: 大きいファイル。presenter は mailbox 753・login_bonus 497・information 458・notification 414 行（home 387・title 275）。`app/app_context.gd` 569 行・関数 59（公開の取得メソッド 52、`_build` が約 150 行、メンバー変数の宣言が約 60 行、ファイル先頭で gdlint の公開メソッド数の上限を外している）。`toast.gd` 544 行 | 左記 | 関数 59 のとおり |
| l | **逸脱 (6)**: 命名の不統一。(i) `mst_` 接頭辞なのにテーブルでないもの: `mst_lookup_status.gd`・`mst_login_bonus_lookup.gd`・`mst_vip_login_bonus_lookup.gd`（entities）・`data/local/mst_row_reader.gd`。(ii) 契約名から実装名が導けないもの: `MasterDataRemoteRepository` ↔ `MasterDataApiRepository`、`MasterStorageRepository` ↔ `LocalMasterDataRepository`、`NotificationRepository` ↔ `NotificationApiHttpRepository`（`*_http_repository.gd` の `InformationBodyHttpRepository`・`AgreementDocumentHttpRepository` は 6 節の命名表に無い接尾辞）。(iii) login の `LoginBonusRepository`（メモリ上の受取結果と段の進捗）は、`MstLoginBonusRepository`（マスター）・`LoginBonusCalendarRepository`（API）と紛らわしい | 左記 | (ii)(iii) は新しい発見 |
| m | **逸脱 (7)**: 型なし `var`（`var x = …`）は `app core master_data contexts` に **37 件で、すべて `toast.gd`**（`tests/` `debug/` は 0）。gdlint は検出しない | `core/presentation/toast.gd` | 37 のとおり。全件が 1 ファイル |
| n | 検査は `tools/check_dependencies.py`（674 行。**有効な規則 ID は 15 種** = D1 D2 P1 P2 Da1 X1 M1 M2 C1 A1 L1 N1 Y1 S1 T1、O1 は欠番）と単体テスト（`tools/tests/test_check_dependencies.py` 356 行・`def test_` 37 個）と gdlint。**抑止コメントは無い**（許可リストの仕組みも無い）。**検査されないもの**: 「presenter は Repository を持たない」（P1 は data 層の参照を禁じるだけで、domain の契約は見ない）、「UseCase の引数に辞書を使わない」、「presentation が通信クラスを使わない」、可変の static、型なし var、ファイルの大きさ、契約と実装の命名の対応 | `tools/check_dependencies.py` | 15 種のとおり |
| o | **ローカル保存**: `local_auth_token_repository.gd`・`local_information_read_repository.gd`・`local_master_data_repository.gd` の 3 つが、それぞれ `_write_atomically`（一時ファイルに書く → 書き込みの成否を見る → rename で確定。失敗したら一時ファイルを消す）を持つ。**原子性はすでにある**。ただし同じ処理が 3 か所に複製（うち 1 つは `PackedByteArray` 版）。マスターの更新は、テーブルのファイル → DB の切り替え → 状態ファイルの順で、状態ファイルの書き込みを確定点にしている | 左記 | **依頼文の「書き込みに原子性なし」は実コードと違う**（単一ファイルは原子的。重複と、複数ファイルの一括確定が無いことが実態）。見送りの理由に反映 |
| p | **サーバーの PENDING 方式**: `api/tests/Architecture/RepositoryOneToOneModelTest.php` は、違反を集め、(1) 定数 `PENDING`（「層/クラス名」の配列）に無い違反があれば「新しい違反を足さない」で失敗、(2) `PENDING` にあるのに違反でなくなったものがあれば「解消済みなので PENDING から消してください」で失敗する（一覧が縮む）。`MstRequiresStringIdTest` は `PENDING_VIOLATIONS`（パス → テーブル名の配列）で同じ。**どちらも今は空**（縮み切った） | サーバーの `api/tests/Architecture/` | なし |
| q | `.claude/architecture.md` の階層図は `core/data/` に `storage/` があるように書くが、**実在しない**（`core/data` は `clock/` `config/` `http/` だけ）。今回の範囲では作らない（保存の共通化は見送り）ので、**文書の側を直す**（8 節） | `.claude/architecture.md` 1・3 節、`core/data/` | 新しい発見 |

## 1. 目的・対象外・見送り

### 1-1. 目的
クライアントの規約（`.claude/architecture.md`）が**すでに書いてあるのに、検査が無く守られていない**ものを、(1) 是正し、(2) 機械的な検査で再発を止める。サーバーが `Architecture` テストで規約を守らせているのと同じ状態に、クライアントを近づける。

### 1-2. やること
ADR 0009 の決定のとおり、次の 7 つ。

| # | 内容 | 設計の節 |
| --- | --- | --- |
| (1) | presenter は UseCase だけを呼ぶ規則の徹底（`login_bonus_presenter.gd` の是正） | 2-1 |
| (2) | 生の API 辞書を domain（UseCase の引数・結果型）に入れない境界（data 層で Response・モデルに変換） | 2-2 |
| (3) | `toast.gd` の通信・Reverb 接続・購読を data 層・UseCase に分ける | 2-3 |
| (4) | `app_context.gd` の分割 | 2-4 |
| (5) | 機械的な検査の追加（許可リストで縮める。サーバーの PENDING 方式） | 3 |
| (6) | master_data・login の命名の統一 | 4 |
| (7) | 可変の static の扱いと、型なし var の検査 | 2-5 |
| （(8)） | `services` の用語の衝突は、改名するかを確認事項にする（小さく） | 2-6・9 節 Q4 |

### 1-3. 対象外
- 画面の見た目・文言・挙動の変更。**純粋なリファクタリング**（段ごとに既存テスト＋e2e・静止画で変わらないことを確かめる。7 節）
- サーバーの変更（API の形は変えない）
- 新しい機能・新しい画面

### 1-4. 見送り（ADR 0009 の「見送り」と同じ。理由と再検討の条件は ADR を参照）
- プレイヤーデータの trx テーブル単位への分割（`PlayerState` の集約を維持）
- UseCase ごとの Response（結果型）の分割（`*_result.gd` の共用を維持）
- サーバーの呼び名（Controller / Service）への改名
- ローカル保存の原子性・重複の共通化（0 節 o のとおり、原子性は単一ファイルではすでにある）
- 大きい presenter の分割（検査 F1 で「増やさない」だけ入れる）
- Mst の 1 テーブル 1 Repository

これらは、5 節の段を実施したあとに、効果（許可リストが縮んだか・変更が書きやすくなったか）を見て、必要なものだけ再検討する。

## 2. 目標の構成（境界ごと）

### 2-1. presenter は UseCase だけを呼ぶ（(1)）

**規則**: presenter（`*_presenter.gd` と presentation 配下の `.gd`）は、`domain/repositories/` の契約（Repository）を参照しない・持たない・受け取らない。UseCase の引数・戻り値に使う型（結果型・読み取りモデル）は参照してよい（今のとおり）。architecture.md 2 節の「presenter は UseCase だけを呼ぶ」の機械化（検査 P3。3 節）。

**是正（login_bonus_presenter）**: 0 節 g のとおり、presenter は進捗（`LoginBonusCalendars`）を Repository から読んで `PrepareLoginBonusMasterUseCase.handle(calendars)` に渡している。是正は、`PrepareLoginBonusMasterUseCase` が**自分で保持中の進捗を読む**形（既定）。

| 項目 | 内容 |
| --- | --- |
| 変更 | `PrepareLoginBonusMasterUseCase.handle()` の引数を無くし、コンストラクタで受け取る `LoginBonusRepository` から `calendars()` を読む。presenter は `_repository`・コンストラクタ引数・`AppContext.login_bonus_repository()` の呼び出しを消す。`AppContext.login_bonus_repository()`（189 行）も消す（他に使う箇所が無いことは実装の段で `grep` して確かめる） |
| 却下した案 | `GetLoginBonusCalendarsUseCase` を新設して presenter が呼ぶ。UseCase が 1 つ増え、進捗を presenter が受け取って別の UseCase に渡す形が残る |
| 見た目・挙動 | 変わらない（読む先が presenter から UseCase に移るだけ。進捗を渡す・読むタイミングは同じ） |
| テスト | 既存の `login_bonus_presenter` のテストは、Repository の偽物を presenter に渡している箇所を、UseCase（偽物の `LoginBonusRepository` を持つ）に差し替える。`PrepareLoginBonusMasterUseCase` のテストは引数なしの呼び出しに直す |

### 2-2. 生の API 辞書を domain に入れない（(2)）

**規則**: domain の「受け渡しの面」（`domain/use_cases/` のファイル、`*_result.gd`、`domain/repositories/` の契約）に、生の応答の辞書（`Dictionary`・`Array[Dictionary]`・型なし `Array`）を出さない。応答は data 層で Response（`data/api/*_response.gd`）→ 型付きのモデルに変換して渡す。architecture.md 2 節の「API 応答」の行（「domain に生の Dictionary を渡さない」）の機械化（検査 U1・U2。3 節）。

**なぜ辞書が通っていたか（0 節 h）**: login の応答は player・information・login の 3 つのコンテキストに配る。受け手の型（player の `PlayerState` など）を送り手が作れない（X1・Da1）ので、辞書を中立の入れ物にしていた。**解は、受け渡しの型を、どのコンテキストからも参照できる場所に置くこと**。

**置き場（仮置き。確認事項 Q1）**: `core/domain/models/`（新設。core は contexts を参照しない C1 を守ったまま、全コンテキストから参照できる）。サーバーが `App\Models` を全体で共有しているのと同じ考え方。

| 型（案） | 中身 | 使う側 |
| --- | --- | --- |
| `SysPlayer` | `sys_player` の項目（`my_id`・`name`・`level`・`level_exp`・`vip_point`・`total_paid_amount`・`last_login_at`。0 節 d の `PlayerState` のコメントのとおり） | login の応答 → player |
| `TrxItem`・`TrxWallet`・`TrxStamina`・`TrxDiamond` | 行の項目（サーバーの api.md の項目名・型。`is_delete` の判定は `PlayerState.is_row_deleted` を型の側に移す） | login・メール・ログインボーナスの `updated_resources` → player |
| `SysInformation` | `InformationItem` を改名して移す（login の応答の `information_list` の要素。`sys_information` の行） | login の応答 → information |
| `PlayerSnapshot` | login 応答の player 部分の束（`SysPlayer`・`Array[TrxItem]`・`Array[TrxWallet]`・`Array[TrxStamina]`・`TrxDiamond`・サーバー時刻のオフセット）。**ユニット・装備の一覧は載せない**（下） | `ApplyLoginDataUseCase.handle(snapshot)` |
| `UpdatedResources` | `updated_resources` の束。**キーがあれば上書き・無ければ現状維持**（mailbox 設計 0 節 b と `api.md` のとおり）を保つため、種別ごとに「あるか」を持つ（`has_items` など） | `ApplyUpdatedResourcesUseCase.handle(updated)` |

- テーブル名に揃える（`trx_item` → `TrxItem`）のは、**この共有の行の型だけ**。Repository のテーブル単位の分割はしない（見送り）。
- `PlayerState`（集約）は維持する。持つ項目を辞書から上の型に変える（`sys_player: SysPlayer`、`items: Array[TrxItem]` など。S5b）。`get_home_summary` の「行を辞書として読む」処理（0 節 h の 57 行）は、型の項目を読む形になり、辞書の判定（`row is Dictionary`・`str(row.get(...))`）が要らなくなる。`CoinAmount`・`DiamondTotal`（表示専用の計算）の引数も型付きの配列になる。`is_empty()`（「ログイン前か」の判定）は、`sys_player` が無い（null）かどうかに変わる（実際のログイン後は `sys_player` が必ず入るので結果は同じ。単体テストで確かめる）。
- **変換は data 層**。`LoginResponse`（`data/api/`）が `JsonReader` で応答を読み、行の型を作る（null と欠落の規則 D3 はここに閉じ込める。今の `LoginResponse` と同じ位置）。メール・ログインボーナス（VIP）の応答の `updated_resources` も、それぞれの `*_response.gd` が `UpdatedResources` に変換して結果型に載せる。
- 新しい型は `RefCounted`（architecture.md 3 節の `Resource` の基準のとおり。`.tres` などは使わない）。

**3 段に分ける（S5a・S5b・S5c）。段をまたぐ一時のつなぎを、許可リストの一時行として明記する**:

| 段 | やること | 一時のつなぎ（許可リストの一時行。次の段で消す） |
| --- | --- | --- |
| S5a | 行の型 4 つと `UpdatedResources` を足す。メール 2 つ（`receive`・`receive_all`）と VIP の再受け取りの応答が `UpdatedResources` に変換し、結果型 3 件（`ReceiveMailResult`・`ReceiveAllMailResult`・`ReceiveVipLoginBonusResult`）の項目を型付きにする。`ApplyUpdatedResourcesUseCase.handle` の引数を `UpdatedResources` に | **`ApplyUpdatedResourcesUseCase` の中で、`PlayerState` がまだ辞書で持っているため、型付きの行を `to_dict()` で辞書に戻してマージする**。このため `apply_updated_resources_use_case.gd` は U1 の許可リストに**残る**（`Dictionary` の語が残る）。呼び出し側の `receive_*_use_case.gd` 3 件は、型付きの値をそのまま渡すので、つなぎは要らない |
| S5b | `SysPlayer`・`PlayerSnapshot` を足す。`LoginResponse` が変換し、`LoginDataResult` の `sys_player`・所持データ・`trx_diamond` を型付きに。`PlayerState` の項目を型付きに。`ApplyLoginDataUseCase`・`GetHomeSummaryUseCase`・`CoinAmount`・`DiamondTotal`・`ApplyUpdatedResourcesUseCase` の中を型付きにし、S5a の `to_dict()` のつなぎを消す。**ユニット・装備の保持をやめる**（下） | `LoginDataResult` の `information_list: Array[Dictionary]`（項目とコンストラクタ引数の 2 行）は S5c まで残る（`login_data_result.gd` が U2 に残る）。`LoginUseCase` は `information_list` を辞書のまま `ApplyLoginInformationUseCase` に渡し続ける（`apply_login_information_use_case.gd` が U1 に残る） |
| S5c | `InformationItem` を `SysInformation` に改名して `core/domain/models/` に移す（参照 21 ファイル。0 節の再確認では、src 12・tests 9）。`LoginResponse` が `Array[SysInformation]` に変換し、`ApplyLoginInformationUseCase.handle(items: Array[SysInformation])` に | なし（許可リストの U1・U2 が空になる。恒久の 1 件を除く） |

**ユニット・装備（`trx_unit_list`・`trx_equipment_list`）は保持をやめる（確認事項 Q3 の既定案）**: 読む処理がどこにも無い（0 節 d）ので、`PlayerSnapshot` に載せず、`LoginResponse` も読まない（サーバーは応答に載せ続けるが、クライアントは無視する）。読む機能（ユニット画面など）を作るときに、サーバーの api.md の項目を見て型を足す。実コードで確かめたこと:
- **保存形式への影響は無い**。`PlayerState` は永続化しない（`player_state.gd`・`local_player_repository.gd` の冒頭のコメントに「メモリのみ」とある）。ファイルへの書き出し・読み出しは、`app/` `core/` `master_data/` `contexts/` を探しても無い。
- **画面・e2e への影響は無い**。ホームの値（`E2E_RESULT: OK`）はコイン・ダイヤ・スタミナ・レベルで、ユニット・装備を使わない。
- **影響を受けるコードとテスト（S5b で直す）**: `login_response.gd`（`TRX_LIST_KEYS` の 5 種 → 所持 3 種。型付きの行に）、`login_data_result.gd`、`login_use_case.gd`、`player_state.gd`、`apply_login_data_use_case.gd`、`apply_updated_resources_use_case.gd`、`debug/verify_auth_login.gd`（123 行。`TRX_LIST_KEYS` を回して件数を表示する検証用の出力。ユニット・装備の件数の行が消える）、`tests/unit/contexts/login/data/login_response_test.gd`（18 件の参照）・`apply_login_data_use_case_test.gd`（9）・`apply_updated_resources_use_case_test.gd`（5）・`tests/unit/app/app_context_test.gd`（105 行。入力に `trx_unit_list` を使っているので、別の種類の行に差し替える）。

**どこまで禁止するか（確認事項 Q2）**: 既定は、検査 U1（`domain/use_cases/` のファイルに辞書・型なし配列を書かない）と U2（`*_result.gd` と `domain/repositories/` の契約に辞書を書かない）。**entities の内部**（`mail_list.gd` の `unread_counts: Dictionary` など「キー → 値の対応表」）は対象外。許可リストの初期値と縮みは 3 節。

**`LoginUseCase` の変更（S5b・S5c）**: `fetched.sys_player`・`fetched.trx_lists`… を個別に渡す代わりに、`fetched.player`（`PlayerSnapshot`）を渡す（S5b）。`information_list` は S5c で `Array[SysInformation]` になる。呼び出しの順序・副作用（`ApplyLoginData` → ログインボーナスの保持 → `ApplyLoginInformation`）は変えない。

### 2-3. Toast の通信・購読を data 層・UseCase に分ける（(3)）

**目標**: `core/presentation/toast.gd` は**表示だけ**（キュー・UI。今の 445 行以降と、キューの管理）にし、通信は notification コンテキストの data と UseCase に移す。

**メソッド名の注意**: `connect`・`disconnect`・`free`・`emit_signal`・`call`・`get`・`set` などは `Object` の既存メソッドと衝突する（GDScript では上書きできない）。契約・UseCase のメソッド名は **`start(user_id, access_token)` / `stop()`** にする。この設計の全体を点検した結果、`Object`・`Node`・`RefCounted` の既存メソッドと衝突する名前は、`connect` / `disconnect` の 2 つだけだった（`handle`・`build`・`replace`・`start`・`stop`・`show_toast`・`to_dict` は衝突しない。シグナル名 `notification_arrived` も、`Object.notification()` と別）。**実装の段でも、新しいメソッド名を足すたびに Godot のドキュメントの `Object` の一覧と照らす**。

| 部品（案） | 置き場 | 責務 |
| --- | --- | --- |
| `ReverbClient`（Node） | `contexts/notification/data/realtime/reverb_client.gd`（`data/realtime/` を足す） | `WebSocketPeer` の接続・`_process` での受信・切断後の再接続・Pusher のプロトコル（`pusher:ping` への pong、`connection_established`、購読の送信）・チャンネル認証の `HTTPRequest`。受け取った通知を `notification_arrived(title, body, type)` シグナルで出す。**今の処理を関数単位でそのまま移し、型だけ付ける**（型なし var 37 件を無くす。`_handle_message` ほかの処理の中身は書き換えない）。ギルドのチャンネルの購読・解除は、確認事項 Q11 の既定どおり、**未使用だが挙動を変えずにそのまま移す**。公開のメソッドは `start(user_id, access_token, endpoint)`・`stop()` |
| `NotificationRealtimeRepository`（契約） | `contexts/notification/domain/repositories/` | `start(user_id, access_token)`・`stop()`。テストで偽物に差し替えるため |
| `NotificationRealtimeApiRepository`（実装） | `contexts/notification/data/repositories/` | `ReverbClient` を使う実装（`ReverbEndpoint` は `AppContext` が `ApiConfig.reverb_endpoint()` から作って、組み立て時にこの実装へ渡す。今は `AppContext` → presenter → Toast と渡している） |
| `StartRealtimeUseCase` | `contexts/notification/domain/use_cases/` | プレイヤー ID・アクセストークンを player・auth の公開 UseCase（`GetPlayerIdUseCase`・`GetAccessTokenUseCase`）から取り、契約の `start` を呼ぶ（`title_presenter.gd:224` が今、`_toast.connect_to_reverb(...)` に渡している値） |
| `Toast`（オートロード。表示だけ） | `core/presentation/toast.gd` | `show_toast(title, body, type)` と UI。`EventBus.toast_requested(title, body, type)` を購読して出す（購読は presentation が `EventBus` を参照してよい。architecture.md 2 節のオートロード行） |
| `EventBus` | `core/domain/event_bus.gd` | シグナルを 3 → 4 に増やす（`toast_requested(title, body, type)`）。`notification_received(type)` は残す |

**チャンネル認証の HTTP（既定案: 例外として architecture.md 11 節に書く。確認事項 Q16）**: 当初の既定案は「`ApiClient` を通す」だったが、実コードを読むと**通せない理由がある**。認証先 `/broadcasting/auth` は API の `/api` の**外**（サーバーのルート直下）にあり、`ApiConfig.broadcasting_auth_url()` が API のベース URL の origin から作っている（`api_config.gd` 97〜100 行。ベース URL の例は `http://localhost:8090/api`）。`ApiClient.request(method, endpoint, …)` は `endpoint` を**ベース URL（`/api` を含む）の後ろに付ける**ので、`/broadcasting/auth` は `/api/broadcasting/auth` になってしまう。通すには `ApiClient` に「ベース URL を使わない絶対 URL」の経路を足す必要があり、`core/data/http/ApiClient`（461 行）の変更になる（範囲外。ほかに、`ApiClient` は `X-Platform`・`X-Master-*`・401 の refresh を付けるが、認証 API には不要）。**既定は、`ReverbClient`（data 層）が自分の `HTTPRequest` で認証する**（今と同じ。H1 は presentation の禁止なので違反ではない）。**architecture.md 11 節の「通信は `ApiClient` に一本化する」に「例外: Reverb のチャンネル認証（API の `/api` の外）」を 1 行足す**。人が `ApiClient` の絶対 URL の経路を望めば、別の段で足す（Q16）。

**通知が届いたときの流れ**（今と同じ順序・同じ結果。以下は S3 当時の記述で、中継・受け手・再開の配線は現状 `EventBusBridge` が持つ。2-4 の表を参照）:
1. `ReverbClient.notification_arrived(title, body, type)`
2. `AppContext` が受けて（`ApiClient` のシグナルを `EventBus` に中継するのと同じ位置。architecture.md 3 節の app の行）、`EventBus.toast_requested.emit(title, body, type)` → `EventBus.notification_received.emit(type)` の順に発行する（今の `_on_notification_created` の `show_toast` → `notification_received` の順）。**これで architecture.md 5 節の末尾の「例外（`EventBus` へ直接出すもの。Toast が `notification_received` を直接出す）」が無くなり、`core/data` のシグナルを `AppContext` が中継する通常の規則に揃う**（5 節の末尾を更新する。8 節）。
3. `Toast` が `toast_requested` でトーストを出し、`AppContext` の既存の受け手が `MarkNotificationReceivedUseCase` を呼ぶ（今のまま）。

**切断（`stop`）の呼び出し箇所（実コードで確認）**: 今は **Toast 自身が `_ready` で `EventBus.session_expired.connect(disconnect_from_reverb)` している**（`toast.gd` 93 行）。Toast の外から `disconnect_from_reverb` を呼ぶ箇所は無い（`connect_to_reverb` の呼び出し元は `title_presenter.gd` の 1 か所だけ）。移した後は、**`AppContext._on_session_expired()`（`app_context.gd` 553 行。今、トークン・所持データ・ログインボーナス・お知らせ・通知の未読を空にしている受け手）の中で `NotificationRealtimeRepository.stop()` を呼ぶ**。セッション切れで購読を止める挙動（無効なトークンで再接続を繰り返さない）は同じ。`AppContext._ready` では接続も切断もしない規則（2 節）は保つ（`stop` は `_ready` ではなくシグナルの受け手の中）。

**`AppContext` の注意**: `ReverbClient` は `ApiClient` と同じく `AppContext` の子 Node として作る。`_ready` では接続せず、シグナルの中継の登録だけ。接続は `StartRealtimeUseCase`（title の presenter が、ログイン完了後に呼ぶ）。

**`title_presenter.gd` の変更**: `_toast`・`_reverb_endpoint`・`AppContext.reverb_endpoint()` の使用が消え（`_toast` は他の用途〔「マスターデータ」のトースト 159 行〕で残る）、`StartRealtimeUseCase.handle()` を呼ぶ。

**既存の `toast_test.gd`（`tests/unit/core/presentation/toast_test.gd`。4 テスト）の移設（S3 の対象）**: 次のとおり、書き換えずに移す。
| 今のテスト | 移設先 |
| --- | --- |
| `test_auth_request_uses_endpoint_auth_url`（認証要求の組み立て） | `tests/unit/contexts/notification/data/reverb_client_test.gd`（認証の組み立ては `ReverbClient` に移る） |
| `test_connect_without_endpoint_does_nothing`（接続先が null なら何もしない） | 同上（`start` の名前に直す） |
| `test_personal_notification_emits_notification_received`（個人宛の通知 → `notification_received`） | `reverb_client_test.gd` で `notification_arrived` が出ることに変える。「`toast_requested` → `notification_received` の順に `EventBus` へ出る」は `AppContext` の中継のテスト（`tests/unit/app/app_context_test.gd`）に足す |
| `test_guild_notification_does_not_emit_notification_received`（ギルドの通知は未読にしない） | `reverb_client_test.gd`（`notification_arrived` が出ない）と、`Toast` がギルドの通知を `toast_requested` で出す側 |
`tests/unit/core/presentation/screen_test_doubles.gd` の Toast の偽物（`connect_to_reverb` の呼び出しを記録）は、`StartRealtimeUseCase` の偽物に置き換える。

**見た目・挙動**: トーストの出方・文言は変えない。接続の順序・タイミング（ログイン完了後に 1 回）も変えない。**Reverb の実動作の確認は、`docs/DEVICE_CHECKS.md` の C8（実機の通信。トーストと、機内モードにして戻したときに固まらないこと）と N2（トースト受信 → 鈴の点）を使う**（どちらも今は「未」）。S3 の PR の確認欄に、C8・N2 を実サーバー（Reverb 起動）で行った結果を書く。確かめていない間は「未確認」と書く。

### 2-4. AppContext の分割（(4)）

**目標**: `app/app_context.gd`（569 行）を、**合成ルートのまま**（architecture.md 3 節の app の行）、コンテキストごとの組み立てに分ける。presenter の呼び出し（`AppContext.login_use_case()` など）は**変えない**（既定。確認事項 Q5）。

| 部品（案） | 責務 |
| --- | --- |
| `app/app_context.gd`（オートロード） | 保存先のルート（`storage_root`）、`ApiClient`・`SystemClock` など共有の依存の生成、各モジュールの生成と呼び出し、presenter 向けの取得メソッド（各モジュールへの 1 行の委譲）、`EventBusBridge` の組み立てと `connect_all()` / `disconnect_all()` の呼び出し。目標は 400 行以下（検査 F1 の許可リストから外す。現状 333 行） |
| `app/event_bus_bridge.gd`（`EventBusBridge`。`RefCounted`） | `ApiClient`・`ReverbClient` のシグナルの `EventBus` への中継、`EventBus` の受け手（`session_expired`・`master_update_required`・`notification_received`）、通知の到着と Reverb 再開の配線。`AppContext` が組み立てる |
| `app/modules/<name>_module.gd`（`RefCounted`。`class_name` あり） | そのコンテキストの Repository 実装・UseCase を作り、`<use_case>()` の取得メソッドを持つ。名前は `master_data`・`auth`・`player`・`login`・`mailbox`・`information`・`notification`・`agreement` と、`core`（月・時計）の 9 つ（既定。確認事項 Q5） |
| 共有の依存 | モジュールの `build(shared)` に束で渡す（`shared` = `ApiClient`・`Clock`・`storage_root`・マスターの Repository 群など。**他モジュールの UseCase を使う依存**〔例: `login` が `player` の `ApplyLoginDataUseCase` を使う〕は、組み立ての順序（master_data → auth → player → information → login → mailbox → notification → agreement）で先に作ったものを渡す。今の `_build` の順序を保つ） |
| `ModuleShared`（`app/modules/module_shared.gd`。束の実体） | 値の入れ物だけ（処理なし）。`ApiClient`・`Clock`・保存先のルート・トークン保存・マスター DB と保存実装・親 Node（`ReverbClient` の `add_child` 先）・先に作ったモジュール（master_data・auth・player・information）を持つ。モジュールは `build(shared)` の間だけ使い、保持しない |

- `app/` は参照の制限を受けない（architecture.md 2 節）ので、`app/modules/` が各コンテキストの data 層の実装を参照してよい（今の `app_context.gd` と同じ）。`app/` の直下にファイルを足す・ディレクトリを足すだけで、リポジトリ直下は変わらないので、`tools/prepare_release_project.py` の分類は不要（実装の段で `make check-release` で確かめる）。
- `debug_*` の取得メソッド（6 件。`debug_auth_token_repository` など）は e2e が使う。**今回は動かさず** `core` モジュールか `AppContext` に残す（debug の置き場の見直しは対象外）。
- テストは `load("res://app/app_context.gd").new()` で別の Node として生成して `storage_root` を差し替える方式（ファイル先頭のコメント）。**この方法を変えない**。モジュールの単体テストは、`shared` に偽物を渡して取得メソッドが非 null を返すことの確認だけ（組み立ての配線の回帰は、既存の AppContext の統合テストと e2e が守る）。

### 2-5. 可変の static と型なし var（(7)）

**可変の static（0 節 j）**:

| 対象 | 是正 |
| --- | --- |
| `ErrorView.tick_seconds`（テストだけが書き換える） | `show_error` に任意の引数 `tick_seconds: float = 1.0` を足し、テストはその引数で短くする。`static var` を消して定数（`const DEFAULT_TICK_SECONDS := 1.0`）にする。「変えたら必ず 1.0 へ戻す」というテストの約束事も要らなくなる |
| `ErrorView._next_token`（予約番号の採番） | 予約を表す `RefCounted` の新しいオブジェクトをボタンのメタに入れ、「最新の予約か」を**参照の同一性**で見る。採番の static が要らなくなる（単調増加を要したのは、同じマイクロ秒でも重ならないようにするため。同一性ならその心配が無い） |
| `RegEx` のキャッシュ 3 件 | **直さない**。初期化後は変わらず、再入しても同じ値。検査 V1 は「型が `RegEx` で名前が `_` で始まる」ものを許可する |

**型なし var（0 節 m）**: すべて `toast.gd`（37 件）。2-3 の書き直しで消える。検査 V2（3 節）は `var 名前 =`（`:` も `:=` も無い宣言）を禁止し、許可リストの初期値は `toast.gd` の 37 件（件数を持たせ、減ったら更新を促す）。**Godot 組み込みの `UNTYPED_DECLARATION` の警告は使わない**（既定案）: 関数の引数・戻り値・ラムダの引数まで拾い、既存の件数が今回の範囲を超えうる（**件数は未計測**）。拡張は確認事項 Q7。

### 2-6. `services` の用語の衝突（(8)。小さく）

0 節 f のとおり、`domain/services/` はサーバーの Service（DB 操作を含む業務ロジック）と**同名で意味が違う**。さらに 5 件のうち 2 件は、規約の「状態を持たない静的関数だけ」に合わない。

| 案 | 内容 | 影響 |
| --- | --- | --- |
| **A. 改名しない。定義を実態に合わせて注記する（既定）** | architecture.md 3 節の `domain/services/` の行を「表示専用の計算・整形。Repository の**読み取り**を使う整形部品も可（UseCase が呼ぶ。presenter は直接受け取らない）」に直し、用語集に「クライアントの services はサーバーの Service とは別」と書く。`MailContentViewBuilder` を presenter が `AppContext` から直接受け取っている点（0 節 f）は、P3 の対象外（Repository 契約ではない）なので許可リストに入らないが、「presenter は UseCase だけ」の趣旨に反するため、**`BuildMailContentViewUseCase` に包む（UseCase が builder を呼び、presenter は UseCase を呼ぶ）のを 2-1 の段に含めるか、見送るかを確認事項 Q4 で聞く** | 小さい。改名の PR は無い |
| B. `domain/calculations/` に改名（純粋な 3 件）し、残り 2 件は UseCase 化 | 呼び名の衝突は無くなる | 5 ファイルの移動と、参照・テスト・既存の client_design.md の注（home-player-info・free-diamond-item）の更新。1 PR 追加 |
| C. `domain/display/`（表示専用）に改名 | 意味が分かりやすい | B と同じ移動 |

## 3. 機械的な検査の追加（(5)）

### 3-1. 許可リスト方式（サーバーの PENDING に合わせる）
サーバー（0 節 p）と同じ 3 つの約束にする。

1. 規則に違反があっても、**許可リストにあれば許す**（既存の違反の棚上げ）
2. 許可リストに**無い**違反、または**許可リストの件数より多い**違反があれば失敗（「新しい違反を足さない」）
3. 許可リストにあるのに、**違反が減っていれば失敗**（「解消した分だけ許可リストの件数を減らす・消す」。リストが縮む）

| 項目 | 内容（既定。確認事項 Q14・Q15） |
| --- | --- |
| 置き場と形式 | `tools/dependency_pending.txt`（新規）。**1 行 1 件、タブ区切りで `規則ID<TAB>パス<TAB>件数<TAB>理由`**。`#` で始まる行と空行は無視。件数は、その規則がそのファイルで数える違反の行数（F1 だけ「ファイルの行数」）。理由は必須（空なら失敗）。サーバーは定数だが、Python の検査の本体（674 行）と一覧を分けると、各段の PR の差分が一覧だけで読める |
| 縮みの判定 | 件数の**減少**は失敗（更新を促す。0 になる行は削除）。件数の**増加**は失敗。**F1 だけは例外**: 行数が減ったときは警告にとどめ（1 行の変更で上下するため）、**500 行以下になったら削除を促す失敗**。F1 の増加は下の 3-3 の扱い |
| 既存の規則（D1〜T1） | 許可リストを**使わない**（今、違反ゼロ。抑止コメントも無いまま。architecture.md 9 節の「違反は設計の誤りとして直し、検査を緩めない」を保つ）。新しい規則だけが許可リストを使える |
| 恒久の許可 | 許可リストに「恒久」の行（理由に `恒久:` で始まる説明を書く）を置ける。縮みの判定は同じ（違反が減れば失敗）。**移行が終わったあとに残ってよいのは、恒久と、見送りの理由つきの行だけ**（3-3） |
| 出力 | 今と同じ `パス:行: [ID] 内容`。許可リストで許した件数を「許可リストで許容 N 件（規則別）」として 1 行表示（`検査対象外 N ファイル` の表示と同じ流儀） |
| 単体テスト | 各規則に「違反あり・許可リストなし → 失敗」「違反あり・件数が一致 → 通る」「違反が許可リストの件数より多い → 失敗」「違反が許可リストの件数より少ない → 失敗」の 4 つを足す（`tools/tests/test_check_dependencies.py`。`def test_` は今 37 個で、見込みは +35 前後）。許可リストのファイルの読み込み（空行・コメント行・理由が空・件数が整数でない）のテストも足す |

### 3-2. 追加する規則 ID（案）と、既存の ID・他の設計 md の ID との関係

**ID の振り方**: 規則 ID は `tools/check_dependencies.py` の出力と architecture.md 9 節の表にある ID の体系（`D1`・`P1`・`Da1`・`N1` など）に**続けて**振る。この見直し専用の接頭辞（`ARC-N2` のような形）は**付けない**（既定。出力の `[ID]` と 9 節の表を、この設計の表と 1 対 1 で同じ文字列にするため。対応表を別に持たない）。**既存の ID と重ならないことは確認した**: architecture.md 9 節と `check_dependencies.py` の既存の ID は D1 D2 P1 P2 Da1 X1 M1 M2 C1 A1 L1 N1 Y1 S1 T1（O1 は欠番）で、下の P3・U1・U2・H1・V1・V2・F1・R1・N2 はどれとも重ならない（`N2` は未使用。`N5`・`N6` は振らない）。

**注意（検索で混ざる）**: `client-secret-protection`・`information`・`home-player-info` など**他の設計 md は、`U1`・`P1`・`N2`・`N5` などの記号を別の意味で使っている**（例: `client-secret-protection` の U1〜U11〔仮置きの一覧〕、`information` の N2・N10〔全体設計の確認事項〕と IN-P10〔画面の仮置き〕）。この設計と architecture.md 9 節の規則 ID は**検査の規則の ID**で、それらとは別物。他の md から規則を指すときは「規則 U1」と書く（記号だけで書かない）。既存の `P1`・`P2` も、他の設計 md の `P1` などと同じ状況で、これまでも混ざっていない（運用で区別している）。

| ID | 内容 | 初期の許可リスト（実測。件数は行数。S1 で数え直す） | 縮める段 |
| --- | --- | --- | --- |
| P3 | presentation（`core/presentation` を含む）は `domain/repositories/` の契約（`*Repository` の型）を参照・保持しない。検出は「サニタイズ済みの行（コメントと文字列の中を空にした行）に `\w+Repository\b`・`\w+_repository\b`・`AppContext\.\w*repository\w*\(` がある」 | `login_bonus_presenter.gd` 6 件（63・103・111・124・156・385 行） | S2 |
| U1 | `domain/use_cases/` のファイルに、サニタイズ済みの**どの行にも**、`\bDictionary\b` と、`\bArray\b(?!\[)`（要素の型の無い `Array`。`Array[...]` は可。`PackedStringArray` は `\b` の位置が違うので当たらない）を書かない。**行単位の正規表現で足りる**: 関数の引数リストが複数行に分かれていても、ファイル全体の行を 1 行ずつ調べるので、構文の解析は要らない（引数・戻り値・ローカル変数・`is Dictionary` のどれでも当たる。「引数だけ」より厳しい） | `apply_updated_resources_use_case.gd` 10・`apply_login_data_use_case.gd` 5・`apply_login_information_use_case.gd` 1・`get_home_summary_use_case.gd` 1（計 4 ファイル） | S5a（つなぎで残る）・S5b・S5c |
| U2 | `*_result.gd`（domain）と `domain/repositories/*.gd` の契約のサニタイズ済みの行に `\bDictionary\b` を書かない。**`table_hashes()`（`master_storage_repository.gd`。テーブル名 → ハッシュの対応表）は恒久の許可** | `login_data_result.gd` 8・`receive_vip_login_bonus_result.gd` 2・`receive_all_mail_result.gd` 2・`receive_mail_result.gd` 2・`master_storage_repository.gd` 1（恒久） | S5a（3 件）・S5b（login_data_result が 8 → 2）・S5c |
| H1 | presentation（`core/presentation` を含む）のサニタイズ済みの行に `\b(HTTPRequest|WebSocketPeer|FileAccess|DirAccess)\b` を書かない（D2 の presentation 版。domain の D2 は既存） | `toast.gd` 13 件 | S3 |
| V1 | `static var` の行は禁止。ただし `^static var _\w+: RegEx` の形（`RegEx` のキャッシュ）は許可。検出は行単位 | `error_view.gd` 2 件 | S4 |
| V2 | 型なし `var`: サニタイズ済みの行が `^\s*(static\s+)?var\s+\w+\s*=`（`:` も `:=` も無い宣言）に当たれば違反。対象は `app core master_data contexts`（`tests/` `debug/` は今 0 件なので対象外）。**行単位の正規表現で足りる**（宣言は 1 行に書かれている。`for x in` やラムダの引数は対象にしない。件数は実測 37 で、すべて `toast.gd`） | `toast.gd` 37 件 | S3 |
| F1 | ファイルの大きさ。`*_presenter.gd`・`app/`・`core/presentation/` で 500 行を超えるものは、許可リストに現在の行数を書く。**増えたら失敗**（3-3 の更新の扱い）。500 以下になったら削除を促す。**分割は強制しない**（見送り） | `mailbox_presenter.gd` 753〔のち 286 行に分割して行を削除〕・`login_bonus_presenter.gd` 497〔のち 351 行に分割して行を削除〕・`information_presenter.gd` 458〔のち 370 行に分割して行を削除〕・`notification_presenter.gd` 414〔のち 361 行に分割して行を削除〕・`app_context.gd` 569・`toast.gd` 544（6 件） | S3（toast を削除）・S7（app_context を削除）。presenter は 4 件とも分割して外れた（mailbox・notification・information・login_bonus。見送りは 0 件） |
| R1 | 契約と実装の命名: `data/repositories/` の実装のファイル名は、`extends` する契約のファイル名から導ける（`local_<契約名の _repository の前>_repository.gd`、`<…>_api_repository.gd`、`<…>_http_repository.gd`） | S6 で是正と同時に追加（許可リストを作らない。0 節 l(ii) の 3 件を直して違反ゼロにする） | S6 |
| N2 | `master_data` の命名。**対象は `master_data/` の `mst_*.gd` のうち、`mst_*_repository.gd`（契約 8 件）を除いたもの**（モデルと、あれば部品）。これらのファイル名（`.gd` を除く）は、`check_dependencies.py` の定数 `MST_TABLES` に載っているテーブル名でなければならない。`MST_TABLES` は **10 件**（実在する Mst のモデル: `mst_config`・`mst_equipment`・`mst_gacha`・`mst_item`・`mst_login_bonus`・`mst_login_bonus_content`・`mst_player_level`・`mst_unit`・`mst_vip_login_bonus`・`mst_vip_login_bonus_content`）。**`docs/MASTER_DATA.md` は全テーブルを列挙していない**（`mst_login_bonus` 系は載っていない。載っているのは `mst_item`・`mst_unit`・`mst_gacha`・`mst_equipment`・`mst_config`・`mst_player_level` など）ので、一覧の正は定数とし、Mst のモデルを足すとき定数も足す（足し忘れは N2 が落ちて気づく） | S6 で是正と同時に追加（許可リストを作らない。`mst_lookup_status.gd`・`mst_login_bonus_lookup.gd`・`mst_vip_login_bonus_lookup.gd`・`mst_row_reader.gd` の 4 件を改名して違反ゼロ） | S6 |

- 規則 ID の接頭辞は既存に合わせ、新しい接頭辞（U・H・V・F・R）を足す。既存の `N1` の命名の判定（`*_api_repository.gd` と `local_*_repository.gd` は `data/repositories/` にだけ置ける）に、`*_http_repository.gd` を同じ扱いで足す（Q9 が既定のとき）。
- **サニタイズ**: 検査は、既存の「ファイルを読んで行ごとに調べる」方式（`app core master_data contexts tests debug` の `*.gd`。`addons` `tools` `reports` `build` は走査しない）の延長で、**各行からコメント（`#` 以降）と文字列リテラルの中を除いた行**に正規表現を当てる（既存の検査がすでにコメント・文字列を除いて読んでいるか、その関数を再利用できるかは**未確認**。実装の段で確かめ、無ければ S1 で足す）。単体テストに「コメントの中の `HTTPRequest`」「文字列の中の `Dictionary`」「複数行に分かれた引数リスト」を入れる。
- **S1 では、全規則（P3・U1・U2・H1・V1・V2・F1）を、現状の違反を許可リストに入れた状態で一度に入れる**。R1・N2 は、S6 で是正する対象が決まる段で入れる（許可リストを作らず、是正と同じ PR で規則を入れて違反ゼロにする。許可リストの項目を増やさないため）。

### 3-3. F1 の許可リストの更新（段の都合で増える行数）
F1 の方針は「**presenter・`app_context.gd` の行数を増やさない。増える段は、許可リストの更新を理由つきでレビューする**」。

- 段の都合で行数が増えるのは、**`app_context.gd`**（S3 の `StartRealtimeUseCase` の取得メソッドと `ReverbClient` の組み立て・中継、S5a〜S5c の組み立ての変更）。このとき、**その段の PR が許可リストの行数を書き換えてよい**。書き換えるときは、4 列目の理由に「S3: `start_realtime_use_case()` の取得メソッドと中継を足したため +N 行」のように**増えた分と理由を書き**、レビューで確かめる。理由が無い・理由に見合わない増加は差し戻す。
- `app_context.gd` は **S7 の目標（当時の F1 の上限 400）で 400 行以下に下げ、許可リストから外す**（組み立てをモジュールに移す。2-4）。S7 より前の増加は一時的。
- presenter 4 件は、見送り（分割しない）の間は**増やさない**としていたが、いずれも分割して許可リストから外れた（mailbox・notification・information・login_bonus）。以後 presenter が 500 行を超えたら行を足さず分割する。
- `toast.gd` は S3 で 250 行前後に縮み、許可リストから外れる。

## 4. 命名の統一（(6)）

### 4-1. Mst
- Mst の Repository は**すでに契約 8・実装 8 が 1 対 1**（0 節 b。依頼文の 11・9 は誤り）。変更なし。
- `mst_` 接頭辞は、**マスターのテーブルの行を表すモデル・その Repository** だけに使う。テーブルでないもの（検索結果の状態・行の読み出し部品）は外す（既定）:

| 現状 | 改名案 | 理由 |
| --- | --- | --- |
| `MstLookupStatus`（`mst_lookup_status.gd`） | `LookupStatus` | 引いた結果の状態（見つかった・行なし・テーブルなし・DB が開けない）で、テーブルではない |
| `MstLoginBonusLookup`・`MstVipLoginBonusLookup` | `LoginBonusLookup`・`VipLoginBonusLookup` | `find_by_id` の戻り値（状態＋行）で、テーブルではない |
| `mst_row_reader.gd`（`data/local/`） | `master_row_reader.gd` | SQLite の行を読む部品で、テーブルではない |

置き場は今の `master_data/domain/entities/` のまま。改名に伴い、契約（`MstLoginBonusRepository.find_by_id` など）の戻り値の型名が変わる。

### 4-2. 契約名と実装名の対応（既定。確認事項 Q9）
6 節の命名表の原則は「契約は `<名前>_repository`、実装は `local_<名前>_repository` か `<名前>_api_repository`」。これに合わせる。

| 現状（契約 ↔ 実装） | 改名案 |
| --- | --- |
| `MasterDataRemoteRepository` ↔ `MasterDataApiRepository` | 契約を `MasterDataRepository` に（実装は変えない） |
| `MasterStorageRepository` ↔ `LocalMasterDataRepository` | 実装を `LocalMasterStorageRepository` に（契約は変えない） |
| `NotificationRepository` ↔ `NotificationApiHttpRepository` | 実装を `NotificationApiRepository` に |
| `InformationBodyRepository` ↔ `InformationBodyHttpRepository`、`AgreementDocumentRepository` ↔ `AgreementDocumentHttpRepository` | 変えない。**6 節の命名表に「`*_http_repository.gd`（HTTP で本文を取る実装。API の呼び出しではない）」を足す**（N1 の判定にも足す） |
| `LoginBonusRepository`（メモリ上の受取結果と段の進捗）↔ `LocalLoginBonusRepository` | 契約を `LoginBonusStateRepository`、実装を `LocalLoginBonusStateRepository` に。`MstLoginBonusRepository`（マスター）・`LoginBonusCalendarRepository`（API）と区別する。`LoginBonusCalendarRepository` ↔ `LoginBonusCalendarApiRepository` は変えない |

実装・契約のファイル名と `class_name` を一緒に直す（1 ファイル 1 クラス・`class_name` はファイル名のパスカルケース。architecture.md 6 節）。`.uid` ファイルは Godot が管理する（リネームは `git mv` で足りるかを実装の段で確かめる。確認済み（下の注）。）

> 注（S6 の実装で確かめた）: `.gd` と `.gd.uid` を `git mv` で一緒に動かせば、`uid://` の値は変わらず（11 組とも内容が同じ。git の判定は R100）、`godot --headless --path . --import` のあとも差分は出ない。今回の対象の `.gd` を参照する `.tscn`・`.tres` の `uid://` は無い（参照はすべて `class_name`）。`.gd` だけを動かすと、Godot は新しい `uid` を発行した `.gd.uid` を作り、古い `.gd.uid` が残る（試して確認）ので、必ず組で動かす。規則 R1・N2 は `tools/check_dependencies.py` に違反ゼロで追加した（許可リストなし）。この段の改名後の 0 節 l の名前は、現在の名前ではない（0 節は着手前の確認結果）。

## 5. 段階的な移行計画

**前提**: 各段は 1 PR で、`make check-quiet` が全段 OK で完結する大きさ。見た目・挙動を変えない純粋なリファクタリング。各段で「既存テストが変更なしで通る」を原則とし、変えるのは呼び出しの形が変わるテストだけ（変えた箇所は PR の本文に書く）。各段の PR は、規約（`.claude/architecture.md` など）の該当箇所を同じ PR で更新する（8 節）。

**順序（直列。既定。確認事項 Q6）**: **S0（試走。PR なし）→ S1 → S2 → S6 → S3 → S5a → S5b → S5c → S7 → S4・S8**（S4 は他の段と独立なので、S1 のあとならどこに入れてもよい。既定は S7 のあと）。

| 順 | 理由 |
| --- | --- |
| S0 → S1 | 前後比較の手順を、検査を入れる前に 1 回試す（7 節）。検査は最初に入れ、以降のすべての段で新しい違反を足せないようにする |
| S1 → S2 | S2 は小さく、P3 を 1 → 0 にして「許可リストが縮む」流れを最初に確かめる |
| S2 → S6 | **`app_context.gd` と `LoginBonusRepository` の名前の重なり**。S2 が `AppContext.login_bonus_repository()` を消し、S6 が `LoginBonusRepository` を `LoginBonusStateRepository` に改名する。逆順だと、S2 が古い名前の取得メソッドを消す差分と、S6 の改名が衝突する |
| S6 → S3 | **契約名の重なり**。S6 が契約・実装の名前を直す（`NotificationApiHttpRepository` → `NotificationApiRepository` など）。S3 は notification の契約・実装を新設するので、名前の規則（R1）が決まってから足す |
| S3 → S5a → S5b → S5c | **`app_context.gd` と `login_use_case.gd` の重なり**。S3 は `app_context.gd` の中継と組み立てに触れる。S5a〜S5c も組み立てを変え、S5b・S5c は `login_use_case.gd` を変える（S5b が `fetched.player`、S5c が `information_list`）。同時に開くと衝突するので直列にする。S5a → S5b → S5c の順は、行の型と置き場（S5a）を先に作り、`PlayerState` の型付け（S5b）、`information` の型（S5c）の順に広げるため（2-2 のつなぎ） |
| S5c → S7 | S7 は `app_context.gd` を分割する。組み立ての中身が変わる段（S2・S3・S5a〜c・S6）をすべて終えてから動かす |
| S7 → S4・S8 | S4 は `error_view.gd` だけで独立。S8 は最後 |

| 段 | 内容 | 対象ファイル | 見込みの規模（未計測） | 許可リストの縮み（件数＝行数。3-2 の初期値から） | 確認方法 | リスク |
| --- | --- | --- | --- | --- | --- | --- |
| **S0** | **試走（PR なし）**。前後比較の手順（7 節）を、コードを変えずに 1 回実行し、静止画が撮れる環境・時計の固定・揺れ幅・しきい値を決める。結果は S1 の PR の本文と、7 節の更新に書く | なし | なし | — | 7 節の手順どおり | 描画できる環境が無いと静止画が撮れない（ヘッドレスでは保存できない。`debug/e2e_driver.gd`）。その場合は `E2E_RESULT` の値の比較に絞る |
| **S1** | 検査の土台。許可リスト方式と、規則 P3・U1・U2・H1・V1・V2・F1 を、現状の違反を許可リストに入れて追加。architecture.md 9 節の規則表・方式の説明を更新 | `tools/check_dependencies.py`、`tools/dependency_pending.txt`（新規）、`tools/tests/test_check_dependencies.py`、`.claude/architecture.md` | python +350〜450 行、テスト +350〜450 行、許可リスト 約 20 行。アプリのコードは変えない | （許可リストを作る。P3 6・U1 17・U2 15〔うち恒久 1〕・H1 13・V1 2・V2 37・F1 6 ファイル） | `make check-quiet`、`make check-deps`。許可リストの実測値（3-2 の表）と検査の出力が一致すること | 誤検出（コメント・文字列の中、複数行の引数リスト）。単体テストで守る |
| **S2** | presenter の是正（2-1）。`PrepareLoginBonusMasterUseCase` が進捗を自分で読む。`AppContext.login_bonus_repository()` を消す | `login_bonus_presenter.gd`、`prepare_login_bonus_master_use_case.gd`、`app_context.gd`、テスト 2〜3 件 | 変更 60〜100 行 | P3: 6 → 0 | 既存テスト。e2e: ログインボーナス画面（ログインからと、ホームのボタンから `--e2e-open-login-bonus`）の静止画の前後比較。VIP の再受け取り後の進捗の引き直し（385 行の経路）は、既存のテストで通ることを確かめる | 進捗を読むタイミングが変わると、再受け取り後の画面が古い進捗で描かれる。UseCase の中で毎回 `calendars()` を読む（引数でなく呼び出しの時点の値）ことで防ぐ |
| **S6** | 命名の統一（4 節）。`mst_` の整理、契約と実装の名前の対応、`LoginBonusStateRepository`。規則 R1・N2 をこの段で追加（違反ゼロ）。architecture.md 6 節の命名表を更新 | master_data の 4 ファイル・契約 2・実装 4・login の契約 1・実装 1・参照する use_cases・`app_context.gd`・テスト約 10〜15 件 | 変更 150〜250 行（ほとんどが名前の置換）。ファイルの移動 約 12 | （許可リストを作らず、R1・N2 を違反ゼロで追加） | 既存テスト（名前の置換のみで通る）。`make check-quiet`。e2e: ログインボーナス画面（マスターから描く）とホームの静止画 | `class_name` の取りこぼし（Godot のグローバルクラスの登録の更新）。`make import` を通す。`.uid` の扱い（4-2 の末尾） |
| **S3** | Toast の分割（2-3）。`ReverbClient`・`NotificationRealtimeRepository`（`start`・`stop`）・実装・`StartRealtimeUseCase`・EventBus の新シグナル。`toast.gd` は表示のみ。`title_presenter.gd` の変更。`AppContext._on_session_expired` で `stop()`。型なし var の解消。**既存の `toast_test.gd` の 4 テストの移設**（2-3 の表）と、`screen_test_doubles.gd` の偽物の置き換え。architecture.md の 5 節末尾・11 節の更新 | `core/presentation/toast.gd`（544 → 250 前後）、新規 5 ファイル（`reverb_client.gd` 約 300 行、ほか各 20〜60 行）、`event_bus.gd`、`app_context.gd`、`title_presenter.gd`、`screen_test_doubles.gd`、`toast_test.gd`（移設・削除）、新規 `reverb_client_test.gd`・`app_context_test.gd` の追記 | 変更 600〜800 行（大半が移動）。テスト +150 行 | H1: 13 → 0、V2: 37 → 0、F1: `toast.gd` の行を削除。F1: `app_context.gd` は +N 行の理由つき更新（3-3） | 既存テスト＋新テスト（6 節）。e2e: ログイン〜ホームが通ること、通知のケース（`debug/e2e_notification_driver.gd`。API の経路）、**`docs/DEVICE_CHECKS.md` の C8・N2 を実サーバー（Reverb 起動）で行う（今は「未」。未確認のまま書かない）** | **最大のリスクはここ**。WebSocket の接続・再接続・認証は、単体テストで通らない部分がある。関数単位でそのまま移し、型だけ付ける。順序（`toast_requested` → `notification_received`）を変えない。切断を `AppContext` に移すので、セッション切れの後に再接続しないこと（C8 の機内モードの確認）を確かめる |
| **S5a** | 辞書の境界その 1（2-2）。`core/domain/models/` に行の型（`TrxItem`・`TrxWallet`・`TrxStamina`・`TrxDiamond`）と `UpdatedResources` を新設。メール 2 つと VIP の応答が変換し、結果型 3 件の `updated_resources` を型付きに。`ApplyUpdatedResourcesUseCase.handle` の引数を型付きに（**つなぎ**: 中で `to_dict()` で辞書に戻す） | `core/domain/models/`（新規 5 前後）、`apply_updated_resources_use_case.gd`、`receive_mail_response.gd`・`receive_all_mail_response.gd`・`receive_vip_login_bonus_response.gd`、結果型 3 件、`receive_*_use_case.gd` 3 件、`PlayerState` の `to_int`・`is_row_deleted` の型側への移動、テスト約 8 件 | 変更 400〜600 行 | U2: 3 ファイル（receive_vip 2・receive_all 2・receive_mail 2）→ 0。U1: **変わらない**（`apply_updated_resources_use_case.gd` は `to_dict()` のつなぎで `Dictionary` の語が残る。件数は組み替えで増減しうるので、その段で更新）。F1: `app_context.gd` は必要なら +N 行の理由つき更新 | 既存テスト（`apply_updated_resources_use_case_test.gd`・`mailbox_use_cases_test.gd`・`login_bonus_calendar_use_cases_test.gd` を型付きの入力に書き換える。**「キー無し・null・型違いは何も壊さない」「キーがあれば上書き・無ければ現状維持」のテストは、そのまま意味を保つ**）。e2e: メールの受け取り（`debug/e2e_mailbox_driver.gd`）の前後で、ホームの数量（コイン・ダイヤ・スタミナ）が同じこと（`E2E_RESULT: OK` の値を比べる） | 辞書の「キーが無い」と「空」の区別を型で落とす（`has_*` を忘れる）。mailbox 設計の `updated_resources` の仕様（空で `[]` が来る）を保つ。つなぎの `to_dict()` が元の辞書と同じ形になること |
| **S5b** | 辞書の境界その 2（2-2）。`SysPlayer`・`PlayerSnapshot`。`LoginResponse` が変換し、`LoginDataResult` の player 部分を型付きに。`PlayerState` の項目を型付きに。`ApplyLoginDataUseCase`・`GetHomeSummaryUseCase`・`CoinAmount`・`DiamondTotal`・`ApplyUpdatedResourcesUseCase` の中を型付きに（`to_dict()` を消す）。`LoginUseCase` の呼び出しを束に。**ユニット・装備の保持をやめる** | `login_response.gd`、`login_data_result.gd`、`login_use_case.gd`、`player_state.gd`、`apply_login_data_use_case.gd`、`apply_updated_resources_use_case.gd`、`get_home_summary_use_case.gd`、`coin_amount.gd`・`diamond_total.gd`、`get_stamina_display_use_case.gd`、`debug/verify_auth_login.gd`、テスト約 10 件（`PlayerState` / `PlayerRepository` を参照する 31 ファイルのうち、項目を読む箇所） | 変更 600〜900 行 | U1: `apply_updated_resources` 10 → 0、`apply_login_data` 5 → 0、`get_home_summary` 1 → 0（4 ファイル → 1 ファイル）。U2: `login_data_result.gd` 8 → 2（`information_list` の 2 行だけ残る） | 既存テスト（`apply_login_data_use_case_test.gd`・`home_use_cases_test.gd`・`home_presenter_test.gd`・`e2e_stamina_popup_test.gd`・`app_context_test.gd`・`login_response_test.gd` を型付きの入力に）。e2e: **新規ユーザー（`--e2e-reset`）と既存ユーザーの両方で、タイトル〜ホームの静止画と `E2E_RESULT: OK` の値（`stamina=… coin diamond login_stamina offset`）が前後で一致** | 影響が最も広い。名前・型の取りこぼしは `make check` で落ちる。JSON の数値は float で来る（`PlayerState.to_int` の扱いを型側に移して落とさない）。ユニット・装備をやめる影響は、2-2 のとおり確認済み（メモリのみで、画面・e2e に影響なし） |
| **S5c** | 辞書の境界その 3（2-2）。`InformationItem` を `SysInformation` に改名して `core/domain/models/` に移す（**参照 21 ファイル**: src 12・tests 9）。`LoginResponse` が `Array[SysInformation]` に変換し、`LoginDataResult.information_list` と `ApplyLoginInformationUseCase.handle` を型付きに | `information_item.gd`（移動・改名）、`information_repository.gd`・`local_information_repository.gd`・`information_list_api_repository.gd`・`information_list_response.gd`・`get_information_list_use_case.gd` など information の domain・data・presentation（3 ファイル）、`login_response.gd`、`login_data_result.gd`、`login_use_case.gd`、`apply_login_information_use_case.gd`、テスト 9 件 | 変更 300〜500 行（ほとんどが名前の置換） | U1: `apply_login_information` 1 → 0（U1 の許可リストが空）。U2: `login_data_result.gd` 2 → 0（U2 は恒久の 1 件だけ残る） | 既存テスト（名前の置換で通る）。e2e: お知らせ画面（一覧・本文・既読）の静止画、ホームの未読の点 | `class_name` の取りこぼし。`information` の presentation（3 ファイル）の参照を落とさない |
| **S7** | AppContext の分割（2-4）。`app/modules/*_module.gd`。F1 の許可リストから `app_context.gd` を外す | `app/app_context.gd`（569 以上 → 400 以下）、新規 `app/modules/` 9 ファイル | 変更 700 行前後（ほとんどが移動）。テスト +60 行 | F1: `app_context.gd` の行を削除 | 既存テスト（AppContext の統合テストと全 presenter のテスト）。e2e: 全画面（タイトル・規約・ホーム・ログインボーナス・メール・お知らせ・通知）を 1 周した静止画の前後比較 | 組み立ての順序（依存の作る順）の取り違え。`_ready` で他のオートロードを呼ばない規則を保つ（2-4）。取得メソッドの取りこぼしは `make check` で落ちる |
| **S4** | static 状態の解消（2-5）。`ErrorView` の `tick_seconds` を引数に、`_next_token` を参照の同一性に。**他の段と独立（S1 のあとならいつでも）。既定は S7 のあと** | `core/presentation/error_view.gd`、`tests/unit/core/presentation/error_view_test.gd`、`show_error` の呼び出し側は変更なし（任意引数） | 変更 60〜100 行 | V1: 2 → 0 | 既存テスト（`error_view_test.gd` は `tick_seconds` の代わりに引数を使う形へ）。e2e: `--e2e-fail-login=429`（再試行の待ちのカウントダウンが同じに出る）の静止画 | カウントダウンの「最新の予約だけが更新・解除できる」性質が崩れる。参照の同一性の比較を、既存の「古い予約が新しい予約を消さない」テストで守る |
| **S8** | 仕上げ。許可リストを確認し、**残るのが恒久と見送りの理由つきの行だけ**であることを確かめる。architecture.md・coding-standards.md・用語集・`implementation-history.md`・既存の client_design.md の注の最終整理（8 節）。ADR に結果を追記 | md のみ | 変更 100〜200 行（md のみ） | **残るのは次の理由つきの行だけ**: 恒久（`U2` の `table_hashes()` 1 件）と、見送り（`F1` の presenter 4 件。分割を見送っているため）。**ユニット・装備の例外は無い**（Q3 の既定案で保持をやめたので） | `make check-quiet`（md だけの PR でも通す。クライアントの CLAUDE.md）、Nexus の `bash scripts/check-doc-links.sh` | なし。見送りの再検討の材料（許可リストの残り・効果）をこの段で ADR の追記に残す |

**段の数**: S0（PR なし）＋ S1・S2・S3・S4・S5a・S5b・S5c・S6・S7・S8 の **10 PR**。

**許可リストの縮みの一覧（件数＝行数。実測は S1 で数え直す）**:

| 規則 | S1 の初期値 | S2 | S6 | S3 | S5a | S5b | S5c | S7 | S4 | S8 の残り |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P3 | 6 | 0 | | | | | | | | 0 |
| U1 | 17（4 ファイル） | | | | 17（組み替えで増減） | 1 ファイル（`apply_login_information` 1） | 0 | | | 0 |
| U2 | 15（5 ファイル。恒久 1） | | | | 9（login_data_result 8・恒久 1） | 3（login_data_result 2・恒久 1） | 1（恒久） | | | 1（恒久） |
| H1 | 13 | | | 0 | | | | | | 0 |
| V1 | 2 | | | | | | | | 0 | 0 |
| V2 | 37 | | | 0 | | | | | | 0 |
| F1 | 6 ファイル | | | 5（toast を削除。app_context は理由つき更新） | （理由つき更新） | （理由つき更新） | （理由つき更新） | 4（app_context を削除） | | 4（presenter。見送り） |

**依存の図**（上の順序と一致。矢印は「先にやる」）:
```
S0 → S1 → S2 → S6 → S3 → S5a → S5b → S5c → S7 → S8
             S1 → S4（独立。S1 のあとならいつでも。既定は S7 のあと）→ S8（S8 は S4 のあと）
```
`app_context.gd`・`login_use_case.gd`・契約名を触る段（S2・S6・S3・S5a・S5b・S5c）は直列で、**同時に開かない**。S4（`error_view.gd` だけ）は並行してよい。

## 6. テスト方針

- **既存のテストは、原則そのまま通す**。変えるのは、呼び出しの形が変わるもの（型付きの入力、UseCase の偽物の差し替え）だけで、各 PR の本文にどのテストをなぜ変えたかを書く。期待値（表示の文言・数量・順序）は変えない。
- **S1（検査）**: 3-1 のとおり、各規則に 4 ケース（なし・一致・多い・少ない）。コメント・文字列リテラルの中の誤検出、複数行に分かれた引数リストを守るケース。許可リストの読み込み（空行・コメント行・理由が空・件数が整数でない）。
- **S2・S4・S6・S7**: 既存テストの書き換えと、S7 のモジュールの取得メソッドの単体テストだけ。
- **S3（Toast）**: 既存の `toast_test.gd`（4 テスト）を 2-3 の表のとおり `reverb_client_test.gd` などへ移し、次を足す。`ReverbClient` は `WebSocketPeer` を差し替えられないため、**今の `_handle_message(raw: String)` に文字列を渡して検証する**（関数は書き換えずにそのまま移す。`pusher:ping` → pong の送信、`connection_established` → 認証の要求、`notification.created` の二重デコード → `notification_arrived(title, body, type)`、不正な JSON を無視する）。`StartRealtimeUseCase` は偽の Repository で呼ぶ（`start` が 1 回呼ばれ、ID・トークンが渡る）。`Toast` は `toast_requested` でキューに積まれることを確かめる。`AppContext` の中継（`toast_requested` → `notification_received` の順）と、`session_expired` で `stop()` が呼ばれることを `app_context_test.gd` に足す。**接続・再接続の実動作は単体テストで通らない（未確認）。`docs/DEVICE_CHECKS.md` の C8・N2 を実サーバー（Reverb 起動）で行い、PR の確認欄に結果を書く**。
- **S5a・S5b・S5c**: 行の型ごとに「項目の読み取り（キー無し・null・型違い・float の数値）」の単体テスト。`UpdatedResources` は「あるか／無いか」の区別。S5a のつなぎ（`to_dict()`）は、元の辞書と同じ形になることのテスト。変換（`*_response.gd`）の既存テストは、辞書の入力から型付きの出力を検証する形に。S5b は `PlayerState.is_empty()` の変更（`sys_player` の有無）のテスト。
- 実装の段では、`make check-quiet`（依存方向 → lint → format → テスト）を全段で通す。

## 7. 前後比較の取り方（見た目・挙動を変えないことの確認）

**考え方**: 実装の前（各段の作業を始める前の `main`）と後（段の PR の先頭）で、同じ操作を実行し、**画面の静止画と `E2E_RESULT` の値**を比べる。動画は撮らない（各段の PR は内部のリファクタリングで、動画を貼る意味が小さい。人が動画を求めれば撮る）。

### 7-1. S0: 試走（S1 の前に 1 回。PR なし）
前後比較の手順そのものが動くかを、コードを変えずに確かめる。**S1 の前に 1 回**行い、結果を S1 の PR の本文に書き、この節の「仮置き」を実測で直す。

1. **描画できる環境を確かめる**: `--e2e-shot` は**ヘッドレスでは保存できない**（`debug/e2e_driver.gd` の説明）。ウィンドウを開ける環境（実機のデスクトップ、または仮想ディスプレイ）で `godot --path . -- --e2e-case=<名前> --e2e-shot=<ディレクトリ>` が PNG を書くことを確かめる。書けない環境なら、以降の静止画の比較を諦め、`E2E_RESULT` の値の比較に絞る（その場合は「静止画は未確認」と各段に書く）。
2. **時計を固定する**: スタミナの回復・サーバー時刻・月が前後で揺れないように、同じ `--e2e-clock-skew=<秒>` と、月の引数（`--e2e-moon-age=<日数>` など。recording.md）を**前後で同じ値**で与える。固定しても揺れる項目（実時間で進むカウントダウンなど）は、試走で洗い出して「差を許す項目」の一覧にする。
3. **同じ状態を 2 回撮って揺れ幅を測る**: 同じ `main` で同じ引数を 2 回実行し、静止画の ssim と `E2E_RESULT` の差を見る（前後の差でなく、**何も変えていなくても出る揺れ**）。この最小の ssim を超える値を、しきい値にする（実測の結果は 10 節。0.99）。背景動画（`BgVideo`）のコマで揺れるなら、背景を覆う前の画面だけを撮る・コマ位置を固定するなど、撮り方を決める。
4. **サーバーの状態を固定する**: `make up`、録画用シード（`make seed` → `make seed-recording` → `make seed-recording-clear-cache`。手順は `Nexus/docs/workflow/recording.md`）。新規ユーザー（`--e2e-reset`）のケースは最後にまとめる（recording.md）。鍵（`NEXUS_CLIENT_SECRET`）の値を端末に出さない。
5. **結果の記録**: 撮れたか・揺れ幅・しきい値・差を許す項目を、S1 の PR の本文に書く。この節の仮置き（Q13）を直す PR は別に出す必要は無い（S1 か S8 で更新）。

### 7-2. 各段の前後比較
1. 前: 段の作業を始める前に、`main` のクライアントで、S0 で決めた状態で、下の対象ケースを `--e2e-shot=<ディレクトリ>` つきで実行し、静止画と `E2E_RESULT: OK` の行を保存する（scratchpad に置き、リポジトリには入れない）
2. 後: 段の PR のブランチで同じ引数・同じサーバーの状態で実行し、保存する
3. 比べる: 静止画は、背景動画（`BgVideo`）と時刻表示・月で揺れうるため、完全一致でなく、**ffmpeg の `ssim` フィルタで画像ごとの類似度を出し、S0 で決めたしきい値（0.99。確認事項 Q13。実測は 10 節）以上**を合格とする（ffmpeg は `scripts/setup.sh` で入る）。しきい値を下回る画像は目視する。`E2E_RESULT` の値は**文字列として一致**させる（S0 で決めた「差を許す項目」を除く）

| 段 | 対象ケース（既存のドライバーの引数。名前は各ドライバーを見て決める） |
| --- | --- |
| S2・S6 | ログイン → ホーム → ログインボーナス（ホームのボタンから `--e2e-open-login-bonus`、ログインからの入口）。VIP の再受け取りがあるデータ |
| S4 | `--e2e-fail-login=429`（再試行の待ち）、`--e2e-fail-login=503`・`network` |
| S3 | 通常のログイン〜ホーム。通知のケース（`e2e_notification_driver.gd`）。Reverb の実動作は DEVICE_CHECKS の C8・N2（手動） |
| S5a | メールの受け取り（1 通・一括）の前後でホームの数量（`E2E_RESULT` の値） |
| S5b | `--e2e-reset`（新規ユーザー）と既存ユーザーの両方でタイトル〜ホーム |
| S5c | お知らせ画面（一覧・本文・既読）、ホームの未読の点 |
| S7 | 上のすべて（全画面を 1 周） |

**確認の記録**: PR の本文に、前後の `E2E_RESULT` の行と、静止画の類似度の最小値・目視した枚数を書く（画像は貼らない。見た目が変わらないことが目的なので、差が出たときだけ貼る）。録画用シードに配信ファイルが無い環境の既知の事象（recording.md 4 節）で、マスターから描く画面が文字の画面になるときは、**前後で同じ状態**であることだけを確かめる。

## 8. 影響を受けるドキュメント（実装の PR で更新する。この文書では変えない）

| 場所 | 何をどう書くか | 段 |
| --- | --- | --- |
| `.claude/architecture.md` 2 節（依存ルール） | 「presenter」の行に、domain の契約も持たないこと（規則 P3）を明記。「API 応答」の行に、受け渡しの面（use_cases・結果型・契約）に辞書を出さない境界（U1・U2）と置き場 `core/domain/models/` を書く。「オートロード」の行に、Toast は表示だけで通信を持たないこと（H1）を足す | S1・S3・S5 |
| 同 3 節（層ごとの責務） | `core/domain/` の行に `models/`（共有の行の型）と `EventBus` のシグナルの追加。`core/presentation/` の `Toast` の説明（表示だけ）。`contexts/{context}/data/` に `realtime/`。`domain/services/` の行（2-6 の案 A のとき）。app の行に `app/modules/` | S3・S5・S7 |
| 同 5 節（リクエストの流れ）の**末尾の「例外（`EventBus` へ直接出すもの）」** | Toast が `notification_received` を直接出す例外を**削除**する（S3 のあとは、`ReverbClient` のシグナルを `AppContext` が `EventBus` へ中継する通常の規則）。受け手（`AppContext` が未読を立て、`HomePresenter` が点を付け直す。`AppContext` の購読が先）の記述は残す | S3 |
| 同 11 節（API 通信と認証） | 「通信は `ApiClient` に一本化する」に**例外 1 行**: Reverb のチャンネル認証（`/broadcasting/auth`。API の `/api` の外にあり、`ReverbClient` が自分の `HTTPRequest` で行う）。Reverb の接続先の段落の「`Toast` が `Toast.connect_to_reverb()` へ渡す」を、`StartRealtimeUseCase` と `NotificationRealtimeApiRepository` の記述に直す | S3 |
| 同 1 節（階層図）・3 節の core | **`core/data/` に `storage/` があるという記述を直す**（実在しない。0 節 q） | S1 |
| 同 4 節（3 層にした理由と DDD の軽量化） | 「テーブル名に揃える／軽量化の範囲」を ADR 0009 の判断（共有の行の型だけテーブル名に揃え、Repository の分割・結果型の分割は見送り）に書き換える。**4 節の方針は維持** | S8（人が確認したあとの最終整理。S1 でも注を足してよい） |
| 同 6 節（命名） | `*_http_repository.gd`、契約と実装の対応（規則 R1）、`mst_` はテーブル専用（規則 N2）、`LoginBonusStateRepository` | S6 |
| 同 9 節（debug 用の置き場とツール） | 規則 ID の表に P3・U1・U2・H1・V1・V2・F1・R1・N2 を足す（出力の ID と同じ文字列。接頭辞は付けない。3-2）。他の設計 md の同名の記号とは別物であることを 1 行書く。許可リスト（`tools/dependency_pending.txt`）の形式（`規則ID<TAB>パス<TAB>件数<TAB>理由`）と、縮める運用・恒久の行の扱いを書く。「抑止コメントは用意しない」は維持し、許可リストの追加は**この移行の間の既存の違反に限る**と書く | S1・S6 |
| `.claude/coding-standards.md` | 「型アノテーション」に、型なし `var` の検査（V2）を足す。可変の `static var` を使わない（V1）。ファイルの大きさの目安（F1。増やさない） | S1 |
| `CLAUDE.md`（クライアント） | 「規約」の表の変更は不要。検査の説明があれば `make check-deps` の説明に許可リストの一言を足す | S1 |
| `docs/DEVICE_CHECKS.md` | C8・N2 の「根拠」の列に、Toast の分割（S3）を足す。結果は S3 の PR の確認欄に書き、人が表の「結果」の列を埋める | S3 |
| `docs/design/*/client_design.md` の注 | `home-player-info`（`PlayerState` の項目・`domain/services/`）、`free-diamond-item`（同）、`notification`（Toast・Reverb の記述）、`mailbox`（`updated_resources` の型）、`login-bonus-calendar`（`LoginBonusRepository` の改名）、`information`（`InformationItem` → `SysInformation`、辞書を渡す理由 IN-P10）の該当箇所に、「型・名前は client-architecture（S3/S5/S6）で変わった」と 1 文の注を足す（元の記述は消さない。設計の履歴として残す）。**実装の PR で `grep` して洗い出す**（今は網羅していない。未確認） | 各段 |
| `docs/glossary.md`（Nexus） | 「許可リスト（PENDING）」（既存の違反を棚上げして縮める方式）。`services`（クライアントの services はサーバーの Service とは別。案 A のとき）。`Repository` の層・テーブル対応の説明は足さない（見送り） | S8 |
| `.claude/implementation-history.md` | 各段の完了を 1 行ずつ | 各段 |
| Nexus の `docs/adr/README.md` | ADR 0009 の行（この設計の PR で足した） | — |

## 9. 確認事項（人が回答するもの。既定案つき）

| # | 質問 | 既定案 | 他の案 |
| --- | --- | --- | --- |
| Q1 | 型付けの置き場と名前（2-2）: login・mailbox・player が共有する行の型（`SysPlayer`・`TrxItem`・`TrxWallet`・`TrxStamina`・`TrxDiamond`・`SysInformation`）と束（`PlayerSnapshot`・`UpdatedResources`）を、どこに置くか | `core/domain/models/`（新設）。行の型はサーバーのテーブル名に揃える | 各コンテキストの `domain/` に置き、X1 に「型だけは他コンテキストが参照してよい」例外を足す（規則が弱くなる）／辞書を許可リストに残して型付けを見送る（(2) が実質やらないことになる） |
| Q2 | 辞書を禁止する範囲（2-2・3-2） | U1（`domain/use_cases/` 全体。ローカル変数も含む）と U2（`*_result.gd`・Repository 契約）。entities の内部の対応表（`unread_counts` など）は対象外 | domain 全体（entities・services を含む。許可リストが約 20 ファイルになる）／`handle` の引数だけ（行単位の検査では難しい） |
| Q3 | 読まない 2 種（`trx_unit_list`・`trx_equipment_list`）の扱い（2-2） | **保持をやめる**（`PlayerSnapshot` に載せず、`LoginResponse` も読まない）。保存形式に影響が無いこと（メモリのみ）、画面・e2e に影響が無いことは実コードで確認済み（2-2）。読む機能で型を足す | 保持を続け、許可リストの一時の例外にする（S8 に例外が残る）／最小の型（`TrxUnit`・`TrxEquipment`。サーバーの api.md の項目を全部写す） |
| Q4 | `services` の扱い（2-6）。あわせて `MailContentViewBuilder` を presenter が直接受け取っている点 | 改名しない。architecture.md の定義を実態に合わせ、用語集に注記。`BuildMailContentViewUseCase` で包むのは、**S2 に含めず、見送り**（P3 の対象外のため） | 案 B（`calculations/` に改名し、2 件を UseCase 化。1 PR 追加）／案 C（`display/`）／`BuildMailContentViewUseCase` を S2 に含める |
| Q5 | AppContext の分割単位（2-4） | コンテキストごとのモジュール 9 つ。presenter の `AppContext.xxx_use_case()` の呼び出しは変えず、委譲のメソッドを残す | 呼び出し側も `AppContext.mailbox.xxx()` に変える（presenter・テスト・e2e の書き換えが大きい）／層ごとに分ける |
| Q6 | 段の順序（5 節） | 直列: S0（試走）→ S1（検査）→ S2 → S6 → S3 → S5a → S5b → S5c → S7 → S4・S8（S4 は独立）。理由は 5 節の表（`app_context.gd`・`login_use_case.gd`・契約名の重なり） | 影響の大きい S5・S3 を先にして、検査を各段に分けて入れる（許可リストは小さいが、移行中に新しい違反が入りうる）／S4 を S1 の直後に入れる |
| Q7 | 型なし `var` の検査の方法（2-5） | 自前の規則 V2（行単位の正規表現）。Godot の `UNTYPED_DECLARATION` は使わない | Godot の警告をエラーにする（関数の引数・戻り値も対象になる。件数は未計測）／V2 を引数・戻り値まで広げる |
| Q8 | ファイルの大きさの検査 F1（「増やさない」。3-3）を入れるか | 入れる（400 行。許可リスト 6 件。段の都合の増加は理由つきで更新してレビュー。`app_context.gd` は S7 で 400 以下にして外す） | 入れない（presenter の分割を見送る以上、数字だけ残る）／上限を 500 行にする |
| Q9 | 契約と実装の命名の揃え方（4-2） | 4-2 の表のとおり（契約 1・実装 2・login の 2 つを改名。`*_http_repository.gd` は命名表に足す） | 改名せず R1 を入れない／`*_http_repository` も `*_api_repository` に改名 |
| Q10 | `mst_` の命名の検査（N2）の「テーブル名の一覧」の置き場 | `check_dependencies.py` の定数 `MST_TABLES`（10 件。`docs/MASTER_DATA.md` は全テーブルを列挙していないので正にしない。Mst のモデルを足すとき定数も足す） | `docs/MASTER_DATA.md` を全テーブルの一覧に直し、そこから読む（md を機械で読むことになる）／N2 を入れず、命名表の規則だけにする |
| Q11 | 未使用のギルド購読（`subscribe_guild`・`unsubscribe_guild`。0 節 i）を、Toast の分割で消すか | 消さず、そのまま `ReverbClient` に移す（挙動を変えない純粋な移動） | 消す（外から呼ぶ箇所が無く、デッドコード。ただし toast.gd の冒頭に「将来の加入時に呼ぶ形を残してある」と書いてある） |
| Q12 | Reverb の接続の置き場（2-3） | notification コンテキストの data（`data/realtime/`）と UseCase | `core/data/` に置く（ギルドなど notification 以外の購読も同じ接続を使うため） |
| Q13 | 前後比較の静止画の合格基準（7 節） | ssim 0.99 以上（しきい値 0.99 は実測と矛盾しない（タイトル画面以外）。タイトル画面だけは未決（各段で揺れとして別報告した。#47 本文の提案「より低いしきい値か目視で扱う必要がある」）。10 節）。下回ったら目視 | 完全一致（揺れる画面は撮り方を決める）／目視のみ |
| Q14 | 許可リストの置き場と形式（3-1） | `tools/dependency_pending.txt`。`規則ID<TAB>パス<TAB>件数<TAB>理由` | Python の定数（サーバーと同じ。1 ファイルで完結するが、差分が検査の本体と混ざる） |
| Q15 | 許可リストの縮みを失敗にするか（3-1 の 3 つ目） | 失敗にする（件数の減少も増加も失敗。サーバーと同じ。F1 の減少だけは警告） | 警告にとどめる（段の PR が小さくなるが、リストが残りやすい） |
| Q16 | Reverb のチャンネル認証を `ApiClient` に通すか（2-3） | 通さない。`ReverbClient` が自分の `HTTPRequest` で行い、architecture.md 11 節に例外を 1 行書く（認証先が `/api` の外にあり、`ApiClient` は `/api` を含むベース URL に付けるため通せない） | `ApiClient` に絶対 URL の経路を足して通す（`core/data/http/` の変更。別の段） |
| Q17 | 規則 ID の接頭辞（3-2） | 付けない（P3・U1・U2・H1・V1・V2・F1・R1・N2。既存の ID と重ならないことは確認済み。他の設計 md の同名の記号とは別物と明記） | `ARC-` などの専用の接頭辞を付ける（検索で混ざらないが、出力と 9 節の表の ID が長くなる。既存の D1 などとも体系が分かれる） |
| Q18 | S0（試走）を S1 の前に必ず 1 回行うか（7-1） | 行う（静止画が撮れる環境の有無・揺れ幅・しきい値を、各段の前に知っておくため） | 行わず、S2 の最初の前後比較で兼ねる |

### 未解決・未確認
- **Reverb の実動作**（S3）: ヘッドレスの単体テストと e2e では通らない。`docs/DEVICE_CHECKS.md` の C8・N2（今は「未」）を実サーバー（Reverb 起動）で行う。
- **静止画の揺れ**（7 節）: 背景動画・時刻・月で、完全一致は期待できない。S0 の試走で決めた（10 節。しきい値 0.99）。描画できる環境が無ければ静止画の比較はできない（`E2E_RESULT` の値の比較に絞る）。
- **サニタイズ**（3-2）: 既存の検査がコメント・文字列を除いて読んでいるか、その関数を再利用できるかは未確認。
- **`.uid` ファイルの扱い**（4-2）: 改名したとき、Godot が `.uid` を張り替えるか、`git mv` で足りるかは未確認。
- **型なし `var` の Godot 警告の件数**（Q7）: 未計測。
- **F1 の行数のしきい値**（Q8）: 400 行で入れた（10 節）。のち 2026-12-15 に 500 行へ統一し固定した（これ以上緩めない。`.claude/architecture.md` の F1 の行）。
- **許可リストの件数**: 3-2 の件数は設計時の概算。S1 で検査の実装と一致するまで数え直した（例: H1 は 13 → 11）。
- **既存の client_design.md の注の網羅**（8 節）: S8 で `grep` して洗い出し、`home-player-info`・`free-diamond-item`・`login-bonus-calendar`・`mailbox`・`information`・`title-to-home`・`notification` に注を足した（10 節）。
- **domain 全体の辞書**（Q2）: 今回は受け渡しの面だけ。entities 内の辞書（`mail_list.gd` など約 15 ファイル）は残る。
- 見送った項目（1-4）の再検討は、S8 のあと、許可リストの残りと変更のしやすさを見て人が決める。

## 10. 実施結果（S8 時点）

確認事項（9 節）は、**設計の既定案のとおりに進めた**（各 PR の本文で確認できる範囲。人の回答があったという意味ではない）。各 PR の本文などで確かめられたのは Q1・Q3・Q4・Q5・Q6・Q8・Q10・Q11・Q14〜Q17。Q2・Q7・Q9・Q12・Q18 は PR 本文では確かめきれていない（結果は下の表と `.claude/implementation-history.md`）。Q13 だけは実測と照らした（上の Q13 の段）。範囲を絞る案（見送りの 6 項目は 1-4 のまま）を、S0（試走・PR なし）を除く 10 PR（S1・S2・S6・S3・S5a・S5b・S5c・S7・S4・S8）で行い、見た目・挙動は変えていない。

| 段 | PR | 結果 |
| --- | --- | --- |
| S1 | #46 | 許可リスト方式と規則 P3・U1・U2・H1・V1・V2・F1。許可リストの不整合を失敗にする規則 PL1 を足した（設計に無かった） |
| S2 | #47 | P3 6 → 0（`PrepareLoginBonusMasterUseCase` が進捗を自分で読む） |
| S6 | #48 | 命名の統一。R1・N2 を違反ゼロで追加 |
| S3 | #49 | Toast を表示だけにし、`ReverbClient`・`NotificationRealtimeRepository`・`StartRealtimeUseCase` を新設。H1・V2 → 0。ギルド宛の通知を未読にしない挙動を保つため、`ReverbClient` に `guild_notification_arrived` を足した（設計は `notification_arrived` だけ。2-3 の差分） |
| S5a | #51 | `UpdatedResources`・行の型 4 つ。U2 の 3 ファイルが消える |
| S5b | #52 | `SysPlayer`・`PlayerSnapshot`・`PlayerState` の型付け。ユニット・装備の保持をやめた（Q3） |
| S5c | #53 | `InformationItem` → `SysInformation`。U1 が空に、U2 は恒久の 1 件だけ |
| S7 | #54 | `app/modules/` の 9 モジュール。`app_context.gd` 592 → 383 行（F1 の行を削除） |
| S4 | #55 | `ErrorView` の可変 static を解消（V1 → 0） |
| S8 | この PR | md の最終整理（許可リストの確認・規約・実装履歴・既存設計の注） |

**許可リストの最終**: 5 行（`python3 tools/check_dependencies.py` の実測。違反 0 件、「許可リストで許容 5 件」）。恒久 1（U2 の `master_storage_repository.gd`）と見送り 4（F1 の presenter 4 件）だけで、設計の 5 節の S8 の残りと一致する。ユニット・装備の例外は無い。

**Q13（前後比較の基準）の実測**: しきい値 0.99 は実測と矛盾しない（タイトル画面以外）。タイトル画面だけは未決（各段で揺れとして別報告した。#47 本文の提案「より低いしきい値か目視で扱う必要がある」）。タイトル画面はトーストの位置で 0.91〜0.98 に揺れた（#48 の info のタイトルが 0.978。何も変えない main 同士でも最小 0.912）。それ以外は、#51〜#55 は最小 0.9987 以上、#49 は最小 0.998、#48 は「ほかの 40 枚は 0.99 以上」。

**設計から変わった点**: 上の表の PL1・`guild_notification_arrived`・H1 の初期値（13 → 実測 11）。`services` は Q4 の既定どおり改名せず、architecture.md の定義を実態に合わせた（`MailContentViewBuilder` を `BuildMailContentViewUseCase` で包むのは見送ったまま）。

**8 節の反映**: `.claude/architecture.md`（4 節を ADR 0009 の判断に、`services` の定義、許可リストの最終）・`.claude/coding-standards.md`・`.claude/implementation-history.md`（S1 の節と結果のまとめ）・既存の `docs/design/*/client_design.md` の注（`home-player-info`・`free-diamond-item`・`login-bonus-calendar`・`mailbox`・`information`・`title-to-home`・`notification`）を直した。用語集（Nexus）と ADR の追記は Nexus 側。

**残る未確認**: Reverb の実動作（`docs/DEVICE_CHECKS.md` の C8・N2 は実サーバーで行うまで「未」）。
