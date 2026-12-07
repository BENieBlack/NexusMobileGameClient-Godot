# 製品ビルドの https / wss の強制と、署名の鍵の許容 クライアント設計

- 判断（ADR。決定の理由と別案）: `Nexus/docs/adr/0010-release-transport-security.md`
- 関連するクライアント設計: [master-distribution](../master-distribution/client_design.md)（`MasterBaseUrl`。ADR 0008）、[client-secret-protection](../client-secret-protection/client_design.md)（鍵の設計。この文書は**上書きせず、追記・参照**する）
- サーバー: コード・設定の変更なし

> 状態: 設計。人の確認待ち。**この文書はコードを変えない。** 「仮置き」は AI の案。コードで確かめた事実（0 節）と、確かめていないこと（9 節）を分ける。**鍵・URL の本番値は、どこにも書かない。**

## 0. 現状の確認結果（コードで確かめた事実）

| 見たもの | 分かったこと |
| --- | --- |
| `core/data/config/api_config.gd` | `DEFAULT_API_BASE_URL = "http://localhost:8090/api"`、`DEFAULT_MASTER_BASE_URL = "http://localhost:8091"`、`DEFAULT_REVERB_SCHEME = "ws"`（host `localhost`・port `8080`・app_key `nexus-local-key`）。値は環境変数（`NEXUS_API_BASE_URL` など）→ `project.godot` の `[nexus]` → 既定の順（`_resolve`）。検証は無い。`reverb_scheme()` は `https`/`wss` → `wss`、**それ以外はすべて `ws`**（不正値を黙って ws にする）。`broadcasting_auth_url()` と `api_origin()` は API のベース URL の origin から作る |
| `project.godot` の `[nexus]` | `api_base_url`・`master_base_url` は `http://localhost…`、`reverb_scheme="ws"`。git の版は開発の値 |
| `master_data/data/api/master_base_url.gd` | `validate(raw, allow_insecure)`: 形（スキーム://ホスト[:ポート] だけ）を見て、**http は `allow_insecure` が真のときだけ可**。`allow_insecure_default()` は `OS.is_debug_build()`。これが現状唯一の https の強制。`NEXUS_ALLOW_INSECURE` のような環境変数の逃げ道はコード全体に**無い**（`allow_insecure` は `master_base_url.gd` と呼び出し側だけ） |
| 通信の出口 | **送信点は grep で数え直した**。`ApiClient`: `HTTPRequest` を作って送るのは `_send_http` の 1 か所だけ。呼び出し元は `_send`（217 行台。`request()` と `_refresh()` が通る。URL は `ApiConfig.api_base_url() + endpoint`）と `download()`（絶対 URL）の 2 経路。`ReverbClient`: `HTTPRequest` の送信が **2 か所**（`subscribe_guild` の presence-guild 認証〔`auth_http.request`、136 行付近〕と `_authenticate_channel`〔`_auth_http.request`、258 行付近〕。どちらも `_build_auth_request` で URL・本文を作る）と、`WebSocketPeer.connect_to_url` が 1 か所（`_do_connect`）。合計: ApiClient 側 1 点（呼び出し 2 経路）+ Reverb 側 3 点 |
| TLS の設定 | `core/` `contexts/` `app/` `master_data/` の `.gd` に `TLSOptions`・`verify`・`unsafe` は**無い**。`HTTPRequest` も `WebSocketPeer` も既定の TLS 検証のまま（既定が検証ありかは Godot の仕様で、9 節で確認する） |
| http:// ws:// の文字列（`debug/`・`tests/`・コメントを除く） | `api_config.gd` の `DEFAULT_API_BASE_URL`・`DEFAULT_MASTER_BASE_URL`（localhost）。`document_url.gd`・`html_to_bbcode.gd`・`information_body.gd`・`terms_viewer_presenter.gd` の「スキームの判定・開いてよい接頭辞」（接続先ではない）。`ws://` は `api_config.gd` のコメントと既定のスキーム値 `"ws"` のみ |
| 製品用の複製 | `tools/prepare_release_project.py` は `project.godot` を複製して autoload・plugins だけ変換する。**`[nexus]` の値は git の版のまま（localhost の http）**。`--embed-secret-env` は鍵だけを埋め込む。`debug/`・`tests/` は複製に入らない。終了コード 0〜4 を使用済み。`--verify-embedded` は鍵の有無だけ見る |
| `make check-release` | 鍵なしの複製をヘッドレスで起動する。接続先は見ない（localhost の http のまま通る）。ヘッドレスの起動は debug ビルド扱いのため、release の実行時の挙動は検査できない（`OS.is_debug_build()` は呼ぶバイナリによる。要確認、9 節） |
| 食い違い | `docs/DEVICE_CHECKS.md` は「http を使えるのは debug ビルドだけ（release は https のみ）」と書くが、マスター配信以外には実装が無い |
| 署名の鍵 | `contexts/auth/data/api/embedded_client_secret.gd` は git の版では空（`VALUE := ""`）。`export_presets.cfg` は無く、pck の暗号化・難読化の設定は無い。製品の複製のスタブに鍵が平文の定数で入る |
| サーバー | `.env.example`: `REVERB_SCHEME=http`・`REVERB_HOST=api-reverb`（キュー側から見た宛先。開発用）。`VerifyClientSignature`: `CLIENT_SECRET` 未設定、またはサンプル値（`your-secret-key` など）は local 以外で拒否。`ThrottleSignUp`: 既定は IP ごと 10 回・端末ごと 3 回・3600 秒（`security.php` の設定値）。複数鍵の仕組みは無い（overview 8 節） |

## 1. 画面・シーン構成と遷移

**新しい画面は無い。** 違反は既存の AppError（`Kind.LOCAL`）として、ErrorView の既存の表示に流す。

| 状態 | 表示 |
| --- | --- |
| 製品で API のベース URL が https でない | 通信を**送らず**、段階（MASTER など）の失敗として「接続先の設定が正しくありません（https が必要です）」（仮置き。`Kind.LOCAL`）と「再試行」。再試行しても設定を直して作り直すまで同じ。値（URL）は画面に出さない |
| 製品で Reverb が wss でない | 通知の WebSocket に**接続しない**。画面には出さない（通知は付加機能。`push_error` を 1 回、値なし）。HTTP の API は動く |
| debug ビルド（エディタ・debug の実行。e2e・録画を含む） | 変更なし。http / ws が通る |

- モバイル特有: 製品では環境変数が使えないことがある（`DEVICE_CHECKS.md` S2。未確認）ので、**製品の接続先は複製の `project.godot` に入れる**（2-3）。

## 2. 決めること（結論・理由・別案）

### 2-1. A: どこで強制するか

| 結論 | 理由 | 別案 |
| --- | --- | --- |
| **実行時（`ApiConfig` の検証 + `ApiClient` の送信前）と、複製のビルド時（`verify-transport`）の併用** | 実行時だけだと製品の既定の誤りが実機で初めて分かる。ビルド時だけだと複製後の書き換えを防げない（ADR 0010 の案 A1・A2） | 片方だけ |
| 実行時の検証は **core の純粋関数**（`ApiConfig` の隣に置く。名前は仮置き `TransportPolicy`）。**`ApiClient` は `_send_http` の冒頭の 1 か所**で URL のスキームを見る（`_send`〔`_refresh` を含む〕と `download` の 2 経路を同時に覆う。経路が増えても取りこぼさない）。違反は `result` に失敗を入れ、HTTPRequest を作らずに返す（リクエスト作成失敗と同じ形）。**Reverb は 3 点すべて**: `_do_connect`（ws_url）と、`HTTPRequest` の 2 つの送信点（`subscribe_guild` と `_authenticate_channel`）。2 つの送信点は共通の `_build_auth_request` の結果の URL を検査する形に寄せる（検査を 1 関数にまとめ、両方の送信前で呼ぶ。実装時に `_build_auth_request` の戻り値に検査を入れるか、送信前の共通ヘルパーにするかを選ぶ） | 出口は 4 点（`_send_http`・`WebSocketPeer`・Reverb の `HTTPRequest` 2 つ）。`download` も見るのは、サーバーが返す規約・お知らせの絶対 URL が http でも通るため（`DocumentUrl.resolve` は http:// も許す） | `ApiConfig` の getter の中で弾く（呼び出し側が AppError にできない。純粋関数にならない） |
| **規則は `MasterBaseUrl.validate` に揃える**: `http` / `ws` は `allow_insecure` が真のときだけ。**依存の向き**: architecture.md は「`core` は `master_data` に依存しない（`master_data` → `core` は可）」と定める（2-1 節）ので、core の `TransportPolicy` が `MasterBaseUrl.allow_insecure_default()` を呼ぶのは**禁止**。**`OS.is_debug_build()` を返す `TransportPolicy.allow_insecure_default()` を core に置き、`MasterBaseUrl.allow_insecure_default()` はそれを呼ぶ形に直す**（master_data → core は許可。挙動は同じ。`MasterBaseUrl` の既存テストは通る）。`.claude/architecture.md` は変更しない（規則どおり。`make check-deps` で確認）。 | 「製品は https のみ」の定義を 1 つ（core）にする。`MasterBaseUrl` は形がホストのみ（パス不可）で API の URL（`/api` 付き）には使えないため、**共用するのは「スキームと allow_insecure の規則」だけ**。別案: `TransportPolicy` が自前の `OS.is_debug_build()` を持つ（定義が 2 か所になる。不採用）。形の検査（パス・ポート）は足さず、スキームと空でないホストだけ見る | `MasterBaseUrl.validate` をそのまま API に使う（`/api` が形に合わない） |
| **debug ビルド限定の環境変数（`NEXUS_ALLOW_INSECURE` など）は作らない** | debug ビルドは元から http が通る。製品に効く逃げ道を持たない方が検査が単純（ADR 0010 の案 A3） | debug 限定の環境変数 |
| 違反時: 起動は**止めない**。`Kind.LOCAL` の失敗を返し、送らない・接続しない。`ErrorMessages` は `message` をそのまま出す（既存）。ログは `push_error` を 1 回（URL の値は出さない） | 起動を `get_tree().quit()` で止めると、原因が画面に出ない。既存の ErrorView の経路を使える | 起動時に落とす（原因が分からない） |
| `reverb_scheme()` の「それ以外は ws」を、**製品では wss 以外をエラーにする**（不正値を黙って ws にしない）。**検査は生の設定値ではなく、`reverb_ws_url()` で解決した後の URL のスキーム**を見る | 黙った ws への降格は、この強制の穴そのもの。生の値（空・`foo`）を見ても、解決後は ws になって通ってしまう | 現状維持（debug のみ ws） |
| localhost / 127.0.0.1 は**特別扱いしない**（debug ビルドだけ http 可。製品では localhost でも https が要る） | 製品が localhost に向く理由が無い。例外を作ると検査が複雑になる | 製品でも localhost の http を許す |

### 2-2. A: 本番値の置き場

| 結論 | 理由 | 別案 |
| --- | --- | --- |
| **製品用の複製の `project.godot` の `[nexus]` に、`make release-product` が環境変数から書く**。環境変数名は仮置き: `NEXUS_RELEASE_API_BASE_URL`・`NEXUS_RELEASE_MASTER_BASE_URL`・`NEXUS_RELEASE_REVERB_HOST`・`NEXUS_RELEASE_REVERB_PORT`・`NEXUS_RELEASE_REVERB_SCHEME`・`NEXUS_RELEASE_REVERB_APP_KEY`。ツールには**名前だけ**を渡す（鍵と同じ。URL は秘密ではないが、渡し方を揃える） | 現状、`[nexus]` は複製でも git の値（localhost）のまま。製品に本番値を入れる経路が無い。環境（本番・ステージング）ごとに値が変わるので git に書かない。製品では環境変数が使えないことがある（DEVICE_CHECKS S2）ので、実行時の環境変数に頼らない | (a) git の `project.godot` に本番値を書く（開発と衝突）。(b) 実行時の環境変数（モバイルで未確認） |
| Reverb の app_key は**秘密ではない公開の識別子**（クライアントが購読に使う）として、同じ経路で入れる。app_secret はクライアントに入れない（サーバーの値。`ApiConfig` にも無い） | app_secret を持たない設計（`ApiConfig` に app_secret が無いことを確認） | — |
| 製品用の複製で、`NEXUS_RELEASE_*` が未設定・空・不正なら**終了コード 5** で失敗（既存の 3 は鍵の環境変数なので別番号にする）。`--verify-transport` の不合格は**別の 6**（意味を混ぜない。仮置き） | localhost のままの製品を作らない | 既定の localhost を残す |
| 実行時の環境変数 `NEXUS_API_BASE_URL` などによる上書きは**残す**が、上書きした値も同じ検査を通す | 製品の PC 版などで検証に使える。検査があれば穴にならない | 製品では環境変数を読まない（仮置き。人が決める。10 節 Q3） |

### 2-3. A: 証明書の検証・ピンニング

- **検証を弱める設定は無い**（0 節。`TLSOptions` なし）。実装で弱める設定（`unsafe` など）を**足さない**ことを、4 節のテストではなく**レビューの観点**に入れる（grep で `TLSOptions`・`unsafe`・`verify` を見る検査を `check-release` に足す案は、誤検出が増えるので採らない。仮置き）。
- **ピンニングは対象外**: 証明書の更新でアプリの再配布が要り、失敗すると全員が接続できなくなる。サーバー側（ロードバランサー・CDN）の運用との合意が要る。必要になれば別の ADR（ADR 0010 の案 A5）。

### 2-4. A: release / debug を縛る仕組みが無い穴（残るリスク）

- 製品の判定は `OS.is_debug_build()` だけ。`export_presets.cfg` が無く、**書き出しを release にするかを縛る仕組みが無い**。**debug テンプレートで書き出した製品は、http も環境変数の上書きも通る**（実行時の検証が許す側に倒れる）。
- `--verify-transport` は複製の `[nexus]` の値は止めるが、**書き出しのテンプレート種別（release / debug）は見えない**。DEVICE_CHECKS の S4 は「https に繋がる」肯定側しか確かめず、この穴を見つけられない。
- **残るリスク**: release の書き出しを人が守る運用に依存する。debug のまま配布されても、`[nexus]` が https / wss なら通信自体は https になる（http を使うのは上書きされたときだけ）。debug 書き出しの製品は他にも debug 用の挙動が残る（E2EDriver は複製で除外済み）。
- **軽減案**: (1) `CLAUDE.md` の書き出し手順に「**release で書き出す**（debug のエクスポートテンプレートで書き出さない）」を足す。書き出しの手順は未整備なので、`export_presets.cfg` を決める段で release 固定にできるかを確認する（要確認）。(2) `DEVICE_CHECKS.md` に**否定側**の項目 S5: 製品を書き出した実機で、接続先を http にした状態（`[nexus]` を http に書き換えた書き出し）で起動すると**拒否される**（http の接続先が製品で使えない。debug 書き出しだと通ってしまうので、release で書き出せている確認にもなる）。(3) 将来 `export_presets.cfg` を置いたら、release の設定を CI で検査する案（この設計では採否を決めない）。

## 3. B: 検査（`tools/prepare_release_project.py` と Makefile）

### 3-1. 追加するもの

`--verify-transport <複製のパス>` を足す（`--verify-embedded` と同じ形。複製を変えない。値を出さない）。**併用規則**: 他の動作の引数（`--out`・`--embed-secret-env` など）とは併用不可だが、**修飾子 `--literals-only` だけは併用できる**（`--verify-transport` の検査の範囲を絞る修飾子で、動作ではない）。`--literals-only` は単独では引数エラー（2）。終了コード: 合格 0／不合格 **6**／引数エラー 2。次を見る:

1. **`[nexus]` の既定**（製品用の複製のみ）: `api_base_url`・`master_base_url` が `https://` で始まる。`reverb_scheme` が `wss`（`https`・`wss` の表記ゆれは `ApiConfig` と同じく許す）。**生の値が `ws`・空・不正でも不合格**（ツールは `ApiConfig` のように降格させない）。`reverb_host` が空でなく、`localhost`・`127.0.0.1` でない。
2. **文字列リテラル**（鍵なしの複製・製品用の複製の両方）: 複製の `.gd`・`.tscn`・`.tres` の中に `http://`・`ws://` が**許可リストの外に無い**。コメント行は対象外（既存のガードと同じ扱い）。許可リスト（ツールの中の定数。ファイルと理由つき）: `core/data/config/api_config.gd` の `DEFAULT_*`（開発の既定。実行時の検証が製品では弾く）、スキームの判定だけに使う `document_url.gd`・`html_to_bbcode.gd`・`information_body.gd`・`terms_viewer_presenter.gd`（接続先ではない）。**許可リストに無い新しい出現は失敗**（足すときは理由を書いて許可リストに足す。見える失敗にする）。許可は**行単位で、行の全文（またはコメントを除いた前半）が一致**するもの。許可した行の行末コメントに `http://` を書いても、コメント部分は無視するだけで許可は広がらない（行末コメントの混入で誤検出・見落としが出ないように、判定は「コメントを除いたコード部分」に対して行う）。アドオン（`godot-sqlite`）の更新で `http://` を含む文字列が入ると失敗する可能性があるので、その場合は**アドオン内は対象外にせず**、許可リストに理由つきで足す（アドオンは複製に入る=製品に入る物なので見る）。
3. 複製の `debug/` が無いこと（既存の分類で保証済み。確認のみ）。

### 3-2. Makefile

| ターゲット | 変更 |
| --- | --- |
| `release-product` | `NEXUS_RELEASE_*` の環境変数名をツールに渡す（鍵と同じ引数形式）。複製を作った後、**ツールの内部で 3-1 の 1・2 を実行**して失敗なら複製を消す（鍵と同じ「失敗したら製品を残さない」） |
| `verify-product` | `--verify-embedded` に加えて `--verify-transport` を実行する（鍵 → 接続先の順。どちらかが 0 以外なら止まる）。書き出す前の確認が 1 コマンドで済む |
| `check-release` | 複製の作成後、`--verify-transport` の**リテラルの検査（3-1 の 2）だけ**を実行（鍵なしの複製には製品の URL が無いため 1 は見ない。オプションで切り分ける。仮置き: `--literals-only`）。起動の確認は従来どおり |

### 3-3. テストの観点

| 対象 | 観点 |
| --- | --- |
| `tools/tests/test_prepare_release_project.py`（新しいクラス `Transport`） | https / wss の製品用の複製で 0／`api_base_url` が http で 5／`reverb_scheme` が ws で 5／`reverb_host` が localhost で 5／`[nexus]` が無い・キーが欠けているで 5／環境変数が未設定・空で `release-product` 相当が失敗し**複製が残らない**／**値を標準出力・標準エラーに出さない**（URL・host の値を含めないで理由コードだけ）／複製を変更しない／他の引数と併用で引数エラー（2）／許可リストの外のファイルに `http://` を足すと 5／許可リストのファイルでも `DEFAULT_*` 以外の行に足すと 5（行単位の許可。仮置き）／コメント行の `http://` は無視／`ws://` も同様／`https://`・`wss://` は誤検出しない（`http://` が `https://` の部分文字列でないこと）／許可リストの項目が複製に実在しない（リネームで古くなった）と**失敗**（古い許可を残さない）／既存のテストが通る |
| gdUnit `tests/unit/core/…/transport_policy_test.gd`（新規） | `allow_insecure` 偽: https / wss は可、http / ws は不可、空・スキームなし・`ftp://`・大文字スキーム・前後の空白は不可。真: http / ws も可。`reverb_scheme` の不正値は製品でエラー（debug は従来どおり ws）。**環境変数 `NEXUS_REVERB_SCHEME`・`[nexus]` の `reverb_scheme` が ws・不正値のとき、解決後の URL が製品で拒否される**（生の値でなく解決後の URL を検査する。`ApiConfig` の環境変数・設定の差し替えは既存テストの方法に従う）。localhost の https は可（製品でも。特別扱いしない）。URL の値が理由コード・メッセージに含まれない |
| `api_client_test.gd`（既存に追加） | 製品相当（`allow_insecure=false` を注入）で http の `request`・`download`・**`_refresh`（再認証）** が HTTP を**送らず**（`HTTPRequest` を作らない。`_send_http` を継承で差し替えるテストでは冒頭の検査まで本物を通す形にする）`Kind.LOCAL`／https は従来どおり送る／debug 相当（真）は http も送る。`allow_insecure` の注入は `MasterBaseUrl` と同じく引数・コールバックで受ける（`OS.is_debug_build()` を直接呼ばない。テストで製品の挙動を作れるようにするため） |
| ReverbClient の既存テスト | 製品相当で ws の endpoint は接続しない（`_ws` が作られない）／wss は接続を試みる。**`_authenticate_channel` と `subscribe_guild`（presence-guild）の 2 つの認証送信とも**、http の認証 URL では `HTTPRequest.request` を呼ばない（送信を差し替えられる形にして確かめる。実装で差し替え点を作る）／https は送る。`WebSocketPeer` の実接続はしない（既存の方針に従う。要確認） |
| `app/`・`title` の既存テスト | 変更なし（debug 相当の既定で通る）。製品相当の失敗の表示は presenter の既存の LOCAL の扱いで足りる |

## 4. C: 署名の鍵（#3）

**既存の client-secret-protection の設計に差分は無い。** 次を**追記**する（その設計の 0 節の下に 1 行の参照を足すだけ。本文は変えない）。

### 4-1. 製品の pck に平文で入る事実

- `make release-product` が鍵を製品用の複製の `embedded_client_secret.gd`（GDScript の定数）に入れる。`export_presets.cfg` が無く、pck の暗号化・スクリプトの暗号化・難読化は使っていない。したがって**製品のパッケージを展開し、pck を読める人は、鍵を取り出せる**。
- Godot のスクリプトは、書き出し時にバイトコード化できるが、定数の文字列は残るため、これに頼らない（挙動は要確認。断定しない。9 節）。

### 4-2. 許容する理由

- 鍵は**正規のアプリから来た要求かを確かめる補助**で、秘密の完全な保護を目的にしない（要件・overview の対象外「アプリ解析への完全な耐性」）。クライアントに入る鍵は原理的に取り出せる。
- 主防御はサーバー側（コードで確認）: `VerifyClientSignature`（timestamp 300 秒・nonce の重複拒否・署名の検証。確認済み）、サンプル値の鍵を local 以外で拒否（確認済み）、`ThrottleSignUp`（IP ごと 10 回・端末ごと 3 回・3600 秒。既定）。**ただし「端末」は `$request->input('device_id')`（クライアントが送る値）なので、乱数に変えれば端末ごとの 3 回は回避できる。実効の主防御は IP 単位の 10 回/時**（確認済み）。署名の対象は `sign_up` のみ（サーバーの `routes/api.php` で `client.signature` と `throttle.signup` が `/auth/sign_up` だけに付く。確認済み）。`sign_in` とゲーム API は署名ではなくアクセストークンで守る。モバイル回線の共有 IP（正規の利用者の巻き込み）と、`$request->ip()` が信頼プロキシの設定で正しい端末の IP になっているかは**未確認**。
- 鍵を取られたときの影響は**新規登録の署名の偽造**に限る（既存ユーザー・他の API の署名には使わない）。

### 4-3. 残るリスク

| リスク | 内容 | 軽減 |
| --- | --- | --- |
| 鍵の抽出 → 新規登録の大量作成 | 署名を偽造できる | `ThrottleSignUp` の IP 単位（10 回/時）が実効。端末単位は `device_id` が自己申告なので当てにしない（上記）。IP を変える（回線・プロキシ）と回避できる。大量のアカウント作成はサーバーの監視で気付く運用 |
| 鍵の漏えい後の復旧 | サーバーは鍵を 1 つしか持たない | overview 8 節の手順（サーバーの `CLIENT_SECRET` と新ビルドの同時切り替え。旧版の新規登録が配布まで 401）。複数鍵の同時許可はサーバーの変更で、頻度が上がったら別機能（要件の対象外のまま） |
| 通信路の盗聴 | 署名の本文・トークンが平文で流れる | **この文書の A（製品は https / wss のみ）が軽減策**。A が入って初めて、鍵以外の通信の保護が成立する |

### 4-4. 採らないもの

- **難読化（分割・XOR・文字列の組み立て）は採らない**: 解析する側が数分で戻せる。防御にならず、誤った安心を生み、コードと検査（`--verify-embedded` が値の形を見る）を複雑にする。
- **pck の暗号化は今回は採らない（要確認。保留）**: Godot の PCK の暗号化は、暗号鍵（256 ビット）をエンジンのビルドに焼き込むため、**カスタムのエクスポートテンプレート**が要る、と理解しているが、**外部の事実であり、Godot の公式ドキュメントで未確認**。確かめられていないので、断定せず、採否を決めない。仮に使っても、鍵はアプリのバイナリに入るので抽出は「遅くなる」だけ。書き出しの手順（`export_presets.cfg`・テンプレート）が決まったら、公式ドキュメントで条件を確かめて再検討する（10 節 Q5）。

## 5. 画面・ドキュメントの変更

| ドキュメント | 変更 |
| --- | --- |
| `docs/DEVICE_CHECKS.md` | 「サーバーへの接続」の「release は https のみ」を「**API・Reverb・マスター配信のすべて。実行時と複製の検査で強制**」に直し、この設計への参照を足す。新しい確認項目: **S4**（肯定側）製品を書き出した実機で、https / wss の本番（またはステージング）に接続できる（ログイン・マスター・通知）／**S5**（否定側。2-4）release で書き出した製品で、接続先を http にすると拒否される（ログイン前に「接続先の設定が正しくありません」が出て、サーバーにリクエストが届かない。debug 書き出しだと通る点も記す）／**S6** `make verify-product` が、接続先を http にした複製で不合格（終了コード 6）になる（実機不要。コマンドの結果）／S3（実 CDN の https）に「API・Reverb も」を追記。未確認の欄は空のまま（人・実機が確かめる） |
| `CLAUDE.md` | 製品ビルドの手順に、`NEXUS_RELEASE_*` の環境変数と、`verify-product` が接続先も見ること、**「release で書き出す（debug のテンプレートで書き出さない）」**（2-4）を足す。`ApiConfig` の行に「製品は https / wss のみ」を 1 行 |
| `.claude/api.md` | ベース URL の節に「製品は https。http は debug ビルドだけ」を足す（`DEVICE_CHECKS` と同じ表現） |
| `docs/design/client-secret-protection/client_design.md` | 冒頭の参照に 1 行: 「鍵が pck に平文で入ることの許容・残るリスクは [release-transport-security](../release-transport-security/client_design.md) 4 節」（本文は変えない） |
| `.claude/architecture.md` | 変更なし。`TransportPolicy` を core に置き `MasterBaseUrl` がそれを呼ぶ（master_data → core は許可）ので規則どおり。`make check-deps` で確認 |

## 6. 既存テスト・e2e・録画・前後比較への影響

- **影響なし（回避済み）**: e2e・録画・前後比較は debug ビルド（エディタ・ヘッドレスの Godot）で動き、`http://localhost` を使う。実行時の検証は `allow_insecure_default()`（`OS.is_debug_build()`）が真なら http を通すため、変わらない。
- 既存の単体テスト: `ApiConfig` の既存テストは、既定値・環境変数の優先順位・`reverb_scheme` の変換を見ているはず（読んでいない。実装時に確認）。`reverb_scheme()` の挙動（debug では不正値を `ws`）は変えないので、通る見込み。
- `make check-release` はリテラルの検査が増える。許可リストが足りないと失敗するので、初回の実装で実際に走らせて許可リストを確定する。
- 製品用の複製に対する `make check-release-quiet` は鍵・URL の環境変数が要らない（リテラルの検査だけ。3-2）。

## 7. サーバーへの依頼

- **依頼なし。**
- 確認（サーバー側の運用。依頼ではなく前提）: production・staging の API が https、Reverb が wss（`REVERB_SCHEME` のサーバー内の値はキュー側の宛先。クライアントの接続先とは別）で公開されること。サーバーの設計は、マスターの `base_url` を production・staging・review で https のみにしている（`.env.example` で確認）。API・Reverb について同等の記述は確認していない（10 節 Q6）。

## 8. 実装の段取り（クライアントの PR 3 本。1 本ずつ、前がマージされてから）

1. **PR 1: 実行時の強制**（`TransportPolicy`・`MasterBaseUrl.allow_insecure_default()` を core 側へ寄せる・`ApiConfig` の `reverb_scheme` の製品の扱い・`ApiClient` の送信前・ReverbClient の接続前・単体テスト）。docs は `.claude/api.md`・`DEVICE_CHECKS.md` の表現のみ。既存の挙動は debug で変わらない
2. **PR 2: 複製の検査と本番値の注入**（`prepare_release_project.py` の `--verify-transport`・`NEXUS_RELEASE_*` の受け取り・Makefile・`tools/tests`）。`CLAUDE.md` の手順の更新を含む。マージ後、製品を作る人は環境変数が増える（PR の説明に目立たせる）
3. **PR 3: ドキュメントと確認項目**（`DEVICE_CHECKS.md` の S4・S5、client-secret-protection への参照、鍵の許容の追記）。PR 1・2 に同梱してもよい（仮置き。docs だけの変更は小さいので、PR 2 に含める案も可）

**順序の理由**: 実行時の強制が先なら、検査が後から入っても製品は安全側に倒れる。検査が先だと、実行時の弾きが無い間に許可リストが固まらない。各 PR で `make check-quiet`（Nexus 側の PR は `check-doc-links.sh`・`check-private-info.sh`）。

## 9. 確かめたこと・確かめられなかったこと

**コードで確かめた（0 節）**: `ApiConfig` の既定値と順序・`reverb_scheme()` の降格・`MasterBaseUrl` の規則・通信の出口 3 か所・TLS の設定が無いこと・`[nexus]` が複製に git のまま入ること・`make check-release` が接続先を見ないこと・`NEXUS_ALLOW_INSECURE` が無いこと・サーバーの `ThrottleSignUp` の既定・サンプル鍵の拒否。

**確かめられなかった（断定しない）**:
- Godot の `HTTPRequest`・`WebSocketPeer` の**既定の TLS 検証が有効であること**（公式ドキュメントで確認する）。コード側に無効化の設定が無いことだけを確かめた。
- `godot --headless`（エディタのバイナリ）の `OS.is_debug_build()` が真であること。ADR 0008 の `MasterBaseUrl` の前提と同じだが、この設計では実機の release で確かめていない（`export_presets.cfg` と書き出しテンプレートが手元に無い）。
- 製品の書き出し後の環境変数の可否（`DEVICE_CHECKS` S2）。
- Godot の PCK の暗号化の条件・スクリプトのバイトコード化と定数の残り方（4-4）。
- `ApiClient.download` の中身の詳細（`request`・`download` の両方が `_send_http` を通ることは、コメント「HTTP を実際に送る唯一の場所」で確認したが、`download` の全体は読んでいない）。
- `ThrottleSignUp` のモバイル回線の共有 IP の巻き込みと、`$request->ip()` の信頼プロキシの設定（サーバー側）。
- `ApiConfig` の既存テストの中身。
- 実機での製品の接続（DEVICE_CHECKS S4・S5）。
- `_refresh` が `_send` 経由で `_send_http` を通ること（呼び出し元の構造は 244〜260 行・410 行の位置から読んだが、`_refresh` の本体は読んでいない）。

## 10. 確認事項（人が決める。AI の仮置きつき）

| # | 確認事項 | 仮置き |
| --- | --- | --- |
| Q1 | 実行時の強制の範囲 | API・チャンネル認証・Reverb・`ApiClient.download` の絶対 URL |
| Q2 | 本番値の環境変数名と `project.godot` への注入 | `NEXUS_RELEASE_API_BASE_URL`・`_MASTER_BASE_URL`・`_REVERB_HOST/_PORT/_SCHEME/_APP_KEY` |
| Q3 | 製品で実行時の環境変数による上書きを許すか | 許す（検査を通すのが条件） |
| Q4 | 違反時の画面の文言と LOCAL の扱い | 「接続先の設定が正しくありません（https が必要です）」。Reverb は画面に出さない |
| Q5 | pck の暗号化 | 保留（公式の条件を確かめてから再検討。今回は採らない） |
| Q6 | サーバーの API・Reverb の本番公開が https / wss であることの確認と、その記述の場所 | 人が運用で確認。サーバーに依頼はしない |
| Q7 | `ThrottleSignUp` の「端末」は自己申告の `device_id`（事実）。実効は IP 単位。これを許容するか、サーバー側で強化（別機能）するか。共有 IP・信頼プロキシは未確認 | 許容。強化はサーバーの別機能として人が判断 |
| Q8 | PR の分け方（3 本、または PR 3 を PR 2 に含める） | 3 本（docs は小さければ含める） |
| Q9 | 終了コード（環境変数の失敗 5・`--verify-transport` の不合格 6）と `--literals-only` の名前・併用規則 | 仮置きのとおり |
| Q10 | 製品のログ方針: `reverb_client.gd` の `print`（`_do_connect` で接続先 URL を出す。値は app_key を含む）を製品で出すか | 製品では出さない（debug のときだけ。URL・app_key をログに出さない）。人が決める |
| Q11 | release 書き出しを縛る仕組み（2-4。手順の文言だけか、`export_presets.cfg` の整備まで含めるか） | 手順の文言 + DEVICE_CHECKS S5。`export_presets.cfg` は書き出しの整備の段で |
