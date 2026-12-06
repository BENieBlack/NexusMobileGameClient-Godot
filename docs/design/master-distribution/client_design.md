# マスター配信ホストをサーバーが返す（基準 URL）クライアント設計

> 注（client-architecture S6）: `MasterDataRemoteRepository` は `MasterDataRepository`、`LocalMasterDataRepository` は `LocalMasterStorageRepository` に改名した（ファイル名も）。型・名前は [client-architecture](../client-architecture/client_design.md) 4 節で変わった。以下の記述は設計当時の名前のまま残す（履歴）。

- 決定: `Nexus/docs/adr/0008-master-base-url-from-server.md`（本文と追記。ADR 0001 を一部置き換える）
- 全体設計: `Nexus/docs/design/master-distribution/{overview,api}.md`
- サーバー設計（正）: `NexusMobileGameServer-Laravel/docs/design/master-distribution/api.md`（version 応答の `master` / `asset`。実装は #81・#82 でマージ済み）
- 関連するクライアント設計: [title-to-home](../title-to-home/client_design.md) 5 節（マスターデータ）。この文書はその「配信ホスト」の行だけを置き換える

> 状態: 設計（S4）。人の確認待ち。**この文書はコードを変えない。** 実コード（`ApiConfig`・`VersionResponse`・`MasterDataApiRepository`・`MasterVersion`・`CheckMasterDataUseCase`・`debug/verify_master_data.gd`・既存テスト）を読んで書いた。「仮置き」は AI の案で、人の確認待ち。

## 0. 現状の確認結果（設計の前提）

| 見たもの | 分かったこと |
| --- | --- |
| `MasterDataApiRepository.resolve_url(url)`（static） | `http` 始まりはそのまま、`/` 始まりは `ApiConfig.master_base_url()` を前置、それ以外は空文字（失敗）。呼ぶのは `download_table` だけ |
| `ApiConfig.master_base_url()` | 環境変数 `NEXUS_MASTER_BASE_URL` → `[nexus] master_base_url` → 既定 `http://localhost:8091` の順。末尾 `/` は除く。**ここは変えない**（フォールバックとして残る） |
| `VersionResponse.from_dict` / `to_domain` | `master.hash` と `master.tables` だけ読む。`asset`・`maintenance` は読まない。`JsonReader.get_dict` で `master` の null・欠落を吸収している |
| `MasterVersion`（`master_data/domain/entities`） | `needs_update` `sys_deploy_id` `master_hash` `tables`（`MasterTable` の配列）。URL の置き場は `MasterTable.url`（相対パスのまま）だけ |
| `CheckMasterDataUseCase` | version を 1 回取得 → 差分のテーブルごとに `_remote.download_table(table)`。保存済みの有無は `(テーブル名, hash)` で判定（`has_table_file(name, hash)`）。URL は見ていない |
| 保存先（`LocalMasterDataRepository`） | ファイル名は `mst_xxx_{hash}.sqlite`、状態は `user://master_state.json`（`deploy_id`・`master_hash`・テーブルごとの hash）。**URL も配信ホストも保存していない** |
| 依存方向（`tools/check_dependencies.py`） | `master_data/data` は `core`（`ApiConfig`・`ApiClient`）と `master_data/domain` を参照してよい（Da1 は「他コンテキスト」と presentation だけ禁止）。`core` は `master_data` を参照できない（C1） |
| `agreement_document_http_repository.gd` の `resolve_url(url, origin)` | 規約 HTML 用の**別物**（API の origin を前置する）。この変更とは無関係で、触らない |
| 既存テスト | `master_data_api_repository_test.gd`（`test_resolve_url`）、`version_response_test.gd`、`api_config_test.gd`（`master_base_url` の優先順）、`fake_master_repositories.gd`（`download_table` を差し替える偽物と `make_version`）、`check_master_data_use_case_test.gd` |

## 1. 画面・シーン構成と遷移

**画面の変更なし。** シーン・遷移・各状態の表示（読み込み中・失敗・空）・文言・タイトルの進捗表示「マスターデータを更新中 (n/m)」は変えない。**ユーザーに見える挙動は変わらない**（ダウンロード先のホストが内部で変わるだけ）。

- サーバーが `base_url` を返さない環境（ローカル・develop 等）は、今と同じ設定値で動く。
- 不正な `base_url` は無視して設定値にフォールバックする（エラー表示・再試行は出さない。サーバーの値が有効ならそのホストだけを使い、失敗しても設定値のホストへは再試行しない。取得に失敗すれば、取得失敗（`DOWNLOAD_FAILED`）の通知「マスターデータを取得できませんでした。保存済みのデータで続行します」（D8。原因ごとの文は title-to-home 5 節）になる）。
- **運用の注意**: release のクライアントは、非本番サーバーが返す http の `base_url` を**静かに無視**して設定値（既定は `localhost`）に落ちる（4-3）。警告ログは出るが画面には出ない。release のビルドを非本番の http サーバーに向けるときは、`[nexus] master_base_url` を合わせるか、サーバーに https の値を設定する。
- モバイル特有の事情: 通信断・タイムアウトの扱いは既存の `ApiClient.download` のまま。基準 URL のために通信を増やさない（`/auth/version` の応答に載ってくるだけ）。

## 2. 構成と変更するファイル

### 2-1. クラスの分担

| クラス（層） | 持つもの |
| --- | --- |
| `ApiConfig`（core/data/config） | **フォールバックの設定値**（`master_base_url()`）。変更なし。コメントの「version の url が "/" 始まりのときに前置する」を「サーバーの `master.base_url` が無い・不正なときの前置」に直す |
| `MasterBaseUrl`（**新規**。`master_data/data/api/master_base_url.gd`） | `master.base_url` の**検査だけ**（純粋関数）。`validate(raw: Variant, allow_insecure: bool) -> MasterBaseUrlCheck`（`{value: String, reason: String}`。通れば `value` が値で `reason` は空、未設定〔キー無し・null・空文字〕は両方空、不正なら `value` が空で `reason` に理由コード）、`allow_insecure_default() -> bool`（`OS.is_debug_build()`）。**理由を返す形にした**のは、警告ログの理由コード（4-4）を呼び出し側が出すため（文字列だけ返すと理由が失われる）。ログは検査の外（`VersionResponse.to_domain`）で出し、`validate` は副作用なしの純粋関数のままにする。サーバーの `PublicBaseUrl` と同じ規則（4 節） |
| `VersionResponse`（data/api） | `master.base_url` を**生のまま**読む（`master_base_url_raw: Variant`。キー無し・null は空文字）。`to_domain()` で `MasterBaseUrl.validate` を通し、`value` を `MasterVersion.master_base_url` に入れ、`reason` が空でなければ警告を出す |
| `MasterVersion`（domain/entities） | **`master_base_url: String`**（検査済み。無い・不正なら空文字）を足す。「サーバーが返した基準 URL」という意味だけを持ち、URL の連結規則は持たない |
| `MasterDataRemoteRepository`（domain/repositories。契約） | `download_table(table: MasterTable, master_base_url: String) -> MasterTableFileResult` に変える（引数を足す） |
| `MasterDataApiRepository`（data/repositories） | `resolve_url(url, server_base_url)` を**インスタンスメソッド**にして連結規則を持つ（3 節の表）。`download_table` が `resolve_url` を呼ぶ |
| `CheckMasterDataUseCase`（domain/use_cases） | 取得した `version` の `master_base_url` を、`download_table(table, version.master_base_url)` の第 2 引数に渡すだけ。URL を組み立てない |
| `debug/verify_master_data.gd` | 解決後のダウンロード先を表示する（6 節）。製品コードではない |

### 2-2. `base_url` の受け渡し（version 応答 → モデル → リポジトリ）

```
/auth/version の JSON
  → VersionResponse.from_dict      master.base_url を生で保持（キー無し・null・非文字列は空）
  → VersionResponse.to_domain      MasterBaseUrl.validate で検査。通った値だけ MasterVersion.master_base_url へ（不正は警告）
  → CheckMasterDataUseCase         download_table(table, version.master_base_url)
  → MasterDataApiRepository        resolve_url(table.url, master_base_url)
                                   空なら ApiConfig.master_base_url()（フォールバック）を前置
```

判断と理由:

- **`MasterTable` には持たせない**（テーブルごとに同じ値を複製しない。基準 URL は `master` に 1 つ）。**`download_table` の引数で渡す**。リポジトリに「最後の version の値」を状態として持たせると、同期の呼び出し順に依存し、同時実行や再実行（`X-Master-Update-Required`）で古い値を使うおそれがある。引数なら 1 回の同期の中で必ず同じ version の値になる。
- **保存しない**（`master_state.json` に入れない・メモリにも残さない）。保存すると、サーバーが基準 URL を変えた・消したのに古い値で取りに行く。毎回の version 応答が正で、ダウンロードの直前に使うだけにする。
- **検査は data 層**（`VersionResponse.to_domain` が呼ぶ）。domain は「検査済みの文字列か空」だけを受け取り、URL の規則（https・形）を知らない。domain に規則を置くと `OS.is_debug_build()` など実行環境の判定が domain に入る。
- `resolve_url` を static からインスタンスメソッドにする理由: **今は実益がない。ADR 0008 の波及の記述（「static からインスタンスメソッドへ」）に揃えただけ**（正直な評価）。フォールバックを `ApiConfig` の直読みのままにするので、差し替えやすさも増えない。引数は **`(url: String, server_base_url: String)`**。仮置き（8 節）: ほかに (a) static のまま引数だけ足す、(b) フォールバックをコンストラクタ注入（`MasterDataApiRepository.new(api_client, fallback_base_url)`。AppContext の組み立てが変わる）がある。(b) は注入の分だけ変更が増えるので、今は採らない。
- **依存方向の規則に反しない**: `master_data/data` → `core`（`ApiConfig`）と `master_data/domain`（`MasterVersion`・契約）の向きだけ。`MasterBaseUrl` は data 内。domain → data の参照は作らない（D1）。core は master_data を参照しない（C1）。`MasterBaseUrl` は `master_data/data/api/` に置くので層ディレクトリの外（S1）にもならない。`make check-deps` で確認する（実装 PR）。
- **AppContext・オートロードへの影響なし。** 組み立ては `MasterDataApiRepository.new(api_client)` のまま。新しいオートロード・シグナル・保存ファイルは足さない。

### 2-3. 変更するファイルと関数

| ファイル | 変更 |
| --- | --- |
| `master_data/data/api/master_base_url.gd`（新規） | 上の `validate` / `allow_insecure_default` |
| `master_data/data/api/version_response.gd` | `master_base_url_raw` を足す。`from_dict` で読む。`to_domain` で検査して `MasterVersion` へ。冒頭コメントの「`asset` は使わない」に `asset.base_url` を含むと書く |
| `master_data/domain/entities/master_version.gd` | `master_base_url` を足す。冒頭コメントの項目表を更新 |
| `master_data/domain/repositories/master_data_remote_repository.gd` | `download_table` の引数 |
| `master_data/data/repositories/master_data_api_repository.gd` | `download_table`・`resolve_url`。冒頭コメントの「将来サーバーが基準 URL を返す案への互換」を現状に直す |
| `master_data/domain/use_cases/check_master_data_use_case.gd` | `download_table` 呼び出しの引数（108 行目付近の 1 か所） |
| `core/data/config/api_config.gd` | コメントだけ（挙動は変えない） |
| `debug/verify_master_data.gd` | 解決後の URL の表示 |
| `docs/MASTER_DATA.md`・`.claude/api.md`・`CLAUDE.md` | 「`url` は `/` 始まりなら配信ホストを前置」の記述を、サーバーの `base_url` 優先・無ければ `ApiConfig.master_base_url()` に直す（CLAUDE.md の接続先の段は「`NEXUS_MASTER_BASE_URL` はサーバーが基準 URL を返さないときの前置」と 1 文足す） |
| `docs/design/title-to-home/client_design.md` 5 節の「配信ホスト」の行（298 行目）と 2-4 の配信ホストの記述（164 行目付近。「将来、サーバーが基準 URL を返す案」の注） | この文書へのリンクと 1 文を足し、古い記述（現行は設定値のみ・将来案）に「ADR 0008 で置き換え」と注す（本文は消さない） |
| `.claude/api.md` の 5 行目（基準 URL の紹介）と 29 行目（`url` の前置の説明） | サーバーの `master.base_url` 優先・無ければ `ApiConfig.master_base_url()` に直す |
| `master_data/domain/repositories/master_data_remote_repository.gd` | 契約コメントと引数名（`_master_base_url`）を直す |
| `debug/verify_master_data.gd` | 冒頭コメント（使い方・流れ）と、既存の `print("API: ... 配信: ...")` の「配信」を「配信（設定値）」に直し、ダウンロード先の行を足す |
| `tests/unit/master_data/data/master_data_api_repository_test.gd` | `resolve_url` と `download_table` の呼び出し（2 引数・インスタンス呼び出し）に合わせる |
| `tests/unit/master_data/domain/use_cases/fake_master_repositories.gd` | 偽の `download_table` の引数。`make_version(needs_update, table_hashes, deploy_id)` に `master_base_url: String = ""` を足し（**既定値は空文字**。既存テストは変わらない）、受け取った値を偽物が記録できるようにする |
| `MasterVersion` の生成箇所 | `version_response.gd`（`to_domain`）・`fake_master_repositories.gd`（`make_version`）・`local_master_data_repository_test.gd`（67・235 行目付近の `MasterVersion.new()`）。新項目の既定値は空文字なので、後者 2 つのテストは変更不要（確認だけ） |

## 3. API 呼び出し

呼び出しは増えない。`GET /auth/version?deploy_version=N` の呼び出しタイミング（タイトルの最初・認証の前、起動後の `X-Master-Update-Required` で再実行）と失敗時（`FAILED` で続行）は title-to-home の 3 節・5 節のまま。`base_url` はその応答の読み方が増えるだけ。

### 3-1. 応答の項目ごとの扱い

| 応答 | 扱い |
| --- | --- |
| `needs_update: false` | `master` は無い。ダウンロードしない（`UP_TO_DATE`）ので `base_url` は使わない。`master_base_url` は空 |
| `master` が無い・null | 空（既存の `JsonReader.get_dict`）。`master.tables` が空なら従来どおり `FAILED` |
| `master.base_url` が無い | 空。フォールバック（正常系。サーバーが未設定のとき） |
| `master.base_url` が null・空文字 | 空（フォールバック）。サーバーは返さない仕様だが、防御として「無い」と同じに扱う。警告は出さない（「未設定」の意味） |
| `master.base_url` が文字列でない（数値・配列・辞書・真偽） | 空（フォールバック）。**警告を出す**（理由 `not_a_string`。サーバーと同じコード。仕様外の値なので設定ミス・仕様変更の合図） |
| `master.base_url` が不正（4 節） | 空（フォールバック）。`push_warning` を出す（値は載せない。4-4） |
| `master.base_url` が正しい | `MasterVersion.master_base_url` に入れ、前置に使う |
| `asset` / `asset.base_url` | **読まない・保持しない**（下の理由） |

**`asset.base_url` を使わない理由**: 使い道が無い（アセットの配信 `url` は R23 の別機能でまだ無い）。ADR 0008 の追記も「クライアントは今は使わない・パースを足すのも R23 まで待つ」。読むと、R23 で `asset` の形（`base_url` の位置・意味）が変わったとき、使っていないのに壊れる・検査の規則が二重になる。`VersionResponse` が `asset` を読まないのは今までと同じなので、**何も足さない**のが一番安全。応答に `asset.base_url` が来ても無視される（加算的）。

### 3-2. ダウンロードに使う URL の決まり方（`resolve_url(url, server_base_url)`）

`server_base_url` は検査済み（空 = サーバーが返さない・不正）。フォールバックは `ApiConfig.master_base_url()`（環境変数 → `[nexus]` → 既定）。

| `url`（`master.tables[].url`） | `server_base_url` | 結果 |
| --- | --- | --- |
| `/masterdata/h/f.sqlite` | `https://cdn.example.com` | `https://cdn.example.com/masterdata/h/f.sqlite`（**サーバー優先**） |
| `/masterdata/h/f.sqlite` | 空 | `ApiConfig.master_base_url()` + `/masterdata/h/f.sqlite`（フォールバック） |
| `https://cdn.example.com/f`（`http` 始まりの絶対 URL） | （どちらでも） | **そのまま**（今の挙動を変えない。サーバーは絶対 URL を返さない。仮置き） |
| `f.sqlite`（`/` で始まらない） | （どちらでも） | 空文字（失敗。`download_table` は通信せず `PARSE`）。変更なし |
| `""` | （どちらでも） | 空文字（失敗）。変更なし |
| `//evil.example.com/f`（`//` 始まり） | （どちらでも） | **空文字（失敗）に変える**（仮置き）。`/` 始まりとして連結すると `base_url//evil...` になる。サーバーは返さないので、防御として弾く |

連結は `server_base_url + url` だけ（`base_url` は末尾スラッシュなし・`url` は `/` 始まりと検査済みなので、スラッシュの二重・欠落が起きない）。サーバーの値は**設定値のフォールバックより必ず優先**する（環境変数 `NEXUS_MASTER_BASE_URL` が設定されていても、サーバーが有効な `base_url` を返せばそちらを使う）。

## 4. Response からモデルへの対応と値の検査

### 4-1. 対応

| 応答 | `VersionResponse` | `MasterVersion` |
| --- | --- | --- |
| `master.base_url` | `master_base_url_raw`（生。キー無し・null は空文字） | `master_base_url`（`MasterBaseUrl.validate` の `value`。通らなければ空文字） |

null と欠落は同じ（空・警告なし）に扱う（D3）。型が文字列でない値（数値・配列・辞書・真偽）は `validate` が空にして理由 `not_a_string` を返し、警告を出す（3-1・4-4 と同じ。サーバーの `not_a_string` に合わせる）。

### 4-2. 検査の規則（`MasterBaseUrl.validate`）

ADR 0008 の仮置き（https のみ・開発は http も可・形が不正は無視）を、サーバーの `PublicBaseUrl` に**合わせた**形にする。クライアントがサーバーより緩いと改ざん・設定ミスの防御にならず、厳しいと「サーバーが返したのにクライアントが捨てる」食い違いが出る。

- 形: サーバーの正規表現と同じ。`^(https?)://ホスト(:ポート)?$`。ホストは英数字とハイフンのラベルをドットで連ねたもの（先頭・末尾はハイフン不可）。ポートは 1〜5 桁で、値は 1〜65535。**スキームは小文字のみ**（サーバーと同じ。`HTTPS://` は不正）。
- 不正になるもの: 空・スキーム無し・`https` と `http` 以外・パス・クエリ・フラグメント・末尾スラッシュ・ユーザー情報（`user@`）・空白・ポートの範囲外・IPv6 リテラル（`[::1]`）・アンダースコアを含むホスト（サーバーの正規表現と同じく通らない）。
- 前後の空白は**除かない**（サーバーが除いて返す前提ではなく、空白があれば不正）。
- スキームの規則: **https は常に可**。**http は `allow_insecure` が真のときだけ可**。
- **末尾の改行に注意（サーバーとの食い違い防止）**: サーバーの正規表現は末尾が `$#D`（PCRE の DOLLAR_ENDONLY）で、`https://cdn.example.com\n` のように**末尾が改行の値を不正にする**。Godot の `RegEx` には D フラグが無く、`$` は末尾改行の手前にも一致するので、そのまま移すと改行つきの値が通ってしまう。対策: **`$` ではなく `\z`（文字列の真の末尾）を使う**。加えて二重の防御として、`search()` の結果の `get_string() == raw`（全体一致）を確かめる。`\r`・`\n`・タブ・全角空白など空白類は、先頭・途中・末尾のどこにあっても不正になる（ホストの文字が ASCII の英数字とハイフンだけなので、規則で自然に弾かれる）。
- ホストの大文字（`CDN.Example.com`）は**可**（サーバーの正規表現も英大文字を許す。小文字に直さず、そのまま使う）。ポートは先頭ゼロを許す（サーバーは `(int)` で範囲を見る）: `00080` は 80 として可、`00000`（0）と `65536` は不可。

### 4-3. 「開発・ローカル」の判定方法（仮置き）

サーバーの「https のみ」は `APP_ENV`（production・staging・review）で決まる。クライアントには `APP_ENV` が無いので、別の判定が要る。

| 案 | 長所 | 短所 |
| --- | --- | --- |
| **A. `OS.is_debug_build()`（採用）** | エディタ・debug のエクスポートで真、release のエクスポートで偽。製品ビルドは**確実に** https のみになる。既存の `debug/` の置き方（製品ビルドから開発専用を除く）と同じ考え方。判定が 1 行で、テストは引数で差し替えられる | debug ビルドを実機の QA に配るとき、http の `base_url` も通る（意図どおり） |
| B. ホストが localhost 系（`localhost`・`127.0.0.1`・`10.0.2.2` など）のときだけ http 可 | ローカル以外の http は release でも弾ける | 実機の LAN（`192.168.x.x`）・エミュレータの別名・Docker のホスト名を列挙し続ける必要があり、漏れるとローカル検証が静かに設定値へ落ちて気づけない。release でも localhost の http が通る |
| C. `[nexus]` の設定（例 `allow_insecure_master`）で切り替え | 明示的 | 製品ビルドで設定が漏れる事故が起きうる。設定項目が増える |

**A を採用（仮置き）。** 組み合わせ（サーバー: 環境 → クライアント: 結果）:

| サーバーが返す値 | サーバーの環境 | クライアント（debug） | クライアント（release） |
| --- | --- | --- | --- |
| `https://…` | どれでも | 使う | 使う |
| `http://…` | production・staging・review | サーバーが返さない | （同左） |
| `http://localhost:8091` など | develop・ローカル等 | 使う | **無視してフォールバック**（設定値） |

最後の行は食い違いではなく意図した差（release のクライアントは、非本番のサーバーが返す http を受け付けない。フォールバックの設定値で動く）。**運用の注意**: これは静かに起きる（警告ログだけ。画面には出ない）ので、release のビルドを非本番の http サーバーに向けた検証では、ダウンロード先がサーバーの指定でなく設定値になる点を覚えておく（1 節）。クライアントがサーバーより**厳しい**のはこの 1 点だけで、それ以外の形の規則は一致させる。

### 4-4. 無視したときの記録

不正（形・http の不許可）で捨てるときは `push_warning("master.base_url を無視します（理由: <コード>）。設定値の配信ホストを使います")` を 1 回出す（`VersionResponse.to_domain` が `validate` の `reason` を見て出す）。理由のコードは **サーバーの `reason` と同じ 4 つ**: `invalid_format` `invalid_port` `https_required`（http を許さないとき。サーバーの環境が production 系でなくクライアントが release、の組み合わせでも同じコードを使う）`not_a_string`。クライアントにも `not_a_string` を持つ（非文字列は警告する。3-1・4-1）。**値そのものはログに出さない**（設定ミスで秘密やユーザー情報が混ざっていてもログに残さないため。サーバーと同じ）。**警告しないのは「空文字・null・キー無し」だけ**（未設定）。出す頻度は version を取得するたび（同期 1 回につき最大 1 回）。

## 5. マスターデータ・アセット

- **保存済みデータとの関係**: 保存済みのファイルは `(テーブル名, hash)` で識別していて（`mst_xxx_{hash}.sqlite`、`has_table_file(name, hash)`）、**URL もホストも保存・比較していない**。`url` は相対パス `/masterdata/{deploy_key}_{hash16}/{file}`（hash がパスに入る）で、基準 URL が変わってもパスは変わらない。
- **`base_url` が変わったときの再取得: 要らない。** 同じ hash のファイルは取り直さない（同じ内容を別ホストから取るだけ）。新しい hash（版が上がった）ときだけ、その時点の `base_url` でダウンロードする。移行（サーバーが `base_url` を返し始めた・変えた）で端末のデータは壊れず、ダウンロードの経路が変わるだけ。
- ホストが変わっても内容の同一性は hash で守られる（サーバーの hash は `manifest.json` のもので、取得後の hash 検証は従来どおり。基準 URL の検査は「どこへ取りに行くか」を守るだけで、内容の検証の代わりではない）。**取得後にクライアントが hash を検証しているかは既存の挙動のまま変えない**（未確認。実装 PR で `CheckMasterDataUseCase`・`save_table_file` を読んで確かめ、していなければ未解決点に追記する）。
- **アセット**: 今は何も変えない・保持もしない（3-1）。R23 で `asset.tables`・`url` と一緒に設計する。

## 6. 確認手順

画面の変更が無いので**動画は撮らない**（動画に映るものが無い。`--e2e` の自動操作で画面を通す手順も、ダウンロード先は画面に出ないので確認にならない）。確認は次の 2 段で行う。

| 段 | 何で | 見せるもの |
| --- | --- | --- |
| 1. 単体テスト（ヘッドレス） | `make test`（実装 PR で追加。7 節） | 検査の境界値・`resolve_url` の組み合わせ・応答のパース・UseCase が `base_url` を渡すこと |
| 2. 実サーバーとの結線（ログ） | `debug/verify_master_data.gd`（ヘッドレス。解決後のダウンロード先を表示させる） | サーバーの `MASTER_PUBLIC_BASE_URL` に応じてダウンロード先が変わること |

**証拠の位置づけ**: verify の「ダウンロード先」の行は、`resolve_url` を別に呼んで表示する**間接的な証拠**（実際の通信先そのものではない）。**直接の証拠**は、ケース 5 の `FAILED`（到達不能なサーバー指定のホストへ取りに行って失敗した）と、配信側（nginx）のアクセスログに来たリクエストのホスト。ケース 3 の成功も、設定値（到達不能）が使われなかったことの直接の証拠になる。

E2E（`E2EDriver`・`--e2e`）は使わない: 起動からホームまでの画面を通すためのもので、今回の変更は画面を通る前の内部の URL にしか効かず、ログも出ない。既存の通し（`--e2e-case=smoke` など）は**回帰の確認**として、実装 PR で 1 回流して成功すること（マスターの更新が壊れていない）を確かめる。

### 6-1. 前提

- サーバー: `make up`（API :8090、配信 :8091）。**ケース 2・3・5 は、サーバーの `APP_ENV` が production・staging・review でないこと**が前提（これらでは http の値をサーバーが返さない）。ローカルの既定の `local` などで撮る、`make migrate-fresh && make seed`、有効な `sys_deploy` と成果物があること（title-to-home の 7-1 と同じ）。
- `debug/verify_master_data.gd` は、`MasterVersion` ごとに「テーブル名 → `resolve_url` の結果」を `print` するよう実装 PR で直す（保存先は `user://verify_master/`。**更新を毎回走らせるため、実行前に `user://verify_master/` を消す**）。`server_base_url` が空だったか（フォールバックか）も同時に表示する。
- 実行: `NEXUS_MASTER_BASE_URL=<値> godot --headless --path . -s res://debug/verify_master_data.gd`（`GODOT_BIN` は環境に合わせる）。サーバーの環境変数は、サーバーのリポジトリの `.env`（または compose の環境）の `MASTER_PUBLIC_BASE_URL` を書き換えて api を再起動する。

### 6-2. ケース

| # | サーバー `MASTER_PUBLIC_BASE_URL` | クライアント `NEXUS_MASTER_BASE_URL` | 期待結果（ログ） |
| --- | --- | --- | --- |
| 1 | 未設定 | 未設定（`[nexus] master_base_url` も既定値のまま。`project.godot` に値があれば、その値が期待のホストになる） | 「サーバーの基準 URL: なし → 設定値を使用」、ダウンロード先は `http://localhost:8091/masterdata/...`、同期が `UPDATED`（回帰） |
| 2 | `http://127.0.0.1:8091`（ホスト表記だけ変える。同じ配信を指す） | 未設定 | ダウンロード先が `http://127.0.0.1:8091/masterdata/...` に変わり、`UPDATED`（**サーバーの値が使われた**） |
| 3 | `http://127.0.0.1:8091` | `http://localhost:9`（到達できない） | ケース 2 と同じダウンロード先で `UPDATED`（**サーバー優先**。設定値は使われない） |
| 4 | 未設定 | `http://localhost:9` | ダウンロード先が `http://localhost:9/...` で失敗（`FAILED`）（フォールバックが効いていることの裏返し） |
| 5 | `http://localhost:9`（到達できない別ポート） | 未設定 | ダウンロード先が `http://localhost:9/...` で失敗（`FAILED`）。**サーバーの値を使って取りに行った**ことの直接の証拠 |
| 6 | `https://cdn.example.com/x`（パスあり） | 未設定 | サーバーが警告ログを出して `base_url` を返さない → ケース 1 と同じ（フォールバック）。サーバーのログに `MASTER_PUBLIC_BASE_URL is invalid` が出ること |

- ケース 6 のサーバーのログ: サーバーのリポジトリの api のログ（`storage/logs/laravel.log`。docker では `make logs` などで api のコンテナのログ。**実際の場所は実装 PR で確かめる**。仮置き）を `grep "MASTER_PUBLIC_BASE_URL is invalid"`。`reason` は `invalid_format`。
- ケース 2 と 3 と 5 は `.env` の値を変えて api を再起動して撮る。**ローカルで別ホスト・別ポートに見せられるので、実在ドメインは使わない**（例の `example.com` はケース 6 の不正値の確認だけで、通信は起きない）。
- クライアント側の「不正は無視してフォールバック」「release で http を無視」は、実サーバーでは再現しづらい（サーバーが先に弾く）ので、**単体テストが唯一の確認**（7 節）。
- 結果の読み方: 標準出力の「ダウンロード先」の行と、`status=`（`UPDATED` / `FAILED`）。サーバー側は nginx のアクセスログ（`:8091` に来たリクエストのホスト）でも確かめられる。
- **未確認**: 実 CloudFront・https の配信（R24・R58）。https の検査は単体テストだけで、実機・実 CDN では未確認。

## 7. 追加・変更するテスト（観点。コードは書かない）

| ファイル | 観点 |
| --- | --- |
| `tests/unit/master_data/data/master_base_url_test.gd`（新規） | **正常**: `https://cdn.example.com`・ポート付き `https://cdn.example.com:8443`・ハイフン入りホスト・`http://localhost:8091`（`allow_insecure` が真）。**境界**: ポート 1・65535 は可、0・65536・6 桁は不可。**境界の追加**: ホストの大文字（`https://CDN.Example.com`）は可、ポート `00080` は可（80）・`00000` は不可。**不正**: 空・null（この 2 つは理由なしの「未設定」）・数値・配列（理由 `not_a_string`）・スキーム無し（`cdn.example.com`）・`ftp://`・大文字スキーム・末尾 `/`・パス・クエリ・フラグメント・`user@`・空白・IPv6・先頭または末尾ハイフンのラベル・アンダースコア。**空白類と改行**: 末尾 `\n`・末尾 `\r\n`・末尾 `\r`・先頭・途中・末尾のタブ・全角空白（`\u3000`）・途中の改行（**末尾改行は `$` の落とし穴の回帰テスト**。4-2）。**理由コード**: 各不正値が期待の `reason`（`invalid_format` `invalid_port` `https_required` `not_a_string`）を返すこと。**http の扱い**: `allow_insecure` が偽なら `http://…` は不可・真なら可、`https` はどちらでも可。**サーバーとの一致**: サーバー api のテストの正常・不正の例と同じ値を並べる（食い違いの検知） |
| `tests/unit/master_data/data/version_response_test.gd` | `master.base_url` ありで `MasterVersion.master_base_url` に入る（テスト実行は debug ビルドで `OS.is_debug_build()` が真なので、http の許可・不許可は `MasterBaseUrl.validate` の引数で別途確認。`to_domain` は https の例で見る）。キー無し・null・`master` が null・`needs_update` が偽・不正な値は空。`asset.base_url` が付いていても `MasterVersion` に影響しない（読まない） |
| `tests/unit/master_data/data/master_data_api_repository_test.gd` | `resolve_url` の組み合わせ表（3-2 の全行）。フォールバックは `ApiConfig.master_base_url()` を期待値にする。`download_table` が `server_base_url` を使った URL で `ApiClient.download` を呼ぶこと（`_client.handler` の URL を検査）・空ならフォールバックの URL・`url` 不正は通信しない |
| `tests/unit/master_data/domain/use_cases/check_master_data_use_case_test.gd` と `fake_master_repositories.gd` | 偽の `download_table` を 2 引数に変更。`make_version` に `master_base_url` を足せるようにする。UseCase が `version.master_base_url` を各テーブルの `download_table` に渡すこと（空も含む）。ハッシュが同じで `base_url` だけ違う再同期はダウンロードしないこと（5 節） |
| `tests/unit/core/data/config/api_config_test.gd` | **ApiConfig の挙動は変えない**ので、既存の優先順（環境変数 → `[nexus]` → 既定、末尾スラッシュ除去、空の環境変数は無視）のテストが通り続けること。サーバーの値と設定値の優先は `resolve_url` 側のテストで見る（ApiConfig は core でサーバーの値を知らない） |
| 回帰 | `make check-quiet`（依存方向 → lint → format → テスト） |

## 8. 未解決点・仮置き（人の確認待ち）

| 項目 | 仮置き | 備考 |
| --- | --- | --- |
| 「開発・ローカル」の判定 | `OS.is_debug_build()`（4-3 の案 A） | release のクライアントは、非本番サーバーが返す http の `base_url` を無視して設定値に落ちる（意図した差）。案 B・C は退けた理由を 4-3 に記載 |
| 検査の規則 | サーバーの `PublicBaseUrl` と同じ形（スキーム小文字・ホストの文字・ポート範囲）。前後の空白は除かない | サーバーの規則が変わったら両方を直す（片方だけ変えない）。テストで一致を見る |
| 検査 API の形 | `validate(raw, allow_insecure) -> {value, reason}`（副作用なし）。ログは `to_domain` が出す | 文字列だけ返す案は理由コードを出せないので退けた。検査クラスにログを持たせる案はテストしにくいので退けた |
| 受け渡し | `MasterVersion.master_base_url`（検査済み）＋ `download_table` の第 2 引数。保存しない | `MasterTable` への持たせ方・リポジトリの状態にする案は退けた（2-2） |
| `resolve_url` | インスタンスメソッド `(url, server_base_url)` | **今は実益なし。ADR 0008 の記述に揃えただけ**。static のまま、またはフォールバックのコンストラクタ注入でも成立する（2-2） |
| `http` 始まりの絶対 URL | そのまま使う（今の挙動を維持） | `begins_with("http")` は `httpfoo` も通す甘さがある。https のみの方針と合わせて `http://` / `https://` に絞るかは別の判断。**追跡先: アセット配信（R23）の設計で絶対 URL の扱いを決めるときに合わせて直す。それまでは Nexus の台帳に未解決点として載せるよう、人に提案する**（サーバーは絶対 URL を返さないので、今は実害なし） |
| ログの理由コード | サーバーと同じ 4 つ（`invalid_format` `invalid_port` `https_required` `not_a_string`） | `insecure_scheme` は作らない（サーバーに無い） |
| release で非本番 http を無視 | 静かに設定値へ落ちる（警告ログのみ） | 運用の注意として 1 節・4-3 に明記 |
| `//` 始まりの `url` | 失敗（空）に変える | サーバーは返さない。防御 |
| 不正のログ | `push_warning`（理由コードのみ。値は出さない） | |
| `asset.base_url` | 読まない・保持しない | R23 で `asset` の形と一緒に設計 |
| 確認の方法 | 動画なし。単体テスト＋ `verify_master_data.gd` のログ（6 節） | E2E は回帰のみ |
| ログの場所（ケース 6） | api の `laravel.log` を grep | 実際の場所は実装 PR で確かめる |
| ダウンロードの hash 検証 | 既存のまま。取得後にクライアントが検証しているかは**未確認** | 5 節。実装 PR で確かめ、していなければ別の課題にする |
| 実 CloudFront・https | **未確認** | R24・R58。単体テストの検査のみ |
| 配信ドメインを変えた直後のキャッシュ（CDN・古い設定値のクライアント） | この文書の範囲外 | ADR 0008 の「引き受けること」のとおり |

食い違いの報告: ADR 0008・サーバー api.md との食い違いは見つからなかった（キー名 `master.base_url`・値の形・未設定はキー無し・検査の規則・`asset.base_url` は今は使わない、すべて一致）。ADR の「波及」はクライアントを `resolve_url`「static からインスタンスメソッドへ」と書いており、この文書もそれに従った。
