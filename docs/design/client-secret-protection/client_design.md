# クライアント署名の鍵（CLIENT_SECRET）の保護 クライアント設計

- 要件: `Nexus/docs/requirements/client-secret-protection.md`
- 全体設計（入力。マージ済み）: `Nexus/docs/design/client-secret-protection/overview.md`（決めること 11 節・未解決点 10 節・未確認 4 節）
- サーバー: コード・設定の変更なし（サーバー設計 S2・S3 は省略の見込み。overview 2 節）。署名の検証は `packages/nexus-core-security` の `VerifyClientSignature` のまま
- 関連するクライアント設計: [title-to-home](../title-to-home/client_design.md) 3-3・3-5（sign_up・署名）。この文書はその「`CLIENT_SECRET` の保護は別機能」の続き

- 鍵が pck に平文で入ることの許容・残るリスク: [release-transport-security](../release-transport-security/client_design.md) 4 節（この文書の本文は変えない）

> 状態: 設計（S4）。人の確認待ち。**この文書はコードを変えない。** 実コード・`tools/prepare_release_project.py`・`Makefile`・CI を読み、Godot 4.7.2 のヘッドレスで挙動を確かめて書いた。「仮置き」は AI の案で人の確認待ち。**鍵の値（本物・仮置き・テスト用）は、この文書のどこにも書かない**（要件 F1）。実際の書き出しは手元に書き出しテンプレートと `export_presets.cfg` が無く、**未確認**のまま。

## 0. 現状の確認結果（設計の前提）

| 見たもの | 分かったこと |
| --- | --- |
| `ClientSignature`（`contexts/auth/data/api/client_signature.gd`） | 鍵は `const CLIENT_SECRET`（仮置きの値）。`compute_signature(timestamp, nonce, body, secret = CLIENT_SECRET)` の既定引数と、`create_headers(body)` がその既定の鍵を使う。鍵・署名をログに出す箇所は無い |
| `AuthApiRepository.sign_up` | `ClientSignature.create_headers(JSON.stringify(body))` を `extra_headers` に付けて送る。`sign_in` は署名なし。`AuthApiRepository.new(api_client, token_store)` は `app/app_context.gd` と `debug/verify_auth_login.gd` が呼ぶ |
| 既存テスト | `client_signature_test.gd`: 既知ベクトルは引数 `secret` で渡す（既定の鍵に依存しない）。ただし `create_headers` のテストは既定の鍵で呼ぶ。`auth_api_repository_test.gd`: 期待値を `compute_signature(...)` の**既定の鍵**で作っている（Q8 の指摘どおり。鍵の取り方を変えると影響を受ける） |
| 失敗の型 | `AppError.Kind.LOCAL` は「端末内の失敗」で、`ErrorMessages.text` は `error.message` をそのまま出す（空なら「エラーが発生しました」）。`ErrorView` は文言と「再試行」を出す。`AuthenticateUseCase` は BUSINESS の 10002・10004 のときだけ sign_in / sign_up を切り替え、他の失敗はそのまま返す |
| 依存方向（`make check-deps`） | `contexts/auth/data/api/` の中どうしの参照は、同じコンテキスト・同じ層なので規則に当たらない。`core/data/config/ApiConfig` は URL・Reverb・platform の設定で、認証専用の値は持っていない |
| 複製ツール（`tools/prepare_release_project.py`） | 順に ①出力先の保護 ②未分類の検出 ③出力先を消して `INCLUDE` を複製 ④複製の `project.godot` の変換 ⑤ガード（複製の `.gd/.tscn/.tres` と `project.godot` の `res://` 参照が複製に実在するか。`%` `{` `*` を含む動的な文字列とコメント行は対象外）。終了コード 0 / 1（未分類・ガード）/ 2（引数・出力先）。`contexts/` は丸ごと `INCLUDE` なので、`contexts/` の下に足すファイルは分類の変更なしで複製に入る |
| `make check-release` | 複製を作る → `--import` → `--quit-after 60` でヘッドレス起動。終了コード 0・出力に `ERROR` が無い・`E2E: ドライバー有効` が無い、を確かめる。**出力に `ERROR` が 1 行でも出ると失敗する** |
| 起動〜認証の順序 | タイトルの presenter は MASTER（`GET /auth/version`）→ AUTH（sign_in / sign_up）→ LOGIN の順。version の `needs_update` は**マスターデータの更新が要るか**（`deploy_version` と最新の `sys_deploy` の比較）で、**アプリ本体の強制更新ではない**（7 節） |
| サーバー | `VerifyClientSignature` は `X-Client-*` の 3 ヘッダー・timestamp 300 秒・nonce 重複・署名を検証する。鍵はサーバーの環境変数 `CLIENT_SECRET`。サーバーのローカルの `.env` には `CLIENT_SECRET` の行があり（`CLIENT_SIGNATURE_SKIP_IN_LOCAL` の行は無く、検証は有効）、**クライアントの現在の定数と同じ値であることを確かめた**（一致・不一致の判定だけ。値は見ていない）。**現状のローカルは鍵を設定しなくても動いている**ので、この機能の後は開発者が環境変数を足す必要がある（N1） |

## 1. 画面・シーン構成と遷移

**画面・シーン・遷移の変更なし。** タイトルの AUTH 段階の失敗表示（文言と「再試行」）をそのまま使う。

| 状態 | 表示 |
| --- | --- |
| 鍵あり・sign_up 成功 | 変更なし（「新規登録中...」→ 次の段階） |
| 鍵なし（開発・録画。**新規**） | sign_up を**送らず**、AUTH 段階の失敗として「鍵が設定されていません（環境変数 NEXUS_CLIENT_SECRET）」（仮置き。`AppError.Kind.LOCAL`）と「再試行」を出す。再試行しても、鍵を設定して再起動するまで同じ表示になる。`sign_in`（保存トークンあり）は鍵なしでも動く |
| 鍵が違う・旧版（401 `INVALID_SIGNATURE`） | 既存のまま（「端末の確認に失敗しました」＋再試行）。7 節 |
| 時刻のずれ（401 `REQUEST_EXPIRED`） | 既存のまま（「端末の時刻を確認してください」） |
| 通信断・429・503 など | 既存のまま |

- 読み込み中・空の状態は無い（新しい画面は無い）。モバイル特有の事情: 鍵が入るのは、**製品用の複製（`make release-product`）から書き出した場合に限る**。鍵なしの複製（`make release-project`）から書き出すと鍵なしの製品ができてしまうので、書き出す前に `--verify-embedded` で確かめることを必須にする（6-3）。確かめた製品では「鍵なし」の表示は出ず、開発・録画のデスクトップだけに出る（出たら複製の取り違え）。製品が環境変数を読むことは想定しない（書き出したモバイルのアプリで `OS.get_environment` が使えるかは**未確認**）
- 文言に環境変数の名前を入れる理由: 名前は秘密ではなく、録画担当（N1）が原因にすぐ気付ける。overview 6 節の「利用者の画面に鍵に触れる文言を足さない」は製品を指す（製品では出ない）。**文言は仮置き**（人の確認待ち。8 節）

## 2. 構成と変更するファイル

### 2-1. 決めたこと（要点）

| # | 決めること | 決定 |
| --- | --- | --- |
| 1 | 生成ファイルの形式と置き場、読み込み方（**実装済み（コードと一致）。人の確認待ち。8 節 U1**。実装: `embedded_client_secret.gd`・`tools/prepare_release_project.py` の `SECRET_STUB`。書き出したアプリで読めるかは未確認〔U10〕） | **git に入れる「空の鍵の置き場」ファイル（GDScript の定数 1 個）を、複製の中だけで上書きする**。読み込みは `preload`（静的参照）。ファイルの有無を実行時に探さない（3 節） |
| 2 | 鍵を読む入口の層と置き場 | **`contexts/auth/data/api/` に新しい小さなクラス `ClientSecretSource`**。`ApiConfig`（core）には足さない（4 節） |
| 3 | テストの鍵の持ち方（Q8） | `compute_signature` / `create_headers` の鍵を**必須の引数**にし、`AuthApiRepository` に鍵の読み手（`Callable`）を注入できるようにする（5 節） |
| 4 | M1 と `res://` ガード | ガードは**鍵を埋め込む前**に走らせる。鍵なしの複製でも落ちない（6 節） |
| 5 | 鍵なし／製品用の区別（N3） | **別の make ターゲットと別の出力先**。製品用は `--embed-secret-env <環境変数名>` を付けたときだけ鍵必須。書き出す前に `--verify-embedded`（`make verify-product`）で鍵入りを確かめるのを必須にする（6 節）。**実装済み（コードと一致）。人の確認待ち（8 節 U1・U2・U7・U8・U11。実装: `Makefile` の `release-product`・`verify-product`）。書き出したアプリでの確認は未〔U10〕** |
| 6 | 鍵が無いときの失敗 | `AppError.Kind.LOCAL`。sign_up を送らない。ログは `push_warning`（値なし）（5 節） |
| 7 | 旧版が 401 のとき（Q4b・N9） | **画面は変えない**（仮置き。8 節 U4）。ただし overview の「`needs_update` が止める」は**事実と違う**（7 節。overview の訂正が要る） |
| 8 | 録画（e2e） | recording.md に鍵の渡し方と映り込みの確認を足す（9 節） |
| 9 | `make check-release` が鍵なしで通る（N8） | 現行コードで**実行して確かめた**（OK。10 節の結果）。設計後も通る根拠は 3・6 節 |

### 2-2. 追加・変更・削除するファイル

| 区分 | ファイル | 内容 |
| --- | --- | --- |
| 追加 | `contexts/auth/data/api/embedded_client_secret.gd`（と `.uid`） | `extends RefCounted` と `const VALUE := ""` だけ（コメントで目的を書く）。**git に入れる版は常に空**。複製ツールが複製の中だけで書き換える。`class_name` は付けない（`preload` で読む。名前を増やさない） |
| 追加 | `contexts/auth/data/api/client_secret_source.gd`（`class_name ClientSecretSource`） | 鍵を読む入口。`static func read() -> String`（`resolve(Embedded.VALUE, OS.get_environment("NEXUS_CLIENT_SECRET"))`）と、純粋関数 `static func resolve(embedded_value, env_value) -> String`（埋め込み値が空でなければそれ、無ければ環境変数、どちらも空なら `""`）。ログに何も出さない |
| 変更 | `contexts/auth/data/api/client_signature.gd` | `const CLIENT_SECRET` を**削除**。`compute_signature(timestamp, nonce, body, secret)` と `create_headers(body, secret)` は `secret` を**必須の引数**にする（既定値なし）。署名の規則・ヘッダー・nonce は変えない。冒頭コメントの「仮置きの値」の記述を直す |
| 変更 | `contexts/auth/data/repositories/auth_api_repository.gd` | `_init(api_client, token_store, secret_reader: Callable = Callable())`。無効な `Callable` なら `ClientSecretSource.read` を使う（`app_context.gd` と `debug/verify_auth_login.gd` の呼び出しは**変更なし**）。`sign_up` の先頭で鍵を読み、空なら LOCAL の失敗を返して送らない。`sign_in` は変えない |
| 変更 | `tools/prepare_release_project.py` | `--embed-secret-env <名前>`（製品用の複製）と `--verify-embedded <複製のパス>`（書き出す前の確認）を足す（6 節）。`SECRET_STUB`（上のファイルのパス）の定数。終了コード 3（鍵の環境変数が空・不正）と 4（確認で鍵が入っていない）を足す。docstring・使い方を更新 |
| 変更 | `tools/tests/test_prepare_release_project.py` | 6 節の観点を足す |
| 変更 | `Makefile` | `release-product`（製品用。鍵必須。**先頭で `build/release-product` を固定パスで `rm -rf` してからツールを呼ぶ**。6-1 手順 2）と `verify-product`（`build/release-product` の鍵入りの確認。鍵は要らない）を足す。`release-project` と `check-release` は変えない（鍵なしのまま CI で通す） |
| 変更 | `CLAUDE.md` | 製品ビルドの手順に環境変数・鍵必須・出力先の区別・開発の環境変数を足す（Q5。11 節） |
| 変更 | `tests/unit/...` | 5 節 |
| 変更なし | `core/data/config/api_config.gd`・`AppContext`・`AuthenticateUseCase`・`ErrorMessages`・`ErrorView`・`.gitignore`・`.github/workflows/ci.yml` | 触らない（CI にジョブも secrets も足さない） |
| 削除 | `ClientSignature.CLIENT_SECRET`（定数） | 上記。履歴に残る仮置き値は書き換えない（overview 9 節） |

### 2-3. 依存方向（`make check-deps` に当てた結果）

`AuthApiRepository`（data/repositories）→ `ClientSecretSource`（data/api）→ `EmbeddedClientSecret`（data/api、`preload`）、`AuthApiRepository` → `ClientSignature`（data/api）。**同じコンテキスト・同じ層の中だけ**で、domain・presentation・他コンテキストへの参照は増えない。

- この構成の雛形（空のスタブ・`ClientSecretSource`）を、リポジトリの写し（`app core master_data contexts tests debug` を一時ディレクトリに複製。`project.godot` は HEAD の版）に置いて `tools/check_dependencies.py` を実行した結果は **違反 0 件（検査 261 ファイル）**。同じ一時ディレクトリで `gdlint` と `gdformat --check` も通った（元のリポジトリは変えていない。一時ディレクトリは消した）
- `OS.get_environment` は data 層で使ってよい（D2 の対象は domain だけ。`ApiConfig` も同じ使い方）。domain（`AuthenticateUseCase`）は鍵を知らない
- 却下: **`ApiConfig` に `client_secret()` を足す案**。`core/` は全コンテキストが使う基盤で、認証専用の秘密を core に置くと、どのコンテキストからも鍵を読めてしまう。`ApiConfig` の `_resolve` は `rstrip("/")` など URL 向けの加工を持ち、鍵には合わない。**却下: `contexts/auth/domain` に鍵の契約（`ClientSecretProvider`）を置く案**。鍵を使うのは data の署名だけで、domain（UseCase）は署名を知らない（architecture.md の `AuthApiRepository` の記述）。契約を足すと使われない抽象になる

## 3. 生成ファイルの形式・置き場・読み込み（決めること 1）

### 3-1. ヘッドレスで確かめたこと（Godot 4.7.2.stable。ソースと `project.godot` は触らず、一時ディレクトリの最小プロジェクトで実行した）

| 場面 | 方法 | 結果 |
| --- | --- | --- |
| ファイルが**無い** | `ResourceLoader.exists("res://….gd")` | `false`。エラー・警告なし |
| 同上 | `FileAccess.file_exists`（`.gd`・`.cfg`） | `false`。エラー・警告なし |
| 同上 | `ConfigFile.load("res://….cfg")` | 戻り値 7（`ERR_FILE_NOT_FOUND`）。エラー・警告なし |
| 同上 | `load("res://無いファイル.gd")` を直接 | **`ERROR` を 2 行出す**（null が返る）。`make check-release` の `ERROR` 検査に引っかかる |
| ファイルが**ある** | 上の 3 方法 | すべて成功。`.gd` は `load` して定数を読める（`.tres`・`.cfg` も読めた） |
| `preload` する側と、そのファイルが**ある** | 空の定数 → 複製ツール相当の上書き | 空のとき「空」、上書き後は「空でない」を読めた |
| `preload` するファイルが**無い** | 同じ一時プロジェクトで起動 | 解析エラーで**終了せず固まった**（120 秒超で打ち切り）。静的参照は「ファイルの欠落を実行時にやり過ごす」ものではない |

### 3-2. 決定とその理由

**決定**: 空の定数だけを持つ `embedded_client_secret.gd` を git に入れ、`ClientSecretSource` が `preload` で読む。製品用の複製では、**複製の中のこのファイルだけ**を、鍵入りの 1 行で上書きする（元の作業ツリーには書かない。N4）。実行時に「ファイルの有無を探す」処理を持たない。

- 却下 A: **ファイルを複製の中に新規に作り、実行時に `ResourceLoader.exists` / `ConfigFile.load` で探す案**（overview の M1 の素直な形）。開発でエラーなしに諦める点は 3-1 のとおり成立する。却下の理由は書き出しである: 文字列のパスで読むファイルは、書き出しの設定（選んだリソースだけを出す形・`include_filter`）次第で**製品に入らない**ことがあり、入らなければ鍵なしの製品が黙ってできる。`.cfg` は特に、リソースでないので設定がなければ入らない。静的な `preload` なら依存として書き出しに含まれる（はず。**未確認**）。ファイルが無いときの `load` 直読みは `ERROR` を出して `check-release` を落とすので、必ず先に存在確認が要る点も、却下 A の手間になる
- 却下 B: **`.cfg` / `.json` / `.tres`**。同上の書き出しの問題があり、GDScript の定数に比べて型・文字の扱いの利点もない
- 採用案の弱点と対策: **開発者が空の定数に手で値を書いてコミットする**事故。対策は (1) 開発は環境変数で渡す手順（CLAUDE.md）、(2) 単体テストが「git の版の `VALUE` が空」を確かめる（値を書くとテストが落ちる）、(3) 手で値を書いたスタブでは、複製ツールの「`const VALUE := ""` がちょうど 1 行」の検査（6-1 手順 6）が合わず、**製品用の複製が失敗する**（見える失敗）、(4) レビュー（`bash scripts/check-private-info.sh` は鍵らしくない文字列を検出できるとは限らない。overview 7 節）
- 採用案の弱点: overview 4 節は「生成ファイルが無い開発でエラーなしに諦める」を前提にしていたが、この案は**ファイルが常に有る**（鍵の有無は値が空かどうか）。overview の M1 の趣旨（鍵を複製の中だけに入れる）は満たす。**overview の文言との差を人が確認する**（8 節 U1）
- 書き出し後の挙動は**未確認**: `preload` した `.gd` の定数が書き出したアプリで読めること（スクリプトの書き出し形式〔テキスト・バイナリトークン〕でも読めるはずだが未確認）、書き出したアプリで `OS.get_environment` が空になること

**実行時に鍵を読む順（N5。AI の案。人の確認待ち。8 節 U9）**: ① 埋め込み値（`EmbeddedClientSecret.VALUE`）が空でなければそれ ② 環境変数 `NEXUS_CLIENT_SECRET` ③ どちらも空なら「鍵が無い」（`""`）。製品は ① があるので環境変数を見ない（開発者の環境変数が製品の挙動を変えない）。値の前後の空白は**加工しない**（サーバーが環境変数をそのまま使うので揃える。環境変数の末尾の改行は手順で避ける）。N2: 空かどうかしか見ない（長さ・強度はサーバー）。

## 4. API 呼び出し

| API | 署名 | 変更 |
| --- | --- | --- |
| `POST /auth/sign_up` | 付ける（規則・ヘッダー 3 種・nonce は現状のまま） | **鍵の取り方だけ**変わる。鍵が空なら**送らない**（LOCAL の失敗） |
| `POST /auth/sign_in`・他の API | 付けない（Q6） | なし |

sign_up の流れ（変更後）: 本文を作る → `secret_reader.call()` で鍵を読む → 空なら `push_warning("署名の鍵が設定されていません")`（値・一部・長さを出さない）して `AuthSessionResult(null, AppError(LOCAL, …))` を返す（通信しない）→ 鍵があれば `ClientSignature.create_headers(JSON.stringify(body), secret)` を付けて従来どおり送る。`AuthenticateUseCase` は LOCAL を BUSINESS でないのでそのまま返し、sign_in への切り替えをしない。

## 5. モデル・null の扱い・失敗の型・ログ・テスト

- **モデル**: 新しいモデルなし。鍵は `String`。`null` は無く、「無い」は `""`。`OS.get_environment` は無いとき `""` を返す
- **失敗の型**: `AppError.Kind.LOCAL`（既存。`ErrorMessages` は `message` をそのまま出す）。文言は「鍵が設定されていません（環境変数 NEXUS_CLIENT_SECRET）」（仮置き）。`ErrorMessages` は変えない。`AppError` に種別を足さない（鍵なしは開発・録画だけで、利用者向けの分岐が要らない）
- **鍵を出さない**: 鍵・その一部・長さ・署名の全文を、ログ・`print`・`push_warning`・エラー文・テストの失敗メッセージに出さない。新設するログは「鍵が無い」という事実だけ。複製ツールも同じ（6 節）。鍵を読むコードに `print` を書かない
- **テストの鍵の持ち方（Q8）**:
  - `client_signature_test.gd`: 既知ベクトルは今のまま（引数の既知の値）。`create_headers` のテストも、テスト用の既知の値を引数で渡す
  - `auth_api_repository_test.gd`: 鍵の読み手に、テスト用の既知の値を返す `Callable` を注入する。期待値はその値と `compute_signature` で作る（本番の鍵・環境変数に依存しない）。署名の規則そのものは既知ベクトルが守る
  - 鍵の読み手が `""` のときの検査を足す（4 節）
  - `ClientSecretSource.resolve` は純粋関数なので、環境変数に触れずに全組み合わせを確かめる
  - `EmbeddedClientSecret.VALUE` が空であること（コミットされる版）を確かめる

## 6. 製品用の複製（決めること 4・5）

### 6-1. 複製ツールの順序（変更後）

`prepare_release_project.py` に **`--embed-secret-env <環境変数名>`**（製品用）を足す。無ければ今までどおり（鍵なし。スタブは空のまま複製される）。

1. 出力先の保護（既存。`check_out_dir`）
2. **製品用のときだけ**: 保護を通した直後に、**古い出力先（`build/release-product`）を消す**（鍵の検査より前。手順 3 で失敗しても前回の複製が残らない）。ただし手順 1 の保護で失敗（終了コード 2。出力先の誤り）したときや、argparse の引数エラー（これも 2）では、ツールはここまで進まないので消えない。そのため **`make release-product` は、ツールを呼ぶ前に Makefile が固定パス `build/release-product` を `rm -rf` する**（保護の対象外の固定パス。ツールの失敗の種類によらず古い出力が残らない）
3. **製品用のときだけ**: 環境変数を読む。**空・未設定なら終了コード 3**（複製は作らない。手順 2 で古い出力は消えている）。引用符・バックスラッシュ・改行・制御文字・ASCII 以外を含むなら終了コード 3（GDScript の文字列を壊さない。サーバーの `openssl rand -hex 32` の形は通る）。メッセージに値を出さない
4. 未分類の検出（既存）→ 出力先を作り直して複製（既存）→ `project.godot` の変換（既存）
5. **ガード（既存）**。ここではまだ鍵を書かない
6. **製品用のときだけ**: 複製の中の `SECRET_STUB` を読み、`const VALUE := ""` の行がちょうど 1 つあることを確かめて、鍵入りの行に置き換える。**置換は `re.sub` を使わず、固定の文字列置換（または置換結果を返す関数）で行う**（鍵の中の `\` や `\1` が置換の記法として解釈されないため。U6 で `\` は不可にするが二重に守る）。鍵に `res://` などが含まれても、ガードは手順 5 で先に済んでいるので実害はない。書いた後にもう一度読み、空でないことを確かめる（値は出力しない）。「鍵を埋め込みました（値は表示しません）」とだけ出す
7. 手順 3〜6 のどこかで失敗したら、**製品用のときは複製を消す**（鍵なしの複製が製品用の出力先に残るのを防ぐ。Makefile の削除・手順 2 の削除と合わせ、**`make release-product` が失敗した後に `build/release-product` は存在しない**。ツール単体を直接呼ぶ場合（make を通さない）は、手順 1 で失敗すると古い出力が消えない。手順は make を使うこと（CLAUDE.md に書く））

### 6-1b. 書き出す前の確認（`--verify-embedded`。M1 の穴を塞ぐ）

鍵なしの複製（`build/release-project`）から書き出すと鍵なしの製品ができ、デスクトップで確かめても**開発者のシェルの `NEXUS_CLIENT_SECRET` が実行時のフォールバックで効くので、鍵なしの製品が正常に見える**。そこで:

- `python3 tools/prepare_release_project.py --verify-embedded <複製のパス>`（`make verify-product` は `build/release-product` に対して呼ぶ）: 複製の `SECRET_STUB` を読み、次の**形に厳密に合う**ときだけ 0 を返す。**ファイルの行の 1 つが全体で `const VALUE := "<許容文字（U6）が 1 字以上>"` に一致し、そのような行がちょうど 1 つ**。次は通らない（4）: コメント行の中の同じ文字列、`"" + "x"` のような式、`static var` など別の宣言による上書き、`VALUE` が複数、空の定数。値・長さ・一部を出力しない（「鍵入り」「鍵なし」とだけ出す）。複製は変更しない
- **引数と終了コード（仮置き。U7）**: `--verify-embedded` は他の動作と**排他**で、`--out`・`--root`・`--force`・`--embed-secret-env` と併用したら引数エラー（argparse の相互排他。終了コード 2）。argparse の引数エラーは 2 を使う点に注意（4 と区別される）。複製のパスが存在しない・ディレクトリでない・スタブが無い場合は**4**（「鍵が入っていない複製」として扱い、書き出さない側に倒す。ツールの使い方の誤りと取り違えて黙って通すより安全なため）。出力は「鍵入り」「鍵なし（理由）」の 1 行だけで、9 節の確認 5 でも値が出ないことを見る
- **残存リスク**: 検査と書き出しの間で複製が別のものに入れ替わる穴は、ツールでは防げない。CLAUDE.md の手順に「`make release-product` の直後に `make verify-product`、その直後に書き出す。間に別の複製の作成（`make release-project`・`make check-release` を含む）を挟まない」「**鍵を更新したら必ず `make release-product` からやり直す**（`verify` は鍵が新しいかを判定できない）」を入れる
- **CLAUDE.md の手順に「書き出す前に必須」として入れる**（必須にすること自体が AI の仮置き。8 節 U11）（`make release-product` → `make verify-product` → 書き出し）。製品の確認（9 節）は `NEXUS_CLIENT_SECRET` を外した環境で行う
- 形の選び方: ツールの引数にして単体テストできるようにし、人が使う入口は `make verify-product` にした（`release-product` が成功しても、別の複製を書き出す誤りは防げないので、書き出す複製のパスを直接確かめられるようにしてある）
- 保留（人の判断。8 節 U8）: 鍵なしの複製に目印（出力先の名前・ファイル）を付ける案は、**書き出し名・書き出しの設定への影響が未確認**なので採らない

### 6-2. M1 と `res://` ガードの関係（決めること 4）

- **ガードは生成の前**。理由: (a) ガードが失敗時に「該当の行」を出力する（`find_bad_refs` の出力）ので、鍵を書いた後に走らせると、鍵を含む行が標準出力に出うる。生成の前なら、ガードは常に空の定数を見る。(b) 鍵なしの複製（`make check-release`）と製品用の複製で、ガードが見る内容が同じになる
- 鍵の行（定数 1 行）に `res://` は無く、動的文字列（`%` `{` `*`）の除外にも関係しない。鍵の文字を ASCII の安全な範囲に絞る（手順 3）ので、ガードの正規表現に誤って当たる文字は入らない
- **スタブの欠落もガードが検出する**: `ClientSecretSource` の `preload("res://contexts/auth/data/api/embedded_client_secret.gd")` は静的な `res://` 参照なので、複製にスタブが無ければ「複製に無い参照」で失敗する（`INCLUDE` の `contexts` は丸ごと複製されるので、通常は起きない。誰かがスタブを消したときの見える失敗）
- **鍵なしの複製で落ちない**: 鍵なしのとき、複製のスタブは git の版のまま（空）。`make check-release` はヘッドレス起動で `ClientSecretSource` を読むことがない（sign_up の時点まで鍵を読まない。`preload` は参照するスクリプトが読み込まれた時点で解決されるが、スタブは存在するので `ERROR` は出ない）。**確かめた結果は 10 節**

### 6-3. 鍵なしの複製と製品用の複製の区別（決めること 5・N3）

| | 鍵なし（検査用） | 製品用 |
| --- | --- | --- |
| ターゲット | `make release-project` / `make check-release`（**変更なし**。CI はこれだけ） | `make release-product`（**新規**） |
| 出力先 | `build/release-project` | `build/release-product`（**別のディレクトリ**） |
| 鍵 | 要らない。環境変数があっても**読まない**（鍵なしの複製に鍵が混ざらない） | 環境変数 **`NEXUS_RELEASE_CLIENT_SECRET`**（N6。下）が必須。無ければ終了コード 3（古い `build/release-product` は Makefile が先に消す） |
| 書き出す前 | 書き出さない（検査用） | `make verify-product`（終了コード 0 でなければ書き出さない） |
| コマンドライン | 鍵を含まない | 鍵を含まない（`--embed-secret-env NEXUS_RELEASE_CLIENT_SECRET` は**環境変数の名前**） |

- **N6（環境変数の名前）の決定**: 製品用は `NEXUS_RELEASE_CLIENT_SECRET`、実行時（開発）は `NEXUS_CLIENT_SECRET`。**別の名前にする**。理由: 開発者のシェルには開発の鍵（`NEXUS_CLIENT_SECRET`）が入っているのが普通で、同じ名前だと**開発の鍵で製品を作る**事故が起きる（開発と本番で別の鍵を使う F4 に反する）。overview の仮置き（同じ名前）の見直しで、人の確認待ち（8 節 U2）
- **取り違え防止**: (1) 出力先の名前を分ける（`release-product` だけを書き出す。CLAUDE.md に書く）、(2) 製品用は実行の最初と失敗時に出力先を消す（6-1 手順 2・7）、(2b) 書き出す前に `make verify-product` を必須にする（6-1b）、(3) 鍵なしの複製は鍵を読まないので、鍵なしの複製に鍵が入ることもない。**鍵なしの複製を書き出す誤りは、ツールだけでは防げない**（Godot で開く場所は人が選ぶ）。防ぐのは `make verify-product` を必須にする手順（CLAUDE.md）と、書き出し後のアプリの確認（S5 の未確認項目）。verify を飛ばす誤りは手順でしか防げない
- 製品用のターゲットの手順の確認: 環境変数なしで `make release-product` → 終了コード 3、および終了コード 2（引数エラー）でも、古い出力も含めて `build/release-product` が存在しない（Makefile の削除による）、を確認項目に入れる（11 節）
- **CI のジョブは作らない**（Q5）。`.github/workflows/ci.yml` は変えず、`permissions: contents: read` のまま、secrets を使わない。製品ビルドのジョブは書き出しテンプレートと `export_presets.cfg` が決まってから別の変更で（overview 7 節）

## 7. 旧版が 401 のときの表示と `needs_update`（決めること 7・N9）

**確かめた事実（コードを読んだ）**:

- タイトルの順序は MASTER（`GET /auth/version`）→ AUTH → LOGIN。MASTER の失敗は止めずに続行する
- version の `needs_update` は、端末の保存済み `deploy_version` と最新のマスターの版（`sys_deploy`）の比較で、**マスターデータの更新が要るかどうか**。サーバーの応答の項目（`needs_update`・`sys_deploy_id`・`master`・`asset`）にアプリ本体の版や最低版は無い。`CheckMasterDataUseCase` も、真ならマスターを取り直すだけ
- したがって、**鍵を更新した後の旧版（旧鍵を持つ）は、`needs_update` では止まらず**、MASTER を通ったあと AUTH の `sign_up` で 401（`INVALID_SIGNATURE`）になる。影響を受けるのは新規登録（保存トークンのない端末）だけ。既存の端末は `sign_in`（署名なし）なので止まらない（overview 8 節と同じ）

**overview の記述との食い違い**: overview 6 節・8 節の「強制更新は version API の `needs_update` に任せる」「旧版が `sign_up` の前に `needs_update` で止まるか未確認」は、**止まらない**が答えで、アプリ本体の強制更新の仕組みはクライアントにもサーバーにも無い。**overview の該当箇所の訂正が要る**（Nexus の別 PR。8 節 U3）。

**表示（Q4b。仮置き）**: 画面は変えず、既存の「端末の確認に失敗しました」＋再試行のままにする。旧版の利用者は再試行しても成功しない（アプリの更新が要る）。理由: (1) 旧鍵の旧版と、鍵が合っていない開発（本物の署名不正）を、クライアントは区別できない、(2) 強制更新の仕組みが無い状態で「更新してください」と出すと、時刻ずれ以外のすべての署名不正に断定的な文言を出すことになる、(3) 鍵の更新は漏えいの疑いがあるときだけ（overview 8 節）で頻度が低い。**「アプリを最新にしてください」の一文を `INVALID_SIGNATURE` に足す案は却下ではなく保留**（人が決める。8 節 U4）。強制更新（最低版の判定）は、必要なら別機能。

## 8. 未解決点と仮置き（**AI の仮置きは人の確認待ち**）

| # | 内容 | 仮置き | 備考 |
| --- | --- | --- | --- |
| U1 | 生成ファイルの形: 実行時に探す新規ファイル（overview の素直な M1）ではなく、**git に入れる空のスタブを複製の中で上書き** | 上書き方式（3-2） | overview 4 節の「生成ファイルが無い開発で諦める」前提と形が違う。`design-change` ではなく M1 の具体化として、overview の文言を人が確認 |
| U2 | 製品ビルドの環境変数名（N6） | `NEXUS_RELEASE_CLIENT_SECRET`（実行時の `NEXUS_CLIENT_SECRET` と別） | overview の仮置き（同名）と違う。取り違え防止が理由 |
| U3 | overview の「`needs_update` に任せる」の訂正（**AI の仮置きではなく、実コードで確認済みの事実による訂正**） | 訂正する（アプリの強制更新の仕組みは無い） | **Nexus で `design-change` の PR を先に出す**。訂正する箇所: overview 6 節の旧版の行、8 節の強制更新の行、10.1 の Q4b、10.2 の N9、11 節の S4 の項。この文書は旧版の挙動（7 節）を事実として書く |
| U4 | 旧版の 401 の文言に「更新してください」を足すか（Q4b） | 足さない（画面変更なし） | 強制更新が別機能で決まったときに再検討 |
| U5 | 鍵なしの失敗の文言 | 「鍵が設定されていません（環境変数 NEXUS_CLIENT_SECRET）」 | **製品の利用者に出る前提ではない（出たら複製の取り違え）**。`make verify-product` の必須化（6-1b）で穴を塞ぐことが前提 |
| U6 | 鍵の許容文字（複製ツール） | 表示可能な ASCII のみ。`"`・`\` と空白・制御文字は不可（終了コード 3） | `openssl rand -hex 32` の形は通る。環境変数の末尾の改行を黙って削らない（鍵が変わるため） |
| U7 | 終了コードの追加と `--verify-embedded` の仕様 | 3 = 製品用の鍵の環境変数が空・不正、4 = `--verify-embedded` で鍵が入っていない（複製のパスが無い場合も 4）。他の動作と排他 | 既存の 0・1・2 は変えない。**AI の仮置き。人の確認待ち** |
| U8 | 鍵なしの複製への目印（出力先名・ファイルなど）で、取り違えを機械的に防ぐか | 付けない。`make verify-product` の必須化で防ぐ | 目印が書き出し名・設定に与える影響が未確認。人の判断 |
| U9 | N4（複製の中だけに書く。元の作業ツリーには書かない）・N5（3-2 の読む順）・N8（10 節で確認） | AI の案（overview の仮置きどおり）。**人の確認待ち**。N8 の実行結果（10 節）だけは実際に確かめた事実 | N4・N5 は設計判断で、確定は人 |
| U10 | N7: 書き出したアプリで、`preload` した定数が読めること・`OS.get_environment` が空になること | **未確認** | 書き出しテンプレートと `export_presets.cfg` が手元に無い。M1 が成立しないと分かったら実装側で曲げず `design-change`（overview 4 節） |
| U11 | 書き出す前に `make verify-product` を必須にする手順（6-1b）と、終了コード 3・4 の追加 | 必須にする | **AI の仮置き。人の確認待ち**。必須にしないと、鍵なしの複製から鍵なしの製品ができる穴（M1）が残る |

## 9. 確認手順（S5 で実行する）

**前提（サーバー）**: ローカルのサーバー（`make up`、API :8090）。サーバーの `CLIENT_SECRET`（`.env`）を、クライアントの環境変数 `NEXUS_CLIENT_SECRET` と**同じ値**にする。値をコマンドラインやコンソールに出さず、サーバーの `.env` から読む（例: `export NEXUS_CLIENT_SECRET="$(grep '^CLIENT_SECRET=' <サーバーのリポジトリ>/.env | cut -d= -f2- | tr -d '"')"`。引用符・末尾の改行が付かないこと）。`CLIENT_SIGNATURE_SKIP_IN_LOCAL` は設定しない（署名の検証を有効のまま通す）。動画用シードは Nexus の `docs/workflow/recording.md` のとおり（Nexus 側の文書。実装の PR と同時に更新する）。

| # | 手順 | 期待 |
| --- | --- | --- |
| 1 | 単体テスト（`make test-quiet`）。観点は 10 節 | 通る |
| 2 | `make check-quiet`（依存方向 → lint → format → テスト → `check-release`） | すべて OK。鍵の環境変数は**未設定**のままで通る（CI と同じ条件） |
| 3 | `make check-release` を鍵なし（`NEXUS_RELEASE_CLIENT_SECRET`・`NEXUS_CLIENT_SECRET` を未設定）で | 複製が起動し、`ERROR` なし。複製の `embedded_client_secret.gd` が空のまま（`grep -c 'VALUE := ""' build/release-project/contexts/auth/data/api/embedded_client_secret.gd` が 1） |
| 4 | **古い `build/release-product` を事前に用意した状態で**（手順 5 の複製を残す）、(a) `make release-product` を環境変数なしで (b) 引数エラーを起こして（例: `make release-product` が呼ぶツールに、実装時にテスト用の不正な引数を渡す。または出力先の保護に失敗する状態）。(b) は終了コード 2 | (a) 終了コード 3、(b) 終了コード 2。**どちらも `build/release-product` が存在しない**（Makefile の `rm -rf` による。make を通さずツールを直接呼ぶと、(b) は消えない） |
| 5 | `NEXUS_RELEASE_CLIENT_SECRET` に確認用の値を入れて `make release-product`（値を画面に出さない） | 終了コード 0。コンソールに値が出ない。`build/release-product/…/embedded_client_secret.gd` に空でない定数がある（`grep -c 'VALUE := ""'` が **0**。値そのものは表示しない）。元の作業ツリーの同じファイルは空のまま（`git status` に出ない。`git diff` に鍵が出ない）。続けて `make verify-product` が終了コード 0。鍵なしの複製（`build/release-project`）に対する `--verify-embedded` は終了コード 4 |
| 6 | 手順 5 の複製を、**`NEXUS_CLIENT_SECRET` と `NEXUS_RELEASE_CLIENT_SECRET` を外した環境**（`env -u …`）で `--headless --import` → `--quit-after 60` で起動 | `ERROR` なし。E2EDriver は動かない（鍵ありの複製の起動確認。overview 5 節。CI では鍵がないため実行しない） |
| 7 | 録画（e2e）: 環境変数を設定して `--e2e-case=smoke --e2e-reset` でホームまで進む | sign_up が成功しホームへ進む。**環境変数を外して**同じコマンド → AUTH で「鍵が設定されていません…」と「再試行」が出て、サーバーのアクセスログに sign_up が来ない |
| 8 | 鍵が映らない確認（F7）: 動画の全コマ・コンソール・ログに、鍵・コマンドラインへの直書きが出ていない。**コマの目視**（鍵らしい文字列が無いこと）と、ログ・出力ファイルに鍵の値が 0 件（値を直書きしない形で検索する。例: `grep -F -- "$NEXUS_CLIENT_SECRET" <ファイル>` を件数だけ見る `-c` で。値は検索に使うだけで出力しない） | 映っていない |
| 9 | 署名が合わない場合: 環境変数を別の値にして sign_up | 「端末の確認に失敗しました」＋再試行（サーバーは 401 `INVALID_SIGNATURE`）。既存の動作の確認 |
| 10 | **書き出し（未確認）**: 手元に書き出しテンプレートと `export_presets.cfg` が無く、実際の書き出しはこの設計の範囲で確かめていない。S5 以降で、`build/release-product` を書き出し、書き出したアプリで sign_up が成功すること（鍵が読めること）と、環境変数が空であることを実機で確かめる | 未確認 |

- **製品の確認は `NEXUS_CLIENT_SECRET` を外した環境で行う**: デスクトップで製品の複製を動かすと、開発者のシェルの `NEXUS_CLIENT_SECRET` が実行時のフォールバックで効いて、鍵なしの製品が正常に見える。鍵が埋め込まれていることの確認は `make verify-product`（確認 5）が本体で、起動の確認（確認 6）は環境変数を外して行う
- `debug/verify_auth_login.gd`（`AuthApiRepository` を直接作る検証スクリプト）は、`NEXUS_CLIENT_SECRET` が無いと sign_up が LOCAL の失敗で終わる。実行前に環境変数を設定する（CLAUDE.md の前提に書く）
- 確認 7 の「鍵なし」の確認で `sign_up` が送られないことは、サーバーのログ（サーバーの `make up` のログ）で見る。レート制限（sign_up は IP あたり 10 回/時間）に注意し、撮り直しすぎない（recording.md）

### 9-1. 録画（e2e）の手順（recording.md）の更新内容（決めること 8）

**Nexus 側の文書で、実際の更新は実装の PR と同時**（この文書では変えない）。足す内容だけ:

- 前提に、環境変数 `NEXUS_CLIENT_SECRET` の設定を**必須**で足す（サーバーの `CLIENT_SECRET` と同じ値。サーバーの `.env` から読む例。コマンドラインに直書きしない。未設定だと `--e2e-reset` の sign_up が「鍵が設定されていません」で止まり、`sign_in` だけのケースは動く）
- 鍵が映らない確認を、「3. 変換と確認」と「4. PR への貼り方」に足す（動画・コンソール・PR の本文に鍵・コマンドラインへの直書きが出ていないことを、貼る前に確かめる）
- 動画の置き場（scratchpad）の注意に「鍵の環境変数を `export` した端末の画面を撮らない」を足す
- 鍵が映らない確認の置き場（F7）: **recording.md の「3. 変換と確認」**（録画の手順の中の確認）と、この設計の確認 8。PR の本文の確認欄にも 1 行入れる

## 10. 実際に確かめたこと（N8・N9・3-1）

| 確認 | 日時・コマンド | 結果 |
| --- | --- | --- |
| `make check-release` が鍵なしで通る（現行コード） | 2026-12-04 15:52（JST）。`env -u NEXUS_CLIENT_SECRET make check-release`（作業ツリーに元からある未コミットの変更を含む状態。ブランチは docs 用） | 複製の作成 → `--import` → ヘッドレス起動（`--quit-after 60`）→ 終了コード 0。「OK check-release: 複製は起動し、E2EDriver は動きません」。約 6 秒。鍵の値は出力に出ない（コマンドは環境変数を渡していない） |
| ファイルが有る／無い場合の読み込み | 一時ディレクトリの最小プロジェクトで `godot --headless -s`（Godot 4.7.2）。3-1 の表 | 3-1 のとおり |
| `preload` のスタブ方式の依存規則・lint・format | 一時ディレクトリに写しを作って `tools/check_dependencies.py`・`gdlint`・`gdformat --check` | 違反 0 件・問題なし。2-3 |
| タイトルの順序と `needs_update` の意味 | `title_presenter.gd`・`check_master_data_use_case.gd`・サーバーの version 応答の項目を読んだ | 7 節 |
| 実行前後の `project.godot` | 作業の前に退避して、最後に `cmp` | 同じ（変更なし。報告に記載） |

- **設計後（実装後）も鍵なしで通る根拠**: 鍵なしの複製はスタブが空のまま複製され、ガードを通り、起動は鍵を読まない。**実装後の再実行は S5 の確認 2・3**。ここで確かめたのは現行コードの `make check-release` と、スタブ方式の最小プロジェクトでの読み込みまで

### 10-1. 追加・変更するテスト（観点）

| 対象 | 観点 |
| --- | --- |
| `client_signature_test.gd` | 既知ベクトルは今のまま。`create_headers` は鍵の引数で署名が変わる（ヘッダー 3 種・nonce は毎回違う・timestamp は現在に近い）。署名にテスト用の鍵以外の値を使っていない |
| `client_secret_source_test.gd`（新規） | `resolve`: 埋め込みあり → 埋め込み（環境変数があっても）／埋め込みなし・環境変数あり → 環境変数／どちらも空 → `""`。`EmbeddedClientSecret.VALUE` が空（git の版） |
| `auth_api_repository_test.gd` | 鍵の読み手を注入した `sign_up`: 署名が注入した鍵・送った本文に対するもの／鍵が空: LOCAL の失敗で通信が 0 回（`calls` が空）／`sign_in` は鍵が空でも送る／鍵の取り方を変えても既存の観点（本文・Authorization なし・冪等キーなし・トークンの取り込み）が通る |
| `authenticate_use_case_test.gd` | 変更なし（偽の `AuthRepository`）。**LOCAL の sign_up 失敗が sign_in に切り替わらない**ことは、既存の分岐（BUSINESS のみ）の確認として 1 件足す |
| `error_messages_test.gd` | 変更なし（LOCAL は既存）。LOCAL が `message` を出す既存の検査で足りる |
| `tools/tests/test_prepare_release_project.py` | 製品用: 環境変数ありで複製のスタブが空でなくなる／**元の作業ツリーのスタブは変わらない**／コンソール出力に鍵がない／環境変数が空・未設定・不正な文字で終了コード 3 かつ**古い出力を残さない**（先に作った複製が消える）・新しい複製も作らない／ガード失敗・スタブ欠落で終了コード 1 かつ製品用の出力先が消える／置換が文字列置換（鍵に `\` や `\1` 相当の文字があっても〔許容文字の検査より前の関数単位の検査で〕そのまま入る）／手で値を書いたスタブ（`VALUE` が 1 行の空でない）では製品用が失敗する／**`--verify-embedded`**: 鍵入りで 0・空で 4・スタブ無しで 4・複製のパスが無いで 4・形が違う（`VALUE` の行が無い・複数・コメント内・`"" + "x"` の式・`static var` による上書き）で 4、他の引数との併用は引数エラー（2）、出力に値が出ず、複製を変更しない／鍵なし: 環境変数があっても複製のスタブは空のまま。既存のテスト（冪等・元を変えない・ガード）は通る |
| `debug/verify_auth_login.gd` と sign_in の既存テスト | 実装時に確認: `AuthApiRepository.new(api_client, token_store)`（注入なし）で作る既存のテスト・検証スクリプトのうち、**sign_in は鍵の環境変数がなくても通る**（`sign_in` は鍵を読まない）。sign_up は環境変数が必要（検証スクリプトの前提に書く） |
| 鍵の混入の検査 | 追跡ファイルに鍵が入っていないことは単体テストで保証できない。`bash scripts/check-private-info.sh --all` と人のレビュー（overview 9 節の公開前の確認は人） |

## 11. 実装の段取りと変更するドキュメント

**実装は 1 つの PR で足りる**（S5）。変更は auth の data 層 3 ファイル・複製ツール・Makefile・テスト・文書で、画面・domain・core を触らず、互いに依存し合う（スタブと入口と署名とツールが揃わないと、鍵なしの複製・`make check` のどちらかが壊れる）ので、分けない。PR 内の順序: ①スタブ・`ClientSecretSource`・署名の引数・`AuthApiRepository` とテスト（鍵なしの `sign_up` が LOCAL）②複製ツールと `release-product`・ツールのテスト ③文書。マージ後に鍵の環境変数を設定していない開発者・録画担当が出るので、PR の説明に「環境変数の設定が必要」を目立たせる（N1）。

| ドキュメント | 変更 |
| --- | --- |
| クライアントの `CLAUDE.md` | 製品ビルドの手順を書き直す: 製品は `make release-product`（環境変数 `NEXUS_RELEASE_CLIENT_SECRET` 必須。無ければ失敗）、書き出すのは `build/release-product` だけ。**書き出す前に `make verify-product` を必須とする**（鍵入りの確認。0 でなければ書き出さない。`make release-product` の直後に verify、その直後に書き出す。間に別の複製の作成を挟まない。鍵を更新したら必ず `release-product` からやり直す。ツールを直接呼ばず make を使う）。製品の起動確認は `NEXUS_CLIENT_SECRET` を外した環境で行う。`debug/verify_auth_login.gd` の実行前にも `NEXUS_CLIENT_SECRET` が要る。`make release-project`／`check-release` は鍵なしの検査用で**書き出さない**。開発・録画は `NEXUS_CLIENT_SECRET`（サーバーの `CLIENT_SECRET` と同じ値）を設定する。鍵・環境変数の値をコマンドラインに直書きしない。`ApiConfig` の行の隣に「鍵は `ClientSecretSource`」を足す。未確認（実際の書き出し）の記述は残す（Q5） |
| `.claude/api.md` | sign_up の署名の節に、鍵の出どころ（`ClientSecretSource`）と、鍵がないとき送らないことを 1〜2 行。鍵の値は書かない |
| `.claude/architecture.md` | 変更なし（`auth/data/api/` の署名の記述の範囲）。必要なら `api/` の説明に 1 行 |
| `docs/design/title-to-home/client_design.md` | 119 行・380 行の「`CLIENT_SECRET` の保護は別機能」に、この設計への参照を 1 行足す（本文は変えない） |
| Nexus の `docs/workflow/recording.md` | 9-1 の内容（**実装の PR と同時**） |
| Nexus の `docs/workflow/development-rules.md` | 規則 12（個人情報・トークン）を、鍵・秘密の値をソースや文書に書かないこと（値は環境変数か secrets から。テスト用の既知の値は例外）へ拡げる（**S5 と同時**。新しい規則は足さない） |
| Nexus の overview | 7 節 U3 の訂正（`needs_update`）と、U1・U2 の差分の反映（別 PR。この設計のマージ後） |
| サーバー | 変更しない（Q9 の文書更新は別 PR・サーバーのリポジトリ） |
