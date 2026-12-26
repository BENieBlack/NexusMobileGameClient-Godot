# アーキテクチャ設計

新しい画面・コンテキスト・API 呼び出しを追加するとき、コンテキストをまたぐ依存を書くとき、既存ファイルを新構成へ移すときに読む。
GDScript の書き方は [coding-standards.md](./coding-standards.md)、サーバー API の通信仕様は [api.md](./api.md)。

クライアントは、サーバー（`NexusMobileGameServer-Laravel`）と同じく**クリーンアーキテクチャと DDD（軽量版）**で作る。層は、モバイルの一般的な Clean Architecture に合わせた **presentation / domain / data の 3 層**。サーバーの規約（[サーバーの CLAUDE.md](../../NexusMobileGameServer-Laravel/CLAUDE.md)、同 `.claude/architecture.md`）と考え方を揃える。

- UseCase は 1 操作 1 つ。結果の型は UseCase ごとに持つ（共用しない）
- 他コンテキストは、相手の公開する契約（domain の公開 UseCase）か共有の EventBus だけを使う。相手の内部を直接参照しない
- 起きたことを伝えるだけなら EventBus（サーバーの Dispatcher に相当）
- 層の呼び名はサーバーに揃えない（サーバーは Laravel の Controller / UseCase / Service / Repository、クライアントは 3 層）。揃えるのは**コンテキスト名**と考え方
- `core/` と `contexts/` は `app/` を参照しない（サーバーの「packages は App を参照しない」に相当）。ただし presentation だけは、オートロード名（`AppContext` / `SceneRouter` / `Toast` / `EventBus`）の参照を許す（2 節）

## 1. 階層

```
res://
├── app/                          # 合成ルート（起動・DI・オートロード）
│   ├── app_context.gd            # 合成ルート（共有の依存・ApiClient の生成、モジュールの呼び出し、取得メソッドの委譲）
│   ├── event_bus_bridge.gd       # EventBus の中継（ApiClient・ReverbClient → EventBus）と受け手（session_expired など。EventBusBridge）
│   ├── modules/                  # コンテキストごとの組み立て（*_module.gd。core・master_data・auth・player・information・login・mailbox・notification・agreement と、共有の束 module_shared.gd）
│   └── scene_router.gd           # 画面遷移（旧 SceneManager）
├── core/                         # ゲーム非依存の基盤（HTTP・設定・Result 等。どこからも使える）
│   ├── domain/                   # result.gd, app_error.gd, event_bus.gd, json_reader.gd 等。models/（複数コンテキストが共有する行の型）
│   ├── data/                     # http/（ApiClient・ApiResult・ApiResponseClassifier = 応答の分類・ApiHeaders = ヘッダーの組み立て・DocumentUrl = 規約・お知らせの本文の URL の解決）, config/（ApiConfig）, clock/（SystemClock）
│   └── presentation/             # toast, error_view, error_messages 等の共通 UI（ローディング・エラーダイアログの部品は無い）。item_icon/（ItemIcon・生成物 ItemIconTable）、safe_area_margins.gd（ホームとログインボーナス画面が共有）、html_to_bbcode.gd（`HtmlToBbcode`。規約とお知らせの本文の HTML → BBCode。もとは agreement の presentation にあり、information と共有するため core へ移した）
├── master_data/                  # 読み取り専用の参照データ。コンテキストに属さない共有モジュール
│   ├── domain/                   #   mst の読み取りモデル、Repository の契約、同期 UseCase（バージョン確認・更新判定）
│   └── data/                     #   SQLite 接続、差分ダウンロード、ハッシュ管理、mst Repository の実装、version API 呼び出し
├── contexts/                     # サーバーの Domain/{Context} と同じ名前（master_data は含めない）
│   ├── auth/                     # sign_up / sign_in / refresh、トークンの保存、タイトル画面
│   │   ├── presentation/         #   title/（*.tscn と *_presenter.gd）
│   │   ├── domain/               #   entities/, use_cases/, repositories/（契約の基底クラス）
│   │   └── data/                 #   api/（呼び出しと応答の型）, local/（保存）, realtime/（notification の ReverbClient）, repositories/（契約の実装）
│   ├── agreement/                # 規約の取得・同意・本文の閲覧、規約画面と閲覧画面
│   ├── login/                    # POST /auth/login、ログインボーナス（カレンダー画面・状態取得・VIP の再受け取り）
│   ├── information/              # お知らせ（login の一覧の取り込み・一覧の取り直し・本文の取得・端末の既読・お知らせ画面。他コンテキストからは login が `ApplyLoginInformationUseCase`、player のホームが `HasUnreadInformationUseCase` を呼ぶ）
│   ├── mailbox/                  # メールボックス（一覧・既読・受け取り・一括受け取り・ロック、メール画面。player の公開 UseCase と master_data の mst_item だけを使う）
│   ├── notification/             # 通知（個人宛の通知の一覧・既読・すべて既読・通知画面。未読の状態はメモリだけ〔ファイルなし〕。player のホームが `HasUnreadNotificationUseCase`・`EnsureNotificationBadgeUseCase` を呼ぶ）
│   ├── player/                   # プレイヤーと所持データの読み取りモデル、ホーム画面（domain/services/ に表示専用の計算）
│   ├── settings/                 # 言語（ロケール）の保存・初期解決・切り替え、設定画面。サーバー API を呼ばない（サーバーに対応する Domain なし。client-localization client_design.md 2-3）
│   └── （今後: gacha / unit / equipment …）
├── qa/                           # QA の複製だけに入る通知の部品（error-report-to-slack。製品の複製には入れない）。層を持たず、error_report/ に RefCounted の純粋な部品（判定・マスク・許可リスト・組み立て・ゲート・頻度制限）を置く。製品のコードは参照しない（T1）
├── tests/                        # contexts/・master_data/・core/ をミラー（unit / integration / e2e）。qa/ のテストは tests/unit/qa/
├── assets/  addons/  data/  docs/
```

各コンテキストの 3 層（presentation / domain / data）は、中身が無い層は作らない。

## 2. 依存ルール

```
presentation ──▶ domain ◀── data（domain の契約を実装する）
```

| ルール | 内容 |
| --- | --- |
| 向き | presentation → domain ← data（data が domain の契約を実装）。**presentation は data を直接参照しない**。domain は presentation・data を参照しない |
| domain | `Node` / `HTTPRequest` / `FileAccess` / シーンに依存しない。`RefCounted` だけで書く。単体テストをエンジン起動なしの軽さで書けること |
| presenter | シーンのスクリプトは API・保存を直接呼ばず、UseCase だけを呼ぶ。UseCase の結果を表示に変える。domain の Repository 契約も持たない（規則 P3）。`HTTPRequest` などの通信・ファイルも使わない（規則 H1） |
| UseCase | 1 操作 1 つ。専用の結果型を返す。Repository は契約（domain）を通して使う |
| master_data | 下の 2-1 を参照。`contexts/*` → `master_data/domain` は読み取りのみ許可 |
| 他コンテキスト | 相手の domain の公開 UseCase、または core の EventBus だけを使う。相手の entities・契約・data は参照しない |
| core | contexts と app を参照しない（`core/presentation` はオートロード名の参照のみ可）。契約（core/domain）を定義し、contexts が実装して AppContext が結ぶ |
| contexts | `res://app/` のパス参照（`preload` / `load`）をしない。**presentation だけは**、オートロード名 `AppContext`（UseCase の受け取り）・`SceneRouter`（遷移）・`Toast` / `EventBus` の参照を許す。**domain / data は app を参照しない**。UseCase の組み立ては AppContext だけが行う |
| API 応答 | `data/api` で型付きオブジェクト（`*_response.gd`）に変換する（腐敗防止層）。null と欠落を同じに扱う規則（D3）はここに閉じ込める。domain に生の Dictionary を渡さない（受け渡しの面は規則 U1・U2 で検査。型は `core/domain/models/` に置く。`updated_resources` は S5a で `UpdatedResources` に、login の player 部分は S5b で `PlayerSnapshot`（`SysPlayer`・`TrxItem` など）に、`information_list` は S5c で `Array[SysInformation]` に移した。既存の違反は許可リストで棚上げし、型付きの値へ移して縮めた。残りは 9 節の許可リストの項）。応答の型・ローカル保存の実装は data に閉じ、domain には契約（基底クラス）だけがある |
| オートロード | 最小に保つ: `AppContext` / `SceneRouter` / `EventBus` / `Toast`。状態はオートロードに置かず、コンテキストの Repository が持つ。`Toast` は表示だけで通信を持たない（規則 H1。Reverb の接続・受信は notification の `data/realtime/ReverbClient`。`EventBus.toast_requested` を受けて出す）。**`AppContext._ready` では他のオートロードを呼ばない**（`EventBus` の購読登録のみ。通信・遷移・Toast は呼ばない）。デバッグ専用のオートロードは debug 用の置き場にする（9 節） |

### 2-1. master_data の位置づけ

`master_data/` は `contexts/` と同階層の**共有モジュール**で、コンテキストではない。読み取り専用の参照データ（`mst_*`）と、その同期（バージョン確認・更新判定・差分ダウンロード）だけを持つ。バージョン確認はマスター同期の一部として置き、`contexts/version` は作らない。

| ルール | 内容 |
| --- | --- |
| 構成 | `domain/`（mst の読み取りモデル、Repository の契約、同期 UseCase）と `data/`（SQLite 接続、差分ダウンロード、ハッシュ管理、mst Repository の実装、version API 呼び出し）。`mst_unit` など個別テーブルの Repository・読み取りモデルもここに置く |
| `contexts/*` → `master_data/domain` | **許可（読み取りのみ）**。各コンテキストは `master_data/domain` の公開 UseCase / Repository 契約を使う。`master_data/data` は参照しない |
| `master_data` → `contexts/*` | **禁止** |
| `master_data` → `core` | 使える（`ApiClient`・`ApiConfig`・`Result`・`AppError`・`EventBus`）。`core` は `master_data` に依存しない |
| ビジネスルール | 置かない（参照と同期だけ）。マスターを使った計算・判定は各コンテキストの UseCase が行う |
| ApiClient との循環 | core の契約（token / `master_hash` の供給）と `ApiClient` のシグナルと `EventBus`（`AppContext` が組み立てる `EventBusBridge` が中継。`master_update_required` の受け手は `master_data`）で解く |
| 層 | `master_data` も presentation / domain / data の 3 層の規則（2 節）に従う。UI は持たない |

依存方向は、スクリプトで検査する（9 節）。違反は設計の誤りとして直し、検査を緩めない。

## 3. 層ごとの責務

### core

| 層 | 置くもの |
| --- | --- |
| `core/domain/` | `Result`（成功/失敗の基底）、`AppError`（失敗の種別 `kind`・`error_code`・`message`・`retry_after`・メンテナンス情報）、`EventBus`（`session_expired`・`master_update_required`・`toast_requested`・`notification_received`・`app_error_shown` の 5 シグナル）、`JsonReader`（null と欠落を同一に扱う読み取り）、`Clock`（端末の現在時刻の契約。実装は `core/data/clock/SystemClock`）、`ServerDatetime`（サーバーの時刻文字列 `Y-m-d H:i:s`〔UTC〕を UNIX 秒に読む純粋関数。読めなければ -1）。API クライアントから見た契約（トークンの供給 `ApiAuthProvider`〔refresh の送信は `ApiClient` が持つ〕、`master_hash` の供給 `MasterHashProvider`）もここに置き、実装は contexts が持つ。`ItemIconResolver`（アイコンの絵のキーを決める純粋関数。絵が在るかは述語 `Callable` で受けるので `Texture2D` に依存せず、domain に置ける。D2）もここ。`EventBus` はオートロードで、`class_name` を付けない。依存チェック D2 は、`project.godot` の `[autoload]` に登録済みのオートロードだけ `core/domain` の Node 継承を許すので、登録しておく。`moon/`（背景の月の純関数 `MoonPhase`・`Hemisphere` と UseCase `GetBackgroundMoonUseCase`、表示値 `BackgroundMoonView`、デバッグ用の上書き `MoonOverride`）と `TimeZoneSource`（端末のタイムゾーンの契約。実装は `core/data/clock/SystemTimeZone`）もここ。`LocaleSource`（現在のエンジンのロケールを読み書きする契約。実装は `core/data/locale/SystemLocale`）・`LocaleCode`（ロケール表記を `ja`/`en` に正規化する状態なしの純粋関数）も、`Clock`/`SystemClock` と同じ形で置く（client-localization client_design.md 2-1）。UseCase は原則 `contexts/` に置くが、複数コンテキストが共有する表示専用のものは `core/domain/` に置いてよい。`models/`（login・mailbox・player が共有する行の型。`RefCounted`。`TrxItem`・`TrxWallet`・`TrxStamina`・`TrxDiamond` と、`updated_resources` の束 `UpdatedResources`〔種別ごとに「あるか」を持ち、キーがあれば上書き・無ければ現状維持を保つ〕、判定・整数化の `TrxRowValue`。置き場の理由: 送り手のコンテキストが受け手の型を作れない〔X1・Da1〕ので、受け渡しの型をどのコンテキストからも参照できる core に置く。client-architecture 2-2。`SysPlayer`・`PlayerSnapshot` は S5b、`SysInformation`〔お知らせ 1 件。`from_dict`・`parse_list`。旧 `InformationItem`〕は S5c で足した）|
| `core/data/` | `api/UpdatedResourcesResponse`（応答の `updated_resources` の辞書を `UpdatedResources` に変換する。メールとログインボーナスの `*_response.gd` が共有。null と欠落の規則 D3 を閉じ込める）、`http/ApiClient`（HTTP の窓口。送受信・401 の自動 refresh・エラー記憶。分類とヘッダーは下の 2 つに委譲）、`http/ApiResponseClassifier`（HTTP の結果を `ApiResult` に分類する状態なしの純関数）、`http/ApiHeaders`（リクエストヘッダーの組み立てと `X-Master-Update-Required`・`Date` などの読み取り。状態なしの純関数）、`http/ApiResult`（通信結果の値）、`http/HttpDate`（`Date` ヘッダーの解釈）、`clock/SystemClock`（端末時計。デバッグ用に `skew_seconds`）、`config/ApiConfig`（ベース URL・配信ホスト・Reverb の接続先と認証 URL。環境変数 `NEXUS_*` → `project.godot` の `[nexus]` → 既定値の順）、`config/TransportPolicy`（製品は https / wss のみの純粋関数。`allow_insecure_default()` = `OS.is_debug_build()` の唯一の定義。`ApiClient._send_http` の冒頭と `ReverbClient` の接続前・認証前が呼び、`MasterBaseUrl` も同じ定義を呼ぶ。設計: release-transport-security） |
| `core/presentation/` | `HtmlToBbcode`（規約・お知らせの本文用。状態なしの純関数）、`Toast`（オートロード。トーストの表示だけ。通信を持たない）、`ErrorView`（エラーの表示）、`ErrorMessages`（エラー種別ごとの表示文言の共通部分）などの共通 UI。ローディング・エラーダイアログの共通部品は無い。`item_icon/`（`ItemIcon` = アイコンの共通部品。`ItemIconTable` = 絵の `preload` 表で、`tools/icons/generate_icons.py` が作る生成物。置き場と手順は `docs/ASSETS.md`）、`NumberText`（桁区切り）、`OverlayHost`（画面に重ねる部品の共通の入れ物。下の「OverlayHost」） |

#### OverlayHost（`core/presentation/overlay_host.gd`）

画面に重ねる部品の共通の入れ物（規則は [coding-standards.md](coding-standards.md)「画面に重ねる部品」）。持つのは、全面の入力遮断（`mouse_filter = STOP`）・暗幕の型（`DimType`: `ACTION` 暗幕あり、`FULLSCREEN` 暗幕なし・閉じるボタンと戻るだけ、`HINT` 暗幕なし・全面タップとタイマーで閉じる）・排他の切替・Android の戻る操作・通信中に閉じてよいかのゲートだけ。後始末（再取得・応答を捨てる・`queue_free`）は各部品が持ち、ホストは `closing`（直前）・`closed`（直後）で知らせる。autoload・contexts は参照しない（A1）。**適用済み**: ホーム（ポップアップ・HINT）・お知らせ本文（FULLSCREEN）・規約閲覧（FULLSCREEN）・メール（詳細・結果・確認の 3 部品・ACTION。最後の適用。状態〔`overlay_kind`・`_detail_mail`・`_dirty` など〕は `MailboxOverlayFlow` に残し、ホストの `opened`・`closed` で更新する。切り替え〔詳細・確認→結果〕は flow の「切り替え中の印」で、`closed` での取り直しを抑える。設計は `docs/design/mailbox/client_design.md` 1-8）。

- 型と定数: `DimType`（`ACTION`・`FULLSCREEN`・`HINT`）、`DIM_COLOR`（暗幕の色。`Color(0, 0, 0, 0.6)`）。`auto_close_sec` は 0 より大きければ開いてからその秒数で自動で閉じる（`HINT` 用）。タイマーもタップ・戻ると同じく `can_close` を見て、閉じてはいけない間は数え直す。遷移中に切れたら保留し、`is_leaving` が解けたときに閉じる
- 入力の扱い: 閉じるタップは実マウス左の押下とタッチの押下。タッチ由来のエミュレートされたマウス（`DEVICE_ID_EMULATION`）は無視し、押下は `accept_event()` で背面へ抜けさせない。**実機の動作は未確認**。再入は、`closing` 中の `open`・`close`・`request_close` を無視する。`closed` の受け手が `open(c)` を呼ぶと c は開き、外側の `open(b)` は false を返す。ゲートの Callable の束縛先が解放済みなら「閉じてよい」として扱う。部品を `remove_child` して戻さず解放もしないと、見えないままホストが開いたままになる（前提外。呼び出し側が `close()` する）。tree の外では `open()` が false（tree に入ってから開く）
- API: `register(kind, control, dim_type, can_close, auto_close_sec)` / `open(kind) -> bool` / `close() -> bool`（部品自身の判断。ゲートを見ない）/ `request_close() -> bool`（ゲートを見る）/ `is_open()` / `current` / `is_leaving` / `is_input_blocked()` / `has_dim()` / `is_auto_close_pending()` / `handle_back_request() -> bool` / シグナル `opened`・`closing`・`closed`
- 使い方: ① 画面の `.tscn` に `OverlayHost`（全面）を置き、部品をその子にする ② `_ready` で `host.register(&"detail", part, OverlayHost.DimType.ACTION, _can_close)` ③ `host.open(&"detail")`。戻る操作は `_notification` で `handle_back_request()` を呼び、`false` のときだけ画面の「戻る」へ流す
- テスト: `tests/unit/core/presentation/overlay_host_test.gd`

### contexts/{context}

| 層 | 置くもの | 備考 |
| --- | --- | --- |
| `presentation/{screen}/` | `.tscn` と `*_presenter.gd` | UI 制御とシグナル接続だけ。業務の判断はしない。UseCase だけを呼ぶ |
| `domain/entities/` | サーバー状態の読み取りモデル、クライアント固有の状態（セッション・再試行など） | サーバーの項目名に合わせる。基底は `RefCounted`（既定）。`Resource` は下の基準を満たすときだけ |
| `domain/services/` | **表示専用の計算・整形の部品**（結果をサーバーへ送らず、保持データも書き換えない）。多くは状態を持たない静的関数（例: `player/domain/services/` の `StaminaRecovery`・`DiamondTotal`・`CoinAmount`）。例外として、Repository の**読み取り**を使う整形部品も置く（`MailContentViewBuilder`・`LoginBonusStageMasterReader`。`MailContentViewBuilder` は UseCase〔`ReceiveMailUseCase`・`ReceiveAllMailUseCase`〕も presenter〔`mailbox_presenter.gd`〕も持つ）。**サーバーの Service（DB 操作を含む業務ロジック）とは別物**（呼び名は揃えない）。採用の条件は 4 節 | `Node` などに依存しない。UseCase が呼ぶ（`MailContentViewBuilder` は現状 presenter が `AppContext` から直接受け取っている。規則 P3 の対象外の既存の形） |
| `domain/use_cases/` | `*_use_case.gd` と、必要なときだけ結果の型 `*_result.gd` | 入口は `handle()`。1 操作 1 つ。成否だけなら `Result` をそのまま返す。値を返すときだけ専用の結果型（UseCase ごと。共用しない）。`await` してよい |
| `domain/repositories/` | Repository の**契約**（基底クラス）。テストで偽物に差し替える Repository にだけ作る | メソッドは `push_error("未実装")` を持つ。UseCase はこの型で受ける |
| `data/api/` | API 呼び出しの部品と、項目の多い API 応答の型（`*_response.gd`） | 応答を型付きに変換し、null と欠落（D3）を処理する。`ApiClient` を使う |
| `data/local/` | ローカル保存の部品（ファイル・SQLite・設定） | |
| `data/realtime/` | リアルタイム通信の部品（notification の `ReverbClient` = WebSocket の接続・再接続・チャンネル認証の流れ。`Node`。`AppContext` の子として置く。`ReverbProtocol` = Pusher メッセージの解析と組み立て〔`data` の二重デコード・認証応答の解析・subscribe / unsubscribe / pong の JSON・イベント名の判定。状態なしの純関数で、送信とログは `ReverbClient` が行う〕、`ReverbChannelAuth` = チャンネル認証の POST の送信と応答待ち・世代の管理〔`RefCounted`。HTTPRequest は `ReverbClient` の子として足す。旧い応答は世代で捨てる〕、`ReverbChannelSubscription` = チャンネル認証の応答の解釈（成功・失敗・警告）と購読の送信〔`RefCounted`。個人チャンネル・ギルドチャンネルの両方。`_ws`・`_socket_id` など接続状態は `ReverbClient` 側に残り、`host`（`ReverbClient`）経由で読み書きする〕、`ReverbReconnect` = 再接続・再開の判断と状態〔`RefCounted`。試行回数・待機・`HaltReason`・上限 5 回と間隔 3 秒。接続・切断は `ReverbClient` が行う〕） | 受け取った通知は自分のシグナルで出し、`EventBus` へは出さない（`EventBusBridge` が中継する）。契約 `NotificationRealtimeRepository` の実装（`data/repositories/notification_realtime_api_repository.gd`）が使う。**画面復帰（`NOTIFICATION_APPLICATION_RESUMED`）は `ReverbClient` 自身が `_notification` で受け**、再接続が上限で止まっていたら再開して自分のシグナルで知らせる（未読の点の確認と、最新のアクセストークンの受け渡しは `EventBusBridge` が受けて行う。`ReverbClient` はトークンを値で受け取るだけ。設計: notification 5-5）。テスト用の差し替え口: WebSocket は `ReverbSocket`（`WebSocketPeer` の薄い包み）を `socket_factory`、認証の POST を `auth_post_sender` で渡す。製品のコードは設定しない |
| `data/repositories/` | 契約の実装（`*_api_repository.gd`、`*_http_repository.gd`、`local_*_repository.gd`） | `ApiResult` を `AppError` に直して `Result` で返す |

**`Resource` か `RefCounted` か**: 既定は `RefCounted`。`Resource` は、`.tres` / `ResourceSaver` / `@export` を**実際に使う**ものだけ。
- `Resource`: 上記を使うデータ。entities は、既存 models（現状はすべて `RefCounted`）を `Resource` に変えず、必要が出たものを都度判断する
- `RefCounted`: API 応答の型、メモリのみの読み取りモデル、UseCase の結果、`AppError`、契約、クライアント固有の状態
- どちらでも domain は `Node` / `HTTPRequest` / シーンに依存しない（`Resource` は `RefCounted` の派生）

**軽量化の指針**（3 層は維持する）:
1. 契約（基底クラス）は、テストで偽物に差し替える Repository にだけ作る
2. 成否だけの UseCase は `Result` をそのまま使い、専用の `*_result.gd` を作らない
3. API 応答の型（`*_response.gd`）は、項目の多い login・version だけに作る。他は最小限にする（小さい応答は data の中で値に取り出す）

### app

| ファイル | 責務 |
| --- | --- |
| `app_context.gd`（オートロード） | 起動時に ApiClient を作り、`modules/` の各モジュール（`RefCounted`。`build(shared)` でそのコンテキストの Repository 実装・UseCase を作り、取得メソッドを持つ）を依存の向きの順（settings → core → master_data → auth → player → information → login → mailbox → notification → agreement。`settings` は言語〔ロケール〕の確定が目的で、`ApiClient` より前に作る。client-localization client_design.md 2-5）に作って結ぶ唯一の場所。共有の依存（`ApiClient`・時計・保存先・マスターの保存実装・先に作ったモジュール）は `module_shared.gd`（`ModuleShared`）の束で渡す。取得メソッドは各モジュールへの 1 行の委譲で、presenter の呼び出しは変わらない。presenter へ UseCase を渡す（`AppContext.login_use_case()` のような取得メソッド。presenter はオートロード名で参照する）。EventBus の購読（受け手）の登録と、`ApiClient` のシグナル（`session_expired` / `master_update_required`）・`ReverbClient` のシグナル（`notification_arrived` → `toast_requested` → `notification_received` の順。ギルド宛は `toast_requested` だけ）の `EventBus` への中継、Reverb 再開の配線は、`app/event_bus_bridge.gd`（`EventBusBridge`。`AppContext` が組み立てて `connect_all()` し、`_exit_tree` で `disconnect_all()` する）が持つ。`ReverbClient` は `ApiClient` と同じく子 Node で、`_ready` では接続せず中継の登録だけ。`_ready` では他のオートロードを呼ばない |
| `scene_router.gd`（オートロード） | 画面遷移。遷移先はコンテキストの presentation のシーン。presenter が `SceneRouter.goto_*()` で呼ぶ |

## 4. 3 層にした理由と、DDD を軽量にする方針

**3 層（presentation / domain / data）の理由**: モバイルアプリの一般的な Clean Architecture の呼び名に合わせ、読む人・ライブラリ・事例の知識をそのまま使えるようにした。サーバーとは**コンテキスト名を揃え、層の呼び名は揃えない**（サーバーは Laravel の Controller / UseCase / Service / Repository。クライアントには Controller も DB トランザクションも無い）。UseCase は domain に置き、API・保存の実装は data が domain の契約を実装して受け持つ。

**DDD を軽量にする方針**:


サーバーが正で、クライアントはビジネスルールを持たない。重い DDD（豊富な不変条件、値オブジェクトの網羅、集約の設計）を持ち込むと、サーバーの規則を二重に書いて食い違う。次の範囲に絞る。**この方針は、クライアントの構成見直し（client-architecture。ADR 0009）のあとも変えない**。見直しで足したのは、規約を守らせる検査（許可リスト方式。9 節）と、共有の行の型（下の表）だけ。

| 項目 | 方針 |
| --- | --- |
| コンテキスト名 | サーバーの `Domain/{Context}` に揃える。対応が一目で分かり、設計書（サーバー側 `docs/design/`）を引きやすい。**`master_data` は対応する Domain なし**。サーバーの Version（バージョン確認 API）と `mst_*`（各機能のマスター）を、クライアントでは 1 つの共有モジュール `master_data/` にまとめる |
| エンティティ | **サーバー状態の読み取りモデル**が中心。サーバーの項目名・型に合わせ、独自の計算・判定を足さない。計算が要る表示は entities に足さず、下の「ドメインサービス」の例外に置く |
| テーブル名への揃え方 | **複数のコンテキストが共有する行の型だけ**、サーバーのテーブル名に揃えて `core/domain/models/` に置く（`SysPlayer`・`TrxItem`・`TrxWallet`・`TrxStamina`・`TrxDiamond`・`SysInformation`、束の `PlayerSnapshot`・`UpdatedResources`）。送り手のコンテキストが受け手の型を作れない（X1・Da1）ため、辞書でなく型で渡すための置き場。**Repository のテーブル単位の分割（1 テーブル 1 Repository）と UseCase ごとの結果型の分割はしない**（クライアントはテーブルを書き込まず、login 応答の写しをメモリに持つだけで、利益が小さいため。判断は ADR 0009）。再検討の条件は ADR 0009 の「見送り」の表 |
| 集約・不変条件 | **クライアント固有の状態**（画面遷移・再試行の段階・セッション・冪等キー）に限る。例: タイトルの段階（MASTER / AUTH / LOGIN）と失敗した段階の記憶 |
| 値オブジェクト | 必要になった時点で足す。最初から作らない |
| ドメインサービス | **原則採用しない。例外**: 表示専用の計算・整形（F9 の例外。home-player-info の「スタミナの自然回復の表示」と「ダイヤの合算」、mailbox の本文の整形、login のマスターの読み分け）に限り、`contexts/{context}/domain/services/` に置いてよい。条件は、結果をサーバーへ送らず保持データも書き換えないこと・計算はサーバーの式と一致させる単体テストがあること・Repository は読み取りだけ使うこと。ルールの判定（サーバーが決めること）は置かない。サーバーの Service とは別物（改名しない。client-architecture 2-6 の案 A） |
| ドメインイベント | 他コンテキストへの通知は `EventBus` のシグナルで足りる。独自のイベント基盤は作らない |

迷ったときは「サーバーが決めることか」で判断する。サーバーが決めることは、クライアントでは表示用の読み取りモデルにとどめる。

## 5. リクエスト（画面操作）の流れの例

タイトル画面での、マスターデータ確認 → 認証 → ログインを通してたどる（設計は `docs/design/title-to-home/client_design.md`）。

```
presenter     auth/presentation/title/title_presenter.gd          段階（MASTER → AUTH → LOGIN）を await で直列に進める
UseCase       master_data/domain/use_cases/check_master_data_use_case.gd
              auth/domain/use_cases/authenticate_use_case.gd
              login/domain/use_cases/login_use_case.gd
契約          auth/domain/repositories/auth_repository.gd          （基底クラス。メソッドは「未実装」）
実装          auth/data/repositories/auth_api_repository.gd       sign_in / sign_up と署名
変換          login/data/api/login_response.gd                    API 応答 → 型付きオブジェクト（項目の多い login のみ。null と欠落をここで処理）
HTTP          core/data/http/api_client.gd               送受信・401 の refresh（分類は api_response_classifier.gd、ヘッダーは api_headers.gd）
保存          auth/data/repositories/local_auth_token_repository.gd
```

1. `title_presenter` が `AppContext` から UseCase を受け取り、段階 1 で `check_master_data_use_case.handle()` を `await` する。失敗でも次へ進み、通知だけ出す
2. 段階 2 で `authenticate_use_case.handle()`。UseCase は `AuthRepository`（契約）の `sign_in()` / `sign_up()` を呼び、10002 / 10004 の切り替えという**操作の規則**を持つ。署名・HTTP は知らない
3. 実装の `auth_api_repository` が `ApiClient.request(...)` を呼ぶ。`ApiClient` は 401 なら refresh して 1 回だけ再送する。refresh に使うトークンは、core が定義した契約を auth の `local_auth_token_repository` が実装して供給する（core は auth を参照しない）
4. `auth_api_repository` が応答からトークンを取り出し（項目が少ないので専用の応答型は作らない）、失敗なら `ApiResult` を `AppError`（種別つき）に直して `Result` で返す
5. UseCase が成功時にトークンを `local_auth_token_repository` に保存し、`Result` を返す
6. 段階 3 で `login_use_case.handle(idempotency_key)`。`login_api_repository` が `POST /auth/login` を送り、`login_response` に変換する。UseCase は、プレイヤー・所持データを `player` コンテキストの公開 UseCase（`apply_login_data_use_case`）に渡し、ログインボーナスの受取結果（`login_bonus_list`）と段の進捗（`login_bonus_calendar`・`vip_login_bonus_calendar`）は自コンテキストの `LoginBonusStateRepository` に保持する（`replace` / `replace_calendars`。list・receive の応答でも段の進捗を置き換える。`clear` でセッション破棄時に両方消す）
7. presenter は `Result` の成否で、エラー文と「再試行」を出す（`core/presentation` の共通表示を使う）か、オートロード名 `SceneRouter` で次の画面へ進む（presenter が UseCase を受け取る `AppContext`、`SceneRouter` は、presentation にだけ許すオートロード名での参照。2 節）
8. refresh が失敗してセッションを破棄するときは、`ApiClient` が自分のシグナル `session_expired` を出し、`EventBusBridge`（`AppContext` が組み立てる）がそれを `EventBus.session_expired` に中継する（`core/data` はオートロード名を参照しない。依存チェック A1）。`auth`（トークン）・`player`（所持データ）・`login`（ログインボーナス）が受け手になり、状態を空にする（受け手の登録は `EventBusBridge`）。`master_data` は `session_expired` を受けない（マスターは端末のもので残す）。受けるのは `master_update_required` だけ。`ApiClient` はこれらを直接呼ばない

**`ReverbClient` のシグナルも同じ形**（S3 で Toast の直接発行の例外をなくした）: Reverb で受けた個人宛の通知は `ReverbClient.notification_arrived(title, body, type)` で出て、`EventBusBridge` が `EventBus.toast_requested(title, body, type)`（`Toast` が表示する）→ `EventBus.notification_received(type)` の順に出す。ギルド全員宛（`guild_notification_arrived`）は `toast_requested` だけで、未読にしない。`notification_received` の受け手は `EventBusBridge`（`notification` のメモリを「未読あり」にする）と `HomePresenter`（点を付け直す。`EventBusBridge` の購読が先）。**再接続が上限で止まったあとの再開は、`ReverbClient` が復帰を自分で受けて始め、再開したときのシグナルを `EventBusBridge` が受けて未読の点の確認（`EnsureNotificationBadgeUseCase`）を呼ぶ**（`ReverbClient` は UseCase・`EventBus`・オートロード名を参照しない。依存チェック A1）。購読の開始は `StartRealtimeUseCase`（タイトルの完了時）、停止は `EventBusBridge._on_session_expired` が契約 `NotificationRealtimeRepository.stop()` を呼ぶ。

マスターデータの更新要求（`X-Master-Update-Required`）も同じ形で、`ApiClient` が自分のシグナル `master_update_required` を出し、`EventBusBridge` が `EventBus.master_update_required` に中継して、`master_data` が受ける。

## 6. 命名

| 種類 | ファイル名 | class_name の例 |
| --- | --- | --- |
| UseCase | `*_use_case.gd` | `LoginUseCase` |
| UseCase の結果（値を返すときだけ） | `*_result.gd`（`Result` を継承） | `CheckMasterDataResult` |
| presenter | `*_presenter.gd` | `TitlePresenter` |
| Repository の契約（domain） | `*_repository.gd` | `AuthRepository` |
| Repository の実装（保存） | `local_*_repository.gd` | `LocalAuthTokenRepository` |
| Repository の実装（API） | `*_api_repository.gd` | `AuthApiRepository` |
| Repository の実装（HTTP で本文を取る） | `*_http_repository.gd`（API の呼び出しではない。お知らせの本文・規約の文書） | `InformationBodyHttpRepository` |
| API 応答の型（項目の多いものだけ） | `*_response.gd` | `LoginResponse` |
| エンティティ | 名詞（サーバーのモデル名に寄せる） | `Player`, `LoginBonus` |

- 1 ファイル 1 クラス。`class_name` にはファイル名のパスカルケースを付ける
- **契約と実装の対応（規則 R1）**: 契約が `foo_repository.gd` なら、実装は `local_foo_repository.gd`・`foo_api_repository.gd`・`foo_http_repository.gd` のどれか（名前だけで「どの契約の実装か」が分かる）。例: `MasterStorageRepository` ↔ `LocalMasterStorageRepository`、`NotificationRepository` ↔ `NotificationApiRepository`、`LoginBonusStateRepository`（メモリ上の受取結果と段の進捗）↔ `LocalLoginBonusStateRepository`。同じコンテキストのマスター用の `MstLoginBonusRepository`・API 用の `LoginBonusCalendarRepository` とは名前で区別する
- **`mst_` はマスターのテーブル専用（規則 N2）**: `master_data/` の `mst_*.gd`（契約の `mst_*_repository.gd` を除く）は、マスターのテーブルの行を表すモデルだけ。検索結果の状態・行の読み出し部品など、テーブルでないものには付けない（`LookupStatus`・`LoginBonusLookup`・`MasterRowReader`）。テーブル名の一覧は `tools/check_dependencies.py` の `MST_TABLES`（Mst のモデルを足すときは、ここにも足す）
- **例外: オートロードのスクリプト（`EventBus` / `AppContext` / `SceneRouter` / `Toast`）には `class_name` を付けない**。オートロード名と同じ `class_name` は Godot 4 で「Class hides an autoload singleton」エラーになる。呼び出し側はオートロード名で参照する
- 型付き変数を使う（契約の型で受ける: `var _repo: AuthRepository`）
- 識別子は英語、コメントは日本語（[language.md](./language.md)）

## 7. GDScript での契約（interface が無い）

GDScript に interface が無いので、契約は**基底クラス**で表す。

```gdscript
# contexts/auth/domain/repositories/auth_repository.gd
class_name AuthRepository
extends RefCounted

func sign_in(_device_id: String) -> Result:
	push_error("未実装: AuthRepository.sign_in")
	return null
```

- 実装は `extends AuthRepository` でメソッドを上書きする
- UseCase は `AuthRepository` 型の変数で受け、AppContext が実装を渡す。テストでは偽の実装を渡す
- 契約・結果の型は、他の層の `class_name` を `preload` せず**型注釈**で参照する。`preload` どうしの循環を作らない（依存チェックで `preload` の循環も検出する）
- ファイルの移動・改名: Godot 4.4 以降（本プロジェクトは 4.7）は `.gd` の隣に `.gd.uid` がある。**`git mv` で `.gd` と `.gd.uid` を一緒に動かす**。エディタ外で動かしたら、`[autoload]`・`preload`・`load` のパス文字列を grep で直す（`.tscn` の `ext_resource` は uid で解決される）

## 8. 移行（完了）

旧構成（`scenes/` と `scripts/` の managers / services / models / repositories / tests）から新構成への移行は、タイトル〜ホームの機能（`docs/design/title-to-home/client_design.md`）で完了した。**旧構成は削除済み**で、`scenes/` と `scripts/` は存在しない。旧オートロード（`UserDataManager` / `SceneManager` / `AuthService` / `MasterDataManager` / `ToastManager`）も廃止した。

### 旧構成からの行き先（記録）

| 旧 | 新 |
| --- | --- |
| `scripts/services/api_client.gd` / `api_result.gd` | `core/data/http/` |
| `scripts/config/api_config.gd` | `core/data/config/` |
| `scripts/utils/json_reader.gd` | `core/domain/json_reader.gd` |
| `scripts/services/auth_service.gd` | `contexts/auth/domain/use_cases/authenticate_use_case.gd` と `data/`（`repositories/auth_api_repository.gd`、`api/` の署名） |
| `scripts/managers/user_data_manager.gd` | トークンは `contexts/auth/data/repositories/local_auth_token_repository.gd`、所持データは `contexts/player/`、ログインボーナスは `contexts/login/` |
| `scripts/managers/master_data_manager.gd` / `scripts/repositories/mst_*` / `scripts/models/mst/*` | `master_data/`（`Mst*` の読み取りモデルと Repository、同期 UseCase） |
| `scripts/models/sys/*`・`trx/*` | `agreement` の `SysAgreement`、`player` の `PlayerState`（S5b で型付き。`SysPlayer`・`TrxItem` などを保持。ユニット・装備は保持しない）。使われなくなった旧モデルは削除 |
| `scenes/title/` `agreement/` `login_bonus/` `home/` | `contexts/{auth,agreement,login,player}/presentation/<画面>/`（`*.tscn` と `*_presenter.gd`） |
| `scenes/api_test/` | `debug/api_test/`（エクスポート除外） |
| `scripts/managers/scene_manager.gd` | `app/scene_router.gd` |
| `scripts/managers/toast_manager.gd` | `core/presentation/toast.gd` |
| `scripts/tests/*` | `tests/unit/`（`core/` と `contexts/` をミラー） |

### これからのルール

- 新しい機能は最初から新構成で書く。`scenes/` や `scripts/` を作り直さない
- 旧構成のディレクトリ（`scripts/` `scenes/`）が戻ったときは、依存チェックでなく `make check-release`（`tools/prepare_release_project.py`）が、未分類のトップレベルとして失敗にして検出する（依存チェックは対象のディレクトリ以外を読まない。ルール O1 は廃止）
- ファイルを動かす・改名するときは、`.gd` と `.gd.uid` を `git mv` で一緒に動かす（7 節）。動作を変えない移動だけの PR と、機能変更の PR は分ける
- 状態をオートロードに持たせない。持ち主は各コンテキストの Repository 1 つ（2 節）

## 9. debug 用の置き場とツール

- e2e ドライバー・`api_test` など開発専用のものは `debug/`（または `tests/e2e/`）に置き、製品ビルドに入れない。現状、e2e ドライバー（`debug/e2e_driver.gd`）は `project.godot` の `[autoload]` の最後に `E2EDriver` として登録してあり、`--e2e` 系の引数が無ければ何もしない。Godot 4.7 は autoload への機能タグ（debug など）を条件として扱わないので、除外は「製品用の複製」で行う: `make release-project`（`tools/prepare_release_project.py`）が `debug/`・`tests/`・`addons/gdUnit4/`・開発用ファイルを除いた複製を `build/release-project` に作り、その `project.godot` から E2EDriver の autoload と gdUnit4 のプラグインを外す。元の `project.godot` は変えない。複製に除外先への参照や、複製に実在しない `res://` の参照が残っていれば終了コード 1。複製に含めるかは許可リスト方式で、リポジトリのトップレベルと `addons/` 直下は `tools/prepare_release_project.py` の `INCLUDE` / `EXCLUDE`（アドオンは `ADDONS_INCLUDE` / `ADDONS_EXCLUDE`）のどちらかに分類する。新しいトップレベルのディレクトリ・ファイル・アドオンを足したら、ここに分類する（忘れると未分類として `make check-release`（CI）が失敗する）。`make check-release` は複製をヘッドレスで起動し、ロードエラーが無く E2EDriver が動かないことを確かめる（`make check` に含まれる）。多重防御として、ドライバーは debug ビルドでなければ引数があっても無効
- `tests/` と `debug/` は `app/` の参照を許す（e2e は AppContext を通して動かす）。ただし `contexts/` と `core/` からは参照しない
- `qa/` は QA 専用の通知の部品の置き場（設計: `docs/design/error-report-to-slack/client_design.md` 3 節）。`prepare_release_project.py` の `EXCLUDE` に分類してあり、製品の複製には入らない（QA の複製だけ別のツールが丸ごと足す）。製品のコードが `qa/` を参照すると、依存方向チェックの T1（パス・`class_name`・オートロード名のどれでも）と、製品の複製の検査（`FORBIDDEN_REFS` と `--verify-no-qa`。終了コード 10）の両方で落ちる。`qa/` は `tests/`・`debug/` と同じく参照元としては検査しないが、V1・V2・F1・N1・L1 は効く。`qa/` から `contexts/`・`master_data/` のファイル・クラスは参照しない（意図した例外は、設計 3-4 の M1 の `AppContext` のオートロード名の呼び出し 1 つ）
- **QA のエラーダイアログ（`qa/error_report/report_dialog.tscn`）は、`coding-standards.md`「画面に重ねる部品」の規則 1・3・7 の例外**（設計 2-2。人の回答 H-14・H-17）。規則 1（画面と同じ `.tscn` の子）: ダイアログはどの画面にも属さないので、オートロード `QaErrorReporter` の `CanvasLayer` に置く（`Toast` と同じ位置づけ）。規則 3（presenter 側でも背面の操作を止める）: 画面の presenter はダイアログの存在を知らない（知らせると製品のコードに通知の部品への参照が入る）ので、全面の `OverlayHost`（`STOP`）だけで止める。規則 7（`z_index` を使わず `.tscn` の子の並びで決める。トーストが最前面）: `CanvasLayer.layer = 101` で **`Toast`（100）より上**に置く（画面と全ての重ねる部品の上。トーストはダイアログの下に隠れる）。それ以外の規則（2 排他・4 暗幕なし〔FULLSCREEN〕・5 投稿中は閉じない・6 戻る操作は案 A・8 SESSION_EXPIRED で先に閉じる）は規約どおり。設計書の本文には「layer 90（`Toast` の下）」とあるが、H-17 の回答は 101 以上で、回答を優先する（設計書は後で直す）

ツール（導入済み。コマンドは [CLAUDE.md](../CLAUDE.md) のコマンド表）:

| 種類 | 内容 | 実行 |
| --- | --- | --- |
| 依存方向チェック | `tools/check_dependencies.py`（Python 標準ライブラリのみ）。`app/ core/ master_data/ contexts/ tests/ debug/ qa/` の `*.gd` を対象に、`preload` / `load` / `extends` の `res://` パス、`class_name` の使用、`[autoload]` 名の参照を読み、違反を `パス:行: [ID] 内容` で出して終了コード 1 にする。対象外のトップディレクトリの `*.gd` は検査せず、「検査対象外 N ファイル」として数だけ表示する（`addons` `tools` `reports` `build` は走査しない）。抑止コメントは用意しない。単体テストは `tools/tests/` | `make check-deps` |
| gdlint / gdformat | gdtoolkit 4.5.0（`tools/requirements.txt`、`.venv-tools/` に入れる）。設定は `.gdlintrc`（命名は 6 節と coding-standards.md のとおり snake_case / PascalCase）。対象は新構成のディレクトリだけ | `make lint` / `make format-check` / `make format` |
| テスト | **GdUnit4**（v6.2.3。`addons/gdUnit4/` は git に入れず、`tools/install_gdunit4.sh` が版とコミット SHA を固定して取得する。`make setup-tools` / `make test` が自動で呼ぶ）。Godot 4.7 に対応し、CLI でヘッドレス実行と JUnit XML 出力ができるため採用。`tests/` に `contexts/` `master_data/` `core/` をミラーして置く。domain と UseCase は Repository の偽実装で単体テストを書く。結果は `reports/`（git 管理外） | `make test` / `make test-quiet` |

依存方向チェックのルール ID（2 節・2-1・6 節の規則に対応）:

| ID | 内容 |
| --- | --- |
| D1 | domain は presentation・data を参照しない |
| D2 | domain はエンジン依存（Node 系の継承、`HTTPRequest` / `FileAccess` / `DirAccess` / `PackedScene` / `SceneTree`、`get_tree()`、`.tscn` の `preload` / `load`）を持たない。オートロードのスクリプトは Node 継承が必須なので対象外 |
| P1 | presentation は data を参照しない |
| P2 | presentation が参照できる他コンテキストは `domain/use_cases/` だけ |
| Da1 | data は presentation と他コンテキストを参照しない |
| X1 | コンテキスト間は相手の `domain/use_cases/` だけ参照できる |
| M1 | contexts は `master_data/data` を参照しない（`master_data/domain` だけ可） |
| M2 | `master_data` は contexts と app を参照しない |
| C1 | core は contexts・master_data・app を参照しない |
| A1 | `res://app/` のパス参照は contexts・master_data・core から禁止。オートロード名の参照は presentation（と `core/presentation`、app、tests、debug）だけ |
| L1 | `[autoload]` のスクリプトは `class_name` を宣言しない |
| N1 | 命名: `*_use_case.gd` は `domain/use_cases/`、`*_presenter.gd` は `presentation/`、`*_api_repository.gd` / `*_http_repository.gd` / `local_*_repository.gd` は `data/repositories/`、`*_response.gd` は `data/api/` にだけ置く。`class_name` はファイル名のパスカルケース（オートロード除く） |
| R1 | 契約と実装の命名: `data/repositories/` の実装が `extends` する契約が `foo_repository.gd` なら、実装のファイル名は `local_foo_repository.gd`・`foo_api_repository.gd`・`foo_http_repository.gd` のどれか。許可リストは使わない（違反ゼロで入れた） |
| N2 | `mst_` の命名: `master_data/` の `mst_*.gd`（`mst_*_repository.gd` の契約を除く）のファイル名は、`check_dependencies.py` の `MST_TABLES`（15 件のテーブル名）に載っているものだけ。許可リストは使わない（違反ゼロで入れた） |
| Y1 | `preload` / `extends` のパスの循環 |
| S1 | `core/` `master_data/` `contexts/<ctx>/` のファイルは presentation / domain / data のいずれかの下に置く |
| O1 | 欠番（旧構成の参照を検出するルール。旧構成の削除に伴い廃止。ID は詰めない。8 節） |
| T1 | 本番コード（app / core / master_data / contexts）は `tests/` `debug/` `qa/` を参照しない（オートロード名による参照も、参照先のスクリプトが `qa/` `tests/` `debug/` なら T1） |
| P3 | presentation（`core/presentation` を含む）は `domain/repositories/` の契約（`*Repository` の型・`*_repository` の変数・`AppContext.xxx_repository()`）を持たない。UseCase を呼ぶ。**許可リストあり** |
| U1 | `domain/use_cases/` のファイルに `Dictionary` と、要素の型の無い `Array`（`Array[...]` は可）を書かない（引数・戻り値・ローカル変数・`is Dictionary` のどれでも）。**許可リストあり** |
| U2 | domain の `*_result.gd` と `domain/repositories/` の契約に `Dictionary` を書かない。テーブル名からハッシュへの対応表 `table_hashes()` は恒久の許可。**許可リストあり** |
| H1 | presentation（`core/presentation` を含む）に `HTTPRequest` / `WebSocketPeer` / `FileAccess` / `DirAccess` を書かない（D2 の presentation 版）。**許可リストあり** |
| V1 | `static var` を書かない。ただし `static var _名前: RegEx`（RegEx のキャッシュ）は可。**許可リストあり** |
| V2 | 型なし `var`（`var x = 1`・初期値なしの `var x`）を書かない。`var x: T`・`var x := ...` は可。対象は `app/ core/ master_data/ contexts/ qa/`（V1 も同じ）。**許可リストあり** |
| F1 | `*_presenter.gd`・`app/`・`core/presentation/`・`qa/` と、行数を見る個別のファイル（`tools/check_dependencies.py` の `F1_EXTRA_FILES`。今は `reverb_client.gd` と `api_client.gd`）は 500 行以下。**上限は 500 で固定。これ以上緩めない（人の決定 2026-12-15。`F1_LIMIT` を固定するテストがある）。400 だった経緯: mailbox の presenter が 753 行になったことから導入した。`reverb_client.gd` は切り出して 400 行以下にした実績があるが、上限は 500 に統一した。** 超えるものは許可リストに現在の行数を書き、**増やさない**（分割は強制しない）。**許可リストあり** |
| PL1 | 許可リスト自体の不整合（列の数・件数・理由の欠け、未知の規則、既存の規則への使用、重複）。許可リストでは許せない |

`app/`・`tests/`・`debug/`・`qa/` は参照の制限を受けない（`tests/` `debug/` は D2 以外の層の規則も対象外。`qa/` は V1・V2・F1 も効く）。P3〜F1 は本番コード（app / core / master_data / contexts）だけが対象で、`tests/` `debug/` は見ない。

**規則 ID の注意**: この表の ID は検査の規則の ID。他の設計 md の `U1`・`P1`・`N2` などの記号は別の意味で使われている（例: `client-secret-protection` の U1〜U11）。他の md から規則を指すときは「規則 U1」と書く。R1（契約と実装の命名）・N2（`mst_` の命名）は S6 で足した（`docs/design/client-architecture/client_design.md`）。

### 許可リスト（既存の違反の棚上げ）

P3〜F1 は、既存の違反を **`tools/dependency_pending.txt`** に棚上げして入れた規則。サーバーの `api/tests/Architecture/` の `PENDING` と同じ方式で、約束は 3 つ。

1. 違反が許可リストの件数と**一致**すれば通る
2. 許可リストに無い違反、または件数より**多い**違反は失敗（新しい違反を足さない）
3. 許可リストの件数より違反が**少なければ失敗**（解消した分だけ件数を減らし、0 になった行は削除する。リストが縮む）

- 形式は 1 行 1 件、タブ区切りで `規則ID<TAB>パス<TAB>件数<TAB>理由`。`#` 始まりと空行は無視。件数は、その規則がそのファイルで数える違反の**行数**（1 行に複数あっても 1 件）。理由は必須
- 検出は「コメントと文字列リテラルの中を空白にした行（`sanitize` の結果）を 1 行ずつ正規表現で調べる」だけ。構文は解析しないので、複数行の引数リストの途中の行も拾い、コメント・文字列の中の語は拾わない
- **F1 だけ**件数が「ファイルの行数」。増えても減っても失敗（減ったら件数を実際の行数に直す）、500 行以下になったら失敗（行を削除する）。段の都合で増えるときは、その PR が件数を書き換え、理由に増えた分と理由を書いてレビューで確かめる
- 理由が `恒久:` で始まる行は、移行が終わっても残してよい（縮みの判定は同じ）。移行が終わって残ってよいのは、恒久と、見送りの理由つきの行だけ
- **移行の結果（client-architecture S8 時点。その後 mailbox の presenter を分割して F1 の行を外し、許可リストは U2 1 件と F1 の 3 件の計 4 行。その後 notification・information・login_bonus も分割して計 1 行）**: S8 時点で残っていたのは理由つきの 5 行（現在は U2 の 1 行だけ）。恒久（U2 の `master_storage_repository.gd` 1 件。`table_hashes()` はテーブル名からハッシュへの対応表で、行の型を持たない）と、見送り（F1 の presenter は 0 件。mailbox・notification・information・login_bonus は分割して行を外した。notification は一覧の行を `NotificationListView`、既読の操作を `NotificationOperation` へ、information は一覧とタブを `InformationListView` へ、login_bonus は受け取りの流れを `LoginBonusReceiveFlow`、報酬の文字を `LoginBonusText` へ切り出した。F1 の見送りの行は今は無い）。P3・U1・H1・V1・V2 と、F1 の `toast.gd`・`app_context.gd` の行は消えた。presenter・`app/`・`core/presentation/` が 500 行を超えたら F1 の行を足さず分割する（再検討の材料は Nexus の ADR 0009 の「結果」〔Nexus #102 でマージ済み〕）
- 許可リストを使えるのは P3〜F1 だけ。既存の規則（D1〜T1）と R1・N2 には使えず、違反は設計の誤りとして直す。**抑止コメントは今までどおり用意しない**。許可リストへの追加は、この移行（`docs/design/client-architecture/client_design.md`）の間の**既存の違反に限る**。新しい違反は足さず、直す
- 出力は `パス:行: [ID] 内容`。許可リストで許した件数は「許可リストで許容 N 件（規則別）」の 1 行で表示する


## 10. 画面の流れ

| 画面 | シーン | 説明 |
| --- | --- | --- |
| タイトル | `contexts/auth/presentation/title/title.tscn` | version 確認 → 認証 → login |
| 規約 | `contexts/agreement/presentation/agreement/agreement.tscn` | 未同意の規約があるときだけ表示。同意を送る。「確認する」で下の閲覧画面を重ねて開く |
| 規約の閲覧 | `contexts/agreement/presentation/terms_viewer/terms_viewer.tscn` | 規約画面の上に重ねる全画面。規約の URL から HTML を取得し（`FetchAgreementDocumentUseCase`）、`HtmlToBbcode`（`core/presentation/`。お知らせと共有するため agreement の presentation から移した）で BBCode にして `RichTextLabel` に描く。状態は読み込み中 / 表示 / エラー（再試行・ブラウザで開く）。遷移ではなく、閉じると規約画面に戻る。規約画面の `OverlayHost`（`TermsOverlay`。`FULLSCREEN`＝暗幕なし・全面タップでは閉じない）の上に載り、閉じるボタンと Android の戻る操作で閉じる（通信中も可） |
| ログインボーナス | `contexts/login/presentation/login_bonus/login_bonus.tscn`（login 直後の入口）・`login_bonus_from_home.tscn`（ホームのボタンから。継承シーンで `entry` だけ変える） | カレンダー（通常の段・VIP の段）と今日の報酬を表示する。login 直後は通信しない。ホームから開くときは `POST /login_bonus/list` で状態を取り、VIP の再受け取りボタン（`POST /login_bonus/receive`）を持つ |
| ホーム | `contexts/player/presentation/home/home.tscn` | メインメニュー |
| メール | `contexts/mailbox/presentation/mailbox/mailbox.tscn` | ホームの「メール」ボタンから開く（`SceneRouter.goto_mailbox()`）。一覧・カテゴリのタブ・絞り込み・一括受け取り。詳細・受け取り結果・一括の確認は同じシーンの上に重ねる部品（別シーンへ遷移しない）。開くたびに `POST /mailbox/list` |
| お知らせ | `contexts/information/presentation/information/information.tscn` | ホームの「お知らせ」ボタンから開く（`SceneRouter.goto_information()`）。カテゴリのタブ（クライアントで絞り込み。未読のあるタブに「●」）・一覧（行は `information_row.tscn`）・取り直しの失敗の帯。本文（`information_body.tscn`。`HtmlToBbcode` で描画）は同じシーンの上に重ねる全面のパネル（別シーンへ遷移しない）。開くたびに login の一覧をすぐ出し、`POST /information/list` で取り直す。本文が表示できたときに既読にする |
| 設定 | `contexts/settings/presentation/settings/settings.tscn` | ホームの TopBar の歯車アイコンから開く（`SceneRouter.goto_settings()`）。言語（日本語／English）の選択だけ。通信なし。切り替えると `ChangeLocaleUseCase` → 画面の作り直し（client-localization client_design.md 1-1） |
| API テスト | `debug/api_test/api_test.tscn` | デバッグ用（タイトル・ホームからは開けない。直接開く） |

遷移: タイトル → 規約 → ログインボーナス → ホーム ⇄ メール（ホームの「メール」ボタン → メール画面 →「戻る」でホーム）・ホーム ⇄ お知らせ（ホームの「お知らせ」ボタン → お知らせ画面 →「戻る」でホーム）。login が成功するまで先へ進まない（詳細は `docs/design/title-to-home/client_design.md`）。

## 11. API 通信と認証（要点）

詳細は [api.md](./api.md) とサーバーの api.md。

- 通信は `core/data/http/ApiClient` に一本化する（**例外**: Reverb のチャンネル認証 `/broadcasting/auth`。API の `/api` の外にあり `ApiClient` は `/api` を含むベース URL に付けるので通せない。`ReverbClient` が自分の `HTTPRequest` で行う。もう 1 つの例外: QA 専用の Slack 通知の送信 `qa/error_report/webhook_sender.gd`（`WebhookSender`）。Slack の webhook への投稿に認証・署名・冪等キーを付けず、401 の refresh や `session_expired` の副作用も持たないため、`ApiClient` を通さず自分の `HTTPRequest`〔1 回ごとに作って破棄・`max_redirects = 0`〕で送る。送る前に `TransportPolicy.check(url, false)` を通し、debug でも http を通さない。設計: `docs/design/error-report-to-slack/client_design.md` 6 節）。HTTP ステータスで失敗を分類し（NETWORK / MAINTENANCE / RATE_LIMITED / CONFLICT / BUSINESS 〔HTTP 299〕/ SESSION_EXPIRED など）、`AppError` として上位に渡す
- 認証は device_id ベース（sign_up は HMAC-SHA256 署名つき、sign_in）。保存トークンの有無で最初に呼ぶ API を決める。振り分けは `auth` の UseCase が持つ
- 401 は `ApiClient` が refresh して 1 回だけ再送する。refresh 失敗は `ApiClient` のシグナル `session_expired`（`EventBusBridge` が `EventBus` へ中継）で知らせる
- 変更を伴う認証付き POST（login・consent・`/login_bonus/receive`・メールの `open`・`receive`・`receive_all`・`lock`）には `X-Unique-Request-Identifier`（冪等キー）を付ける。キーの寿命は「ひとつの操作」で、持つのは presenter（操作の呼び出し元）
- API のベース URL と配信ホストは `ApiConfig` の 1 か所
- Reverb（WebSocket の通知）の接続先も `ApiConfig`（環境変数 `NEXUS_REVERB_HOST` / `_PORT` / `_SCHEME` / `_APP_KEY`、`[nexus]` の `reverb_host` / `reverb_port` / `reverb_scheme` / `reverb_app_key`、既定 `localhost` / `8080` / `ws` / `nexus-local-key`）。チャンネル認証の URL は API のベース URL の origin + `/broadcasting/auth`（設定は無い。Reverb のポートではなく API サーバーにある）。`ReverbEndpoint`（`core/domain`）は `AppContext` が `ApiConfig.reverb_endpoint()` から作り、組み立て時に `NotificationRealtimeApiRepository` へ渡す。タイトルの presenter は `StartRealtimeUseCase.handle()` を呼ぶだけ（ID・トークンは UseCase が `GetPlayerIdUseCase`・`GetAccessTokenUseCase` から取る）
